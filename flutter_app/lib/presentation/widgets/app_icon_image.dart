import 'package:flutter/material.dart';

/// Renders the Behind Goblin app icon (rounded square) from
/// `assets/app_icon_transparent.png` at [size] logical pixels.
///
/// Used wherever the brand mark appears so it stays
/// consistent across the app. If [color] is provided, the icon is
/// tinted via a color filter.
///
/// Deliberately no `cacheWidth`: resizing during decode aliases the thin die
/// lines, and the mipmapped [FilterQuality.medium] draw keeps them smooth.
class AppIconImage extends StatelessWidget {
  final double size;
  final Color? color;

  const AppIconImage({super.key, required this.size, this.color});

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      'assets/app_icon_transparent.png',
      width: size,
      height: size,
      filterQuality: FilterQuality.medium,
    );
    if (color == null) return image;
    return ColorFiltered(
      colorFilter: ColorFilter.mode(color!, BlendMode.srcIn),
      child: image,
    );
  }
}
