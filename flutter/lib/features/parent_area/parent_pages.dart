import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../app/router/routes.dart';
import '../../app/session/app_session_cubit.dart';
import '../../core/design_system/app_colors.dart';
import '../../core/design_system/app_metrics.dart';
import '../../core/design_system/app_theme.dart';
import '../../core/design_system/widgets/pip_mascot.dart';
import '../../core/utils/digits.dart';
import '../../l10n/l10n.dart';
import '../learning/bloc/overview_cubit.dart';
import '../learning/data/progress_repository.dart';
import '../profile/domain/profile.dart';
import '../sync/cloud_backup.dart';
import '../sync/parent_account.dart';
import 'sign_in_page.dart';

/// Calm, adult-styled scaffold shared by every parent screen.
class _ParentScaffold extends StatelessWidget {
  const _ParentScaffold({required this.title, required this.children, this.leading});

  final String title;
  final List<Widget> children;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgParent,
      appBar: AppBar(
        backgroundColor: AppColors.bgParent,
        surfaceTintColor: Colors.transparent,
        title: Text(title, style: context.text.headlineMedium),
        leading: leading,
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.s5, 0, AppSpacing.s5, AppSpacing.s6),
          children: children,
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child, this.padding = const EdgeInsets.all(AppSpacing.s4)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  // Material (not a coloured DecoratedBox) so ListTile ink splashes show.
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.s4),
    child: Material(
      color: AppColors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: const BorderSide(color: AppColors.line),
      ),
      child: Padding(padding: padding, child: child),
    ),
  );
}

/// Progress overview for parents (canvas 07, empty state 30).
class ParentDashboardPage extends StatelessWidget {
  const ParentDashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context);
    return BlocBuilder<OverviewCubit, OverviewState>(
      builder: (context, overview) {
        final p = overview.progress;
        final avg = p.skills.isEmpty
            ? 0
            : (p.skills.map((s) => s.averageScore).reduce((a, b) => a + b) / p.skills.length).round();
        void backToKidMode() {
          context.read<AppSessionCubit>().lockParent();
          context.go(Routes.map);
        }

        // The gate replaces the route stack, so the dashboard is usually the
        // only page: without this, Android's Back button would close the app
        // and leave the parent area unlocked.
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) backToKidMode();
          },
          child: _ParentScaffold(
            title: l10n.parentDashboardTitle,
            leading: IconButton(
              tooltip: l10n.kidMode,
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: backToKidMode,
            ),
            children: [
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Stat(value: localizeDigits(p.activitiesCompleted, locale), label: l10n.activitiesLabel),
                    const SizedBox(width: AppSpacing.s3),
                    _Stat(value: localizeDigits(p.totalStars, locale), label: l10n.starsLabel),
                    const SizedBox(width: AppSpacing.s3),
                    _Stat(value: p.isEmpty ? '–' : '${localizeDigits(avg, locale)}%', label: l10n.averageScore),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.s4),
              if (p.isEmpty)
                _Card(
                  child: Column(
                    children: [
                      const PipMascot(size: 110),
                      Text(l10n.noLearningYet, style: context.text.titleLarge, textAlign: TextAlign.center),
                      const SizedBox(height: AppSpacing.s1),
                      Text(l10n.noLearningYetBody, style: context.text.bodySmall, textAlign: TextAlign.center),
                    ],
                  ),
                )
              else
                _Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.skillsPractised, style: context.text.bodyMedium!.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: AppSpacing.s3),
                      for (final s in p.skills) _SkillBar(skill: s, title: _skillTitle(overview, s.skill)),
                    ],
                  ),
                ),
              _Card(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.tune_rounded),
                      title: Text(l10n.settings),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push(Routes.parentSettings),
                    ),
                    // BACKEND OFF: content packs download from Supabase.
                    // const Divider(height: 1),
                    // ListTile(
                    //   leading: const Icon(Icons.download_for_offline_outlined),
                    //   title: Text(l10n.offlineLibrary),
                    //   subtitle: Text(l10n.offlineLibraryBody),
                    //   trailing: const Icon(Icons.chevron_right_rounded),
                    //   onTap: () => context.push(Routes.parentOffline),
                    // ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.shield_outlined),
                      title: Text(l10n.privacyCenter),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push(Routes.parentPrivacy),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// The module that teaches [skill] names it ("Letter Explorer"); activity
  /// titles are too narrow ("Letters A–E").
  static String _skillTitle(OverviewState overview, String skill) {
    final content = overview.content;
    if (content == null) return skill;
    for (final module in content.worlds.expand((w) => w.modules)) {
      if (module.activityIds.any((id) => content.activities[id]?.skill == skill)) return module.title;
    }
    return skill;
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.all(AppSpacing.s3),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: context.typo.tile(26)),
          Text(label, style: context.text.bodySmall!.copyWith(color: AppColors.ink3)),
        ],
      ),
    ),
  );
}

