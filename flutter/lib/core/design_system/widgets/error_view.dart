import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../app_metrics.dart';
import '../app_theme.dart';
import 'clay.dart';
import 'pip_mascot.dart';

/// Friendly full-screen problem state for children (canvas screen 28).
///
/// Never blames the child, never shows raw error text, and always offers a
/// way forward: retry and/or go back.
class ErrorView extends StatelessWidget {
  const ErrorView({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.cloud_off_rounded,
    this.retryLabel,
    this.onRetry,
    this.backLabel,
    this.onBack,
  });

  final String title;
  final String message;
  final IconData icon;
  final String? retryLabel;
  final VoidCallback? onRetry;
  final String? backLabel;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s6),
        child: Column(
          children: [
            const Spacer(),
            Stack(
              clipBehavior: Clip.none,
              children: [
                const PipMascot(size: 150, mood: PipMood.oops),
                PositionedDirectional(
                  top: -8,
                  end: -24,
                  child: CircleAvatar(
                    radius: 28,
                    backgroundColor: AppColors.surface,
                    child: Icon(icon, color: AppColors.ink3, size: 30),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s5),
            Semantics(
              liveRegion: true,
              child: Text(title, style: context.text.headlineMedium, textAlign: TextAlign.center),
            ),
            const SizedBox(height: AppSpacing.s2),
            Text(
              message,
              style: context.text.bodyLarge!.copyWith(color: AppColors.ink2),
              textAlign: TextAlign.center,
            ),
            const Spacer(),
            if (onRetry != null && retryLabel != null)
              ClayButton(label: retryLabel!, icon: Icons.refresh_rounded, onPressed: onRetry),
            if (onBack != null && backLabel != null) ...[
              const SizedBox(height: AppSpacing.s3),
              ClayButton(
                label: backLabel!,
                icon: Icons.map_outlined,
                variant: ClayButtonVariant.secondary,
                onPressed: onBack,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
