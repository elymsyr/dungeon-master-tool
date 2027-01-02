import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// A fade from top to bottom: [colors] at [stops], like a vertical
/// `LinearGradient` in a `DecoratedBox`.
///
/// Drawn as coloured corners instead of a gradient: over a picture as wide as
/// the page the gradient took a third of the frame, this takes nothing that
/// can be measured. Nothing is drawn before the first stop.
class FadePaint extends StatelessWidget {
  const FadePaint({
    super.key,
    required this.stops,
    required this.colors,
    this.child,
  }) : diagonal = false;

  /// From the top left corner to the bottom right one.
  const FadePaint.diagonal({super.key, required this.colors, this.child})
    : stops = const [0, 1],
      diagonal = true;

  final bool diagonal;
  final List<double> stops;
  final List<Color> colors;
  final Widget? child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _FadePainter(stops, colors, diagonal),
    size: child == null ? Size.infinite : Size.zero,
    child: child,
  );
}

class _FadePainter extends CustomPainter {
  const _FadePainter(this.stops, this.colors, this.diagonal);

  final bool diagonal;
  final List<double> stops;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = diagonal ? Color.lerp(colors.first, colors.last, 0.5)! : null;
    final corners = ui.Vertices(
      ui.VertexMode.triangleStrip,
      [
        for (final t in stops) ...[
          Offset(0, t * size.height),
          Offset(size.width, t * size.height),
        ],
      ],
      colors: [
        if (mid != null) ...[
          colors.first,
          mid,
          mid,
          colors.last,
        ] else
          for (final c in colors) ...[c, c],
      ],
    );
    canvas.drawVertices(corners, BlendMode.dst, Paint());
    corners.dispose();
  }

  @override
  bool shouldRepaint(_FadePainter old) =>
      old.diagonal != diagonal ||
      !listEquals(old.stops, stops) ||
      !listEquals(old.colors, colors);
}
