import 'dart:convert';

import 'package:dungeon_master_tool/application/providers/combat_provider.dart';
import 'package:dungeon_master_tool/application/services/event_bus.dart';
import 'package:dungeon_master_tool/domain/entities/character.dart';
import 'package:dungeon_master_tool/domain/entities/entity.dart';
import 'package:dungeon_master_tool/domain/entities/schema/default_dnd5e_schema.dart';
import 'package:dungeon_master_tool/domain/entities/session.dart';
import 'package:flutter_test/flutter_test.dart';

CombatNotifier _notifier(
  Map<String, dynamic> data, {
  List<Character> characters = const [],
}) => CombatNotifier(
  () => <String, Entity>{},
  () => generateDefaultDnd5eSchema(),
  () => characters,
  () => data,
  AppEventBus(),
  (_) async {},
  (_) async {},
  () => true,
);

// ignore: invalid_use_of_protected_member
CombatState _state(CombatNotifier n) => n.state;

/// One encounter with a map, a grid, fog, a hidden token and one goblin.
String _setUpBattle(CombatNotifier n) {
  n.createEncounter('Ships');
  n.addDirectRow('Goblin', stats: {'hp': '7', 'max_hp': '7'});
  final enc = _state(n).activeEncounter!;
  final goblin = enc.combatants.single.id;
  n.saveMapData(
    encounterId: enc.id,
    mapPath: '/maps/ships.png',
    tokenPositions: {
      goblin: {'x': 120.0, 'y': 80.0},
    },
    tokenSizeMultipliers: {goblin: 2},
    hiddenTokenIds: [goblin],
  );
  n.saveFogAndAnnotation(encounterId: enc.id, fogData: 'Zm9n');
  n.updateGridSettings(
    encounterId: enc.id,
    gridSize: 70,
    gridVisible: true,
    gridSnap: true,
    feetPerCell: 5,
  );
  return enc.id;
}

void main() {
  test('a saved battle comes back as it was, as its own encounter', () {
    final data = <String, dynamic>{};
    final n = _notifier(data);
    final id = _setUpBattle(n);
    n.saveBattle(id, 'Two dark ships');

    // The table moves on after saving.
    n.modifyHp(_state(n).activeEncounter!.combatants.single.id, -5);
    n.saveFogAndAnnotation(encounterId: id, fogData: 'bmV3');

    n.loadBattle(_state(n).savedBattles.single.id);

    final loaded = _state(n).activeEncounter!;
    expect(_state(n).encounters, hasLength(2), reason: 'nothing overwritten');
    expect(loaded.id, isNot(id));
    expect(loaded.name, 'Two dark ships');
    expect(loaded.mapPath, '/maps/ships.png');
    expect(loaded.fogData, 'Zm9n');
    expect(loaded.gridSize, 70);
    expect(loaded.gridVisible, isTrue);
    final c = loaded.combatants.single;
    expect(c.hp, 7);
    expect(loaded.tokenPositions[c.id], {'x': 120.0, 'y': 80.0});
    expect(loaded.tokenSizeMultipliers[c.id], 2);
    expect(loaded.hiddenTokenIds, [c.id]);
    // The encounter it was saved from keeps its later changes.
    final original = _state(n).encounters.firstWhere((e) => e.id == id);
    expect(original.combatants.single.id, isNot(c.id));
    expect(original.fogData, 'bmV3');
  });

  test('a blank encounter is replaced, and a second load is numbered', () {
    final n = _notifier({});
    final id = _setUpBattle(n);
    n.saveBattle(id, 'Ambush');
    n.createEncounter('Encounter 2');
    final battle = _state(n).savedBattles.single.id;

    n.loadBattle(battle);
    expect(_state(n).encounters.map((e) => e.name), ['Ships', 'Ambush']);
    n.loadBattle(battle);
    expect(
      _state(n).encounters.map((e) => e.name),
      ['Ships', 'Ambush', 'Ambush (2)'],
    );
  });

  test('saved battles survive a reopen; same name replaces', () {
    final data = <String, dynamic>{};
    final n = _notifier(data);
    final id = _setUpBattle(n);
    n.saveBattle(id, 'Ambush');
    n.saveBattle(id, 'ambush');
    n.saveBattle(id, 'Docks');
    expect(_state(n).savedBattles.map((b) => b.name), ['Docks', 'ambush']);
    n.deleteBattle(_state(n).savedBattles.first.id);

    final stored = jsonDecode(jsonEncode(data)) as Map<String, dynamic>;
    final reopened = _notifier(stored);
    expect(_state(reopened).savedBattles.single.name, 'ambush');
    expect(
      _state(reopened).savedBattles.single.encounter.combatants.single.name,
      'Goblin',
    );
  });

  test('closing clears the table; only unsaved changes count', () {
    final n = _notifier({});
    final id = _setUpBattle(n);
    expect(n.isBattleSaved(id), isFalse);
    n.saveBattle(id, 'Ambush');
    expect(n.isBattleSaved(id), isTrue);

    n.closeBattle(id);
    final blank = _state(n).activeEncounter!;
    expect(_state(n).encounters, hasLength(1));
    expect(blank.mapPath, isNull);
    expect(blank.combatants, isEmpty);

    n.loadBattle(_state(n).savedBattles.single.id);
    final loaded = _state(n).activeEncounter!;
    expect(n.isBattleSaved(loaded.id), isTrue, reason: 'nothing changed');
    n.modifyHp(loaded.combatants.single.id, -1);
    expect(n.isBattleSaved(loaded.id), isFalse);
  });

  test('undo does not take a saved battle back', () {
    final n = _notifier({});
    final id = _setUpBattle(n);
    n.createEncounter('Other');
    n.saveBattle(id, 'Ambush');
    n.undo();
    expect(_state(n).savedBattles, hasLength(1));
  });

  test("a player's HP follows the character card, not the saved battle", () {
    const hero = Entity(
      id: 'hero',
      name: 'Hero',
      categorySlug: 'player-character',
      fields: {'hp': 30, 'max_hp': 30, 'ac': 15},
    );
    Character sheet(int hp) => Character(
      id: 'c1',
      templateId: 't',
      templateName: 't',
      entity: hero.copyWith(fields: {...hero.fields, 'hp': hp}),
      createdAt: '',
      updatedAt: '',
    );
    final characters = [sheet(30)];
    final n = _notifier({}, characters: characters);
    n.createEncounter('Road');
    n.addCombatantForCharacter(characters.single);
    n.saveBattle(_state(n).activeEncounter!.id, 'Road');

    characters[0] = sheet(11);
    n.loadBattle(_state(n).savedBattles.single.id);

    final Combatant c = _state(n).activeEncounter!.combatants.single;
    expect((c.hp, c.maxHp, c.stats['hp']), (11, 30, '11'));
  });
}
