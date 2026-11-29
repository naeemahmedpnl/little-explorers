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
```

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

## Design

| Concern | How it is handled |
| --- | --- |
| Child privacy | Child profiles hold only an age band, an optional nickname and a locale. No names, birth dates, location, voice or device IDs. |
| Access control | Row Level Security on every table. Parents can read only their own children's data; content tables are public read-only and only when published. |
| Writes | The app never inserts progress directly. `sync_progress(profile_id, attempts)` checks ownership, caps batch size and upserts aggregates. |
| Offline sync | Each attempt carries a device-generated `client_attempt_id`; `unique (profile_id, client_attempt_id)` makes retries harmless. |
| Retention | Raw attempts are purged after 90 days; `learning_progress` keeps the aggregate. |
| Deletion | `request_account_deletion()` queues a request; the edge function deletes the auth user, which cascades through all family data. |
| Consent | `parent_consents` is an append-only history per purpose. |

## Before launch

- Run the migrations against a real project and add pgTAP tests for the RLS
  policies (each policy: owner can, other parent cannot, anon cannot).
- Legal review of COPPA (US), GDPR (Germany) and Pakistan requirements against
  the actual data flows (PRD §10).
- Fill real `sha256` values for `content_packs` once packs are built.
