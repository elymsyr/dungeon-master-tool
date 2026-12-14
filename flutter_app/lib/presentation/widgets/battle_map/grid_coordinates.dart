import 'dart:math' as math;

import 'package:flutter/painting.dart';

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

/// Writes "A1", "B2"… in the top-left corner of every visible grid cell. Shared
/// by the DM map and the player view so both name the same cell the same way.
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
  final fontSize = cell * 0.25;
  if (fontSize != _labelsFontSize) {
    _labels.clear();
    _labelsFontSize = fontSize;
  }
  final cols = (size.width / cell).ceil();
  final rows = (size.height / cell).ceil();
  final firstCol = math.max(0, ((visible.left - origin.dx) / cell).floor());
  final lastCol = math.min(cols, ((visible.right - origin.dx) / cell).ceil());
  final firstRow = math.max(0, ((visible.top - origin.dy) / cell).floor());
  final lastRow = math.min(rows, ((visible.bottom - origin.dy) / cell).ceil());
  for (var col = firstCol; col < lastCol; col++) {
    final letters = columnLabel(col);
    for (var row = firstRow; row < lastRow; row++) {
      final text = '$letters${row + 1}';
      final painter = _labels[text] ??= TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: const Color(0x80FFFFFF),
            fontSize: fontSize,
            height: 1,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(
        canvas,
        origin + Offset(col * cell + cell * 0.06, row * cell + cell * 0.06),
      );
    }
  }
}
