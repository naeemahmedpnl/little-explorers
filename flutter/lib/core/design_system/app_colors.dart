import 'package:flutter/widgets.dart';

/// Colour tokens. Names match the "Design tokens" board on the design canvas.
abstract final class AppColors {
  // Text & surfaces
  static const ink = Color(0xFF1B2A4A);
  static const ink2 = Color(0xFF33456B);
  static const ink3 = Color(0xFF4A5878);
  static const line = Color(0xFFDCE3EF);
  static const surface = Color(0xFFFFFFFF);
  static const bgParent = Color(0xFFF5F7FB);
  static const bgChild = Color(0xFFF2F6FC);
  static const bgSky = Color(0xFFBDE4FF);

  // Action
  static const primary = Color(0xFF2563EB);
  static const primaryShade = Color(0xFF1A47B0);
  static const primaryTint = Color(0xFFEEF3FF);
  static const primaryText = Color(0xFF1D4FD8);
  static const accent = Color(0xFFFFB800);
  static const accentShade = Color(0xFFC98A00);
  static const mascot = Color(0xFFF57A2A);
  static const mascotShade = Color(0xFFD4520E);
  static const cream = Color(0xFFFDF1E6);

  // Feedback
  static const success = Color(0xFF1E9E5A);
  static const successShade = Color(0xFF157443);
  static const successText = Color(0xFF0F6B38);
  static const successTint = Color(0xFFE3F7EA);
  static const hintTint = Color(0xFFFFF4DB);
  static const hintShade = Color(0xFFF5D38A);
  static const hintText = Color(0xFF7A4A00);
  static const error = Color(0xFFB4231A);
  static const errorTint = Color(0xFFFDE7E5);
  static const disabled = Color(0xFFC9D3E6);
  static const neutralShade = Color(0xFFD5DFF0);
  static const wrongFill = Color(0xFFF4F4F4);
  static const wrongBorder = Color(0xFFB9C0CC);
  static const wrongText = Color(0xFF8A93A6);
  static const switchOff = Color(0xFF8A96AD);

  // Worlds
  static const forest = Color(0xFF5CC47C);
  static const forestShade = Color(0xFF3B9A5A);
  static const city = Color(0xFF6FA2FF);
  static const cityShade = Color(0xFF3F6FD1);
  static const galaxy = Color(0xFF8E74FF);
  static const galaxyShade = Color(0xFF5E45D1);
  static const island = Color(0xFFFF9CC2);
  static const islandShade = Color(0xFFD86A95);
  static const story = Color(0xFF6D3FE0);
}
