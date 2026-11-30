import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../app/router/routes.dart';
import '../../app/session/app_session_cubit.dart';
import '../../core/design_system/app_colors.dart';
import '../../core/design_system/app_metrics.dart';
import '../../core/design_system/app_theme.dart';
import '../../core/design_system/widgets/clay.dart';
import '../../core/design_system/widgets/pip_mascot.dart';
import '../../core/utils/digits.dart';
import '../../l10n/l10n.dart';
import '../profile/domain/profile.dart';

/// Shown while the local database opens; routes on to the map or welcome.
class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  @override
  void initState() {
    super.initState();
    final session = context.read<AppSessionCubit>().state;
    if (session.status == SessionStatus.ready) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _route(session));
    }
  }

  void _route(AppSessionState state) {
    if (mounted) context.go(state.hasProfile ? Routes.map : Routes.welcome);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocListener<AppSessionCubit, AppSessionState>(
      listenWhen: (a, b) => a.status != b.status && b.status == SessionStatus.ready,
      listener: (context, state) => _route(state),
      child: Scaffold(
        backgroundColor: const Color(0xFFCBE9FF),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const PipMascot(size: 180),
              const SizedBox(height: AppSpacing.s4),
              Text(l10n.appTitle, style: context.text.displayLarge, textAlign: TextAlign.center),
              const SizedBox(height: AppSpacing.s2),
              Text(l10n.tagline, style: context.text.bodyLarge!.copyWith(color: AppColors.ink2)),
              const SizedBox(height: AppSpacing.s6),
              const SizedBox(
                width: 200,
                child: LinearProgressIndicator(minHeight: 10, borderRadius: BorderRadius.all(Radius.circular(99))),
              ),
              const SizedBox(height: AppSpacing.s2),
              Text(l10n.loadingBackpack, style: context.text.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: const Color(0xFFFFF4E3),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.s6),
          children: [
            const Center(child: PipMascot(size: 170)),
            const SizedBox(height: AppSpacing.s3),
            Text(l10n.welcomeTitle, style: context.text.headlineLarge, textAlign: TextAlign.center),
            const SizedBox(height: AppSpacing.s2),
            Text(
              l10n.welcomeBody,
              style: context.text.bodyLarge!.copyWith(color: AppColors.ink2),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.s6),
            _PromiseCard(
              items: [
                (Icons.menu_book_rounded, AppColors.successText, l10n.welcomeNoAds, l10n.welcomeNoAdsBody),
                (Icons.download_rounded, AppColors.primaryText, l10n.welcomeOffline, l10n.welcomeOfflineBody),
                (Icons.shield_outlined, AppColors.story, l10n.welcomeNoAccount, l10n.welcomeNoAccountBody),
              ],
            ),
            const SizedBox(height: AppSpacing.s8),
            ClayButton(
              label: l10n.imAGrownUp,
              icon: Icons.lock_outline_rounded,
              onPressed: () => context.push(Routes.gate(next: Routes.setup)),
            ),
          ],
        ),
      ),
    );
  }
}

class _PromiseCard extends StatelessWidget {
  const _PromiseCard({required this.items});

  final List<(IconData, Color, String, String)> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.s4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: const [BoxShadow(color: Color(0xFFF2D49A), offset: Offset(0, 6))],
      ),
      child: Column(
        children: [
          for (final (icon, color, title, body) in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.s2),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(icon, color: color),
                  ),
                  const SizedBox(width: AppSpacing.s3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: context.text.bodyMedium!.copyWith(fontWeight: FontWeight.w800)),
                        Text(body, style: context.text.bodySmall!.copyWith(color: AppColors.ink3)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Parent-only: age band, learning language and optional nickname.
class SetupPage extends StatefulWidget {
  const SetupPage({super.key});

  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  AgeBand _age = AgeBand.fiveToSix;
  AppLanguage? _language;
  final _nickname = TextEditingController();
  bool _saving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _language ??= AppLanguage.fromDevice(Localizations.localeOf(context));
  }

  @override
  void dispose() {
    _nickname.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() => _saving = true);
    final session = context.read<AppSessionCubit>();
    await session.createProfile(ageBand: _age, language: _language!, nickname: _nickname.text);
    session.lockParent();
    if (mounted) context.go(Routes.map);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // The gate replaces the route stack, so Android's Back button would
    // otherwise close the app instead of returning to the welcome screen.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) context.go(Routes.welcome);
      },
      child: Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.s6),
            children: [
              Text(l10n.setupTitle, style: context.text.headlineLarge),
              const SizedBox(height: AppSpacing.s1),
              Text(l10n.setupSubtitle, style: context.text.bodyMedium!.copyWith(color: AppColors.ink3)),
              const SizedBox(height: AppSpacing.s6),
              _SectionLabel(l10n.ageBand),
              Row(
                children: [
                  for (final band in AgeBand.values) ...[
                    if (band != AgeBand.values.first) const SizedBox(width: AppSpacing.s2),
                    Expanded(
                      child: _ChoiceCard(
                        selected: band == _age,
                        semanticLabel: '${band.label} ${l10n.years}',
                        onTap: () => setState(() => _age = band),
                        child: Text(
                          localizeDigitsIn(band.label, Localizations.localeOf(context)),
                          style: context.typo.tile(22),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: AppSpacing.s6),
              _SectionLabel(l10n.learningLanguage),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: AppSpacing.s3,
                crossAxisSpacing: AppSpacing.s3,
                childAspectRatio: 1.6,
                children: [
                  for (final lang in AppLanguage.values)
                    _ChoiceCard(
                      height: 92,
                      selected: lang == _language,
                      semanticLabel: '${lang.nativeName}, ${lang.englishName}',
                      onTap: () => setState(() => _language = lang),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            lang.nativeName,
                            style: AppTypography(
                              locale: lang.locale,
                              useGoogleFonts: context.typo.useGoogleFonts,
                            ).heading(24),
                          ),
                          Text('${lang.badge} · ${lang.englishName}', style: context.text.bodySmall),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.s6),
              _SectionLabel(l10n.nicknameOptional),
              TextField(controller: _nickname, maxLength: 16, textInputAction: TextInputAction.done),
              Text(l10n.nicknameHelp, style: context.text.bodySmall!.copyWith(color: AppColors.ink3)),
              const SizedBox(height: AppSpacing.s8),
              ClayButton(label: l10n.startAdventure, onPressed: _saving ? null : _start),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.s2),
    child: Text(text.toUpperCase(), style: context.text.labelSmall!.copyWith(color: AppColors.ink3)),
  );
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.selected,
    required this.onTap,
    required this.child,
    required this.semanticLabel,
    this.height = 72,
  });

  final double height;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      child: ClayPressable(
        color: selected ? AppColors.primaryTint : AppColors.surface,
        shade: selected ? AppColors.primaryShade : AppColors.neutralShade,
        radius: AppRadius.lg,
        depth: AppClay.md,
        height: height,
        border: Border.all(color: selected ? AppColors.primary : Colors.white, width: 3),
        onTap: onTap,
        semanticLabel: semanticLabel,
        child: child,
      ),
    );
  }
}
