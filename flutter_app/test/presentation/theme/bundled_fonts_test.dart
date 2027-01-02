import 'dart:convert';

import 'package:dungeon_master_tool/presentation/theme/palettes.dart';
import 'package:dungeon_master_tool/presentation/widgets/dice/dice_roll_view.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Uygulama font indirmiyor; tema ya da zar görünümüne eklenen bir font
  // bundle_fonts.py'ye ve pubspec.yaml'a eklenmezse burada yakalanır.
  test('her tema ve zar fontu pubspec.yaml içinde tanımlı', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    final families = {for (final f in manifest) f['family']};
    final asked = {
      for (final p in themePalettes.values) ?p.fontFamily,
      for (final look in diceLooks.values)
        if (look.font != null) diceFont(look).fontFamily!,
    };
    expect(asked.difference(families), isEmpty);
    for (final f in manifest) {
      for (final file in f['fonts'] as List) {
        final data = await rootBundle.load(file['asset'] as String);
        expect(data.lengthInBytes, greaterThan(0));
      }
    }
  });
}
