import 'package:uuid/uuid.dart';

import '../dnd5e_constants.dart';
import '../entity_category_schema.dart';
import '../field_group.dart';
import '../field_schema.dart';
import 'groups.dart';

const _uuid = Uuid();

/// Tier-1 content category slugs, in canonical order.
/// Shape-only — row content (classes, spells, monsters, …) ships via
/// the `srd_core.dnd5e-pkg.json` content pack per design §6.
const tier1Slugs = <String>[
  'class',
  'subclass',
  'species',
  'subspecies',
  'background',
  'feat',
  'spell',
  'weapon',
  'armor',
  'tool',
  'adventuring-gear',
  'ammunition',
  'pack',
  'mount',
  'vehicle',
  'trinket',
  'magic-item',
  'trait',
  'creature-action',
  'monster',
  'animal',
  'starter-bundle',
];

/// Dünya online'a alındığında oyunculara **otomatik gitmeyen** Tier-1
/// kategorileri. Canavar ve loot DM'in elinde kalır — oyuncunun karakterini
/// yaratmak için bunlara ihtiyacı yok. Aynı set yeni kart yaratma
/// diyaloğunun "Share with players" varsayılanını da kapatır.
const seedExcludedSlugs = <String>{
  'monster',
  'animal',
  'creature-action',
  'magic-item',
};

/// Equipment slugs an NPC / monster may carry. Used as the allowed-types
/// list for `equipment_refs` relations.
const equipmentSlugs = <String>[
  'weapon',
  'armor',
  'tool',
  'adventuring-gear',
  'ammunition',
  'pack',
  'mount',
  'vehicle',
  'trinket',
  'magic-item',
];

/// Build every Tier-1 content category.
/// [startOrderIndex] continues the global orderIndex across Tier-0+Tier-1.
List<EntityCategorySchema> buildTier1Content({
  required String schemaId,
  required String now,
  required int startOrderIndex,
}) {
  var i = startOrderIndex;
  return [
    _classCategory(schemaId, now, i++),
    _subclassCategory(schemaId, now, i++),
    _speciesCategory(schemaId, now, i++),
    _subspeciesCategory(schemaId, now, i++),
    _backgroundCategory(schemaId, now, i++),
    _featCategory(schemaId, now, i++),
    _spellCategory(schemaId, now, i++),
    _weaponCategory(schemaId, now, i++),
    _armorCategory(schemaId, now, i++),
    _toolCategory(schemaId, now, i++),
    _adventuringGearCategory(schemaId, now, i++),
    _ammunitionCategory(schemaId, now, i++),
    _packCategory(schemaId, now, i++),
    _mountCategory(schemaId, now, i++),
    _vehicleCategory(schemaId, now, i++),
    _trinketCategory(schemaId, now, i++),
    _magicItemCategory(schemaId, now, i++),
    _traitCategory(schemaId, now, i++),
    _creatureActionCategory(schemaId, now, i++),
    _monsterCategory(schemaId, now, i++),
    _animalCategory(schemaId, now, i++),
    _starterBundleCategory(schemaId, now, i++),
  ];
}

// ---------------------------------------------------------------------------
// PR-2 (2026-04-29): alignment, weapon-category, armor-category, tool-category,
// feat-category, casting-time-unit, casting-component, area-shape promoted to
// Tier-0 lookups; consumers reference them via relation fields.
// ---------------------------------------------------------------------------
// Field helpers
// ---------------------------------------------------------------------------

class _FB {
  final String categoryId;
  final String now;
  int idx = 0;
  final List<FieldSchema> out = [];
  _FB(this.categoryId, this.now);

  FieldSchema _base({
    required String key,
    required String label,
    required FieldType type,
    bool required_ = false,
    String groupId = grpIdentity,
    int gridSpan = 1,
    bool isList = false,
    FieldValidation validation = const FieldValidation(),
    String? helpText,
    dynamic defaultValue,
    List<Map<String, String>> subFields = const [],
  }) {
    final f = FieldSchema(
      fieldId: _uuid.v4(),
      categoryId: categoryId,
      fieldKey: key,
      label: label,
      fieldType: type,
      isRequired: required_,
      isBuiltin: true,
      groupId: groupId,
      gridColumnSpan: gridSpan,
      isList: isList,
      validation: validation,
      helpText: helpText ?? '',
      defaultValue: defaultValue,
      subFields: subFields,
      orderIndex: idx++,
      createdAt: now,
      updatedAt: now,
    );
    out.add(f);
    return f;
  }

  void text(String k, String l, {bool required_ = false, String g = grpIdentity, int span = 1, String? help}) =>
      _base(key: k, label: l, type: FieldType.text, required_: required_, groupId: g, gridSpan: span, helpText: help);

  void textarea(String k, String l, {String g = grpIdentity, int span = 2}) =>
      _base(key: k, label: l, type: FieldType.textarea, groupId: g, gridSpan: span);

  void markdown(String k, String l, {String g = grpRules, int span = 2, bool required_ = false}) =>
      _base(key: k, label: l, type: FieldType.markdown, groupId: g, gridSpan: span, required_: required_);

  void integer(String k, String l,
      {bool required_ = false, int? min, int? max, String g = grpIdentity, String? help, dynamic defaultValue}) =>
      _base(
        key: k,
        label: l,
        type: FieldType.integer,
        required_: required_,
        groupId: g,
        helpText: help,
        defaultValue: defaultValue,
        validation: FieldValidation(
          minValue: min?.toDouble(),
          maxValue: max?.toDouble(),
        ),
      );

  void floatF(String k, String l,
      {bool required_ = false, double? min, double? max, String g = grpIdentity, String? help}) =>
      _base(
        key: k,
        label: l,
        type: FieldType.float_,
        required_: required_,
        groupId: g,
        helpText: help,
        validation: FieldValidation(minValue: min, maxValue: max),
      );

  void boolean(String k, String l, {String g = grpIdentity, bool required_ = false, String? help, bool? defaultValue}) =>
      _base(key: k, label: l, type: FieldType.boolean_, groupId: g, required_: required_, helpText: help, defaultValue: defaultValue);

  void enum_(String k, String l, List<String> vals,
          {bool required_ = false, bool isList = false, String g = grpIdentity}) =>
      _base(
        key: k,
        label: l,
        type: FieldType.enum_,
        required_: required_,
        isList: isList,
        groupId: g,
        validation: FieldValidation(allowedValues: vals),
      );

  void relation(String k, String l, List<String> allowed,
      {bool isList = false, bool required_ = false, String g = grpIdentity}) =>
      _base(
        key: k,
        label: l,
        type: FieldType.relation,
        isList: isList,
        required_: required_,
        groupId: g,
        validation: FieldValidation(allowedTypes: allowed),
      );

  void dice(String k, String l, {bool required_ = false, String g = grpIdentity}) =>
      _base(key: k, label: l, type: FieldType.dice, required_: required_, groupId: g);

  void levelTable(String k, String l, {String g = grpProgression}) =>
      _base(key: k, label: l, type: FieldType.levelTable, groupId: g, gridSpan: 2);

  void levelTextTable(String k, String l, {String g = grpProgression}) =>
      _base(key: k, label: l, type: FieldType.levelTextTable, groupId: g, gridSpan: 2);

  void spellSlotProgression(String k, String l, {String g = grpSpellcasting}) =>
      _base(key: k, label: l, type: FieldType.spellSlotProgression, groupId: g, gridSpan: 2);

  void subspeciesOptions(String k, String l, {String g = grpRules}) =>
      _base(key: k, label: l, type: FieldType.subspeciesOptions, groupId: g, gridSpan: 2);

  void crCalculator(String k, String l, {String g = grpMeta}) =>
      _base(key: k, label: l, type: FieldType.crCalculator, groupId: g, gridSpan: 2);

  void classFeatures(String k, String l, {String g = grpFeatures}) =>
      _base(
        key: k,
        label: l,
        type: FieldType.classFeatures,
        groupId: g,
        gridSpan: 2,
        defaultValue: const <Map<String, dynamic>>[],
      );

  void spellEffectList(String k, String l, {String g = grpRules}) =>
      _base(
        key: k,
        label: l,
        type: FieldType.spellEffectList,
        groupId: g,
        gridSpan: 2,
        defaultValue: const <Map<String, dynamic>>[],
      );

  void rangedSenseList(String k, String l, {String g = grpSensesLanguages}) =>
      _base(
        key: k,
        label: l,
        type: FieldType.rangedSenseList,
        groupId: g,
        gridSpan: 2,
        defaultValue: const <Map<String, dynamic>>[],
      );

  void equipmentChoiceGroups(String k, String l, {String g = grpProgression}) =>
      _base(
        key: k,
        label: l,
        type: FieldType.equipmentChoiceGroups,
        groupId: g,
        gridSpan: 2,
        defaultValue: const <Map<String, dynamic>>[],
      );

  void resourcePoolGrants(String k, String l, {String g = grpGrantsResources}) =>
      _base(
        key: k,
        label: l,
        type: FieldType.resourcePoolGrants,
        groupId: g,
        gridSpan: 2,
        defaultValue: const <Map<String, dynamic>>[],
      );

  void playerChoices(String k, String l, {String g = grpGrantsResources}) =>
      _base(
        key: k,
        label: l,
        type: FieldType.playerChoices,
        groupId: g,
        gridSpan: 2,
        defaultValue: const <Map<String, dynamic>>[],
      );

