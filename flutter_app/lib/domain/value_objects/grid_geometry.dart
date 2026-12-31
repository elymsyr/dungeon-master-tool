import 'dart:math' as math;
import 'dart:ui';

/// Izgaranın haritaya oturuşu: kare kenarı (canvas px, kesirli olabilir) ve ilk
/// çizginin sol/üstten kayması. Bütün yakalama (snap) hesapları buradan geçer ki
/// DM haritası, oyuncu ekranı ve oyuncunun kendi hamlesi aynı kareyi seçsin.
class GridGeometry {
  final double cell;
  final Offset offset;

  const GridGeometry(this.cell, [this.offset = Offset.zero]);

  /// Nearest grid line crossing — shapes, AoE origins, fog rectangles, images.
  Offset snapPoint(Offset p) {
    if (cell <= 0) return p;
    double snap(double v, double o) => ((v - o) / cell).roundToDouble() * cell + o;
    return Offset(snap(p.dx, offset.dx), snap(p.dy, offset.dy));
  }

  /// Where the **centre** of a token [span] cells wide belongs so that it covers
  /// whole cells: an odd span centres on a cell, an even span on a crossing.
  Offset snapToken(Offset p, [int span = 1]) {
    if (cell <= 0) return p;
    if (span.isEven) return snapPoint(p);
    double snap(double v, double o) =>
        (((v - o) / cell - 0.5).roundToDouble() + 0.5) * cell + o;
    return Offset(snap(p.dx, offset.dx), snap(p.dy, offset.dy));
  }

  /// Whole cells a token of [diameter] canvas px covers (at least one).
  int spanOf(double diameter) =>
      cell <= 0 ? 1 : math.max(1, (diameter / cell).round());

  /// The grid that fits a rectangle the DM drew over [squaresAcross] printed
  /// squares: its width gives the cell size, its top-left corner the offset.
  /// Both sides of the drag count, so a slightly uneven square averages out.
  static GridGeometry fromDrawnSquare(Rect box, int squaresAcross) {
    final n = math.max(1, squaresAcross);
    final side = (box.width.abs() + box.height.abs()) / 2;
    final cell = side / n;
    return GridGeometry(cell, wrapOffset(Offset(box.left, box.top), cell));
  }

  /// [o] folded into `0 ≤ value < cell`.
  static Offset wrapOffset(Offset o, double cell) =>
      cell <= 0 ? Offset.zero : Offset(o.dx % cell, o.dy % cell);

  /// Size multiplier the players' screen uses for a token the DM never resized
  /// by hand (`diameter = tokenSize × multiplier`). While [tokenSize] is still
  /// the default the token fills its squares; once the DM has picked a size,
  /// players see that size, as the DM does.
  double autoTokenMultiplier(num cells, int tokenSize) =>
      tokenSize == defaultTokenSize
          ? cells * cell / tokenSize
          : cells.toDouble();

  static const int defaultTokenSize = 50;
}
