-- Little Explorers — reliable account deletion
--
-- process-deletions used to read 'pending' rows and mark them 'processing'
-- one by one. A crash in between left rows stuck in 'processing' forever, a
-- failed delete was never tried again, and two overlapping runs could pick
-- the same row. Now:
--   * claim_deletion_requests() locks a batch atomically (skip locked), so
--     overlapping runs never share a row;
--   * rows stuck in 'processing' for longer than p_stale are claimed again;
--   * failed rows are retried with exponential backoff, up to p_max_attempts;
--   * finish_deletion_request() records the outcome.
-- Only the service role (the edge function) can call these.

alter table public.deletion_requests
  add column attempts        smallint    not null default 0,
  add column next_attempt_at timestamptz not null default now(),
  add column claimed_at      timestamptz;

drop index if exists public.deletion_requests_status_idx;
create index deletion_requests_due_idx on public.deletion_requests (status, next_attempt_at);

-- ---------------------------------------------------------------------------
-- claim_deletion_requests(limit, stale, max_attempts)
-- ---------------------------------------------------------------------------
create or replace function public.claim_deletion_requests(
  p_limit        integer  default 25,
  p_stale        interval default interval '30 minutes',
  p_max_attempts integer  default 5
)
returns setof public.deletion_requests
language plpgsql
security definer
set search_path = ''
as $$
begin
  return query
  update public.deletion_requests r
  set status     = 'processing',
      claimed_at = now(),
      attempts   = r.attempts + 1
  where r.id in (
    select d.id
    from public.deletion_requests d
    where d.attempts < p_max_attempts
      and (
        (d.status in ('pending', 'failed') and d.next_attempt_at <= now())
        or (d.status = 'processing' and d.claimed_at < now() - p_stale)
      )
    order by d.requested_at
    limit p_limit
    for update skip locked
  )
  returning r.*;
end;
$$;

-- ---------------------------------------------------------------------------
-- finish_deletion_request(id, ok, error)
--   Backoff after a failure: 30 min, 1 h, 2 h, 4 h, ... capped at 24 h.
-- ---------------------------------------------------------------------------
create or replace function public.finish_deletion_request(p_id uuid, p_ok boolean, p_error text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.deletion_requests r
  set status          = case when p_ok then 'completed' else 'failed' end::public.deletion_status,
      processed_at    = now(),
      claimed_at      = null,
      error           = case when p_ok then null else coalesce(p_error, 'unknown error') end,
      next_attempt_at = case when p_ok then r.next_attempt_at
                             else now() + least(interval '15 minutes' * power(2, r.attempts), interval '24 hours')
                        end
  where r.id = p_id and r.status = 'processing';
end;
$$;

revoke all on function public.claim_deletion_requests(integer, interval, integer) from public, anon, authenticated;
revoke all on function public.finish_deletion_request(uuid, boolean, text) from public, anon, authenticated;
grant execute on function public.claim_deletion_requests(integer, interval, integer) to service_role;
grant execute on function public.finish_deletion_request(uuid, boolean, text) to service_role;

-- ---------------------------------------------------------------------------
-- request_account_deletion(): asking again revives a request that ran out of
-- retries instead of adding a second row.
-- ---------------------------------------------------------------------------
create or replace function public.request_account_deletion()
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  if (select auth.uid()) is null then
    raise exception 'not signed in' using errcode = '42501';
  end if;

  select id into v_id
  from public.deletion_requests
  where parent_id = (select auth.uid()) and status in ('pending', 'processing', 'failed')
  order by requested_at desc
  limit 1;

  if v_id is null then
    insert into public.deletion_requests (parent_id)
    values ((select auth.uid()))
    returning id into v_id;
  else
    update public.deletion_requests
    set status = 'pending', attempts = 0, next_attempt_at = now(), claimed_at = null
    where id = v_id and status = 'failed';
  end if;

  return v_id;
end;
$$;

revoke all on function public.request_account_deletion() from public, anon;
grant execute on function public.request_account_deletion() to authenticated;
