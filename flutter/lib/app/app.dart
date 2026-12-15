import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

import '../core/audio/audio_service.dart';
import '../core/design_system/app_theme.dart';
import '../features/learning/bloc/overview_cubit.dart';
import '../features/learning/data/content_repository.dart';
import '../features/learning/data/progress_repository.dart';
import '../features/offline/content_packs.dart';
import '../features/profile/data/profile_repository.dart';
import '../features/profile/domain/profile.dart';
import '../features/sync/cloud_backup.dart';
import '../features/sync/parent_account.dart';
import '../features/sync/sync_repository.dart';
import '../l10n/l10n.dart';
import 'router/app_router.dart';
import 'session/app_session_cubit.dart';

/// Dependencies created once in `main` and handed to the widget tree.
class AppDependencies {
  const AppDependencies({
    required this.profiles,
    required this.content,
    required this.progress,
    required this.sync,
    required this.packStore,
    this.packCatalog = const EmptyPackCatalog(),
    this.packDownloader,
    this.audio = const SilentAudioService(),
    this.account = const DisabledParentAccount(),
    this.useGoogleFonts = true,
  });

  final ProfileRepository profiles;
  final ContentRepository content;
  final ProgressRepository progress;
  final SyncRepository sync;
  final PackStore packStore;
  final PackCatalog packCatalog;
  final PackDownloader? packDownloader;
  final AudioService audio;
  final ParentAccount account;
  final bool useGoogleFonts;
}

class LittleExplorersApp extends StatefulWidget {
  const LittleExplorersApp({super.key, required this.deps});

  final AppDependencies deps;

  @override
  State<LittleExplorersApp> createState() => _LittleExplorersAppState();
}

class _LittleExplorersAppState extends State<LittleExplorersApp> {
  late final AppSessionCubit _session = AppSessionCubit(widget.deps.profiles)..start();
  late final OverviewCubit _overview = OverviewCubit(content: widget.deps.content, progress: widget.deps.progress);
  late final GoRouter _router = buildRouter(_session);
  late final CloudBackupService _backup = CloudBackupService(
    account: widget.deps.account,
    sync: widget.deps.sync,
    profiles: widget.deps.profiles,
  );

  @override
  void initState() {
    super.initState();
    // Catch up on anything finished while offline. Never blocks or throws.
    _backup.syncNow();
  }

  @override
  void dispose() {
    _router.dispose();
    _overview.close();
    _session.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final deps = widget.deps;
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: deps.content),
        RepositoryProvider.value(value: deps.progress),
        RepositoryProvider.value(value: deps.sync),
        RepositoryProvider.value(value: deps.audio),
        RepositoryProvider.value(value: _backup),
        RepositoryProvider.value(value: deps.packStore),
        RepositoryProvider.value(value: deps.packCatalog),
        RepositoryProvider(create: (_) => deps.packDownloader ?? PackDownloader()),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider.value(value: _session),
          BlocProvider.value(value: _overview),
        ],
        child: BlocConsumer<AppSessionCubit, AppSessionState>(
          // Reload lesson content whenever the learning language changes.
          listenWhen: (a, b) => a.profile?.language != b.profile?.language && b.profile != null,
          listener: (context, state) => _overview.load(state.profile!.language.tag),
          buildWhen: (a, b) => a.profile?.language != b.profile?.language || a.settings != b.settings,
          builder: (context, state) {
            // Before setup the app speaks English; afterwards, the child's language.
            final locale =
                state.profile?.language.locale ??
                AppLanguage.fromDevice(WidgetsBinding.instance.platformDispatcher.locale).locale;
            return MaterialApp.router(
              onGenerateTitle: (context) => context.l10n.appTitle,
              debugShowCheckedModeBanner: false,
              routerConfig: _router,
              locale: locale,
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              theme: AppTheme.build(
                locale,
                useGoogleFonts: deps.useGoogleFonts,
              ),
              builder: (context, child) {
                // The parent "Reduce motion" setting behaves like the OS one.
                final media = MediaQuery.of(context);
                return MediaQuery(
                  data: media.copyWith(disableAnimations: media.disableAnimations || state.settings.reduceMotion),
                  child: child!,
                );
              },
            );
          },
        ),
      ),
    );
  }
}
