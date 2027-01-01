import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../domain/services/uvtt_map.dart';
import '../../domain/value_objects/media_kind.dart';

/// A Universal VTT file turned into what the battle map already understands:
/// a picture file in a temp folder and the grid that sits on it.
class UvttImport {
  const UvttImport({
    required this.imagePath,
    required this.cell,
    required this.offsetX,
    required this.offsetY,
  });

  final String imagePath;
  final double cell;
  final double offsetX;
  final double offsetY;
}

/// The biggest square the grid takes and the longest side we keep.
const _maxCell = 256.0;
const _maxSide = 8192;

/// Throws when the file is not a Universal VTT map or its picture is broken.
Future<UvttImport> importUvtt(String path, {int? maxBytes}) async {
  final map = await compute(_parse, path);
  final limit = maxBytes ?? MediaKind.battleMap.maxBytes;
  final buffer = await ui.ImmutableBuffer.fromUint8List(map.image);
  final descriptor = await ui.ImageDescriptor.encoded(buffer);
  final sourceWidth = descriptor.width;
  final longest = math.max(descriptor.width, descriptor.height);

  var bytes = map.image;
  var extension = map.imageExtension;
  var width = sourceWidth;
  var scale = math.min(
    1.0,
    math.min(_maxCell / map.cellFor(sourceWidth), _maxSide / longest),
  );
  // Redraw until it fits the online battle map limit.
  while (scale < 1 || bytes.length > limit) {
    if (scale >= 1) scale = 0.8;
    width = math.max(1, (sourceWidth * scale).round());
    final codec = await descriptor.instantiateCodec(
      targetWidth: width,
      targetHeight: math.max(1, (descriptor.height * scale).round()),
    );
    final image = (await codec.getNextFrame()).image;
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    codec.dispose();
    if (data == null) throw const FormatException('cannot redraw picture');
    bytes = data.buffer.asUint8List();
    extension = 'png';
    if (bytes.length <= limit || width <= 512) break;
    scale *= 0.8;
  }
  descriptor.dispose();
  buffer.dispose();

  // Without `map_size` the cell comes from the file and shrinks with it.
  final cell = map.columns > 0
      ? map.cellFor(width)
      : map.pixelsPerGrid * width / sourceWidth;
  final dir = await Directory.systemTemp.createTemp('dmt_uvtt_');
  final out = File(
      p.join(dir.path, '${p.basenameWithoutExtension(path)}.$extension'));
  await out.writeAsBytes(bytes, flush: true);
  return UvttImport(
    imagePath: out.path,
    cell: cell,
    offsetX: map.offsetX(cell),
    offsetY: map.offsetY(cell),
  );
}

UvttMap _parse(String path) => UvttMap.parse(File(path).readAsStringSync());
