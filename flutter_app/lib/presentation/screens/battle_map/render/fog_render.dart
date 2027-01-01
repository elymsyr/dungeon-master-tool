import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

/// Fog feather in canvas units.
const double _fogSigma = 12;

/// Ring around the canvas the baked fog extends into, in canvas units: the
/// blur fades to transparent at the image edge, and that fade must land
/// outside the canvas or the map peeks through full-cover fog.
const double fogPad = _fogSigma * 3;

/// Bakes the fog's feather once per fog change. Blurring a map-sized image
/// in every paint (each token move, trail tick, resize) was the player
/// phone's heaviest frame. The result covers the canvas plus [fogPad] on
/// every side, and since it is blurred it can be stored at a fraction of the
/// resolution.
ui.Image blurFog(ui.Image fog, Size canvas) {
  final src = Rect.fromLTWH(0, 0, fog.width.toDouble(), fog.height.toDouble());
  if (canvas.isEmpty) canvas = src.size;
  // Output px per canvas unit: the feather keeps 3 px of blur, which
  // upscales smooth. ponytail: raise the 3 if edges look stepped on big
  // displays.
  const sigma = 3.0, unit = sigma / _fogSigma, pad = fogPad * unit;
  final inner = const Offset(pad, pad) & canvas * unit;
  final full = inner.inflate(pad); // starts at (0, 0)
  final recorder = ui.PictureRecorder();
  final paint = Paint()..filterQuality = FilterQuality.medium;
  // Stretched copy under the pad ring carries the edge cells outwards; the
  // exact copy replaces it over the canvas so the fog stays aligned.
  Canvas(recorder)
    ..saveLayer(full,
        Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma))
    ..drawImageRect(fog, src, full, paint)
    ..drawImageRect(fog, src, inner, paint..blendMode = BlendMode.src)
    ..restore();
  return recorder
      .endRecording()
      .toImageSync(full.width.ceil(), full.height.ceil());
}

/// Draws a [blurFog]-baked fog over [dest] (the canvas rect) as solid black.
/// [scale] is output px per canvas unit.
void paintFog(Canvas canvas, ui.Image fog, Rect dest, double scale) {
  canvas.save();
  // The clip drops the fading pad ring outside the canvas.
  canvas.clipRect(dest);
  canvas.drawImageRect(
    fog,
    Rect.fromLTWH(0, 0, fog.width.toDouble(), fog.height.toDouble()),
    dest.inflate(fogPad * scale),
    Paint()
      ..isAntiAlias = true
      ..filterQuality = FilterQuality.medium
      ..colorFilter =
          const ColorFilter.mode(Color(0xFF000000), BlendMode.srcIn),
  );
  canvas.restore();
}
