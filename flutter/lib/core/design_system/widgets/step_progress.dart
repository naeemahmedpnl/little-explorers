import 'package:flutter/material.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../utils/digits.dart';
import '../app_colors.dart';
import '../app_metrics.dart';
import '../app_theme.dart';

/// Question progress bar with a text counter (design spec: `StepProgress`).
class StepProgress extends StatelessWidget {
  const StepProgress({super.key, required this.current, required this.total, this.doneColor = AppColors.success});

  /// Zero-based index of the question being answered.
  final int current;
  final int total;
  final Color doneColor;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context);
    return Semantics(
      label: AppLocalizations.of(context).questionProgress(current + 1, total),
      excludeSemantics: true,
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                for (var i = 0; i < total; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: AnimatedContainer(
                      duration: AppMotion.rise,
                      height: 12,
                      decoration: BoxDecoration(
                        color: i < current
                            ? doneColor
                            : i == current
                            ? AppColors.accent
                            : AppColors.surface,
                        borderRadius: BorderRadius.circular(99),
                        boxShadow: i == current ? const [BoxShadow(color: Colors.white, spreadRadius: 3)] : null,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s3),
          Text(
            '${localizeDigits(current + 1, locale)}/${localizeDigits(total, locale)}',
            style: context.typo.tile(18).copyWith(color: AppColors.successText),
          ),
        ],
      ),
    );
  }
}
