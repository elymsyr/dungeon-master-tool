import 'dart:ui';

import 'package:dungeon_master_tool/domain/value_objects/grid_geometry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a drawn square gives a fractional cell and the offset of its corner',
      () {
    // 30 columns on a 2048 px map printed from x = 12: cells of 68.27 px.
    const cell = 2048 / 30;
    final g = GridGeometry.fromDrawnSquare(
        const Rect.fromLTWH(12 + cell * 4, 20 + cell * 2, cell * 3, cell * 3),
        3);
    expect(g.cell, closeTo(cell, 1e-9));
    expect(g.offset.dx, closeTo(12, 1e-9));
    expect(g.offset.dy, closeTo(20, 1e-9));
    // No drift at the far edge: the 30th line is still where the map's is.
    expect(g.snapPoint(const Offset(2058, 20)).dx, closeTo(12 + 30 * cell, 1e-9));
  });

  test('a slightly uneven square is averaged', () {
    final g = GridGeometry.fromDrawnSquare(const Rect.fromLTWH(0, 0, 98, 102), 2);
    expect(g.cell, 50);
  });

  test('tokens cover whole cells: odd spans centre on a cell, even on a line',
      () {
    const g = GridGeometry(50, Offset(10, 20));
    expect(g.snapToken(const Offset(48, 80)), const Offset(35, 95));
    expect(g.snapToken(const Offset(48, 80), 2), const Offset(60, 70));
    expect(g.snapToken(const Offset(48, 80), 3), const Offset(35, 95));
    expect(g.spanOf(50), 1);
    expect(g.spanOf(101), 2);
    expect(g.spanOf(5), 1);
  });

  test('players see the size the DM picked; an untouched one fills the square',
      () {
    const g = GridGeometry(100);
    expect(50 * g.autoTokenMultiplier(1, 50), 100);
    expect(50 * g.autoTokenMultiplier(2, 50), 200);
    expect(100 * g.autoTokenMultiplier(1, 100), 100);
    expect(75 * g.autoTokenMultiplier(1, 75), 75);
  });
}
