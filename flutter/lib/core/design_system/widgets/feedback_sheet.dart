import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../app_metrics.dart';
import '../app_theme.dart';
import 'clay.dart';

enum FeedbackKind { hint, success }

/// Bottom sheet that slides up after an answer (design spec: `FeedbackSheet`).
class FeedbackSheet extends StatelessWidget {
  const FeedbackSheet({
    super.key,
    required this.kind,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final FeedbackKind kind;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final success = kind == FeedbackKind.success;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.fromLTRB(AppSpacing.s5, AppSpacing.s5, AppSpacing.s5, AppSpacing.s6 + bottomInset),
        decoration: BoxDecoration(
          color: success ? AppColors.successTint : AppColors.hintTint,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.xxl)),
          boxShadow: [
            BoxShadow(color: success ? const Color(0xFFA6D8B5) : AppColors.hintShade, offset: const Offset(0, -6)),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: success ? AppColors.success : AppColors.accent,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    success ? Icons.check_rounded : Icons.lightbulb_outline_rounded,
                    color: success ? Colors.white : AppColors.ink,
                    size: 30,
                  ),
                ),
                const SizedBox(width: AppSpacing.s4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: context.text.headlineMedium!.copyWith(
                          fontSize: 22,
                          color: success ? AppColors.successText : AppColors.ink,
                        ),
                      ),
                      Text(message, style: context.text.bodyMedium!.copyWith(color: AppColors.ink2)),
                    ],
                  ),
                ),
              ],
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: AppSpacing.s4),
              ClayButton(
                label: actionLabel!,
                onPressed: onAction,
                variant: success ? ClayButtonVariant.success : ClayButtonVariant.primary,
                trailingIcon: Icons.arrow_forward_rounded,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
