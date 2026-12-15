-- Deletion worker: claim, retry with backoff, reclaim stuck rows, give up.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

select ok(has_function_privilege('service_role', 'public.claim_deletion_requests(integer, interval, integer)', 'execute'),
  'the service role can claim');
select ok(not has_function_privilege('authenticated', 'public.claim_deletion_requests(integer, interval, integer)', 'execute'),
  'parents cannot claim');
select ok(not has_function_privilege('anon', 'public.finish_deletion_request(uuid, boolean, text)', 'execute'),
  'anon cannot finish');

insert into auth.users (id, email) values
  ('33333333-3333-3333-3333-333333333333', 'parent-c@example.com'),
  ('44444444-4444-4444-4444-444444444444', 'parent-d@example.com');

-- Parent C asks twice: one request.
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}', true);
select public.request_account_deletion() as first_id \gset
select is(public.request_account_deletion(), :'first_id'::uuid, 'asking again reuses the open request');
reset role;

create temp table claimed as select * from public.claim_deletion_requests();
select is((select count(*)::int from claimed where parent_id = '33333333-3333-3333-3333-333333333333'), 1,
  'the pending request is claimed');
select is((select status::text || '/' || attempts from public.deletion_requests where id = :'first_id'),
  'processing/1', 'and marked processing on its first attempt');
select is((select count(*)::int from public.claim_deletion_requests()), 0,
  'a second run does not take it again');

select public.finish_deletion_request(:'first_id', false, 'auth timeout');
select is((select status::text || ':' || error from public.deletion_requests where id = :'first_id'),
  'failed:auth timeout', 'a failure is recorded');
select is((select next_attempt_at from public.deletion_requests where id = :'first_id'),
  now() + interval '30 minutes', 'first retry waits 30 minutes');
select is((select count(*)::int from public.claim_deletion_requests()), 0, 'not retried before then');

update public.deletion_requests set next_attempt_at = now() - interval '1 minute' where id = :'first_id';
select is((select attempts::int from public.claim_deletion_requests() where id = :'first_id'), 2,
  'retried once the wait is over');
select public.finish_deletion_request(:'first_id', false, 'auth timeout');
select is((select next_attempt_at from public.deletion_requests where id = :'first_id'),
  now() + interval '60 minutes', 'the wait doubles');

-- A run that crashed after claiming leaves the row in processing.
update public.deletion_requests
set status = 'processing', claimed_at = now() - interval '1 hour', next_attempt_at = now()
where id = :'first_id';
select is((select attempts::int from public.claim_deletion_requests() where id = :'first_id'), 3,
  'a row stuck in processing is picked up again');

select public.finish_deletion_request(:'first_id', true);
select is((select status::text || ':' || coalesce(error, 'none') from public.deletion_requests where id = :'first_id'),
  'completed:none', 'success clears the error');
select public.finish_deletion_request(:'first_id', false, 'late duplicate');
select is((select status::text from public.deletion_requests where id = :'first_id'),
  'completed', 'a finished request cannot be reopened by a late result');

-- Parent D's request ran out of retries.
insert into public.deletion_requests (parent_id, status, attempts, next_attempt_at, error)
values ('44444444-4444-4444-4444-444444444444', 'failed', 5, now() - interval '1 day', 'auth down');
select is((select count(*)::int from public.claim_deletion_requests() where parent_id = '44444444-4444-4444-4444-444444444444'),
  0, 'no more retries after five attempts');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"44444444-4444-4444-4444-444444444444","role":"authenticated"}', true);
select lives_ok($$ select public.request_account_deletion() $$, 'D asks again');
reset role;
select is((select count(*)::int from public.deletion_requests where parent_id = '44444444-4444-4444-4444-444444444444'),
  1, 'asking again revives the old request instead of adding one');
select is((select count(*)::int from public.claim_deletion_requests() where parent_id = '44444444-4444-4444-4444-444444444444'),
  1, 'and it is claimed again');

select * from finish();
rollback;
