import 'package:dungeon_master_tool/application/providers/combat_provider.dart';
import 'package:dungeon_master_tool/application/services/event_bus.dart';
import 'package:dungeon_master_tool/core/config/app_paths.dart';
import 'package:dungeon_master_tool/domain/entities/schema/default_dnd5e_schema.dart';
import 'package:dungeon_master_tool/presentation/l10n/app_localizations.dart';
import 'package:dungeon_master_tool/presentation/screens/session/session_screen.dart';
import 'package:dungeon_master_tool/presentation/theme/palettes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// A dialog's text controllers must outlive its closing animation.
void main() {
  AppPaths.dataRoot = '/tmp/quick_add_test';
  AppPaths.worldsDir = '/tmp/quick_add_test/worlds';
  AppPaths.cacheDir = '/tmp/quick_add_test/cache';

  testWidgets('Quick Add closes cleanly, by Add and by Cancel', (t) async {
    t.view.physicalSize = const Size(1600, 900);
    t.view.devicePixelRatio = 1;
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
    await t.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        theme: buildThemeData('dark'),
        home: const Scaffold(body: SessionScreen()),
      ),
    ));
    await t.pumpAndSettle();

    for (final close in ['Add', 'Cancel']) {
      await t.tap(find.text('Add').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Quick Add'));
      await t.pumpAndSettle(const Duration(milliseconds: 300));
      await t.enterText(
          find.descendant(
              of: find.byType(AlertDialog), matching: find.byType(TextField))
              .first,
          'Goblin');
      await t.pump();
      await t.tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.text(close)));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: 'closed by $close');
    }
    expect(
        c.read(combatProvider).activeEncounter!.combatants.single.name,
        'Goblin');

    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
    c.dispose();
  });
}
