import 'package:flutter/material.dart';

import 'perf/image_cache_size.dart';

/// Renders the Behind Goblin eye emblem from
/// `assets/app_icon_transparent.png` at [size] logical pixels.
///
/// Used wherever the brand mark appears so it stays
/// consistent across the app. If [color] is provided, the icon is
/// tinted via a color filter.
class AppIconImage extends StatelessWidget {
  final double size;
  final Color? color;

  const AppIconImage({super.key, required this.size, this.color});

  @override
  Widget build(BuildContext context) {
    final cachePx = cachePxFromLogical(context, size);
    final image = Image.asset(
      'assets/app_icon_transparent.png',
      width: size,
      height: size,
      cacheWidth: cachePx,
      cacheHeight: cachePx,
      filterQuality: FilterQuality.medium,
    );
    if (color == null) return image;
    return ColorFiltered(
      colorFilter: ColorFilter.mode(color!, BlendMode.srcIn),
      child: image,
    );
  }
}