  void spellsAtLevel(String k, String l, {String g = grpGrantsProficiency}) =>
      _base(
        key: k,
        label: l,
        type: FieldType.spellsAtLevel,
        groupId: g,
        gridSpan: 2,
        defaultValue: const <Map<String, dynamic>>[],
      );

  /// The shared "what does this card grant?" block.
  ///
  /// Every part is a plainly-named field a DM can read without knowing any
  /// DSL — `hp_bonus_per_level: 2` instead of
  /// `{kind: hp_bonus_per_level, value: 2}`. [CharacterResolver.applyGrantsFrom]
  /// is the single reader for all of them.
  ///
  /// The flags exist so a category only gains the parts it does not already
  /// express in its own typed fields: a Class already has
  /// `saving_throw_refs` / `armor_training_refs` / `caster_kind`, so handing it
  /// a second way to grant proficiencies would recreate exactly the ambiguity
  /// this block removes. Class features live on class-feature Feat cards,
  /// which is where the block does belong — the Class card only names which
  /// of them arrive at which level, on its `features` rows.
  void grantBlock({
    bool proficiencies = true,
    bool spells = true,
    bool languages = true,
    bool defense = true,
    bool senses = true,
    bool speeds = true,
    bool actions = true,
    bool traits = true,
    bool numeric = true,
    bool unarmoredAc = true,
    bool resources = true,
    bool state = true,
    bool notes = true,
  }) {
    // ── Condition gate ─────────────────────────────────────────────────────
    // When set, every grant on this card is conditional: the resolver routes
    // them to `EffectiveCharacter.conditionalGrants` (rendered as "while
    // raging" chips) instead of the unconditional totals.
    if (state) {
      relation('active_while_state_ref', 'Only While State Active',
          const ['character-state'],
          g: grpGrantsProficiency);
    }

    // ── Proficiencies, languages, spells ───────────────────────────────────
    if (proficiencies) {
      relation('granted_skill_proficiencies', 'Skill Proficiencies',
          const ['skill'],
          isList: true, g: grpGrantsProficiency);
      relation('granted_tool_proficiencies', 'Tool Proficiencies',
          const ['tool'],
          isList: true, g: grpGrantsProficiency);
      relation('granted_save_proficiencies', 'Saving Throw Proficiencies',
          const ['ability'],
          isList: true, g: grpGrantsProficiency);
      relation('granted_weapon_proficiencies', 'Weapon Proficiencies',
          const ['weapon-category', 'weapon'],
          isList: true, g: grpGrantsProficiency);
      relation('granted_armor_proficiencies', 'Armor Proficiencies',
          const ['armor-category'],
          isList: true, g: grpGrantsProficiency);
      relation('granted_expertise_skills', 'Expertise Skills', const ['skill'],
          isList: true, g: grpGrantsProficiency);
    }
    if (languages) {
      relation('granted_languages', 'Languages', const ['language'],
          isList: true, g: grpGrantsProficiency);
    }
    if (spells) {
      relation('granted_spell_refs', 'Spells', const ['spell'],
          isList: true, g: grpGrantsProficiency);
      relation('granted_cantrip_refs', 'Cantrips', const ['spell'],
          isList: true, g: grpGrantsProficiency);
      relation('always_prepared_spell_refs', 'Always-Prepared Spells',
          const ['spell'],
          isList: true, g: grpGrantsProficiency);
      // The level-gated sibling of `granted_spell_refs`: one row per spell
      // that unlocks at a character level (Drow's Faerie Fire at 3). Kept a
      // separate field rather than an option on the flat list so the flat
      // list stays a plain "you know these" picker.
      spellsAtLevel('granted_spells_at_level', 'Spells by Level');
    }

    // ── Numeric bonuses ────────────────────────────────────────────────────
    if (numeric) {
      statBlock('ability_bonuses', 'Ability Score Bonuses',
          g: grpGrantsNumeric,
          defaultValue: const {
            'STR': 0, 'DEX': 0, 'CON': 0, 'INT': 0, 'WIS': 0, 'CHA': 0, //
          });
      integer('ability_bonus_cap', 'Ability Score Cap',
          min: 20, max: 30, g: grpGrantsNumeric,
          help: 'Cap for the bonuses above. Leave empty for the default 20 '
              '(Primal Champion raises it to 25).');
      integer('ac_bonus', 'AC Bonus', min: -10, max: 10, g: grpGrantsNumeric);
      integer('speed_bonus_ft', 'Walking Speed Bonus (ft)',
          min: -60, max: 60, g: grpGrantsNumeric);
      integer('initiative_bonus', 'Initiative Bonus',
          min: -10, max: 20, g: grpGrantsNumeric);
      integer('hp_bonus_flat', 'Max HP Bonus (flat)',
          min: -50, max: 100, g: grpGrantsNumeric);
      integer('hp_bonus_per_level', 'Max HP Bonus per Level',
          min: -5, max: 10, g: grpGrantsNumeric);
      integer('extra_attack_count', 'Attacks per Attack Action',
          min: 1, max: 8, g: grpGrantsNumeric,
          help: 'Total attacks, not extra ones. Leave empty for the default 1.');
      levelTable('extra_attack_count_by_level', 'Attacks by Level',
          g: grpGrantsNumeric);
      integer('crit_threshold', 'Critical Hit Threshold',
          min: 2, max: 20, g: grpGrantsNumeric,
          help: '19 = crits on 19-20. Leave empty for the default 20.');
      integer('weapon_mastery_count', 'Weapon Mastery Slots',
          min: 0, max: 8, g: grpGrantsNumeric);
    }
    if (unarmoredAc) {
      integer('unarmored_ac_base', 'Unarmored AC Base',
          min: 0, max: 20, g: grpGrantsNumeric,
          help: 'Replaces AC while no armor is worn: base + the ability '
              'modifiers below.');
      relation('unarmored_ac_abilities', 'Unarmored AC Abilities',
          const ['ability'],
          isList: true, g: grpGrantsNumeric);
      boolean('unarmored_ac_shield_allowed', 'Shield Allowed with Unarmored AC',
          g: grpGrantsNumeric);
    }

    // ── Defense, senses, movement, granted actions ─────────────────────────
    if (defense) {
      relation('granted_damage_resistances', 'Damage Resistances',
          const ['damage-type'],
          isList: true, g: grpGrantsDefense);
      relation('granted_damage_immunities', 'Damage Immunities',
          const ['damage-type'],
          isList: true, g: grpGrantsDefense);
      relation('granted_damage_vulnerabilities', 'Damage Vulnerabilities',
          const ['damage-type'],
          isList: true, g: grpGrantsDefense);
      relation('granted_condition_immunities', 'Condition Immunities',
          const ['condition'],
          isList: true, g: grpGrantsDefense);
    }
    if (senses) {
      rangedSenseList('granted_senses', 'Senses', g: grpGrantsDefense);
    }
    if (speeds) {
      integer('speed_fly_ft', 'Fly Speed (ft)',
          min: -1, max: 120, g: grpGrantsDefense,
          help: '-1 = equal to walking speed.');
      integer('speed_swim_ft', 'Swim Speed (ft)',
          min: -1, max: 120, g: grpGrantsDefense,
          help: '-1 = equal to walking speed.');
      integer('speed_climb_ft', 'Climb Speed (ft)',
          min: -1, max: 120, g: grpGrantsDefense,
          help: '-1 = equal to walking speed.');
      integer('speed_burrow_ft', 'Burrow Speed (ft)',
          min: -1, max: 120, g: grpGrantsDefense,
          help: '-1 = equal to walking speed.');
    }
    if (actions) {
      relation('granted_action_refs', 'Granted Actions',
          const ['creature-action'],
          isList: true, g: grpGrantsDefense);
      relation('granted_bonus_action_refs', 'Granted Bonus Actions',
          const ['creature-action'],
          isList: true, g: grpGrantsDefense);
      relation('granted_reaction_refs', 'Granted Reactions',
          const ['creature-action'],
          isList: true, g: grpGrantsDefense);
    }
    if (traits) {
      relation('trait_refs', 'Traits', const ['trait'],
          isList: true, g: grpGrantsDefense);
    }

    // ── Resource pools + deferred player choices ────────────────────────────
    if (resources) {
      resourcePoolGrants('resource_pool_grants', 'Resource Pools');
      playerChoices('player_choices', 'Player Choices');
    }

    // ── Anything the engine does not model ─────────────────────────────────
    // One note per line. Shown verbatim on the character sheet under "Other
    // Effects" so a rule the resolver cannot compute is still in front of the
    // player instead of silently dropped.
    if (notes) {
      _base(
        key: 'mechanical_notes',
        label: 'Mechanical Notes',
        type: FieldType.textarea,
        groupId: grpGrantsNotes,
        gridSpan: 2,
        helpText: 'One rule per line. Shown on the character sheet as-is.',
      );
    }
  }

  void statBlock(String k, String l, {String g = grpAbilityScores, dynamic defaultValue}) =>
      _base(
        key: k,
        label: l,
        type: FieldType.statBlock,
        groupId: g,
        gridSpan: 2,
        defaultValue: defaultValue ??
            const {'STR': 10, 'DEX': 10, 'CON': 10, 'INT': 10, 'WIS': 10, 'CHA': 10},
      );

  void proficiencyTable(String k, String l, {String g = grpCombat, dynamic defaultValue}) =>
      _base(
        key: k,
        label: l,
        type: FieldType.proficiencyTable,
        groupId: g,
        gridSpan: 2,
        defaultValue: defaultValue,
      );
}

