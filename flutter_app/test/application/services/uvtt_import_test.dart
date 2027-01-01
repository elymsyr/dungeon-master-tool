import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dungeon_master_tool/application/services/uvtt_import.dart';
import 'package:flutter_test/flutter_test.dart';

/// A [side]×[side] map of 10 squares.
Future<File> _map(Directory dir, int side) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(const ui.Color(0xFF336699), ui.BlendMode.src);
  final image = await recorder.endRecording().toImage(side, side);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  final file = File('${dir.path}/cave.dd2vtt');
  return file.writeAsString(jsonEncode({
    'resolution': {
      'map_origin': {'x': 0, 'y': 0},
      'map_size': {'x': 10, 'y': 10},
      'pixels_per_grid': side / 10,
    },
    'image': base64.encode(png!.buffer.asUint8List()),
  }));
}

Future<int> _widthOf(String path) async {
  final buffer = await ui.ImmutableBuffer.fromFilePath(path);
  return (await ui.ImageDescriptor.encoded(buffer)).width;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('uvtt_test'));
  tearDown(() => dir.delete(recursive: true));

  test('writes the picture out and measures its squares', () async {
    final result = await importUvtt((await _map(dir, 1000)).path);
    addTearDown(() => File(result.imagePath).parent.delete(recursive: true));
    expect(result.imagePath, endsWith('cave.png'));
    expect(result.cell, 100);
    expect(await _widthOf(result.imagePath), 1000);
  });

  test('redraws squares the grid cannot take, and the cell follows', () async {
    final result = await importUvtt((await _map(dir, 4000)).path);
    addTearDown(() => File(result.imagePath).parent.delete(recursive: true));
    expect(result.cell, 256);
    expect(await _widthOf(result.imagePath), 2560);
  });
}
