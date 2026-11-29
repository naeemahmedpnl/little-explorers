import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'core/config/env.dart';
import 'core/database/app_database.dart';
import 'features/learning/data/content_repository.dart';
import 'features/learning/data/progress_repository.dart';
import 'features/profile/data/profile_repository.dart';
import 'features/sync/sync_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  // Prefer fonts bundled in assets/google_fonts; only fetch when missing.
  GoogleFonts.config.allowRuntimeFetching = true;

  final db = AppDatabase();
  final progress = ProgressRepository(db);

  SyncRepository sync = const DisabledSyncRepository();
  if (Env.hasSupabase) {
    await Supabase.initialize(url: Env.supabaseUrl, publishableKey: Env.supabasePublishableKey);
    sync = SupabaseSyncRepository(Supabase.instance.client, progress);
  }

  runApp(
    LittleExplorersApp(
      deps: AppDependencies(
        profiles: ProfileRepository(db),
        content: ContentRepository(),
        progress: progress,
        sync: sync,
      ),
    ),
  );
}
