-- Little Explorers — initial schema
-- Design rules (PRD §8.2):
--   * Child profiles never store real names, birth dates, location, voice or device IDs.
--   * Parent identity (auth.users) is kept apart from child learning data.
--   * Raw attempts are short-lived; aggregated progress is what we keep.
--   * Every table that holds family data has Row Level Security.

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------------
-- Enums
-- ---------------------------------------------------------------------------
create type public.age_band as enum ('4-5', '5-6', '6-7', '7-8');
create type public.locale_code as enum ('en-US', 'en-GB', 'de-DE', 'ur-PK');
create type public.completion_status as enum ('not_started', 'in_progress', 'completed');
create type public.consent_purpose as enum ('cloud_backup', 'crash_reports', 'session_reminders');
create type public.consent_status as enum ('granted', 'withdrawn');
create type public.deletion_status as enum ('pending', 'processing', 'completed', 'failed');
create type public.activity_type as enum (
  'choose_symbol', 'count_objects', 'add_objects', 'subtract_objects',
  'trace_letter', 'phonics_picture', 'story'
);

-- ---------------------------------------------------------------------------
-- Shared helpers
-- ---------------------------------------------------------------------------
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- Families
-- ---------------------------------------------------------------------------
create table public.parent_accounts (
  id          uuid primary key references auth.users (id) on delete cascade,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table public.child_profiles (
  id          uuid primary key default gen_random_uuid(),
  parent_id   uuid not null references public.parent_accounts (id) on delete cascade,
  nickname    text check (nickname is null or char_length(nickname) between 1 and 16),
  age_band    public.age_band not null,
  locale      public.locale_code not null default 'en-US',
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index child_profiles_parent_idx on public.child_profiles (parent_id);

create table public.parent_consents (
  id          uuid primary key default gen_random_uuid(),
  parent_id   uuid not null references public.parent_accounts (id) on delete cascade,
  purpose     public.consent_purpose not null,
  status      public.consent_status not null,
  recorded_at timestamptz not null default now()
);
create index parent_consents_parent_idx on public.parent_consents (parent_id, purpose, recorded_at desc);

-- Deletion requests outlive the parent row on purpose (audit trail), so no FK cascade.
create table public.deletion_requests (
  id            uuid primary key default gen_random_uuid(),
  parent_id     uuid not null,
  status        public.deletion_status not null default 'pending',
  requested_at  timestamptz not null default now(),
  processed_at  timestamptz,
  error         text
);
create index deletion_requests_status_idx on public.deletion_requests (status, requested_at);

-- ---------------------------------------------------------------------------
-- Learning content (read-only for apps, written by the content team)
-- ---------------------------------------------------------------------------
create table public.learning_worlds (
  id          text primary key,                 -- e.g. 'alphabet_forest'
  sort_order  smallint not null,
  is_published boolean not null default false
);

create table public.learning_modules (
  id              text primary key,             -- e.g. 'letter_explorer'
  world_id        text not null references public.learning_worlds (id) on delete cascade,
  skill_category  text not null,
  sort_order      smallint not null,
  unlock_after    text references public.learning_modules (id)
);
create index learning_modules_world_idx on public.learning_modules (world_id, sort_order);

create table public.activities (
  id              text primary key,             -- e.g. 'alphabet_letter_b_001'
  module_id       text not null references public.learning_modules (id) on delete cascade,
  activity_type   public.activity_type not null,
  difficulty      smallint not null check (difficulty between 1 and 5),
  min_age_band    public.age_band not null,
  max_age_band    public.age_band not null,
  est_seconds     smallint not null default 180,
  offline_available boolean not null default true,
  is_published    boolean not null default false,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);
create index activities_module_idx on public.activities (module_id, difficulty);

create table public.activity_translations (
  activity_id     text not null references public.activities (id) on delete cascade,
  locale          public.locale_code not null,
  title           text not null,
  instruction     text not null,
  audio_asset     text,
  reviewed_by_native_speaker boolean not null default false,
  primary key (activity_id, locale)
);

create table public.activity_questions (
  id              uuid primary key default gen_random_uuid(),
  activity_id     text not null references public.activities (id) on delete cascade,
  locale          public.locale_code not null,
  sort_order      smallint not null,
  question_type   public.activity_type not null,
  configuration   jsonb not null,               -- prompt, options, answer, hint, feedback
  unique (activity_id, locale, sort_order)
);

create table public.achievements (
  id                text primary key,           -- e.g. 'letter_b_explorer'
  achievement_type  text not null,
  rule              jsonb not null
);

create table public.content_packs (
  id              text primary key,             -- e.g. 'ur-PK-core'
  locale          public.locale_code not null,
  version         integer not null,
  download_size   bigint not null check (download_size > 0),
  storage_path    text not null,
  sha256          text not null,
  is_published    boolean not null default false,
  created_at      timestamptz not null default now()
);

create table public.content_pack_items (
  content_pack_id text not null references public.content_packs (id) on delete cascade,
  asset_id        text not null,
  primary key (content_pack_id, asset_id)
);

-- ---------------------------------------------------------------------------
-- Progress (owned by a child profile, therefore by its parent)
-- ---------------------------------------------------------------------------
create table public.learning_progress (
  profile_id        uuid not null references public.child_profiles (id) on delete cascade,
  activity_id       text not null references public.activities (id) on delete cascade,
  completion_status public.completion_status not null default 'not_started',
  best_stars        smallint not null default 0 check (best_stars between 0 and 3),
  best_score        smallint not null default 0 check (best_score between 0 and 100),
  attempts_count    integer not null default 0,
  last_played_at    timestamptz,
  updated_at        timestamptz not null default now(),
  primary key (profile_id, activity_id)
);

create table public.activity_attempts (
  id                 uuid primary key default gen_random_uuid(),
  client_attempt_id  uuid not null,             -- generated on device: makes sync idempotent
  profile_id         uuid not null references public.child_profiles (id) on delete cascade,
  activity_id        text not null references public.activities (id) on delete cascade,
  correct_count      smallint not null check (correct_count >= 0),
  total_count        smallint not null check (total_count > 0 and correct_count <= total_count),
  hints_used         smallint not null default 0,
  stars              smallint not null check (stars between 0 and 3),
  completed_at       timestamptz not null,
  received_at        timestamptz not null default now(),
  unique (profile_id, client_attempt_id)
);
create index activity_attempts_profile_idx on public.activity_attempts (profile_id, completed_at desc);

create table public.profile_achievements (
  profile_id      uuid not null references public.child_profiles (id) on delete cascade,
  achievement_id  text not null references public.achievements (id) on delete cascade,
  earned_at       timestamptz not null default now(),
  primary key (profile_id, achievement_id)
);

-- ---------------------------------------------------------------------------
-- updated_at triggers
-- ---------------------------------------------------------------------------
create trigger parent_accounts_updated_at before update on public.parent_accounts
  for each row execute function public.set_updated_at();
create trigger child_profiles_updated_at before update on public.child_profiles
  for each row execute function public.set_updated_at();
create trigger activities_updated_at before update on public.activities
  for each row execute function public.set_updated_at();
create trigger learning_progress_updated_at before update on public.learning_progress
  for each row execute function public.set_updated_at();

-- Create the parent row automatically when an auth user signs up.
create or replace function public.handle_new_parent()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.parent_accounts (id) values (new.id) on conflict do nothing;
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_parent();

-- ---------------------------------------------------------------------------
-- Row Level Security
-- ---------------------------------------------------------------------------
alter table public.parent_accounts      enable row level security;
alter table public.child_profiles       enable row level security;
alter table public.parent_consents      enable row level security;
alter table public.deletion_requests    enable row level security;
alter table public.learning_worlds      enable row level security;
alter table public.learning_modules     enable row level security;
alter table public.activities           enable row level security;
alter table public.activity_translations enable row level security;
alter table public.activity_questions   enable row level security;
alter table public.achievements         enable row level security;
alter table public.content_packs        enable row level security;
alter table public.content_pack_items   enable row level security;
alter table public.learning_progress    enable row level security;
alter table public.activity_attempts    enable row level security;
alter table public.profile_achievements enable row level security;

-- Is the profile owned by the signed-in parent?
create or replace function public.owns_profile(p_profile_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.child_profiles cp
    where cp.id = p_profile_id and cp.parent_id = (select auth.uid())
  );
$$;

-- Parents: only their own row.
create policy "parent reads own account" on public.parent_accounts
  for select to authenticated using (id = (select auth.uid()));

-- Child profiles: full CRUD on own children only.
create policy "parent manages own children" on public.child_profiles
  for all to authenticated
  using (parent_id = (select auth.uid()))
  with check (parent_id = (select auth.uid()));

-- Consents: append-only history, readable by owner.
create policy "parent reads own consents" on public.parent_consents
  for select to authenticated using (parent_id = (select auth.uid()));
create policy "parent records own consents" on public.parent_consents
  for insert to authenticated with check (parent_id = (select auth.uid()));

-- Deletion requests: parent can see and create their own.
create policy "parent reads own deletion requests" on public.deletion_requests
  for select to authenticated using (parent_id = (select auth.uid()));
create policy "parent creates own deletion request" on public.deletion_requests
  for insert to authenticated with check (parent_id = (select auth.uid()) and status = 'pending');

-- Published content is public (works before sign-in; no personal data).
create policy "published worlds are public" on public.learning_worlds
  for select to anon, authenticated using (is_published);
create policy "modules of published worlds are public" on public.learning_modules
  for select to anon, authenticated using (
    exists (select 1 from public.learning_worlds w where w.id = world_id and w.is_published));
create policy "published activities are public" on public.activities
  for select to anon, authenticated using (is_published);
create policy "translations of published activities are public" on public.activity_translations
  for select to anon, authenticated using (
    exists (select 1 from public.activities a where a.id = activity_id and a.is_published));
create policy "questions of published activities are public" on public.activity_questions
  for select to anon, authenticated using (
    exists (select 1 from public.activities a where a.id = activity_id and a.is_published));
create policy "achievements are public" on public.achievements
  for select to anon, authenticated using (true);
create policy "published packs are public" on public.content_packs
  for select to anon, authenticated using (is_published);
create policy "items of published packs are public" on public.content_pack_items
  for select to anon, authenticated using (
    exists (select 1 from public.content_packs p where p.id = content_pack_id and p.is_published));

-- Progress: only for profiles the parent owns.
create policy "parent reads own progress" on public.learning_progress
  for select to authenticated using (public.owns_profile(profile_id));
create policy "parent reads own attempts" on public.activity_attempts
  for select to authenticated using (public.owns_profile(profile_id));
create policy "parent reads own achievements" on public.profile_achievements
  for select to authenticated using (public.owns_profile(profile_id));
-- Writes to progress go through sync_progress() below, never direct inserts.