EntityCategorySchema _mk({
  required String schemaId,
  required String categoryId,
  required String name,
  required String slug,
  required String color,
  required String icon,
  required List<FieldSchema> fields,
  required List<FieldGroup> groups,
  required int orderIndex,
  required String now,
  List<String> allowedInSections = const ['mindmap', 'worldmap'],
  List<String> filterFieldKeys = const [],
}) {
  return EntityCategorySchema(
    categoryId: categoryId,
    schemaId: schemaId,
    name: name,
    slug: slug,
    icon: icon,
    color: color,
    isBuiltin: true,
    orderIndex: orderIndex,
    fields: fields,
    fieldGroups: groups,
    allowedInSections: allowedInSections,
    filterFieldKeys: filterFieldKeys,
    createdAt: now,
    updatedAt: now,
  );
}

// ---------------------------------------------------------------------------
// Tier-1 categories
// ---------------------------------------------------------------------------

EntityCategorySchema _classCategory(String schemaId, String now, int orderIndex) {
  final catId = _uuid.v4();
  final fb = _FB(catId, now);
  fb.relation('primary_ability_ref', 'Primary Ability', const ['ability'], required_: true);
  fb.relation('secondary_ability_ref', 'Secondary Ability', const ['ability']);
  fb.enum_('hit_die', 'Hit Die', const ['d6', 'd8', 'd10', 'd12'], required_: true);
  fb.relation('saving_throw_refs', 'Saving Throw Proficiencies', const ['ability'], isList: true, required_: true);
  fb.integer('skill_proficiency_choice_count', 'Skill Choice Count', min: 0, max: 4, g: grpProgression);
  fb.relation('skill_proficiency_options', 'Skill Options', const ['skill'], isList: true, g: grpProgression);
  fb.relation('weapon_proficiency_categories', 'Weapon Category Proficiencies',
      const ['weapon-category'], isList: true, g: grpProgression);
  fb.relation('weapon_proficiency_specifics', 'Specific Weapon Proficiencies', const ['weapon'], isList: true, g: grpProgression);
  fb.integer('tool_proficiency_count', 'Tool Choice Count', min: 0, max: 3, g: grpProgression);
  fb.relation('tool_proficiency_options', 'Tool Options', const ['tool'], isList: true, g: grpProgression);
  fb.relation('armor_training_refs', 'Armor Training', const ['armor-category'],
      isList: true, g: grpProgression);
  // Unconditional grants a class makes on top of the choice-driven fields
  // above: Rogue's Thieves' Tools, Druid's Herbalism Kit + Druidic. Same field
  // keys the grant block uses elsewhere, so one mechanic still has one name;
  // the class just does not get the rest of the block (see the note below).
  fb.relation('granted_tool_refs', 'Granted Tools', const ['tool'],
      isList: true, g: grpProgression);
  fb.relation('granted_languages', 'Granted Languages', const ['language'],
      isList: true, g: grpProgression);
  // Chargen picker filters, not grants: which feat category the L1 "order"
  // choice draws from (Cleric's Divine Order) and which weapons the Weapon
  // Mastery picker offers.
  fb.text('l1_order_feat_category', 'L1 Order Feat Category', g: grpProgression);
  fb.text('weapon_mastery_filter', 'Weapon Mastery Filter', g: grpProgression);
  // Typed starting inventory (auto-import to PC.inventory) — granted unconditionally.
  // Use equipment_choice_groups for "Choose A or B" structured picks; resolver merges both.
  fb.relation('default_inventory_refs', 'Default Inventory',
      const ['adventuring-gear', 'weapon', 'armor', 'tool', 'pack', 'ammunition'],
      isList: true, g: grpProgression);
  fb.equipmentChoiceGroups('equipment_choice_groups', 'Starting Equipment Choices', g: grpProgression);
  fb.dice('starting_gold_dice', 'Starting Gold Dice', g: grpProgression);
  fb.enum_('complexity', 'Complexity', const ['Low', 'Average', 'High'], g: grpProgression);
  fb.relation('casting_ability_ref', 'Casting Ability', const ['ability'], g: grpSpellcasting);
  fb.enum_('caster_kind', 'Caster Kind', const ['None', 'Full', 'Half', 'Third', 'Pact', 'Ritual'], required_: true, g: grpSpellcasting);
  fb.relation('spellcasting_focus_ref', 'Spellcasting Focus', const ['arcane-focus', 'druidic-focus', 'holy-symbol'], g: grpSpellcasting);
  fb.classFeatures('features', 'Features by Level', g: grpFeatures);
  fb.levelTable('cantrips_known_by_level', 'Cantrips Known', g: grpSpellcasting);
  fb.levelTable('prepared_spells_by_level', 'Prepared Spells', g: grpSpellcasting);
  fb.spellSlotProgression('spell_slots_by_level', 'Spell Slots Override (per Level)');
  // Typed multiclass prereqs (SRD s.24): one or more abilities ≥ N to qualify.
  // PC must have *every* listed ability ≥ multiclass_prereq_min_score.
  fb.relation('multiclass_prereq_ability_refs', 'Multiclass Prereq Abilities',
      const ['ability'], isList: true, g: grpProgression);
  fb.integer('multiclass_prereq_min_score', 'Multiclass Prereq Min Score',
      min: 1, max: 30, g: grpProgression);
  // Fighter: Strength *or* Dexterity — any one listed ability is enough.
  fb.boolean('multiclass_prereq_any_of', 'Multiclass Prereq: Any One',
      g: grpProgression);
  fb.markdown('multiclass_requirements', 'Multiclass Requirements (narrative)', g: grpProgression);
  // SRD s.25: when this class is taken via multiclass, only this proficiency
  // subset is granted (e.g. Barbarian multiclass = shields + martial weapons,
  // not full Barbarian proficiencies).
  fb.markdown('multiclass_granted_proficiencies', 'Multiclass Granted Proficiencies', g: grpProgression);
  // No grant block here: every mechanical grant a class makes already has a
  // typed home above (`saving_throw_refs`, `armor_training_refs`,
  // `caster_kind`, the level tables) and per-level features live on
  // class-feature Feat cards, named by the `features` row for their level.

  return _mk(
    schemaId: schemaId,
    categoryId: catId,
    name: 'Class',
    slug: 'class',
    color: '#1976d2',
    icon: 'workspaces',
    fields: fb.out,
    groups: const [
      FieldGroup(groupId: grpIdentity, name: 'Core Traits', gridColumns: 2, orderIndex: 0),
      FieldGroup(groupId: grpProgression, name: 'Progression', gridColumns: 2, orderIndex: 1),
      FieldGroup(groupId: grpSpellcasting, name: 'Spellcasting', gridColumns: 2, orderIndex: 2),
      FieldGroup(groupId: grpFeatures, name: 'Features', gridColumns: 1, orderIndex: 3),
    ],
    orderIndex: orderIndex,
    now: now,
    filterFieldKeys: const ['caster_kind'],
  );
}

EntityCategorySchema _subclassCategory(String schemaId, String now, int orderIndex) {
  final catId = _uuid.v4();
  final fb = _FB(catId, now);
  fb.relation('parent_class_ref', 'Parent Class', const ['class'], required_: true);
  fb.integer('granted_at_level', 'Granted at Level', required_: true, min: 1, max: 20);
  fb.integer('bonus_skill_pick_count', 'Bonus Skill Picks at Grant', min: 0, max: 6);
  // Proficiency extensions beyond the parent class, read by the resolver's
  // subclass pass. Same three keys the Class category uses — the mechanic
  // keeps one name whichever card grants it.
  fb.relation('saving_throw_refs', 'Extra Saving Throw Proficiencies',
      const ['ability'], isList: true, g: grpProgression);
  fb.relation('weapon_proficiency_categories', 'Extra Weapon Category Proficiencies',
      const ['weapon-category'], isList: true, g: grpProgression);
  fb.relation('armor_training_refs', 'Extra Armor Training',
      const ['armor-category'], isList: true, g: grpProgression);
  // R5 / F-pass0-10: a 2014-shaped archetype brings its own spellcasting to a
  // non-caster class (Eldritch Knight / Arcane Trickster). The parent class
  // says `None`, so without this field `CasterKind.third` is unreachable and
  // the character gets no slots. Absent = the parent class decides.
  fb.enum_('caster_kind', 'Caster Kind',
      const ['None', 'Full', 'Half', 'Third', 'Pact', 'Ritual'],
      g: grpProgression);
  fb.classFeatures('features', 'Features by Level', g: grpFeatures);
  fb.markdown('flavor_description', 'Flavor', g: grpFeatures);
  // No grant block — same rationale as Class: subclass mechanics ship as
  // class-feature Feat cards, named by this card's `features` row for their
  // level — the subclass states the edge, not the feat.

  return _mk(
    schemaId: schemaId,
    categoryId: catId,
    name: 'Subclass',
    slug: 'subclass',
    color: '#1565c0',
    icon: 'fork_right',
    fields: fb.out,
    groups: const [
      FieldGroup(groupId: grpIdentity, name: 'Identity', gridColumns: 2, orderIndex: 0),
      FieldGroup(groupId: grpProgression, name: 'Progression', gridColumns: 2, orderIndex: 1),
      FieldGroup(groupId: grpFeatures, name: 'Features', gridColumns: 1, orderIndex: 2),
    ],
    orderIndex: orderIndex,
    now: now,
  );
}

