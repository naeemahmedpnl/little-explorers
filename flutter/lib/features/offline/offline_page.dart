import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/design_system/app_colors.dart';
import '../../core/design_system/app_metrics.dart';
import '../../core/design_system/app_theme.dart';
import '../../core/utils/digits.dart';
import '../../l10n/l10n.dart';
import 'content_packs.dart';
import 'offline_cubit.dart';

/// Parent-only screen listing lesson packs (canvas 24, errors on 29).
class OfflinePage extends StatelessWidget {
  const OfflinePage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: AppColors.bgParent,
      appBar: AppBar(
        backgroundColor: AppColors.bgParent,
        surfaceTintColor: Colors.transparent,
        title: Text(l10n.offlineLibrary, style: context.text.headlineMedium),
      ),
      body: BlocBuilder<OfflineCubit, OfflineState>(
        builder: (context, state) {
          if (state.loading) return const Center(child: CircularProgressIndicator());
          return RefreshIndicator(
            onRefresh: context.read<OfflineCubit>().load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(AppSpacing.s5, 0, AppSpacing.s5, AppSpacing.s6),
              children: [
                Text(l10n.offlineIntro, style: context.text.bodyMedium!.copyWith(color: AppColors.ink3)),
                const SizedBox(height: AppSpacing.s4),
                if (state.catalogError != null)
                  _Banner(
                    icon: state.catalogError == PackError.noInternet
                        ? Icons.wifi_off_rounded
                        : Icons.info_outline_rounded,
                    title: state.catalogError == PackError.noInternet ? l10n.errorNoInternetTitle : null,
                    message: state.catalogError == PackError.noInternet
                        ? l10n.errorNoInternetBody
                        : l10n.catalogUnavailable,
                    tone: _Tone.info,
                    actionLabel: l10n.tryAgain,
                    onAction: context.read<OfflineCubit>().load,
                  ),
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    border: Border.all(color: AppColors.line),
                  ),
                  child: Column(
                    children: [
                      for (final (i, item) in state.items.indexed) ...[
                        if (i > 0) const Divider(height: 1, color: Color(0xFFEDF1F7)),
                        _PackRow(item: item),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _PackRow extends StatelessWidget {
  const _PackRow({required this.item});

  final PackItem item;

  String _errorText(BuildContext context, PackError e) => switch (e) {
    PackError.noInternet => context.l10n.errorNoInternetBody,
    PackError.damaged => context.l10n.errorDownloadDamaged,
    PackError.storageFull => context.l10n.errorStorageFull,
    PackError.failed => context.l10n.errorDownloadFailed,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context);
    final cubit = context.read<OfflineCubit>();
    final lang = item.language;
    final status = item.isDownloaded ? l10n.packDownloaded : l10n.packBuiltIn;
    final version = l10n.packVersion(item.activeVersion);
    final remote = item.remote;
    final size = remote == null ? null : l10n.packSizeMb((remote.sizeBytes / 1048576).toStringAsFixed(0));

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: AppColors.primaryTint, borderRadius: BorderRadius.circular(14)),
                child: Text(
                  lang.badge,
                  style: context.text.labelSmall!.copyWith(color: AppColors.primaryText, letterSpacing: 0),
                ),
              ),
              const SizedBox(width: AppSpacing.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${lang.nativeName} · ${lang.englishName}',
                      style: AppTypography(
                        locale: lang.locale,
                        useGoogleFonts: context.typo.useGoogleFonts,
                      ).body(15, weight: FontWeight.w800),
                    ),
                    Text(
                      localizeDigitsIn([status, version, ?size].join(' · '), locale),
                      style: context.text.bodySmall!.copyWith(color: AppColors.ink3),
                    ),
                  ],
                ),
              ),
              if (item.busy)
                Semantics(
                  liveRegion: true,
                  label: l10n.packDownloading,
                  child: const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3)),
                )
              else if (item.canUpdate)
                FilledButton.icon(
                  onPressed: () => cubit.download(lang),
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: Text(item.isDownloaded ? l10n.packUpdate : l10n.packDownload),
                )
              else if (item.isDownloaded)
                TextButton(onPressed: () => cubit.remove(lang), child: Text(l10n.packRemove))
              else
                const Icon(Icons.check_circle_rounded, color: AppColors.success, semanticLabel: ''),
            ],
          ),
          if (item.busy) ...[
            const SizedBox(height: AppSpacing.s3),
            const LinearProgressIndicator(minHeight: 6, borderRadius: BorderRadius.all(Radius.circular(99))),
          ],
          if (item.error case final error?) ...[
            const SizedBox(height: AppSpacing.s3),
            _Banner(
              icon: switch (error) {
                PackError.noInternet => Icons.wifi_off_rounded,
                PackError.storageFull => Icons.sd_storage_outlined,
                _ => Icons.error_outline_rounded,
              },
              message: _errorText(context, error),
              tone: _Tone.error,
              actionLabel: error == PackError.storageFull ? null : l10n.tryAgain,
              onAction: error == PackError.storageFull ? null : () => cubit.download(lang),
            ),
          ],
        ],
      ),
    );
  }
}

enum _Tone { info, error }

class _Banner extends StatelessWidget {
  const _Banner({
    required this.icon,
    required this.message,
    required this.tone,
    this.title,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String? title;
  final String message;
  final _Tone tone;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final error = tone == _Tone.error;
    final fg = error ? AppColors.error : AppColors.hintText;
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: EdgeInsets.only(bottom: error ? 0 : AppSpacing.s4),
        padding: const EdgeInsets.all(AppSpacing.s3),
        decoration: BoxDecoration(
          color: error ? AppColors.errorTint : AppColors.hintTint,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: error ? const Color(0xFFE7A3A0) : AppColors.hintShade),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: fg, size: 22),
            const SizedBox(width: AppSpacing.s2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title != null)
                    Text(title!, style: context.text.bodyMedium!.copyWith(fontWeight: FontWeight.w800)),
                  Text(message, style: context.text.bodySmall!.copyWith(color: AppColors.ink2)),
                ],
              ),
            ),
            if (actionLabel != null) TextButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ),
      ),
    );
  }
}
