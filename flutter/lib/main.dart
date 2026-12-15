import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';
// BACKEND OFF: see the Supabase block in main().
// import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'core/audio/device_audio_service.dart';
// import 'core/config/env.dart'; // BACKEND OFF
import 'core/database/app_database.dart';
import 'features/learning/data/content_repository.dart';
import 'features/learning/data/progress_repository.dart';
import 'features/offline/content_packs.dart';
import 'features/profile/data/profile_repository.dart';
import 'features/sync/parent_account.dart';
import 'features/sync/sync_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  // Every weight the theme uses is bundled in assets/google_fonts, so the app
  // never downloads fonts (works offline from the very first launch).
  GoogleFonts.config.allowRuntimeFetching = false;

  final audio = await DeviceAudioService.create();
  final db = AppDatabase();
  final progress = ProgressRepository(db);
  final packStore = PackStore(Directory('${(await getApplicationSupportDirectory()).path}/content_packs'));

  // BACKEND OFF: offline-only build. Cloud backup, parent sign-in and
  // downloadable content packs stay disabled until Supabase is connected.
  // To turn them back on, uncomment this block and the imports above.
  const SyncRepository sync = DisabledSyncRepository();
  const ParentAccount account = DisabledParentAccount();
  const PackCatalog catalog = EmptyPackCatalog();
  // SyncRepository sync = const DisabledSyncRepository();
  // ParentAccount account = const DisabledParentAccount();
  // PackCatalog catalog = const EmptyPackCatalog();
  // if (Env.hasSupabase) {
  //   await Supabase.initialize(url: Env.supabaseUrl, publishableKey: Env.supabasePublishableKey);
  //   sync = SupabaseSyncRepository(Supabase.instance.client, progress);
  //   account = SupabaseParentAccount(Supabase.instance.client);
  //   catalog = SupabasePackCatalog(
  //     Supabase.instance.client,
  //     storageBaseUrl: '${Env.supabaseUrl}/storage/v1/object/public/content-packs/',
  //   );
  // }

  runApp(
    LittleExplorersApp(
      deps: AppDependencies(
        profiles: ProfileRepository(db),
        content: ContentRepository(downloaded: packStore.readContent),
        progress: progress,
        sync: sync,
        packStore: packStore,
        packCatalog: catalog,
        audio: audio,
        account: account,
      ),
    ),
  );
}