EntityCategorySchema _speciesCategory(String schemaId, String now, int orderIndex) {
  final catId = _uuid.v4();
  final fb = _FB(catId, now);
  // Identity: lineage + size + lifespan flavor.
  fb.relation('size_ref', 'Size', const ['size'], required_: true);
  fb.relation('creature_type_ref', 'Creature Type', const ['creature-type'], required_: true);
  fb.text('age', 'Typical Lifespan');
  // Movement: base + 4 specialised speeds.
  fb.integer('speed_ft', 'Walking Speed (ft)', required_: true, min: 0, max: 120, g: grpCombat);
  fb.integer('speed_burrow_ft', 'Burrow (ft)', min: 0, max: 120, g: grpCombat);
  fb.integer('speed_climb_ft', 'Climb (ft)', min: 0, max: 120, g: grpCombat);
  fb.integer('speed_fly_ft', 'Fly (ft)', min: 0, max: 120, g: grpCombat);
  fb.integer('speed_swim_ft', 'Swim (ft)', min: 0, max: 120, g: grpCombat);
  // Everything a species grants — the shared block. `speeds: false` because the
  // four specialised speeds above are the species' own innate movement and live
  // in the Movement group; the resolver reads the same keys either way.
  fb.grantBlock(speeds: false);
  // Feats every member of the species gets. The forward edge that replaced
  // `feat.auto_granted_by` — a species has no level table, so unlike a class
  // it names the feats flat.
  fb.relation('granted_feat_refs', 'Granted Feats', const ['feat'],
      isList: true, g: grpGrantsProficiency);
  // Lineage / subspecies / ancestry options. Each row carries a name, a
  // narrative description, and (optionally) the same ref-list grant fields
  // available at the species level — folded by CharacterResolver when the
  // character entity declares a matching `subspecies_id`.
  fb.subspeciesOptions('subspecies_options', 'Subspecies / Lineage Options', g: grpRules);

  return _mk(
    schemaId: schemaId,
    categoryId: catId,
    name: 'Species',
    slug: 'species',
    color: '#00897b',
    icon: 'diversity_3',
    fields: fb.out,
    groups: [
      const FieldGroup(groupId: grpIdentity, name: 'Identity', gridColumns: 2, orderIndex: 0),
      const FieldGroup(groupId: grpCombat, name: 'Movement', gridColumns: 5, orderIndex: 1),
      ...grantGroups(2),
      const FieldGroup(groupId: grpRules, name: 'Lineage Options', gridColumns: 1, orderIndex: 7),
    ],
    orderIndex: orderIndex,
    now: now,
  );
}

EntityCategorySchema _subspeciesCategory(String schemaId, String now, int orderIndex) {
  final catId = _uuid.v4();
  final fb = _FB(catId, now);
  // Parent link — the analogue of subclass.parent_class_ref. A subspecies is a
  // leaf scoped to one species; chargen narrows the picker by this ref.
  fb.relation('parent_species_ref', 'Parent Species', const ['species'], required_: true);
  // Identity overrides (optional — subspecies inherit the parent's by default).
  fb.relation('size_ref', 'Size', const ['size']);
  fb.relation('creature_type_ref', 'Creature Type', const ['creature-type']);
  fb.integer('speed_ft', 'Walking Speed (ft)', min: 0, max: 120, g: grpCombat);
  fb.integer('speed_burrow_ft', 'Burrow (ft)', min: 0, max: 120, g: grpCombat);
  fb.integer('speed_climb_ft', 'Climb (ft)', min: 0, max: 120, g: grpCombat);
  fb.integer('speed_fly_ft', 'Fly (ft)', min: 0, max: 120, g: grpCombat);
  fb.integer('speed_swim_ft', 'Swim (ft)', min: 0, max: 120, g: grpCombat);
  // Migration key: the `subspecies_options` row name this entity was split out
  // of, so characters saved before the field→entity move still match. Never
  // authored by hand.
  fb.text('legacy_subspecies_key', 'Legacy Subspecies Key',
      help: 'Migration only — matches saves that stored the old option name.');
  // Same grant block as Species, so CharacterResolver folds them identically.
  fb.grantBlock(speeds: false);
  // Same forward edge as Species — see the note there.
  fb.relation('granted_feat_refs', 'Granted Feats', const ['feat'],
      isList: true, g: grpGrantsProficiency);

  return _mk(
    schemaId: schemaId,
    categoryId: catId,
    name: 'Subspecies',
    slug: 'subspecies',
    color: '#26a69a',
    icon: 'diversity_2',
    fields: fb.out,
    groups: [
      const FieldGroup(groupId: grpIdentity, name: 'Identity', gridColumns: 2, orderIndex: 0),
      const FieldGroup(groupId: grpCombat, name: 'Movement', gridColumns: 5, orderIndex: 1),
      ...grantGroups(2),
    ],
    orderIndex: orderIndex,
    now: now,
  );
}

EntityCategorySchema _backgroundCategory(String schemaId, String now, int orderIndex) {
  final catId = _uuid.v4();
  final fb = _FB(catId, now);
  fb.relation('granted_skill_refs', 'Granted Skills', const ['skill'], isList: true, required_: true);
  fb.relation('granted_tool_refs', 'Granted Tools', const ['tool'], isList: true);
  // Soldier-style "pick one of this tool family" grant: the value names a tool
  // subcategory and the wizard offers its members (`gaming_set` → every
  // Gaming Set tool). Distinct from `granted_tool_refs`, which grants outright.
  fb.text('granted_tool_variant_group', 'Granted Tool Variant Group',
      help: "Tool subcategory to pick one from, e.g. 'gaming_set'.");
  // R4 / F-pass0-05: max was 5 and the source says "Any six" (a5e-ddg Dungeon
  // Robber). Widened, not clamped — a ceiling that silently truncates a real
  // count is the same lie as inventing one. Permissive; no data migration.
  fb.integer('granted_language_count', 'Granted Language Count', min: 0, max: 10);
  // R5 / F-pass0-09: the source sometimes names the language instead of
  // counting it (Crime Syndicate Member → Thieves' Cant). Same key the class
  // and the grant block use, read by the background pass — the count stays for
  // "one of your choice", this holds the named half.
  fb.relation('granted_languages', 'Granted Languages', const ['language'],
      isList: true);
  fb.relation('ability_score_options', 'Ability Score Options', const ['ability'], isList: true, required_: true);
  // R5 / F-pass0-03: A5E writes "+1 Charisma and one other ability score" — a
  // mandatory bump plus a free one. Without a home for the mandatory half the
  // mapper had to widen `ability_score_options` to all six, which said the
  // opposite of the source. The fixed ability lands here and the options list
  // goes back to being the set the *free* bump may choose from.
  fb.relation('asi_fixed_ability_ref', 'Fixed Ability Bonus', const ['ability']);
  fb.integer('asi_free_bonus_count', 'Free Ability Bonuses', min: 0, max: 3,
      help: 'How many +1 bumps the player picks from Ability Score Options.');
  // SRD 2024 p.83: each background allows either +2/+1 to two abilities
  // or +1/+1/+1 to three (player picks at creation). Listing both options
  // makes the rule explicit; resolver/UI presents the choice.
  fb.enum_('asi_distribution_options', 'ASI Distribution Options',
      const ['+2/+1', '+1/+1/+1'],
      isList: true, required_: true);
  fb.relation('origin_feat_ref', 'Origin Feat', const ['feat'], required_: true);
  // Typed starting equipment (auto-import to PC.inventory) — granted unconditionally.
  // Use equipment_choice_groups for structured A/B picks; resolver merges both.
  fb.relation('default_inventory_refs', 'Default Inventory',
      const ['adventuring-gear', 'weapon', 'armor', 'tool', 'pack', 'ammunition'],
      isList: true, g: grpRules);
  fb.equipmentChoiceGroups('equipment_choice_groups', 'Starting Equipment Choices', g: grpRules);
  fb.integer('starting_gold_gp', 'Starting Gold (gp)', min: 0);
  fb.integer('gold_alternative_gp', 'Gold Alternative (gp)', min: 0,
      help: 'Choose this gp instead of default_inventory_refs');
  // No grant block: a background's whole mechanical footprint is the four typed
  // fields above (skills, tools, language slots, ASI) plus its Origin Feat,
  // which is where any further mechanic belongs.

  return _mk(
    schemaId: schemaId,
    categoryId: catId,
    name: 'Background',
    slug: 'background',
    color: '#8d6e63',
    icon: 'history_edu',
    fields: fb.out,
    groups: const [
      FieldGroup(groupId: grpIdentity, name: 'Grants', gridColumns: 2, orderIndex: 0),
      FieldGroup(groupId: grpRules, name: 'Equipment', gridColumns: 1, orderIndex: 1),
    ],
    orderIndex: orderIndex,
    now: now,
  );
}