class _SkillBar extends StatelessWidget {
  const _SkillBar({required this.skill, required this.title});

  final SkillSummary skill;
  final String title;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context);
    final color = skill.averageScore >= 71
        ? AppColors.success
        : skill.averageScore >= 41
        ? AppColors.primary
        : const Color(0xFFE8890C);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s3),
      child: Semantics(
        label: '$title ${skill.averageScore}%',
        excludeSemantics: true,
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(title, style: context.text.bodySmall!.copyWith(fontWeight: FontWeight.w700)),
                ),
                Text(
                  '${localizeDigits(skill.averageScore, locale)}%',
                  style: context.text.bodySmall!.copyWith(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s1),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: skill.averageScore / 100,
                minHeight: 10,
                color: color,
                backgroundColor: const Color(0xFFEDF1F7),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Profile, language and comfort settings (canvas 22).
class ParentSettingsPage extends StatelessWidget {
  const ParentSettingsPage({super.key, this.backToMap = false});

  /// Opened from the map's name pill: Back locks the parent area again and
  /// returns to the map instead of the dashboard.
  final bool backToMap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final session = context.watch<AppSessionCubit>();
    final profile = session.state.profile;
    final locale = Localizations.localeOf(context);
    final settings = session.state.settings;
    void save(AppSettings s) => session.updateSettings(s);

    void backToKidMode() {
      session.lockParent();
      context.go(Routes.map);
    }

    final page = _ParentScaffold(
      title: l10n.settings,
      leading: backToMap
          ? IconButton(
              tooltip: l10n.kidMode,
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: backToKidMode,
            )
          : null,
      children: [
        if (profile != null)
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.ageBand, style: context.text.bodyMedium!.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: AppSpacing.s2),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<AgeBand>(
                    // The check icon squeezed "7–8" onto two lines; the fill already shows selection.
                    showSelectedIcon: false,
                    segments: [
                      for (final b in AgeBand.values)
                        ButtonSegment(value: b, label: Text(localizeDigitsIn(b.label, locale), maxLines: 1)),
                    ],
                    selected: {profile.ageBand},
                    onSelectionChanged: (s) => session.updateProfile(profile.copyWith(ageBand: s.first)),
                  ),
                ),
                const SizedBox(height: AppSpacing.s4),
                Text(l10n.learningLanguage, style: context.text.bodyMedium!.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: AppSpacing.s2),
                DropdownButtonFormField<AppLanguage>(
                  initialValue: profile.language,
                  items: [
                    for (final lang in AppLanguage.values)
                      DropdownMenuItem(value: lang, child: Text('${lang.nativeName} (${lang.badge})')),
                  ],
                  onChanged: (lang) {
                    if (lang != null) session.updateProfile(profile.copyWith(language: lang));
                  },
                ),
              ],
            ),
          ),
        _Card(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              SwitchListTile(
                title: Text(l10n.voiceNarration),
                subtitle: Text(l10n.voiceNarrationBody),
                value: settings.voiceOn,
                onChanged: (v) => save(settings.copyWith(voiceOn: v)),
              ),
              SwitchListTile(
                title: Text(l10n.soundEffects),
                value: settings.soundOn,
                onChanged: (v) => save(settings.copyWith(soundOn: v)),
              ),
              SwitchListTile(
                title: Text(l10n.reduceMotion),
                subtitle: Text(l10n.reduceMotionBody),
                value: settings.reduceMotion,
                onChanged: (v) => save(settings.copyWith(reduceMotion: v)),
              ),
              SwitchListTile(
                title: Text(l10n.breakReminder),
                subtitle: Text(l10n.breakReminderBody),
                value: settings.breakReminder,
                onChanged: (v) => save(settings.copyWith(breakReminder: v)),
              ),
            ],
          ),
        ),
      ],
    );
    if (!backToMap) return page;
    // Android Back must lock the parent area too, as on the dashboard.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) backToKidMode();
      },
      child: page,
    );
  }
}

