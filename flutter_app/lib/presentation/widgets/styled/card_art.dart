import 'package:flutter/material.dart';

import '../../../domain/value_objects/asset_ref.dart';
import '../../theme/dm_tool_colors.dart';
import '../asset_ref_image.dart';

/// A card's picture in the styled layouts, or [icon] on a tinted field.
/// [extent] is the longest side of its box.
Widget styledArt(
  String path,
  DmToolColors palette, {
  required double extent,
  IconData icon = Icons.public,
  double iconSize = 28,
}) {
  final fallback = ColoredBox(
    color: Color.alphaBlend(
      palette.featureCardAccent.withValues(alpha: 0.18),
      palette.featureCardBg,
    ),
    child: Center(
      child: Icon(icon, size: iconSize, color: palette.featureCardAccent),
    ),
  );
  if (path.isEmpty) return fallback;
  return AssetRefImage(
    ref: AssetRef(path),
    fit: BoxFit.cover,
    extent: extent,
    errorWidget: fallback,
  );
}