EntityCategorySchema _featCategory(String schemaId, String now, int orderIndex) {
  final catId = _uuid.v4();
  final fb = _FB(catId, now);
  fb.relation('category_ref', 'Category', const ['feat-category'], required_: true);
  // Typed prerequisites (gate machinery; freeform `prerequisite_text` for narrative).
  fb.relation('prereq_ability_ref', 'Prereq Ability', const ['ability'], g: grpIdentity);
  fb.integer('prereq_min_score', 'Prereq Min Score', min: 1, max: 30, g: grpIdentity);
  fb.relation('prereq_class_refs', 'Prereq Classes', const ['class'], isList: true, g: grpIdentity);
  fb.relation('prereq_species_refs', 'Prereq Species', const ['species'], isList: true, g: grpIdentity);
  fb.integer('prereq_min_character_level', 'Prereq Min Char Level', min: 1, max: 20, g: grpIdentity);
  fb.boolean('prereq_requires_spellcasting', 'Requires Spellcasting', g: grpIdentity);
  fb.markdown('prerequisite', 'Prerequisite (narrative)', g: grpIdentity, span: 2);
  fb.boolean('repeatable', 'Repeatable', required_: true);
  fb.integer('repeatable_limit', 'Repeat Limit', min: 1, max: 20, help: 'null = unlimited');
  // Player-facing? When false (e.g. auto-granted class features like Rage),
  // the feat is hidden from the player feat-picker UI but still rendered on
  // the character sheet via the auto-grant walker. Default true.
  fb.boolean('chooseable', 'Player-Chooseable',
      defaultValue: true, g: grpIdentity);
  // No "auto-granted by" field here. Which card hands out this feat, and at
  // which level, is stated once — by that card: `class`/`subclass` name it on
  // the `features` row for the level, `species`/`subspecies` on
  // `granted_feat_refs`, `background` on `origin_feat_ref`.
  // Typed Ability Score Increase. ASI options + amount (often +1, sometimes +2).
  fb.relation('asi_ability_options', 'ASI Ability Options', const ['ability'], isList: true, g: grpRules);
  fb.integer('asi_amount', 'ASI Amount', min: 0, max: 2, defaultValue: 0, g: grpRules);
  fb.integer('asi_max_score', 'ASI Max Score Cap', min: 1, max: 30, defaultValue: 20, g: grpRules);
  // Number of skill proficiencies the player picks on the spot when the feat
  // is acquired (Skill Expert: 1). Editor queues a `skillProficiency` pending
  // choice via the resolver dialog when the feat is taken post-creation.
  fb.integer('bonus_skill_pick_count', 'Bonus Skill Picks on Take', min: 0, max: 4, g: grpRules);
  // Number of expertise picks queued when the feat is acquired (Skill Expert
  // ships with 1). Eligible skills are restricted to the PC's currently
  // proficient set — dialog filters automatically.
  fb.integer('bonus_expertise_pick_count', 'Bonus Expertise Picks on Take', min: 0, max: 4, g: grpRules);
  // Resilient pattern — feat's ASI also grants saving-throw proficiency for
  // the chosen ability. Editor's `featAsi` pending resolution reads this and
  // flips `saving_throws.rows[i].proficient` for the bumped ability.
  fb.boolean('grants_save_prof_from_asi', 'Grants Save Prof from ASI Ability', g: grpRules);
  fb.markdown('benefits', 'Flavor / Edge Cases (narrative)', g: grpRules);
  // Feats — including the class/subclass-feature feats that carry every
  // per-level class mechanic — are the block's main home.
  fb.grantBlock();

  return _mk(
    schemaId: schemaId,
    categoryId: catId,
    name: 'Feat',
    slug: 'feat',
    color: '#ff7043',
    icon: 'stars',
    fields: fb.out,
    groups: [
      const FieldGroup(groupId: grpIdentity, name: 'Identity', gridColumns: 2, orderIndex: 0),
      const FieldGroup(groupId: grpRules, name: 'Rules Text', gridColumns: 1, orderIndex: 1),
      ...grantGroups(2),
    ],
    orderIndex: orderIndex,
    now: now,
    filterFieldKeys: const ['category_ref'],
  );
}

EntityCategorySchema _spellCategory(String schemaId, String now, int orderIndex) {
  final catId = _uuid.v4();
  final fb = _FB(catId, now);
  fb.integer('level', 'Level', required_: true, min: 0, max: 9);
  fb.relation('school_ref', 'School', const ['spell-school'], required_: true);
  fb.integer('casting_time_amount', 'Casting Time Amount', required_: true, min: 1, defaultValue: 1);
  fb.relation('casting_time_unit_ref', 'Casting Time Unit', const ['casting-time-unit'], required_: true);
  fb.text('reaction_trigger', 'Reaction Trigger', help: 'Only for Reaction casting time');
  fb.boolean('is_ritual', 'Ritual', required_: true);
  fb.enum_('range_type', 'Range Type', const ['Self', 'Touch', 'Ranged', 'Sight', 'Unlimited'], required_: true);
  fb.integer('range_ft', 'Range (ft)', min: 0);
  fb.relation('area_shape_ref', 'Area Shape', const ['area-shape']);
  fb.integer('area_size_ft', 'Area Size (ft)', min: 0);
  fb.relation('components', 'Components', const ['casting-component'], isList: true, required_: true);
  fb.text('material_description', 'Material Description');
  fb.integer('material_cost_gp', 'Material Cost (gp)', min: 0);
  fb.boolean('material_consumed', 'Material Consumed');
  fb.relation('duration_unit_ref', 'Duration Unit', const ['duration-unit'], required_: true);
  fb.integer('duration_amount', 'Duration Amount', min: 0);
  fb.boolean('requires_concentration', 'Concentration', required_: true);
  fb.markdown('description', 'Narrative Description', required_: true, g: grpRules);
  fb.spellEffectList('effects', 'Effects (typed DSL)', g: grpRules);
  fb.levelTextTable('at_higher_levels_text', 'At Higher Levels (narrative)', g: grpRules);
  fb.relation('class_refs', 'Class Spell Lists', const ['class'], isList: true, required_: true);
  fb.relation('damage_type_refs', 'Damage Types', const ['damage-type'], isList: true);
  fb.relation('save_ability_ref', 'Save Ability', const ['ability']);
  fb.enum_('attack_type', 'Attack Type', const ['None', 'Melee', 'Ranged']);
  fb.relation('applied_condition_refs', 'Applied Conditions', const ['condition'], isList: true);

  return _mk(
    schemaId: schemaId,
    categoryId: catId,
    name: 'Spell',
    slug: 'spell',
    color: '#7b1fa2',
    icon: 'auto_awesome',
    fields: fb.out,
    groups: const [
      FieldGroup(groupId: grpIdentity, name: 'Identity', gridColumns: 2, orderIndex: 0),
      FieldGroup(groupId: grpRules, name: 'Rules Text', gridColumns: 1, orderIndex: 1),
    ],
    orderIndex: orderIndex,
    now: now,
    filterFieldKeys: const ['level', 'school_ref'],
  );
}

EntityCategorySchema _weaponCategory(String schemaId, String now, int orderIndex) {
  final catId = _uuid.v4();
  final fb = _FB(catId, now);
  fb.relation('category_ref', 'Category', const ['weapon-category'], required_: true);
  fb.boolean('is_melee', 'Melee', required_: true);
  fb.dice('damage_dice', 'Damage Dice', required_: true);
  fb.relation('damage_type_ref', 'Damage Type', const ['damage-type'], required_: true);
  fb.relation('property_refs', 'Properties', const ['weapon-property'], isList: true, g: grpProperties);
  fb.relation('mastery_ref', 'Mastery', const ['weapon-mastery'], required_: true, g: grpProperties);
  fb.integer('normal_range_ft', 'Normal Range (ft)', min: 0, g: grpProperties);
  fb.integer('long_range_ft', 'Long Range (ft)', min: 0, g: grpProperties);
  fb.dice('versatile_damage_dice', 'Versatile Damage', g: grpProperties);
  fb.relation('ammunition_type_ref', 'Ammunition Type', const ['ammunition'], g: grpProperties);
  fb.floatF('cost_gp', 'Cost (gp)', required_: true, min: 0, g: grpCostWeight);
  fb.floatF('weight_lb', 'Weight (lb)', required_: true, min: 0, g: grpCostWeight);
  // No grant block: a mundane weapon's mechanics are the typed fields above.
  // A weapon that grants something is a Magic Item card with `base_item_ref`.

  return _mk(
    schemaId: schemaId,
    categoryId: catId,
    name: 'Weapon',
    slug: 'weapon',
    color: '#6d4c41',
    icon: 'colorize',
    fields: fb.out,
    groups: const [
      FieldGroup(groupId: grpIdentity, name: 'Identity', gridColumns: 2, orderIndex: 0),
      FieldGroup(groupId: grpProperties, name: 'Properties', gridColumns: 2, orderIndex: 1),
      FieldGroup(groupId: grpCostWeight, name: 'Cost & Weight', gridColumns: 2, orderIndex: 2),
    ],
    orderIndex: orderIndex,
    now: now,
    filterFieldKeys: const ['category_ref', 'damage_type_ref'],
  );
}

EntityCategorySchema _armorCategory(String schemaId, String now, int orderIndex) {
  final catId = _uuid.v4();
  final fb = _FB(catId, now);
  fb.relation('category_ref', 'Category', const ['armor-category'], required_: true);
  // min 0: the Shield row stores base_ac 2 (an AC bonus, not a body-armor
  // base). min 10 would reject it in the content editor.
  fb.integer('base_ac', 'Base AC', required_: true, min: 0, max: 20);
  fb.boolean('adds_dex', 'Adds DEX', required_: true);
  fb.integer('dex_cap', 'DEX Cap', min: 0, max: 10);
  fb.integer('strength_requirement', 'STR Requirement', min: 0, max: 30);
  fb.boolean('stealth_disadvantage', 'Stealth Disadvantage', required_: true);
  fb.integer('don_time_minutes', 'Don (min)', required_: true, min: 0);
  fb.integer('doff_time_minutes', 'Doff (min)', required_: true, min: 0);
  fb.floatF('cost_gp', 'Cost (gp)', required_: true, min: 0, g: grpCostWeight);
  fb.floatF('weight_lb', 'Weight (lb)', required_: true, min: 0, g: grpCostWeight);
  // No grant block — same rationale as Weapon: magic armor is a Magic Item.

  return _mk(
    schemaId: schemaId,
    categoryId: catId,
    name: 'Armor',
    slug: 'armor',
    color: '#5d4037',
    icon: 'shield',
    fields: fb.out,
    groups: const [
      FieldGroup(groupId: grpIdentity, name: 'Identity', gridColumns: 2, orderIndex: 0),
      FieldGroup(groupId: grpCostWeight, name: 'Cost & Weight', gridColumns: 2, orderIndex: 1),
    ],
    orderIndex: orderIndex,
    now: now,
    filterFieldKeys: const ['category_ref'],
  );
}