/// What is stored, consent toggles and on-device data deletion (canvas 23).
class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});

  Future<void> _confirmDelete(BuildContext context) async {
    final l10n = context.l10n;
    final backup = context.read<CloudBackupService>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.deleteAllConfirmTitle),
        content: Text(
          backup.isSignedIn ? '${l10n.deleteAllConfirmBody}\n\n${l10n.deleteCloudNote}' : l10n.deleteAllConfirmBody,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      // Cloud first: if the server can't be reached, keep the device data so
      // the parent can try again rather than leave an orphaned backup.
      await backup.deleteCloudData();
    } on CloudException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(cloudErrorText(l10n, e))));
      return;
    }
    if (!context.mounted) return;
    await context.read<AppSessionCubit>().deleteAllLearningData();
    messenger.showSnackBar(SnackBar(content: Text(l10n.dataDeleted)));
    if (context.mounted) context.go(Routes.welcome);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final session = context.watch<AppSessionCubit>();
    final settings = session.state.settings;
    return _ParentScaffold(
      title: l10n.privacyCenter,
      children: [
        Container(
          margin: const EdgeInsets.only(bottom: AppSpacing.s4),
          padding: const EdgeInsets.all(AppSpacing.s4),
          decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(AppRadius.lg)),
          child: Row(
            children: [
              const Icon(Icons.verified_user_outlined, color: Color(0xFF7FD6A0), size: 40),
              const SizedBox(width: AppSpacing.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.privacyPrivateByDefault,
                      style: context.text.bodyMedium!.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      l10n.privacyPrivateByDefaultBody,
                      style: context.text.bodySmall!.copyWith(color: const Color(0xFFC9D6EE)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        _Card(
          child: _Fact(
            title: l10n.privacyWhatWeKeep,
            body: l10n.privacyKeepList,
            icon: Icons.check_circle_outline_rounded,
          ),
        ),
        _Card(
          child: _Fact(title: l10n.privacyNeverCollect, body: l10n.privacyNeverList, icon: Icons.block_rounded),
        ),
        _Card(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              // BACKEND OFF: cloud backup needs Supabase.
              // _BackupSection(on: settings.cloudBackup),
              SwitchListTile(
                title: Text(l10n.crashReports),
                subtitle: Text(l10n.crashReportsBody),
                value: settings.crashReports,
                onChanged: (v) => session.updateSettings(settings.copyWith(crashReports: v)),
              ),
            ],
          ),
        ),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.error,
            side: const BorderSide(color: Color(0xFFE7A3A0), width: 1.5),
            minimumSize: const Size.fromHeight(52),
          ),
          icon: const Icon(Icons.delete_outline_rounded),
          label: Text(l10n.deleteAllData),
          onPressed: () => _confirmDelete(context),
        ),
      ],
    );
  }
}

/// Cloud backup switch, plus the signed-in parent and a sign-out button.
// Not shown while the backend is off (see PrivacyPage); kept for later.
// ignore: unused_element
class _BackupSection extends StatefulWidget {
  const _BackupSection({required this.on});

  final bool on;

  @override
  State<_BackupSection> createState() => _BackupSectionState();
}

class _BackupSectionState extends State<_BackupSection> {
  bool _busy = false;

  Future<void> _busyWhile(Future<void> Function() body) async {
    setState(() => _busy = true);
    try {
      await body();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggle(bool on) async {
    final l10n = context.l10n;
    final backup = context.read<CloudBackupService>();
    final session = context.read<AppSessionCubit>();
    final messenger = ScaffoldMessenger.of(context);
    if (!on) {
      await _busyWhile(backup.disable);
      await session.refresh();
      return;
    }
    if (!backup.isAvailable) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.backupUnavailable)));
      return;
    }
    if (!backup.isSignedIn) {
      final signedIn = await context.push<bool>(Routes.parentSignIn);
      if (signedIn != true || !mounted) return;
    }
    await _busyWhile(() async {
      try {
        await backup.enable();
        messenger.showSnackBar(SnackBar(content: Text(l10n.backupOn)));
      } on CloudException catch (e) {
        messenger.showSnackBar(SnackBar(content: Text(cloudErrorText(l10n, e))));
      }
    });
    await session.refresh();
  }

  Future<void> _signOut() async {
    final session = context.read<AppSessionCubit>();
    await _busyWhile(context.read<CloudBackupService>().signOut);
    await session.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final email = context.read<CloudBackupService>().signedInEmail;
    return Column(
      children: [
        SwitchListTile(
          title: Text(l10n.cloudBackup),
          subtitle: Text(l10n.cloudBackupBody),
          value: widget.on,
          onChanged: _busy ? null : _toggle,
          secondary: _busy
              ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
              : null,
        ),
        if (email != null)
          ListTile(
            leading: const Icon(Icons.account_circle_outlined, color: AppColors.primaryText),
            title: Text(l10n.signedInAs(email), style: context.text.bodySmall),
            trailing: TextButton(onPressed: _busy ? null : _signOut, child: Text(l10n.signOut)),
          ),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.title, required this.body, required this.icon});

  final String title;
  final String body;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, color: AppColors.primaryText),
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
  );
}
