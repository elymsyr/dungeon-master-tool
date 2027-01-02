// Her karede yeniden ödenen çizimler listelere, haritalara ve yeni yapılara
// geri sızmasın: bulanıklık, renk geçişi ve bulanık yazı gölgesi telefonda
// kasmanın ölçülen sebepleriydi (bkz. vault/20-Systems/Interface-Layouts.md).
//
//   cd flutter_app && flutter test test/presentation/theme/paint_cost_test.dart

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  List<String> hits(Iterable<String> dirs, RegExp bad) => [
    for (final d in dirs)
      for (final f in Directory(
        'lib/presentation/$d',
      ).listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart'))
          for (final (i, line) in f.readAsLinesSync().indexed)
            if (!line.trimLeft().startsWith('//') && bad.hasMatch(line))
              '${f.path}:${i + 1}: ${line.trim()}',
  ];

  test('arayüzde arkasını bulanıklaştıran ya da maskeleyen katman yok', () {
    expect(hits(['.'], RegExp(r'\b(BackdropFilter|ShaderMask)\(')), isEmpty);
  });

  test('yeni yapılarda gradient yok, FadePaint var', () {
    expect(hits(['widgets/styled'], RegExp(r'Gradient\(')), isEmpty);
  });

  test('harita yazılarının gölgesi bulanık değil', () {
    final dirs = [
      'screens/battle_map',
      'screens/map',
      'screens/session',
      'screens/player_window',
      'widgets/battle_map',
    ];
    expect(hits(dirs, RegExp(r'(?<!Box)\bShadow\(.*blurRadius')), isEmpty);
  });
}
