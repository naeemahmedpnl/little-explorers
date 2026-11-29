import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'core/config/env.dart';
import 'core/database/app_database.dart';
import 'features/learning/data/content_repository.dart';
import 'features/learning/data/progress_repository.dart';
import 'features/offline/content_packs.dart';
import 'features/profile/data/profile_repository.dart';
import 'features/sync/sync_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  // Prefer fonts bundled in assets/google_fonts; only fetch when missing.
  GoogleFonts.config.allowRuntimeFetching = true;

  final db = AppDatabase();
  final progress = ProgressRepository(db);
  final packStore = PackStore(Directory('${(await getApplicationSupportDirectory()).path}/content_packs'));

  SyncRepository sync = const DisabledSyncRepository();
  PackCatalog catalog = const EmptyPackCatalog();
  if (Env.hasSupabase) {
    await Supabase.initialize(url: Env.supabaseUrl, publishableKey: Env.supabasePublishableKey);
    sync = SupabaseSyncRepository(Supabase.instance.client, progress);
    catalog = SupabasePackCatalog(
      Supabase.instance.client,
      storageBaseUrl: '${Env.supabaseUrl}/storage/v1/object/public/content-packs/',
    );
  }

  runApp(
    LittleExplorersApp(
      deps: AppDependencies(
        profiles: ProfileRepository(db),
        content: ContentRepository(downloaded: packStore.readContent),
        progress: progress,
        sync: sync,
        packStore: packStore,
        packCatalog: catalog,
      ),
    ),
  );
}
