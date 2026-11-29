import 'package:flutter/material.dart';

import '../../../core/design_system/app_colors.dart';
import '../domain/learning_content.dart';

/// Placeholder artwork for phonics pictures until illustrated assets land.
/// Each picture keeps a distinct colour *and* shape, so meaning never
/// depends on colour alone.
abstract final class PictureArt {
  static (IconData, Color) of(String pictureId) => switch (PictureWord.values.byName(pictureId)) {
    PictureWord.apple => (Icons.apple, const Color(0xFFE5484D)),
    PictureWord.ball => (Icons.sports_soccer_rounded, AppColors.primary),
    PictureWord.sun => (Icons.wb_sunny_rounded, AppColors.accentShade),
    PictureWord.moon => (Icons.nightlight_round, AppColors.story),
    PictureWord.car => (Icons.directions_car_rounded, AppColors.primaryText),
    PictureWord.house => (Icons.home_rounded, AppColors.mascotShade),
    PictureWord.star => (Icons.star_rounded, AppColors.accent),
    PictureWord.bird => (Icons.flutter_dash, AppColors.story),
  };
}
