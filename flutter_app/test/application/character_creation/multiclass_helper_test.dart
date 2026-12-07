import 'package:dungeon_master_tool/application/character_creation/multiclass_helper.dart';
import 'package:dungeon_master_tool/application/services/builtin_srd_entities.dart';
import 'package:dungeon_master_tool/domain/entities/entity.dart';
import 'package:flutter_test/flutter_test.dart';

Entity _classEntity({
  required String id,
  required String name,
  required List<String> prereqAbilities,
  int minScore = 13,
  bool anyOf = false,
  String? casterKind,
}) =>
    Entity(
      id: id,
      name: name,
      categorySlug: 'class',
      fields: {
        'caster_kind': ?casterKind,
        'multiclass_prereq_ability_refs': [
          for (final a in prereqAbilities) {'slug': 'ability', 'name': a},
        ],
        'multiclass_prereq_min_score': minScore,
        if (anyOf) 'multiclass_prereq_any_of': true,
      },
    );

void main() {
  group('checkMulticlassPrereq', () {
    test('single-ability AND prereq passes when score ≥ min', () {
      final fighter = _classEntity(
        id: 'class-barbarian',
        name: 'Barbarian',
        prereqAbilities: ['Strength'],
      );
      final res = checkMulticlassPrereq(
        classEntity: fighter,
        entities: const {},
        abilityScores: {'STR': 14},
      );
      expect(res.met, isTrue);
    });

    test('single-ability AND prereq fails when score < min', () {
      final wiz = _classEntity(
        id: 'class-wizard',
        name: 'Wizard',
        prereqAbilities: ['Intelligence'],
      );
      final res = checkMulticlassPrereq(
        classEntity: wiz,
        entities: const {},
        abilityScores: {'INT': 12},
      );
      expect(res.met, isFalse);
      expect(res.reason, contains('Intelligence'));
      expect(res.reason, contains('13'));
    });

    test('multi-ability AND prereq needs all of them', () {
      final pal = _classEntity(
        id: 'class-paladin',
        name: 'Paladin',
        prereqAbilities: ['Strength', 'Charisma'],
      );
      final ok = checkMulticlassPrereq(
        classEntity: pal,
        entities: const {},
        abilityScores: {'STR': 14, 'CHA': 13},
      );
      expect(ok.met, isTrue);

      final partial = checkMulticlassPrereq(
        classEntity: pal,
        entities: const {},
        abilityScores: {'STR': 14, 'CHA': 12},
      );
      expect(partial.met, isFalse);
      expect(partial.reason, contains('Charisma'));
    });

    test('any_of prereq passes when one ability meets min', () {
      final fighter = _classEntity(
        id: 'class-fighter',
        name: 'Fighter',
        prereqAbilities: ['Strength', 'Dexterity'],
        anyOf: true,
      );
      final res = checkMulticlassPrereq(
        classEntity: fighter,
        entities: const {},
        abilityScores: {'STR': 9, 'DEX': 14},
      );
      expect(res.met, isTrue);
    });

    test('SRD Fighter takes Strength or Dexterity (RAPOR-5 #12)', () {
      final srd = buildBuiltinSrdEntities();
      final fighter = srd.values.firstWhere(
          (e) => e.categorySlug == 'class' && e.name == 'Fighter');
      bool met(Map<String, int> scores) => checkMulticlassPrereq(
              classEntity: fighter, entities: srd, abilityScores: scores)
          .met;
      expect(met({'STR': 8, 'DEX': 16}), isTrue);
      expect(met({'STR': 12, 'DEX': 12}), isFalse);
    });

    test('class with no multiclass refs is allowed unconditionally', () {
      const cls = Entity(
        id: 'class-x',
        name: 'X',
        categorySlug: 'class',
        fields: {},
      );
      final res = checkMulticlassPrereq(
        classEntity: cls,
        entities: const {},
        abilityScores: const {},
      );
      expect(res.met, isTrue);
    });
  });

  group('totalCharacterLevel', () {
    test('sums every class level', () {
      expect(totalCharacterLevel(const {'a': 3, 'b': 2}), 5);
    });
    test('zero on empty', () {
      expect(totalCharacterLevel(const {}), 0);
    });
  });

  group('combinedCasterLevel', () {
    final wizard = _classEntity(
      id: 'class-wizard',
      name: 'Wizard',
      prereqAbilities: const [],
      casterKind: 'full',
    );
    final paladin = _classEntity(
      id: 'class-paladin',
      name: 'Paladin',
      prereqAbilities: const [],
      casterKind: 'half',
    );
    final ek = _classEntity(
      id: 'class-eldritch-knight',
      name: 'Eldritch Knight',
      prereqAbilities: const [],
      casterKind: 'third',
    );
    final fighter = _classEntity(
      id: 'class-fighter',
      name: 'Fighter',
      prereqAbilities: const [],
      casterKind: 'none',
    );
    final entities = {
      wizard.id: wizard,
      paladin.id: paladin,
      ek.id: ek,
      fighter.id: fighter,
    };

    test('single full caster = full level', () {
      expect(
        combinedCasterLevel(
          classLevels: {wizard.id: 5},
          entities: entities,
        ),
        5,
      );
    });

    // SRD 5.2.1 Multiclassing: "Half your levels (round up) in the Paladin
    // and Ranger classes" (RAPOR-5 #11).
    test('half caster contributes half its level, rounded up', () {
      expect(
        combinedCasterLevel(
          classLevels: {paladin.id: 1},
          entities: entities,
        ),
        1,
      );
      expect(
        combinedCasterLevel(
          classLevels: {paladin.id: 5},
          entities: entities,
        ),
        3,
      );
    });

    test('third caster contributes floor(level/3), nothing below L3', () {
      expect(
        combinedCasterLevel(
          classLevels: {ek.id: 2},
          entities: entities,
        ),
        0,
      );
      expect(
        combinedCasterLevel(
          classLevels: {ek.id: 6},
          entities: entities,
        ),
        2,
      );
    });

    test('non-caster contributes 0', () {
      expect(
        combinedCasterLevel(
          classLevels: {fighter.id: 5},
          entities: entities,
        ),
        0,
      );
    });

    test('multi-class sums each contribution', () {
      // Wizard 3 (full=3) + Paladin 4 (half=2) + Fighter 5 (0) = 5
      expect(
        combinedCasterLevel(
          classLevels: {
            wizard.id: 3,
            paladin.id: 4,
            fighter.id: 5,
          },
          entities: entities,
        ),
        5,
      );
    });
  });

  // RAPOR-5 #1: level-up wrote only the levelled class's table, so a Wizard
  // taking Warlock lost its slots, and the pact slots vanished once a second
  // full caster joined.
  group('characterSpellSlots', () {
    Entity cls(String id, String kind) => _classEntity(
        id: id, name: id, prereqAbilities: const [], casterKind: kind);
    final entities = {
      for (final e in [
        cls('wizard', 'Full'),
        cls('cleric', 'Full'),
        cls('warlock', 'Pact'),
        cls('fighter', 'None'),
      ])
        e.id: e,
    };
    Map<int, int> slots(Map<String, int> levels) =>
        characterSpellSlots(classLevels: levels, entities: entities);

    test('a single caster keeps its own table; a non-caster has none', () {
      expect(slots({'wizard': 5}), {1: 4, 2: 3, 3: 2});
      // The "before" of Wizard 5 → Cleric 1: not empty, so spent slots stay
      // spent.
      expect(slots({'wizard': 5, 'cleric': 0}), {1: 4, 2: 3, 3: 2});
      expect(slots({'fighter': 5}), isEmpty);
    });

    test('pact slots are added to the other slots, level by level', () {
      // Wizard 5 (4/3/2) + Warlock 1 (one 1st-level pact slot).
      expect(slots({'wizard': 5, 'warlock': 1}), {1: 5, 2: 3, 3: 2});
      // Wizard 1 + Cleric 1 = caster level 2 (three 1st) + Warlock 3 (two 2nd).
      expect(slots({'warlock': 3, 'wizard': 1, 'cleric': 1}), {1: 3, 2: 2});
    });

    test('pactSpellSlots keeps only the Warlock part (RAPOR-5 #2)', () {
      Map<int, int> pact(Map<String, int> l) =>
          pactSpellSlots(classLevels: l, entities: entities);
      expect(pact({'warlock': 3, 'wizard': 1, 'cleric': 1}), {2: 2});
      expect(pact({'wizard': 5}), isEmpty);
      expect(pact({'warlock': 0}), isEmpty);
    });

    test('restedSpellSlots: long rest fills all, short rest only pact', () {
      const max = {1: 4, 2: 5, 3: 2};
      const rem = {1: 0, 2: 1};
      expect(restedSpellSlots(max, rem), max);
      expect(restedSpellSlots(max, null), max);
      // Two 2nd-level pact slots back, 1st stays spent, 3rd was never spent.
      expect(restedSpellSlots(max, rem, pact: {2: 2}), {1: 0, 2: 3, 3: 2});
      expect(restedSpellSlots(max, {2: 4}, pact: {2: 2}), {1: 4, 2: 5, 3: 2});
    });
  });
}
