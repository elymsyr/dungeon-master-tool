// Renders every concept screen to PNG at phone size:
//   SHOTS=<folder> flutter test test/ui_concepts/render_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'book.dart';
import 'data.dart';
import 'gallery.dart';
import 'goblin.dart';
import 'table.dart';

Future<void> _fonts() async {
  Future<void> family(String name, List<String> files) async {
    final loader = FontLoader(name);
    for (final f in files) {
      loader.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
    }
    await loader.load();
  }

  for (final n in ['Alegreya', 'AlegreyaSans', 'Barlow', 'BarlowC', 'Manrope', 'Brico']) {
    await family(n, [for (final w in [400, 500, 700, 800]) '$assetDir/$n$w.ttf']);
  }
  await family('MaterialIcons', [
    '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'
  ]);
}

void main() {
  final shots = Platform.environment['SHOTS'] ?? '/tmp/ui_concepts';
  const screens = <String, Widget>{
    'a-book-1': BookWorlds(), 'a-book-2': BookMonster(), 'a-book-3': BookCombat(),
    'b-table-1': TableWorlds(), 'b-table-2': TableMonster(), 'b-table-3': TableCombat(),
    'c-gallery-1': GalleryWorlds(), 'c-gallery-2': GalleryMonster(), 'c-gallery-3': GalleryCombat(),
    'd-goblin-1': GoblinWorlds(), 'd-goblin-2': GoblinMonster(), 'd-goblin-3': GoblinCombat(),
  };

  for (final MapEntry(:key, :value) in screens.entries) {
    testWidgets(key, (t) async {
      debugDisableShadows = false;
      await t.runAsync(_fonts);
      t.view.physicalSize = const Size(780, 1688);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      // Decode the pictures before any screen asks for them.
      await t.pumpWidget(const MaterialApp(home: SizedBox()));
      final context = t.element(find.byType(SizedBox).first);
      await t.runAsync(() async {
        for (final name in images) {
          await precacheImage(art(name), context);
        }
      });
      final boundary = GlobalKey();
      await t.pumpWidget(RepaintBoundary(
        key: boundary,
        child: MaterialApp(debugShowCheckedModeBanner: false, home: Material(child: value)),
      ));
      await t.pumpAndSettle();
      await t.runAsync(() async {
        final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await render.toImage(pixelRatio: 2);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        Directory(shots).createSync(recursive: true);
        File('$shots/$key.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
      debugDisableShadows = true;
    });
  }
}
