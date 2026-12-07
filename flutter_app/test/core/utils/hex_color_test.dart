// RAPOR-3 #12: içe aktarılan bozuk renk çizimde fırlatmasın.
import 'dart:ui' show Color;

import 'package:dungeon_master_tool/core/utils/hex_color.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('6 hane opak, 8 hane alfa korunur, # isteğe bağlı', () {
    expect(parseHexColor('#12ab34'), const Color(0xFF12AB34));
    expect(parseHexColor('12AB34'), const Color(0xFF12AB34));
    expect(parseHexColor('#8012ab34'), const Color(0x8012AB34));
  });

  test('bozuk değer fallback', () {
    const grey = Color(0xFF808080);
    for (final bad in ['blue', '#12345G', '', '#fff', '+12345', '#123456789']) {
      expect(parseHexColor(bad), grey, reason: bad);
    }
    expect(parseHexColor('blue', fallback: const Color(0xFF000000)),
        const Color(0xFF000000));
  });
}