EntityCategorySchema _toolCategory(String schemaId, String now, int orderIndex) {
  final catId = _uuid.v4();
  final fb = _FB(catId, now);
  fb.relation('category_ref', 'Category', const ['tool-category'], required_: true);
  fb.relation('variant_of_ref', 'Variant Of', const ['tool']);
  fb.relation('ability_ref', 'Ability', const ['ability'], required_: true);
  fb.integer('utilize_check_dc', 'Utilize DC', min: 0, max: 30);
  fb.textarea('utilize_description', 'Utilize Description');
  fb.relation('craftable_items', 'Craftable Items', const ['adventuring-gear'], isList: true);
  fb.floatF('cost_gp', 'Cost (gp)', required_: true, min: 0, g: grpCostWeight);
  fb.floatF('weight_lb', 'Weight (lb)', required_: true, min: 0, g: grpCostWeight);

  return _mk(
    schemaId: schemaId,
    categoryId: catId,
    name: 'Tool',
    slug: 'tool',
    color: '#795548',
    icon: 'build',
    fields: fb.out,
    groups: const [
      FieldGroup(groupId: grpIdentity, name: 'Identity', gridColumns: 2, orderIndex: 0),
      FieldGroup(groupId: grpCostWeight, name: 'Cost & Weight', gridColumns: 2, orderIndex: 1),
    ],
    orderIndex: orderIndex,
    now: now,
  );
}

EntityCategorySchema _adventuringGearCategory(String schemaId, String now, int orderIndex) {
  final catId = _uuid.v4();
  final fb = _FB(catId, now);
  fb.integer('cost_cp', 'Cost (cp)', required_: true, min: 0);
  fb.floatF('weight_lb', 'Weight (lb)', required_: true, min: 0);
  fb.integer('utilize_check_dc', 'Utilize Check DC', min: 0, max: 30);
  fb.relation('utilize_ability_ref', 'Utilize Ability', const ['ability']);
  fb.markdown('utilize_description', 'Utilize (narrative)');
  fb.boolean('consumable', 'Consumable', required_: true);
  fb.boolean('is_focus', 'Is Spellcasting Focus');
  fb.relation('focus_kind_ref', 'Focus Kind', const ['arcane-focus', 'druidic-focus', 'holy-symbol']);

  return _mk(
    schemaId: schemaId,
    categoryId: catId,
    name: 'Adventuring Gear',
    slug: 'adventuring-gear',
    color: '#8d6e63',
    icon: 'inventory_2',
    fields: fb.out,
    groups: const [
      FieldGroup(groupId: grpIdentity, name: 'Identity', gridColumns: 2, orderIndex: 0),
      FieldGroup(groupId: grpRules, name: 'Rules', gridColumns: 1, orderIndex: 1),
    ],
    orderIndex: orderIndex,
    now: now,
  );
}

EntityCategorySchema _ammunitionCategory(String schemaId, String now, int orderIndex) {
  final catId = _uuid.v4();
  final fb = _FB(catId, now);
  fb.text('storage_container', 'Storage Container', help: 'e.g. quiver, pouch, case');
  fb.floatF('cost_gp', 'Cost (gp)', required_: true, min: 0);
  fb.floatF('weight_lb', 'Weight (lb)', required_: true, min: 0);
  fb.integer('bundle_count', 'Bundle Count', required_: true, min: 1, max: 500);

  return _mk(
    schemaId: schemaId,
    categoryId: catId,
    name: 'Ammunition',
    slug: 'ammunition',
    color: '#4e342e',
    icon: 'album',
    fields: fb.out,
    groups: const [
      FieldGroup(groupId: grpIdentity, name: 'Identity', gridColumns: 2, orderIndex: 0),
    ],
    orderIndex: orderIndex,
    now: now,
  );
}

EntityCategorySchema _packCategory(String schemaId, String now, int orderIndex) {
  final catId = _uuid.v4();
  final fb = _FB(catId, now);
  fb.integer('cost_gp', 'Cost (gp)', required_: true, min: 0);
  fb.floatF('weight_lb', 'Weight (lb)', min: 0);
  // Typed item refs; quantities listed in narrative markdown until quantity-on-
  // relation is supported (T5 in field_mechanics.md §5).
  fb.relation('content_refs', 'Content Items',
      const ['adventuring-gear', 'weapon', 'armor', 'tool', 'ammunition'],
      isList: true, g: grpRules);
  // Map<index, quantity> — paired with content_refs to give per-item counts
  // (e.g. "10 torches"). levelTable shape (Map<String,int>), so the key is the
  // item's **position in `content_refs`**: FieldType has no generic "id→int"
  // map, and the ref resolver rewrites map values only — a key can never
  // become a UUID (audit T2-3).
  fb.levelTable('content_quantities', 'Content Quantities (by content_refs index)',
      g: grpRules);
  fb.markdown('contents', 'Contents (narrative)', g: grpRules);

  return _mk(
    schemaId: schemaId,
    categoryId: catId,
    name: 'Equipment Pack',
    slug: 'pack',
    color: '#6d4c41',
    icon: 'backpack',
    fields: fb.out,
    groups: const [
      FieldGroup(groupId: grpIdentity, name: 'Identity', gridColumns: 2, orderIndex: 0),
      FieldGroup(groupId: grpRules, name: 'Contents', gridColumns: 1, orderIndex: 1),
    ],
    orderIndex: orderIndex,
    now: now,
  );
}

EntityCategorySchema _mountCategory(String schemaId, String now, int orderIndex) {
  final catId = _uuid.v4();
  final fb = _FB(catId, now);
  fb.integer('carrying_capacity_lb', 'Carrying Capacity (lb)', required_: true, min: 0);
  fb.integer('speed_ft', 'Speed (ft)', required_: true, min: 0);
  fb.integer('cost_gp', 'Cost (gp)', required_: true, min: 0);
  fb.boolean('is_trained', 'Trained');

  return _mk(
    schemaId: schemaId,
    categoryId: catId,
    name: 'Mount',
    slug: 'mount',
    color: '#6d4c41',
    icon: 'pets',
    fields: fb.out,
    groups: const [
      FieldGroup(groupId: grpIdentity, name: 'Identity', gridColumns: 2, orderIndex: 0),
    ],
    orderIndex: orderIndex,
    now: now,
  );
}

EntityCategorySchema _vehicleCategory(String schemaId, String now, int orderIndex) {
  final catId = _uuid.v4();
  final fb = _FB(catId, now);
  fb.enum_('vehicle_kind', 'Kind', const ['Land', 'Waterborne', 'Airborne'], required_: true);
  fb.floatF('speed_mph', 'Speed (mph)', min: 0);
  fb.integer('crew', 'Crew', min: 0);
  fb.integer('passengers', 'Passengers', min: 0);
  fb.floatF('cargo_tons', 'Cargo (tons)', min: 0);
  fb.integer('ac', 'AC', min: 0, max: 30);
  fb.integer('hp', 'HP', min: 0);
  fb.integer('damage_threshold', 'Damage Threshold', min: 0);
  fb.integer('cost_gp', 'Cost (gp)', min: 0);

  return _mk(
    schemaId: schemaId,
    categoryId: catId,
    name: 'Vehicle',
    slug: 'vehicle',
    color: '#455a64',
    icon: 'directions_boat',
    fields: fb.out,
    groups: const [
      FieldGroup(groupId: grpIdentity, name: 'Identity', gridColumns: 2, orderIndex: 0),
    ],
    orderIndex: orderIndex,
    now: now,
    filterFieldKeys: const ['vehicle_kind'],
  );
}

EntityCategorySchema _trinketCategory(String schemaId, String now, int orderIndex) {
  final catId = _uuid.v4();
  final fb = _FB(catId, now);
  fb.integer('roll_d100', 'd100 Roll', min: 1, max: 100, required_: true);
  fb.markdown('description', 'Description', required_: true, g: grpRules);

  return _mk(
    schemaId: schemaId,
    categoryId: catId,
    name: 'Trinket',
    slug: 'trinket',
    color: '#a1887f',
    icon: 'diamond',
    fields: fb.out,
    groups: const [
      FieldGroup(groupId: grpIdentity, name: 'Identity', gridColumns: 2, orderIndex: 0),
      FieldGroup(groupId: grpRules, name: 'Description', gridColumns: 1, orderIndex: 1),
    ],
    orderIndex: orderIndex,
    now: now,
  );
}

