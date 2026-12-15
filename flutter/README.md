# Little Explorers — Flutter app

Learning adventures for children aged 4–8. Android + iOS, offline-first,
English (US/UK), German and Urdu (right-to-left).

## Run it

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # Drift database code
flutter run
```

Cloud backup is optional. To enable it, point the app at a Supabase project
(see `../backend`):

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://<project>.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<publishable key>
```

## Quality gates

```bash
dart format --set-exit-if-changed lib test
flutter analyze        # strict casts/raw types + extra lints (analysis_options.yaml)
flutter test           # unit, bloc, repository, widget and app-flow tests
```

## Architecture

Feature-first clean architecture with BLoC, as specified in the PRD (§7.2).

```
lib/
├── app/                    App shell, GoRouter + guards, app-wide session cubit
├── core/
│   ├── audio/              Device text-to-speech + generated sound effects
│   ├── config/             --dart-define configuration
│   ├── database/           Drift (SQLite) schema — local source of truth
│   ├── design_system/      Tokens + ClayButton, AnswerTile, FeedbackSheet, Pip…
│   └── utils/              Locale-aware digits (Urdu ۱۲۳)
├── features/
│   ├── onboarding/         Splash, welcome, parent-only setup
│   ├── parent_gate/        Adult check with 3 tries + 30 s lockout
│   ├── profile/            Child profile (age band, language, optional nickname)
│   ├── learning/           Content loading, activity engine, map, worlds, rewards
│   ├── parent_area/        Dashboard, settings, privacy center
│   └── sync/               Parent account, cloud backup, idempotent progress upload
└── l10n/                   ARB files (en, en_GB, de, ur) → generated/
assets/learning_content/<locale>/content.json   Lessons per locale
```

**Data flow:** pages → Bloc/Cubit → repositories → Drift / asset bundle /
Supabase. Widgets never touch the database directly.

**Activity engine:** every activity is data (`content.json`), not a hand-built
screen. `ActivityBloc` plays any activity type; only first-try answers count
towards the score, and `LearningRules` turns the score into stars and a
recommendation using the PRD thresholds (0–40 / 41–70 / 71–89 / 90–100).

**Child safety built in**

- No child account, no real name, no birth date; age band only.
- Parent area and setup are behind the parent gate (router guard).
- Progress stays on the device; cloud backup is off by default. Turning it
  on needs a parent sign-in (email code) and records consent on the server.
- "Delete all learning data" wipes the profile, attempts and backup consent.
- No ad SDK is integrated yet. Add one only after verifying it against
  Google Play's Families Self-Certified Ads SDK list, and only on a separate
  break screen — never inside activities or stories.

## Adding content

Edit `assets/learning_content/<locale>/content.json`. The test suite checks
that every answer is one of the options, that maths pictures match the answer,
and that all locales ship the same activity IDs. Activity IDs must also exist
in the backend `activities` table for sync.

## Done recently

- Fonts bundled in `assets/google_fonts/`; no runtime downloads.
- Audio: prompts are spoken with device text-to-speech, plus correct, wrong
  and finished sound effects (`DeviceAudioService`). The sound and voice
  switches in Settings control them.
- Parent sign-in with a one-time email code, cloud backup switch, sync after
  each activity and on start, server-side deletion
  (`lib/features/sync/`, local database schema version 2).

## Still to do

- Connect a real Supabase project (see `backend/README.md` → "Connect the
  app") and test sign-in and sync end to end.
- Record native-speaker phonics sounds per language; text-to-speech covers
  prompts and praise but not letter sounds.
- Replace the vector Pip (`PipMascot`) with the Rive file from the 3D artist.
- Screens designed but not built yet: storybook, help, ad break, shapes.
- Check on a real Android phone (start-up time, tracing, Nastaliq).
