-- Little Explorers — sync, privacy and retention functions

-- ---------------------------------------------------------------------------
-- sync_progress(profile_id, attempts)
--   Called by the app when the parent has turned on cloud backup.
--   Idempotent: re-sending the same client_attempt_id is a no-op, so the
--   offline queue can safely retry after a dropped connection.
--   `attempts` is a JSON array of:
--     { client_attempt_id, activity_id, correct_count, total_count,
--       hints_used, stars, completed_at }
-- ---------------------------------------------------------------------------
create or replace function public.sync_progress(p_profile_id uuid, p_attempts jsonb)
returns table (accepted integer, duplicates integer)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_total    integer;
  v_inserted integer;
begin
  if not public.owns_profile(p_profile_id) then
    raise exception 'profile not found' using errcode = '42501';
  end if;

  if jsonb_typeof(p_attempts) <> 'array' or jsonb_array_length(p_attempts) > 500 then
    raise exception 'attempts must be an array of at most 500 items' using errcode = '22023';
  end if;

  v_total := jsonb_array_length(p_attempts);

  with incoming as (
    select *
    from jsonb_to_recordset(p_attempts) as a(
      client_attempt_id uuid,
      activity_id       text,
      correct_count     smallint,
      total_count       smallint,
      hints_used        smallint,
      stars             smallint,
      completed_at      timestamptz
    )
  ),
  inserted as (
    insert into public.activity_attempts
      (client_attempt_id, profile_id, activity_id, correct_count, total_count,
       hints_used, stars, completed_at)
    select client_attempt_id, p_profile_id, activity_id, correct_count, total_count,
           coalesce(hints_used, 0), stars, completed_at
    from incoming
    on conflict (profile_id, client_attempt_id) do nothing
    returning activity_id, correct_count, total_count, stars, completed_at
  ),
  aggregated as (
    select activity_id,
           max(stars) as stars,
           max(round(100.0 * correct_count / total_count))::smallint as score,
           count(*) as n,
           max(completed_at) as last_played
    from inserted
    group by activity_id
  ),
  upserted as (
    insert into public.learning_progress as lp
      (profile_id, activity_id, completion_status, best_stars, best_score, attempts_count, last_played_at)
    select p_profile_id, activity_id, 'completed', stars, score, n, last_played
    from aggregated
    on conflict (profile_id, activity_id) do update set
      completion_status = 'completed',
      best_stars     = greatest(lp.best_stars, excluded.best_stars),
      best_score     = greatest(lp.best_score, excluded.best_score),
      attempts_count = lp.attempts_count + excluded.attempts_count,
      last_played_at = greatest(lp.last_played_at, excluded.last_played_at)
    returning 1
  )
  select count(*) into v_inserted from inserted;

  return query select v_inserted, v_total - v_inserted;
end;
$$;

revoke all on function public.sync_progress(uuid, jsonb) from public, anon;
grant execute on function public.sync_progress(uuid, jsonb) to authenticated;

-- ---------------------------------------------------------------------------
-- request_account_deletion()
--   Creates a pending request. The process-deletions edge function performs
--   the actual erasure with the service role (including auth.users).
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
  where parent_id = (select auth.uid()) and status in ('pending', 'processing')
  limit 1;

  if v_id is null then
    insert into public.deletion_requests (parent_id)
    values ((select auth.uid()))
    returning id into v_id;
  end if;

  return v_id;
end;
$$;

revoke all on function public.request_account_deletion() from public, anon;
grant execute on function public.request_account_deletion() to authenticated;

-- ---------------------------------------------------------------------------
-- purge_old_attempts(days)
--   Retention: raw attempts are kept for 90 days by default; the aggregated
--   learning_progress row stays. Schedule daily with pg_cron, e.g.
--     select cron.schedule('purge-attempts', '15 3 * * *',
--       $$select public.purge_old_attempts(90)$$);
-- ---------------------------------------------------------------------------
create or replace function public.purge_old_attempts(p_days integer default 90)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_deleted integer;
begin
  delete from public.activity_attempts
  where completed_at < now() - make_interval(days => p_days);
  get diagnostics v_deleted = row_count;
  return v_deleted;
end;
$$;

revoke all on function public.purge_old_attempts(integer) from public, anon, authenticated;
