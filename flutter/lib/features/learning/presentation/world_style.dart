import 'package:flutter/material.dart';

import '../../../core/design_system/app_colors.dart';
import '../../../l10n/l10n.dart';

/// Visual identity of each learning world.
class WorldStyle {
  const WorldStyle({required this.color, required this.shade, required this.glyph, required this.icon});

  final Color color;
  final Color shade;
  final String glyph;
  final IconData icon;

  static WorldStyle of(String worldId) => switch (worldId) {
    'alphabet_forest' => const WorldStyle(
      color: AppColors.forest,
      shade: AppColors.forestShade,
      glyph: 'A',
      icon: Icons.forest_rounded,
    ),
    'number_city' => const WorldStyle(
      color: AppColors.city,
      shade: AppColors.cityShade,
      glyph: '3',
      icon: Icons.location_city_rounded,
    ),
    'discovery_galaxy' => const WorldStyle(
      color: AppColors.galaxy,
      shade: AppColors.galaxyShade,
      glyph: '',
      icon: Icons.public_rounded,
    ),
    _ => const WorldStyle(
      color: AppColors.island,
      shade: AppColors.islandShade,
      glyph: '',
      icon: Icons.palette_rounded,
    ),
  };

  static String name(AppLocalizations l10n, String worldId) => switch (worldId) {
    'alphabet_forest' => l10n.worldAlphabetForest,
    'number_city' => l10n.worldNumberCity,
    'discovery_galaxy' => l10n.worldDiscoveryGalaxy,
    _ => l10n.worldCreativityIsland,
  };
}
