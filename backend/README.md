# Little Explorers — backend (Supabase / PostgreSQL)

The app works fully offline. The backend only adds **optional** cloud backup
of progress for signed-in parents, a content catalogue, and privacy workflows.

## Contents

```
supabase/
├── config.toml
├── migrations/
│   ├── 20261128000000_initial_schema.sql          Tables, enums, triggers, RLS
│   └── 20261128000100_sync_and_privacy_functions.sql
├── seed.sql                                      Worlds, modules, activities
└── functions/process-deletions/index.ts          Scheduled account erasure
```

## Run locally

Requires Docker and the Supabase CLI (`brew install supabase/tap/supabase`).

```bash
cd backend
supabase start            # starts Postgres, Auth, API on localhost
supabase db reset         # applies migrations + seed.sql
supabase functions serve process-deletions --env-file ./supabase/.env.local
supabase test db          # pgTAP: row-level security and the deletion worker
```

`supabase db start` starts only Postgres, which is enough for `supabase test db`.

`supabase/.env.local` (never commit it):

```
CRON_SECRET=<random string>
```

## Deploy

```bash
supabase link --project-ref <ref>
supabase db push
supabase functions deploy process-deletions --no-verify-jwt
supabase secrets set CRON_SECRET=<random string>
```

Then schedule (Dashboard → Integrations → Cron, or pg_cron):

- `process-deletions` hourly, with header `x-cron-secret`.
- `select public.purge_old_attempts(90);` daily.

## Connect the app

The app builds and runs without a backend; cloud backup then says it isn't
available. To turn it on:

1. Create the Supabase project and run **Deploy** above.
2. Dashboard → Authentication → Email Templates: paste
   `supabase/templates/sign_in_code.html` into both **Confirm signup** and
   **Magic Link** (the app asks for the 6-digit code, so the email must show
   `{{ .Token }}`). Set the OTP length to 6 under Authentication → Providers → Email.
3. Set up custom SMTP (Authentication → SMTP) before real parents use it; the
   built-in mailer is rate-limited and meant for testing.
4. Run the app with the project URL and the **publishable** key (never the
   secret key, and never commit either):

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://<ref>.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<publishable key>
```

Flow in the app: grown-up gate → Privacy center → turn on **Back up progress
to the cloud** → email → code. That records `cloud_backup` consent, creates the
child's row in `child_profiles` and calls `sync_progress`. After that the app
syncs when it starts and after each finished activity. Turning backup off
records the withdrawal; **Delete all learning data** calls
`request_account_deletion()` first and keeps the device data if the server
can't be reached.

## Design

| Concern | How it is handled |
| --- | --- |
| Child privacy | Child profiles hold only an age band, an optional nickname and a locale. No names, birth dates, location, voice or device IDs. |
| Access control | Row Level Security on every table. Parents can read only their own children's data; content tables are public read-only and only when published. |
| Writes | The app never inserts progress directly. `sync_progress(profile_id, attempts)` checks ownership, caps batch size and upserts aggregates. |
| Offline sync | Each attempt carries a device-generated `client_attempt_id`; `unique (profile_id, client_attempt_id)` makes retries harmless. |
| Retention | Raw attempts are purged after 90 days; `learning_progress` keeps the aggregate. |
| Deletion | `request_account_deletion()` queues a request; the edge function deletes the auth user, which cascades through all family data. It claims requests with `claim_deletion_requests()` (row locks, so overlapping runs never share a request), retries failures with backoff (30 min, 1 h, 2 h, … up to 5 tries), picks up requests stuck in "processing" for 30 minutes, and reports the ones that ran out of tries as `needs_attention`. |
| Consent | `parent_consents` is an append-only history per purpose. |

## Before launch

- Run the migrations against a real project. pgTAP tests for the RLS policies
  and the deletion worker are in `supabase/tests/database/`.
- Alert on `needs_attention > 0` from `process-deletions` (a parent's deletion
  failed five times and needs a person).
- Legal review of COPPA (US), GDPR (Germany) and Pakistan requirements against
  the actual data flows (PRD §10).
- Test sign-in end to end on a real project (the app code is covered only by
  unit and widget tests against a fake account so far).
- Fill real `sha256` values for `content_packs` once packs are built.
