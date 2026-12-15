-- Row Level Security: the owner can, another parent cannot, anonymous cannot.
-- Run with `supabase test db` (everything rolls back).
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

select is_empty(
  $$ select tablename from pg_tables where schemaname = 'public' and not rowsecurity $$,
  'every public table has row level security'
);

-- ---------------------------------------------------------------------------
-- Fixtures (as the database owner)
-- ---------------------------------------------------------------------------
insert into auth.users (id, email) values
  ('11111111-1111-1111-1111-111111111111', 'parent-a@example.com'),
  ('22222222-2222-2222-2222-222222222222', 'parent-b@example.com');

select is(
  (select count(*)::int from public.parent_accounts
   where id in ('11111111-1111-1111-1111-111111111111', '22222222-2222-2222-2222-222222222222')),
  2, 'signing up creates the parent row');

insert into public.learning_worlds (id, sort_order, is_published) values
  ('t_world', 90, true), ('t_hidden_world', 91, false);
insert into public.learning_modules (id, world_id, skill_category, sort_order) values
  ('t_module', 't_world', 'counting', 1);
insert into public.activities (id, module_id, activity_type, difficulty, min_age_band, max_age_band, is_published) values
  ('t_published', 't_module', 'count_objects', 1, '4-5', '7-8', true),
  ('t_draft',     't_module', 'count_objects', 1, '4-5', '7-8', false);

insert into public.child_profiles (id, parent_id, nickname, age_band) values
  ('aaaaaaaa-0000-0000-0000-000000000001', '11111111-1111-1111-1111-111111111111', 'Comet', '5-6'),
  ('bbbbbbbb-0000-0000-0000-000000000001', '22222222-2222-2222-2222-222222222222', 'Nova',  '6-7');
insert into public.parent_consents (parent_id, purpose, status) values
  ('11111111-1111-1111-1111-111111111111', 'cloud_backup', 'granted');
insert into public.deletion_requests (parent_id) values
  ('22222222-2222-2222-2222-222222222222');
insert into public.activity_attempts
  (client_attempt_id, profile_id, activity_id, correct_count, total_count, stars, completed_at) values
  (gen_random_uuid(), 'aaaaaaaa-0000-0000-0000-000000000001', 't_published', 4, 5, 2, now());
insert into public.learning_progress (profile_id, activity_id, completion_status, best_stars, best_score, attempts_count) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 't_published', 'completed', 2, 80, 1);

-- ---------------------------------------------------------------------------
-- Parent A (owner)
-- ---------------------------------------------------------------------------
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}', true);

select is((select count(*)::int from public.parent_accounts), 1, 'A sees only their own parent row');
select is((select count(*)::int from public.child_profiles), 1, 'A sees only their own child');
select is((select nickname from public.child_profiles), 'Comet', 'and it is the right child');

select lives_ok(
  $$ insert into public.child_profiles (parent_id, age_band)
     values ('11111111-1111-1111-1111-111111111111', '4-5') $$,
  'A can add a child');
select throws_ok(
  $$ insert into public.child_profiles (parent_id, age_band)
     values ('22222222-2222-2222-2222-222222222222', '4-5') $$,
  '42501', null, 'A cannot add a child to B');
select throws_ok(
  $$ update public.child_profiles set parent_id = '22222222-2222-2222-2222-222222222222'
     where id = 'aaaaaaaa-0000-0000-0000-000000000001' $$,
  '42501', null, 'A cannot hand a child to B');
select lives_ok(
  $$ update public.child_profiles set nickname = 'Hacked'
     where id = 'bbbbbbbb-0000-0000-0000-000000000001' $$,
  'updating B''s child runs but matches nothing');
select lives_ok(
  $$ delete from public.child_profiles where id = 'bbbbbbbb-0000-0000-0000-000000000001' $$,
  'deleting B''s child runs but matches nothing');

select lives_ok(
  $$ insert into public.parent_consents (parent_id, purpose, status)
     values ('11111111-1111-1111-1111-111111111111', 'cloud_backup', 'withdrawn') $$,
  'A can record consent');
select throws_ok(
  $$ insert into public.parent_consents (parent_id, purpose, status)
     values ('22222222-2222-2222-2222-222222222222', 'cloud_backup', 'granted') $$,
  '42501', null, 'A cannot record consent for B');
select lives_ok(
  $$ update public.parent_consents set status = 'granted' $$,
  'rewriting consent history runs but matches nothing');
select lives_ok(
  $$ delete from public.parent_consents $$,
  'deleting consent history runs but matches nothing');

select throws_ok(
  $$ insert into public.deletion_requests (parent_id, status)
     values ('11111111-1111-1111-1111-111111111111', 'completed') $$,
  '42501', null, 'A cannot create an already-completed deletion request');
select is((select count(*)::int from public.deletion_requests), 0, 'A cannot see B''s deletion request');

