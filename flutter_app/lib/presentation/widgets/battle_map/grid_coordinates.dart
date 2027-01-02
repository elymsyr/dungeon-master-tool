import 'dart:math' as math;

import 'package:flutter/painting.dart';
import '../perf/text_outline.dart';

/// Spreadsheet-style column name: 0 → A, 25 → Z, 26 → AA.
String columnLabel(int index) {
  var n = index + 1;
  var label = '';
  while (n > 0) {
    n--;
    label = String.fromCharCode(65 + n % 26) + label;
    n ~/= 26;
  }
  return label;
}

/// Cells narrower than this on screen get no label — it would be unreadable.
const _minScreenCell = 18.0;

final _labels = <String, TextPainter>{};
double _labelsFontSize = 0;

/// Labels the grid like a chessboard: column letters (A, B…) along the top
/// edge, row numbers (1, 2…) along the left edge. Shared by the DM map and the
/// player view so both name the same cell the same way. The edges stick to the
/// visible part of the map, so the labels stay on screen while panning.
/// [origin] is where the map's top-left corner sits, [size] the map's extent and
/// [cell] one square, all in the canvas' current units; [scale] turns those
/// units into screen pixels.
void paintGridCoordinates(
  Canvas canvas, {
  required Offset origin,
  required Size size,
  required double cell,
  required Rect visible,
  double scale = 1,
}) {
  if (cell <= 0 || cell * scale < _minScreenCell) return;
  final fontSize = cell * 0.3;
  if (fontSize != _labelsFontSize) {
    _labels.clear();
    _labelsFontSize = fontSize;
  }
  TextPainter label(String text) => _labels[text] ??= TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: const Color(0xDDFFFFFF),
            fontSize: fontSize,
            fontWeight: FontWeight.w600,
            height: 1,
            shadows: mapTextOutline,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

  final cols = (size.width / cell).ceil();
  final rows = (size.height / cell).ceil();
  final firstCol = math.max(0, ((visible.left - origin.dx) / cell).floor());
  final lastCol = math.min(cols, ((visible.right - origin.dx) / cell).ceil());
  final firstRow = math.max(0, ((visible.top - origin.dy) / cell).floor());
  final lastRow = math.min(rows, ((visible.bottom - origin.dy) / cell).ceil());
  final pad = cell * 0.06;
  final top = math.max(origin.dy, visible.top) + pad;
  final left = math.max(origin.dx, visible.left) + pad;
  for (var col = firstCol; col < lastCol; col++) {
    final p = label(columnLabel(col));
    p.paint(canvas,
        Offset(origin.dx + col * cell + (cell - p.width) / 2, top));
  }
  for (var row = firstRow; row < lastRow; row++) {
    final p = label('${row + 1}');
    p.paint(canvas,
        Offset(left, origin.dy + row * cell + (cell - p.height) / 2));
  }
}
