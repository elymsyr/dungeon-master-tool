import 'dart:convert';

import 'package:dungeon_master_tool/domain/services/uvtt_map.dart';
import 'package:flutter_test/flutter_test.dart';

final _png = [0x89, 0x50, 0x4E, 0x47, 13, 10, 26, 10, 0, 0, 0, 13, 0x49];

String _file({Map<String, Object?>? resolution, String? image}) => jsonEncode({
      'format': 0.3,
      'resolution': resolution ??
          {
            'map_origin': {'x': 0, 'y': 0},
            'map_size': {'x': 10, 'y': 8},
            'pixels_per_grid': 256,
          },
      'image': image ?? base64.encode(_png),
    });

void main() {
  test('reads the picture and the grid', () {
    final map = UvttMap.parse(_file());
    expect(map.imageExtension, 'png');
    expect(map.image, _png);
    expect(map.cellFor(2560), 256);
    // A picture redrawn at half size has half-size squares.
    expect(map.cellFor(1280), 128);
    expect(map.offsetX(128), 0);
  });

  test('an export starting mid-square shifts the grid', () {
    final map = UvttMap.parse(_file(resolution: {
      'map_origin': {'x': 2.25, 'y': -0.5},
      'map_size': {'x': 10, 'y': 8},
      'pixels_per_grid': 100,
    }));
    expect(map.offsetX(100), 75);
    expect(map.offsetY(100), 50);
  });

  test('falls back to pixels_per_grid without map_size', () {
    final map = UvttMap.parse(_file(resolution: {'pixels_per_grid': 70}));
    expect(map.cellFor(1400), 70);
  });

  test('rejects what is not a Universal VTT map', () {
    for (final bad in [
      'nonsense',
      '[]',
      '{}',
      _file(resolution: {}),
      _file(image: ''),
      _file(image: base64.encode(utf8.encode('not a picture at all'))),
    ]) {
      expect(() => UvttMap.parse(bad), throwsFormatException, reason: bad);
    }
  });

  test('knows the three extensions', () {
    expect(isUvttPath('/a/Cave.DD2VTT'), isTrue);
    expect(isUvttPath('a.uvtt'), isTrue);
    expect(isUvttPath('a.df2vtt'), isTrue);
    expect(isUvttPath('a.png'), isFalse);
  });
}
