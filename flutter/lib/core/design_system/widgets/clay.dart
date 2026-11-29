import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_colors.dart';
import '../app_metrics.dart';
import '../app_theme.dart';

/// A pressable "clay" surface: solid offset shadow that collapses on press.
///
/// Every tappable child-facing element is built on this so press feedback is
/// identical across the app.
class ClayPressable extends StatefulWidget {
  const ClayPressable({
    super.key,
    required this.child,
    required this.color,
    required this.shade,
    required this.onTap,
    required this.semanticLabel,
    this.depth = AppClay.lg,
    this.radius = AppRadius.lg,
    this.border,
    this.height,
    this.width,
    this.padding = EdgeInsets.zero,
    this.isButton = true,
  });

  final Widget child;
  final Color color;
  final Color shade;
  final VoidCallback? onTap;
  final String semanticLabel;
  final double depth;
  final double radius;
  final BoxBorder? border;
  final double? height;
  final double? width;
  final EdgeInsetsGeometry padding;
  final bool isButton;

  @override
  State<ClayPressable> createState() => _ClayPressableState();
}

class _ClayPressableState extends State<ClayPressable> {
  bool _down = false;

  void _set(bool value) {
    if (widget.onTap == null || _down == value) return;
    setState(() => _down = value);
  }

  @override
  Widget build(BuildContext context) {
    final depth = _down ? 1.0 : widget.depth;
    final enabled = widget.onTap != null;
    return Semantics(
      button: widget.isButton,
      enabled: enabled,
      label: widget.semanticLabel,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _set(true),
        onTapCancel: () => _set(false),
        onTapUp: (_) => _set(false),
        onTap: enabled
            ? () {
                HapticFeedback.selectionClick();
                widget.onTap!();
              }
            : null,
        child: Padding(
          padding: EdgeInsets.only(bottom: widget.depth),
          child: AnimatedContainer(
            duration: AppMotion.press,
            curve: Curves.easeOut,
            height: widget.height,
            width: widget.width,
            padding: widget.padding,
            transform: Matrix4.translationValues(0, widget.depth - depth, 0),
            decoration: BoxDecoration(
              color: widget.color,
              borderRadius: BorderRadius.circular(widget.radius),
              border: widget.border,
              boxShadow: [BoxShadow(color: widget.shade, offset: Offset(0, depth))],
            ),
            alignment: Alignment.center,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

enum ClayButtonVariant { primary, success, secondary }

/// The main call-to-action button (design spec: `ClayButton`).
class ClayButton extends StatelessWidget {
  const ClayButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = ClayButtonVariant.primary,
    this.icon,
    this.trailingIcon,
    this.height = 60,
  });

  final String label;
  final VoidCallback? onPressed;
  final ClayButtonVariant variant;
  final IconData? icon;
  final IconData? trailingIcon;
  final double height;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final (Color fill, Color shade, Color ink) = switch (variant) {
      _ when !enabled => (AppColors.disabled, AppColors.disabled, AppColors.ink2),
      ClayButtonVariant.primary => (AppColors.primary, AppColors.primaryShade, Colors.white),
      ClayButtonVariant.success => (AppColors.success, AppColors.successShade, Colors.white),
      ClayButtonVariant.secondary => (AppColors.surface, AppColors.neutralShade, AppColors.ink),
    };
    final style = context.text.labelLarge!.copyWith(color: ink);
    return ClayPressable(
      color: fill,
      shade: shade,
      height: height,
      depth: enabled ? AppClay.lg - 1 : 0,
      onTap: onPressed,
      semanticLabel: label,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, color: ink, size: 22), const SizedBox(width: AppSpacing.s2)],
          Flexible(
            child: Text(label, style: style, overflow: TextOverflow.ellipsis, maxLines: 1),
          ),
          if (trailingIcon != null) ...[
            const SizedBox(width: AppSpacing.s2),
            Icon(trailingIcon, color: ink, size: 22),
          ],
        ],
      ),
    );
  }
}

/// Square icon button used in top bars (48 dp target).
class ClayIconButton extends StatelessWidget {
  const ClayIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.semanticLabel,
    this.shade = AppColors.neutralShade,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String semanticLabel;
  final Color shade;

  @override
  Widget build(BuildContext context) {
    return ClayPressable(
      color: AppColors.surface,
      shade: shade,
      width: AppSpacing.minTouchTarget,
      height: AppSpacing.minTouchTarget,
      radius: AppRadius.md,
      depth: AppClay.sm,
      onTap: onPressed,
      semanticLabel: semanticLabel,
      child: Icon(icon, color: AppColors.ink, size: 24),
    );
  }
}
