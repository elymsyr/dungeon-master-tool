import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../../domain/value_objects/map_image.dart';

/// Draws one placed picture in canvas space — shared by the DM map and the
/// player view. A hidden one (only the DM ever has it) is drawn ghosted.
void paintMapImage(Canvas canvas, MapImage image, ui.Image bitmap) {
  canvas.save();
  canvas.translate(image.center.dx, image.center.dy);
  canvas.rotate(image.rotation);
  canvas.drawImageRect(
    bitmap,
    Offset.zero & Size(bitmap.width.toDouble(), bitmap.height.toDouble()),
    Rect.fromCenter(
        center: Offset.zero, width: image.width, height: image.height),
    Paint()
      ..filterQuality = FilterQuality.medium
      ..color = Color.fromRGBO(0, 0, 0, image.hidden ? 0.4 : 1),
  );
  canvas.restore();
}