select is((select count(*)::int from public.activity_attempts), 1, 'A sees their child''s attempts');
select is((select count(*)::int from public.learning_progress), 1, 'A sees their child''s progress');
select throws_ok(
  $$ insert into public.activity_attempts
       (client_attempt_id, profile_id, activity_id, correct_count, total_count, stars, completed_at)
     values (gen_random_uuid(), 'aaaaaaaa-0000-0000-0000-000000000001', 't_published', 5, 5, 3, now()) $$,
  '42501', null, 'progress cannot be written directly, only through sync_progress');

select is(
  (select accepted from public.sync_progress('aaaaaaaa-0000-0000-0000-000000000001',
    '[{"client_attempt_id":"cccccccc-0000-0000-0000-000000000001","activity_id":"t_published",
       "correct_count":5,"total_count":5,"hints_used":0,"stars":3,"completed_at":"2026-12-01T10:00:00Z"}]')),
  1, 'A can sync their own child');
select is(
  (select duplicates from public.sync_progress('aaaaaaaa-0000-0000-0000-000000000001',
    '[{"client_attempt_id":"cccccccc-0000-0000-0000-000000000001","activity_id":"t_published",
       "correct_count":5,"total_count":5,"hints_used":0,"stars":3,"completed_at":"2026-12-01T10:00:00Z"}]')),
  1, 'sending the same attempt again is a duplicate');
select is((select best_stars::int from public.learning_progress), 3, 'sync raises best stars');
select throws_ok(
  $$ select * from public.sync_progress('bbbbbbbb-0000-0000-0000-000000000001', '[]') $$,
  '42501', null, 'A cannot sync to B''s child');

select throws_ok($$ select * from public.claim_deletion_requests() $$, '42501', null,
  'parents cannot run the deletion worker');
select throws_ok($$ select public.finish_deletion_request(gen_random_uuid(), true) $$, '42501', null,
  'parents cannot mark deletions done');
select throws_ok($$ select public.purge_old_attempts(0) $$, '42501', null,
  'parents cannot purge attempts');

-- ---------------------------------------------------------------------------
-- Parent B (another family)
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims', '{"sub":"22222222-2222-2222-2222-222222222222","role":"authenticated"}', true);

select is((select count(*)::int from public.child_profiles
           where parent_id = '11111111-1111-1111-1111-111111111111'), 0, 'B cannot see A''s children');
select is((select count(*)::int from public.parent_consents), 0, 'B cannot see A''s consents');
select is((select count(*)::int from public.activity_attempts), 0, 'B cannot see A''s attempts');
select is((select count(*)::int from public.learning_progress), 0, 'B cannot see A''s progress');
select is((select count(*)::int from public.parent_accounts
           where id = '11111111-1111-1111-1111-111111111111'), 0, 'B cannot see A''s account');
select is((select count(*)::int from public.deletion_requests), 1, 'B sees their own deletion request');

-- ---------------------------------------------------------------------------
-- Anonymous (the app before a parent signs in)
-- ---------------------------------------------------------------------------
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);

select is((select count(*)::int from public.child_profiles), 0, 'anon sees no children');
select is((select count(*)::int from public.parent_accounts), 0, 'anon sees no parents');
select is((select count(*)::int from public.parent_consents), 0, 'anon sees no consents');
select is((select count(*)::int from public.activity_attempts), 0, 'anon sees no attempts');
select throws_ok(
  $$ insert into public.child_profiles (parent_id, age_band)
     values ('11111111-1111-1111-1111-111111111111', '4-5') $$,
  '42501', null, 'anon cannot add a child');
select throws_ok($$ select * from public.sync_progress('aaaaaaaa-0000-0000-0000-000000000001', '[]') $$,
  '42501', null, 'anon cannot sync');
select throws_ok($$ select public.request_account_deletion() $$, '42501', null,
  'anon cannot request deletion');

select is((select count(*)::int from public.activities where id = 't_published'), 1, 'published content is public');
select is((select count(*)::int from public.activities where id = 't_draft'), 0, 'draft content is hidden');
select is((select count(*)::int from public.learning_worlds where id = 't_hidden_world'), 0, 'unpublished worlds are hidden');

-- ---------------------------------------------------------------------------
-- Nothing above changed another family's data
-- ---------------------------------------------------------------------------
reset role;

select is((select nickname from public.child_profiles where id = 'bbbbbbbb-0000-0000-0000-000000000001'),
  'Nova', 'B''s child is unchanged and still there');
select is((select count(*)::int from public.parent_consents
           where parent_id = '11111111-1111-1111-1111-111111111111'), 2, 'consent history only grew');
select is((select count(*)::int from public.parent_consents
           where parent_id = '11111111-1111-1111-1111-111111111111' and status = 'granted'), 1,
  'the original consent row was not rewritten');

select * from finish();
rollback;