EntityCategorySchema _magicItemCategory(String schemaId, String now, int orderIndex) {
  final catId = _uuid.v4();
  final fb = _FB(catId, now);
  fb.relation('magic_category_ref', 'Category', const ['magic-item-category'], required_: true);
  fb.relation('rarity_ref', 'Rarity', const ['rarity'], required_: true);
  // Body slot for wearables (head/hands/finger/etc.). 'None' = non-wearable
  // (wand, ioun stone, consumable). Resolver enforces max_equipped per slot.
  fb.relation('body_slot_ref', 'Body Slot', const ['body-slot']);
  fb.boolean('requires_attunement', 'Requires Attunement', required_: true);
  // Typed attunement gates.
  fb.relation('attunement_class_refs', 'Attunement: Classes', const ['class'],
      isList: true, g: grpProperties);
  fb.relation('attunement_species_refs', 'Attunement: Species', const ['species'],
      isList: true, g: grpProperties);
  fb.relation('attunement_alignment_refs', 'Attunement: Alignments',
      const ['alignment'], isList: true, g: grpProperties);
  fb.relation('attunement_min_ability_ref', 'Attunement: Min Ability',
      const ['ability'], g: grpProperties);
  fb.integer('attunement_min_ability_score', 'Attunement: Min Score',
      min: 1, max: 30, g: grpProperties);
  fb.boolean('attunement_spellcaster_only', 'Attunement: Spellcaster Only',
      g: grpProperties);
  fb.markdown('attunement_prereq', 'Attunement Prerequisite (narrative)', g: grpProperties);
  fb.boolean('is_cursed', 'Cursed', required_: true);
  fb.relation('base_item_ref', 'Base Item', const ['weapon', 'armor', 'adventuring-gear']);
  fb.integer('charges_max', 'Max Charges', min: 0);
  fb.text('charge_regain', 'Charge Regain', help: 'e.g. "1d6+4 at dawn"');
  fb.enum_(
    'activation',
    'Activation',
    const ['None', 'Magic Action', 'Bonus Action', 'Reaction', 'Utilize', 'Command Word', 'Consumable'],
    required_: true,
  );
  fb.text('command_word', 'Command Word');
  fb.markdown('effects', 'Effects (narrative)', required_: true, g: grpRules);
  // What the item grants while equipped / attuned. `resources: false` because
  // an item's uses are `charges_max` + `charge_regain` above; `traits` and
  // `unarmoredAc` are species/class shapes that no item uses.
  fb.grantBlock(resources: false, traits: false, unarmoredAc: false);
  fb.integer('cost_gp', 'Cost (gp)', min: 0, g: grpCostWeight);
  fb.floatF('weight_lb', 'Weight (lb)', min: 0, g: grpCostWeight);
  fb.boolean('is_sentient', 'Sentient', required_: true);
  fb.integer('sentient_int', 'INT', min: 3, max: 30);
  fb.integer('sentient_wis', 'WIS', min: 3, max: 30);
  fb.integer('sentient_cha', 'CHA', min: 3, max: 30);
  fb.relation('sentient_alignment_ref', 'Sentient Alignment', const ['alignment']);
  fb.text('sentient_communication', 'Communication');
  fb.text('sentient_senses', 'Senses');
  fb.text('sentient_special_purpose', 'Special Purpose');

  return _mk(
    schemaId: schemaId,
    categoryId: catId,
    name: 'Magic Item',
    slug: 'magic-item',
    color: '#8e24aa',
    icon: 'auto_fix_high',
    fields: fb.out,
    groups: [
      const FieldGroup(groupId: grpIdentity, name: 'Identity', gridColumns: 2, orderIndex: 0),
      const FieldGroup(groupId: grpProperties, name: 'Properties', gridColumns: 2, orderIndex: 1),
      const FieldGroup(groupId: grpRules, name: 'Effects', gridColumns: 1, orderIndex: 2),
      ...grantGroups(3),
      const FieldGroup(groupId: grpCostWeight, name: 'Cost & Weight', gridColumns: 2, orderIndex: 8),
    ],
    orderIndex: orderIndex,
    now: now,
    filterFieldKeys: const ['rarity_ref', 'magic_category_ref'],
  );
}

EntityCategorySchema _monsterCategory(String schemaId, String now, int orderIndex) {
  final catId = _uuid.v4();
  final fb = _FB(catId, now);
  fb.relation('size_ref', 'Size', const ['size'], required_: true);
  fb.relation('creature_type_ref', 'Creature Type', const ['creature-type'], required_: true);
  fb.text('tags_line', 'Tags (e.g. "(goblinoid)")');
  fb.textarea('description', 'Description');
  fb.relation('alignment_ref', 'Alignment', const ['alignment']);
  // Audit B10: `alignment_ref` is a single Tier-0 relation, so "any alignment"
  // and "chaotic neutral or chaotic evil" have no home in it. They ship as
  // prose beside a null ref rather than as a coerced pick.
  fb.text('alignment_note', 'Alignment Note');
  // Combat
  fb.integer('ac', 'AC', required_: true, min: 0, max: 30, g: grpCombat);
  fb.text('ac_note', 'AC Note', g: grpCombat);
  fb.integer('initiative_modifier', 'Init Mod', required_: true, g: grpCombat);
  fb.integer('initiative_score', 'Initiative Score', required_: true, g: grpCombat);
  fb.integer('hp_average', 'HP (avg)', required_: true, min: 0, g: grpCombat);
  fb.dice('hp_dice', 'HP Dice', required_: true, g: grpCombat);
  fb.integer('speed_walk_ft', 'Walk (ft)', required_: true, min: 0, g: grpCombat);
  fb.integer('speed_burrow_ft', 'Burrow (ft)', min: 0, g: grpCombat);
  fb.integer('speed_climb_ft', 'Climb (ft)', min: 0, g: grpCombat);
  fb.integer('speed_fly_ft', 'Fly (ft)', min: 0, g: grpCombat);
  fb.integer('speed_swim_ft', 'Swim (ft)', min: 0, g: grpCombat);
  fb.boolean('can_hover', 'Hover', g: grpCombat);
  // Abilities
  fb.statBlock('stat_block', 'Ability Scores');
  fb.proficiencyTable('save_bonuses', 'Saves',
      g: grpCombat, defaultValue: proficiencyTableDefault(kDnd5eSavingThrows));
  fb.proficiencyTable('skill_bonuses', 'Skills',
      g: grpCombat, defaultValue: proficiencyTableDefault(kDnd5eSkills));
  // Defenses
  fb.relation('resistance_refs', 'Resistances', const ['damage-type'], isList: true, g: grpResistances);
  fb.relation('vulnerability_refs', 'Vulnerabilities', const ['damage-type'], isList: true, g: grpResistances);
  fb.relation('damage_immunity_refs', 'Damage Immunities', const ['damage-type'], isList: true, g: grpResistances);
  fb.relation('condition_immunity_refs', 'Condition Immunities', const ['condition'], isList: true, g: grpResistances);
  // R3 / F-pass0-19: the source splits the qualifier off the list — the three
  // physical types sit in `damage_resistances` while "from nonmagical attacks"
  // lives in a boolean beside them. A flat ref list cannot hold it, so the
  // source's own display sentence ships alongside, `alignment_note`-style.
  fb.text('resistance_note', 'Resistance Note', g: grpResistances);
  fb.text('immunity_note', 'Immunity Note', g: grpResistances);
  // Senses & Languages
  fb.rangedSenseList('senses', 'Senses (sense + range)', g: grpSensesLanguages);
  fb.integer('passive_perception', 'Passive Perception', required_: true, min: 0, max: 30, g: grpSensesLanguages);
  fb.relation('language_refs', 'Languages', const ['language'], isList: true, g: grpSensesLanguages);
  fb.integer('telepathy_ft', 'Telepathy (ft)', min: 0, g: grpSensesLanguages);
  // R3 / F-pass0-20: "understands Common but can't speak" is a language line
  // no `language_refs` list can state. Same shape as `resistance_note`.
  fb.text('language_note', 'Language Note', g: grpSensesLanguages);
  // Meta
  fb.enum_('cr', 'Challenge Rating',
      const ['0', '1/8', '1/4', '1/2', '1', '2', '3', '4', '5', '6', '7', '8', '9', '10', '11', '12', '13', '14', '15', '16', '17', '18', '19', '20', '21', '22', '23', '24', '25', '26', '27', '28', '29', '30'],
      required_: true, g: grpMeta);
  fb.integer('xp', 'XP', required_: true, min: 0, g: grpMeta);
  fb.integer('proficiency_bonus', 'Proficiency Bonus', required_: true, min: 2, max: 9, g: grpMeta);
  // DMG p.273-275 CR estimator. Reads `ac` + `hp_average` off the same
  // entity and prompts the author for offensive inputs (attack bonus,
  // average DPR). Renders defensive / offensive / suggested CR + XP.
  fb.crCalculator('cr_helper', 'CR Helper');
  // Traits / actions — NPC parite (typed refs)
  fb.relation('trait_refs', 'Traits', const ['trait'], isList: true, g: grpTraitsActions);
  fb.relation('action_refs', 'Actions', const ['creature-action'], isList: true, required_: true, g: grpTraitsActions);
  fb.relation('bonus_action_refs', 'Bonus Actions', const ['creature-action'], isList: true, g: grpTraitsActions);
  fb.relation('reaction_refs', 'Reactions', const ['creature-action'], isList: true, g: grpTraitsActions);
  fb.integer('legendary_action_uses', 'Legendary Action Uses', min: 0, max: 5, g: grpTraitsActions);
  fb.relation('legendary_action_refs', 'Legendary Actions', const ['creature-action'], isList: true, g: grpTraitsActions);
  fb.relation('lair_action_refs', 'Lair Actions', const ['creature-action'], isList: true, g: grpTraitsActions);
  fb.markdown('traits_md', 'Traits & Features', g: grpTraitsActions);
  fb.relation('spell_refs', 'Spells', const ['spell'], isList: true, g: grpSpells);
  fb.markdown('spells_md', 'Spellcasting', g: grpSpells);
  fb.relation('gear_refs', 'Gear', const ['adventuring-gear', 'weapon', 'armor'], isList: true, g: grpTraitsActions);
  fb.markdown('equipment_md', 'Equipment & Gear', g: grpTraitsActions);

  return _mk(
    schemaId: schemaId,
    categoryId: catId,
    name: 'Monster',
    slug: 'monster',
    color: '#d32f2f',
    icon: 'coronavirus',
    fields: fb.out,
    groups: const [
      FieldGroup(groupId: grpIdentity, name: 'Identity', gridColumns: 2, orderIndex: 0),
      FieldGroup(groupId: grpAbilityScores, name: 'Ability Scores', gridColumns: 1, orderIndex: 1),
      FieldGroup(groupId: grpCombat, name: 'Combat', gridColumns: 2, orderIndex: 2),
      FieldGroup(groupId: grpResistances, name: 'Defenses', gridColumns: 2, orderIndex: 3),
      FieldGroup(groupId: grpSensesLanguages, name: 'Senses & Languages', gridColumns: 2, orderIndex: 4),
      FieldGroup(groupId: grpMeta, name: 'Meta', gridColumns: 2, orderIndex: 5),
      FieldGroup(groupId: grpTraitsActions, name: 'Traits & Actions', gridColumns: 1, orderIndex: 6),
      FieldGroup(groupId: grpSpells, name: 'Spellcasting', gridColumns: 1, orderIndex: 7),
    ],
    orderIndex: orderIndex,
    now: now,
    allowedInSections: const ['encounter', 'mindmap', 'worldmap', 'projection'],
    filterFieldKeys: const ['cr', 'creature_type_ref'],
  );
}

