import 'dart:io';
import 'dart:ui' as ui;

import 'package:dungeon_master_tool/application/providers/combat_provider.dart';
import 'package:dungeon_master_tool/application/services/event_bus.dart';
import 'package:dungeon_master_tool/core/config/app_paths.dart';
import 'package:dungeon_master_tool/domain/entities/schema/default_dnd5e_schema.dart';
import 'package:dungeon_master_tool/presentation/screens/battle_map/battle_map_notifier.dart';
import 'package:dungeon_master_tool/presentation/l10n/app_localizations.dart';
import 'package:dungeon_master_tool/presentation/screens/session/session_screen.dart';
import 'package:dungeon_master_tool/presentation/theme/palettes.dart';
import 'package:dungeon_master_tool/presentation/widgets/battle_map/battle_map_controls.dart';
import 'package:dungeon_master_tool/presentation/widgets/battle_map/battle_map_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The session tab on a phone, with Android's 48 px tap targets — a desktop
/// run never shows the overlap this guards against.
void main() {
  AppPaths.dataRoot = '/tmp/session_phone_test';
  AppPaths.worldsDir = '/tmp/session_phone_test/worlds';
  AppPaths.cacheDir = '/tmp/session_phone_test/cache';
  // Set to a folder to keep screenshots.
  final shots = Platform.environment['SHOTS'];

  Future<void> loadFonts() async {
    final dir = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    for (final (family, file) in [
      ('Roboto', 'Roboto-Regular.ttf'),
      ('MaterialIcons', 'MaterialIcons-Regular.otf'),
    ]) {
      final bytes = File('$dir/$file').readAsBytesSync();
      await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
  }

  for (final (width, locale) in [(393.0, 'en'), (360.0, 'en'), (360.0, 'tr')]) {
    testWidgets('phone ${width.round()} $locale: bars fit and nothing overlaps',
        (t) async {
      // Real letters: the test font's square ones are wider than a phone's.
      await t.runAsync(loadFonts);
      t.view.physicalSize = Size(width * 2, 760 * 2);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      final c = ProviderContainer(overrides: [
        combatProvider.overrideWith((_) => CombatNotifier(
              () => {},
              () => generateDefaultDnd5eSchema(),
              () => [],
              () => {'world_id': 'w'},
              AppEventBus(),
              (_) async {},
              (_) async {},
              () => true,
            )),
      ]);
      final boundary = GlobalKey();
      final base = buildThemeData(Platform.environment['THEME'] ?? 'dark');
      // Button styles name no font, so tests draw boxes; name one.
      ButtonStyle named(ButtonStyle? style) => (style ?? const ButtonStyle())
          .copyWith(textStyle: const WidgetStatePropertyAll(
              TextStyle(fontSize: 13, fontFamily: 'Roboto')));
      await t.pumpWidget(RepaintBoundary(
        key: boundary,
        child: UncontrolledProviderScope(
          container: c,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            locale: Locale(locale),
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            theme: base.copyWith(
              textButtonTheme:
                  TextButtonThemeData(style: named(base.textButtonTheme.style)),
              textTheme: base.textTheme.apply(fontFamily: 'Roboto'),
              filledButtonTheme:
                  FilledButtonThemeData(style: named(base.filledButtonTheme.style)),
              outlinedButtonTheme: OutlinedButtonThemeData(
                  style: named(base.outlinedButtonTheme.style)),
            ),
            home: const Scaffold(body: SessionScreen()),
          ),
        ),
      ));
      await t.pumpAndSettle();

      Future<void> shot(String name) async {
        if (shots == null) return;
        await t.runAsync(() async {
          final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await render.toImage(pixelRatio: 2);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$shots/${name}_${width.round()}.png').writeAsBytesSync(png!.buffer.asUint8List());
        });
      }

      await shot('session');

      Rect combatBar() => t.getRect(find.ancestor(
          of: find.byIcon(Icons.skip_next), matching: find.byType(BattleMapFloating)));
      // Every combat button is reachable without scrolling sideways.
      expect(t.getRect(find.byType(BattleMapCastButton)).right,
          lessThanOrEqualTo(combatBar().right));
      expect(combatBar().right, lessThanOrEqualTo(width));
      // The combat bar clears the map's own bar.
      expect(combatBar().bottom,
          lessThanOrEqualTo(t.getRect(find.byType(BattleMapBar)).top));

      if (locale != 'en') {
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 3));
        c.dispose();
        return;
      }

      // The event log starts hidden on a phone and opens above the bar.
      expect(find.byType(TextField), findsNothing);
      await t.tap(find.byIcon(Icons.speaker_notes_off));
      await t.pumpAndSettle();
      await shot('session_log');
      expect(t.getRect(find.byType(TextField)).bottom,
          lessThanOrEqualTo(combatBar().top));

      // An empty map says how to open one.
      expect(find.text('Load battle map'), findsOneWidget);
      // It offers the three ways to a map, from a sheet.
      await t.tap(find.text('Load battle map'));
      await t.pumpAndSettle();
      await shot('load_sheet');
      expect(find.text('From device'), findsOneWidget);
      expect(find.text('From location battlemaps'), findsOneWidget);
      expect(find.text('Free map'), findsOneWidget);
      await t.tapAt(const Offset(20, 20));
      await t.pumpAndSettle();

      // Maps and images open from one button, as a sheet.
      await t.tap(find.descendant(
          of: find.byType(BattleMapBar), matching: find.text('Map')));
      await t.pumpAndSettle();
      await shot('map_sheet');
      expect(find.text('Open Map Image'), findsOneWidget);
      expect(find.text('Map images'), findsOneWidget);
      await t.tapAt(const Offset(20, 20));
      await t.pumpAndSettle();
      expect(find.text('Open Map Image'), findsNothing);
      await t.tap(find.text('More'));
      await t.pumpAndSettle();
      await shot('more_sheet');
      await t.tapAt(const Offset(20, 20));
      await t.pumpAndSettle();

      // A free map fills the canvas with the chosen colour.
      await t.tap(find.text('Load battle map'));
      await t.pumpAndSettle();
      await t.tap(find.text('Free map'));
      // Drawing and writing the picture is real work, one step at a time.
      Future<void> settle() async {
        for (var i = 0; i < 10; i++) {
          await t.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 100)));
          await t.pump();
        }
        await t.pumpAndSettle();
      }

      for (var i = 0; i < 4; i++) {
        if (c.read(combatProvider).activeEncounter!.mapPath != null) break;
        await settle();
      }
      await settle();
      await shot('free_map');
      final map = c.read(battleMapProvider(
          c.read(combatProvider).activeEncounter!.id));
      expect(map.backgroundImage?.width, 2048);
      expect(map.gridVisible, isTrue);
      expect(c.read(combatProvider).activeEncounter!.mapPath, contains('free_map_'));
      expect(find.text('Load battle map'), findsNothing);

      // The combat menu saves the battle and closes the map.
      Future<void> menu(String item) async {
        await t.tap(find.byIcon(Icons.more_vert));
        await t.pumpAndSettle();
        await shot('combat_menu');
        await t.tap(find.text(item));
        await settle();
      }

      // Closing an unsaved battle asks first; Cancel keeps it.
      await menu('Close battle map');
      await shot('close_unsaved');
      expect(find.text('Close without saving'), findsOneWidget);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(c.read(combatProvider).activeEncounter!.mapPath, isNotNull);

      await menu('Save battle');
      await t.enterText(find.byType(TextField).last, 'Two dark ships');
      await shot('save_dialog');
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(c.read(combatProvider).savedBattles.single.name, 'Two dark ships');
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();

      // Saved, so it closes without a question, back to the list.
      await menu('Close battle map');
      expect(find.text('Close without saving'), findsNothing);
      expect(c.read(combatProvider).activeEncounter!.mapPath, isNull);
      await settle();
      await shot('list');
      await t.tap(find.text('Two dark ships'));
      await settle();
      await settle();
      final loaded = c.read(combatProvider).activeEncounter!;
      expect(loaded.name, 'Two dark ships');
      expect(loaded.mapPath, contains('free_map_'));
      await shot('loaded');

      // A battle that was only looked at is still the saved one.
      await menu('Close battle map');
      expect(find.text('Close without saving'), findsNothing);

      // Deleting asks, then the list is empty again.
      await t.tap(find.byIcon(Icons.delete_outline));
      await t.pumpAndSettle();
      await shot('delete_dialog');
      await t.tap(find.text('Delete'));
      await t.pumpAndSettle();
      expect(c.read(combatProvider).savedBattles, isEmpty);

      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 3));
      c.dispose();
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  }
}
