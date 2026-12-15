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
    PictureWord.cake => (Icons.cake_rounded, AppColors.islandShade),
    PictureWord.door => (Icons.door_front_door_rounded, AppColors.mascotShade),
    PictureWord.egg => (Icons.egg_rounded, AppColors.accentShade),
    PictureWord.fire => (Icons.local_fire_department_rounded, AppColors.mascot),
    PictureWord.gift => (Icons.card_giftcard_rounded, AppColors.error),
    PictureWord.key => (Icons.key_rounded, AppColors.accentShade),
    PictureWord.leaf => (Icons.eco_rounded, AppColors.success),
    PictureWord.lock => (Icons.lock_rounded, AppColors.ink3),
    PictureWord.pizza => (Icons.local_pizza_rounded, AppColors.mascot),
    PictureWord.rabbit => (Icons.cruelty_free_rounded, AppColors.galaxyShade),
    PictureWord.rocket => (Icons.rocket_rounded, AppColors.primary),
    PictureWord.tree => (Icons.park_rounded, AppColors.forestShade),
    PictureWord.umbrella => (Icons.umbrella_rounded, AppColors.story),
    PictureWord.van => (Icons.airport_shuttle_rounded, AppColors.cityShade),
    PictureWord.watch => (Icons.watch_rounded, AppColors.ink2),
    PictureWord.book => (Icons.menu_book_rounded, AppColors.primaryText),
    PictureWord.plane => (Icons.flight_rounded, AppColors.cityShade),
    PictureWord.ear => (Icons.hearing_rounded, AppColors.mascotShade),
    PictureWord.anchor => (Icons.anchor_rounded, AppColors.ink2),
    PictureWord.cloud => (Icons.cloud_rounded, AppColors.city),
    PictureWord.train => (Icons.train_rounded, AppColors.error),
    PictureWord.tv => (Icons.tv_rounded, AppColors.ink3),
    PictureWord.phone => (Icons.phone_iphone_rounded, AppColors.ink2),
    PictureWord.scissors => (Icons.content_cut_rounded, AppColors.error),
    PictureWord.hand => (Icons.back_hand_rounded, AppColors.mascot),
    PictureWord.heart => (Icons.favorite_rounded, AppColors.error),
    PictureWord.chair => (Icons.chair_rounded, AppColors.mascotShade),
  };
}