EntityCategorySchema _traitCategory(String schemaId, String now, int orderIndex) {
  final catId = _uuid.v4();
  final fb = _FB(catId, now);
  fb.text('source', 'Source', help: 'Origin (race, class, monster name, …)');
  fb.enum_('trait_kind', 'Trait Kind', const [
    'Passive',
    'Sense',
    'Defensive',
    'Movement',
    'Spellcasting',
    'Other',
  ]);
  fb.markdown('description', 'Description (narrative)', g: grpRules);
  fb.markdown('benefits', 'Flavor / Edge Cases (narrative)', g: grpRules);
  // Player-facing? Narrative class/species traits are auto-granted and should
  // not appear in any player-picker UI. Default false to keep the trait
  // catalogue out of choice surfaces unless explicitly opted in.
  fb.boolean('chooseable', 'Player-Chooseable',
      defaultValue: false, g: grpIdentity);
  // No "auto-granted by" field — same rule as Feat. A trait is handed out by
  // the `granted_trait_refs` on a class/subclass `features` row, or by
  // `species.trait_refs` / `subspecies.trait_refs`.
  // A trait is the species/monster analogue of a feat, so it carries the same
  // block. `traits: false` — a trait granting other traits invites cycles.
  fb.grantBlock(traits: false);

  return _mk(
    schemaId: schemaId,
    categoryId: catId,
    name: 'Trait',
    slug: 'trait',
    color: '#7e57c2',
    icon: 'auto_awesome',
    fields: fb.out,
    groups: [
      const FieldGroup(groupId: grpIdentity, name: 'Identity', gridColumns: 2, orderIndex: 0),
      const FieldGroup(groupId: grpRules, name: 'Rules', gridColumns: 1, orderIndex: 1),
      ...grantGroups(2),
    ],
    orderIndex: orderIndex,
    now: now,
    filterFieldKeys: const ['trait_kind', 'source'],
  );
}

EntityCategorySchema _creatureActionCategory(String schemaId, String now, int orderIndex) {
  final catId = _uuid.v4();
  final fb = _FB(catId, now);
  fb.text('source', 'Source', help: 'Origin (monster, NPC, class, …)');
  fb.enum_('action_type', 'Action Type', const [
    'Action',
    'Bonus Action',
    'Reaction',
    'Legendary Action',
    'Lair Action',
    'Mythic Action',
    'Free',
  ], required_: true);
  fb.enum_('recharge_kind', 'Recharge Kind',
      const ['None', 'Roll', 'Short Rest', 'Long Rest', 'Day', 'Dawn', 'Dusk']);
  fb.integer('recharge_min_roll', 'Recharge Min Roll', min: 1, max: 6,
      help: 'Roll d6; success if ≥ this. e.g. 5 means "Recharge 5–6"');
  fb.text('recharge', 'Recharge (narrative)', help: 'Free-form fallback');
  fb.integer('uses_per_day', 'Uses / Day', min: 0);
  // R3 / F-pass0-28: a legendary action can cost more than one of the
  // creature's per-round legendary actions. Absent = the default 1.
  fb.integer('legendary_action_cost', 'Legendary Action Cost',
      min: 1, max: 5, g: grpRules,
      help: 'Legendary actions this one spends (default 1)');
  fb.boolean('is_attack', 'Is Attack');
  fb.enum_('attack_kind', 'Attack Kind', const [
    'Melee Weapon',
    'Ranged Weapon',
    'Melee Spell',
    'Ranged Spell',
  ]);
  fb.integer('attack_bonus', 'Attack Bonus');
  fb.integer('reach_ft', 'Reach (ft)', min: 0);
  fb.integer('range_normal_ft', 'Range Normal (ft)', min: 0);
  fb.integer('range_long_ft', 'Range Long (ft)', min: 0);
  fb.dice('damage_dice', 'Damage Dice');
  fb.relation('damage_type_ref', 'Damage Type', const ['damage-type']);
  fb.integer('save_dc', 'Save DC', min: 1, max: 30);
  fb.relation('save_ability_ref', 'Save Ability', const ['ability']);
  // Conditions inflicted on hit / failed save (e.g. Stinking Cloud → Poisoned).
  fb.relation('applied_condition_refs', 'Applied Conditions', const ['condition'],
      isList: true, g: grpRules);
  // Multi-target / multi-effect actions (e.g. Dragon Breath cone, multiple
  // damage rolls, secondary save effect). Mirrors Spell.effects.
  fb.spellEffectList('effects', 'Effect Rows (typed)', g: grpRules);
  fb.markdown('description', 'Description (narrative)', required_: true, g: grpRules);

  return _mk(
    schemaId: schemaId,
    categoryId: catId,
    name: 'Action',
    slug: 'creature-action',
    color: '#ef6c00',
    icon: 'flash_on',
    fields: fb.out,
    groups: const [
      FieldGroup(groupId: grpIdentity, name: 'Identity', gridColumns: 2, orderIndex: 0),
      FieldGroup(groupId: grpRules, name: 'Rules', gridColumns: 1, orderIndex: 1),
    ],
    orderIndex: orderIndex,
    now: now,
    filterFieldKeys: const ['action_type', 'source'],
  );
}

EntityCategorySchema _animalCategory(String schemaId, String now, int orderIndex) {
  // Animal shares Monster's shape (design §5.2 p254-343). Same fields, own slug
  // so the Beast listing on p344 filters cleanly.
  final monster = _monsterCategory(schemaId, now, orderIndex);
  // Rebuild with animal-specific identity, keep field shape identical.
  final catId = _uuid.v4();
  final rebuilt = [
    for (final f in monster.fields)
      f.copyWith(
        fieldId: _uuid.v4(),
        categoryId: catId,
      ),
  ];
  return monster.copyWith(
    categoryId: catId,
    name: 'Animal',
    slug: 'animal',
    color: '#4caf50',
    icon: 'cruelty_free',
    orderIndex: orderIndex,
    fields: rebuilt,
    filterFieldKeys: const ['cr'],
  );
}

// PR-6 (2026-04-29): SRD 2024 s.24 higher-level start bundles. PC creation
// reads matching row by `starting_level` (1/5/11/17) to grant gold + magic
// items. Authors can homebrew custom tiers.
EntityCategorySchema _starterBundleCategory(String schemaId, String now, int orderIndex) {
  final catId = _uuid.v4();
  final fb = _FB(catId, now);
  fb.integer('starting_level', 'Starting Level', required_: true, min: 1, max: 20);
  fb.integer('starting_gold_gp', 'Starting Gold (gp)', required_: true, min: 0);
  fb.relation('magic_item_choice_refs', 'Magic Item Choices', const ['magic-item'], isList: true);
  fb.integer('magic_item_choice_count', 'Magic Item Pick Count', min: 0, max: 10);
  fb.relation('granted_magic_items', 'Auto-Granted Magic Items', const ['magic-item'], isList: true);
  fb.markdown('notes', 'Notes', g: grpRules);

  return _mk(
    schemaId: schemaId,
    categoryId: catId,
    name: 'Starter Bundle',
    slug: 'starter-bundle',
    color: '#ffa726',
    icon: 'inventory_2',
    fields: fb.out,
    groups: const [
      FieldGroup(groupId: grpIdentity, name: 'Bundle', gridColumns: 2, orderIndex: 0),
      FieldGroup(groupId: grpRules, name: 'Notes', gridColumns: 1, orderIndex: 1),
    ],
    orderIndex: orderIndex,
    now: now,
    filterFieldKeys: const ['starting_level'],
  );
}
