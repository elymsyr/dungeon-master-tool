import '../entities/entity.dart';
import '../entities/schema/builtin/builtin_dnd5e_v2_schema.dart';
import '../entities/schema/builtin/content.dart' show tier1Slugs;
import '../entities/schema/builtin/groups.dart';
import '../entities/schema/builtin/lookups.dart'
    show dmAuthoredLookupSlugs, tier0Slugs;
import '../entities/schema/dnd5e_constants.dart' show kDnd5eAbilities;
import '../entities/schema/encounter_config.dart';
import '../entities/schema/entity_category_schema.dart';
import '../entities/schema/field_schema.dart';
import '../entities/schema/world_schema.dart';
import '../entities/schema/world_schema_hash.dart';
import '../value_objects/map_image.dart' show kMapImageCategorySlug;
import 'free_encounter.dart' show builtinBattlemapFields, encounterSection;
import 'free_field_styles.dart';
import 'free_grants.dart' show LevelMode;
import 'free_srd_levels.dart';
import 'free_srd_texts.dart' show srdStartingAtHigherLevels;
import 'template_edit.dart' show playerCardFieldKey, syncPresets;

/// The one gate between the built-in and the free code paths
/// (docs/free-template/ROADMAP.md K3).
bool isFreeTemplate(WorldSchema schema) => schema.freeRootId != null;

/// Id of the ready-made SRD free template: the built-in template's copy,
/// generated from code like the built-in one and never stored.
const srdFreeTemplateId = 'builtin-dnd5e-srd-free';

/// The ready-made SRD free template (read-only; copy it to edit).
final WorldSchema srdFreeTemplate = copyAsFreeTemplate(
  generateBuiltinDnd5eV2Schema().schema,
  id: srdFreeTemplateId,
  name: 'D&D 5e (SRD 5.2.1) - Free Template',
  now: '2026-10-22T00:00:00.000Z',
);

/// The templates the app ships: viewed and copied, never edited or deleted.
bool isBuiltinTemplate(WorldSchema schema) =>
    schema.schemaId == builtinDnd5eV2SchemaId ||
    schema.schemaId == srdFreeTemplateId;

/// True when [schema] descends from the built-in SRD template.
bool isSrdLineage(WorldSchema schema) =>
    schema.freeRootId == builtinDnd5eV2SchemaId;

/// The codex sidebar group the built-in slug lists give [slug] (0 lookups,
/// 1 content, 2 DM; anything else is 2). Same rule as the sidebar's
/// `_tierFor`; a free category's own `tier` wins over it.
int builtinTier(String slug) {
  if (tier0Slugs.contains(slug) && !dmAuthoredLookupSlugs.contains(slug)) {
    return 0;
  }
  return tier1Slugs.contains(slug) ? 1 : 2;
}

/// The SRD copy's Combat stats block (DESIGN §16.2, D36): the built-in
/// `combat_stats` keys, plus Conditions; Speed, CR and the level leave it.
const _srdCombat = CombatStatsSpec(
  values: [
    CombatValue(key: 'ac', label: 'AC'),
    CombatValue(
      key: 'initiative',
      label: 'Initiative',
      type: CombatValueType.dice,
    ),
    CombatValue(key: 'xp', label: 'XP', encounter: false),
    CombatValue(
      key: 'conditions',
      label: 'Conditions',
      type: CombatValueType.cards,
      targets: ['condition'],
    ),
  ],
);

/// Built-in categories that join the encounter without a Combat stats
/// block; the SRD copy takes them out of it (ROADMAP Faz 9: the built-in
/// encounter gives them a stand-in 10 HP / 10 AC).
const _noCombatSlugs = {'encounter', 'trap'};

/// Monster and animal cards keep their combat values in flat fields; the
/// copy gives them the block (the converter fills it from those fields,
/// §16.3) instead.
const _flatCombatSlugs = {'monster', 'animal'};
const _flatCombatKeys = {'ac', 'hp_average', 'initiative_modifier'};

/// A field the SRD copy adds beside [f]: the same group and timestamps.
FieldSchema _added(
  FieldSchema f, {
  required String id,
  required String key,
  required String label,
  required FieldType type,
  Map<String, dynamic>? config,
  int span = 1,
}) => FieldSchema(
  fieldId: id,
  categoryId: f.categoryId,
  fieldKey: key,
  label: label,
  fieldType: type,
  groupId: f.groupId,
  gridColumnSpan: span,
  styleConfig: config,
  createdAt: f.createdAt,
  updatedAt: f.updatedAt,
);

/// [f] as an SRD copy holds it (ROADMAP §6): nothing when it is dropped, a
/// free style for the types converted so far (with the fields that come
/// out of it), else unchanged (a kept SRD type, converted in a later
/// phase). Card data is not touched; the free styles read the SRD shapes
/// as they are (`free_field_styles.dart`).
Iterable<FieldSchema> _srdCopyFields(
  FieldSchema f,
  EntityCategorySchema cat,
) sync* {
  if (_srdDroppedKeys.contains(f.fieldKey) ||
      (_srdDroppedFields[cat.slug]?.contains(f.fieldKey) ?? false)) {
    return;
  }
  if (_flatCombatSlugs.contains(cat.slug) &&
      _flatCombatKeys.contains(f.fieldKey)) {
    // The block takes the place of the first of them.
    if (f.fieldKey == 'ac') {
      yield _srdCombat.applyTo(
        _added(
          f,
          id: '${cat.categoryId}-combat',
          key: 'combat_stats',
          label: 'Combat Stats',
          type: FieldType.combatStats,
          span: 2,
        ),
      );
    }
    return;
  }
  if (f.fieldType == FieldType.combatStats) {
    yield _srdCombat.applyTo(f.copyWith(defaultValue: null));
    // Out of the block, as numbers (D36).
    yield _added(
      f,
      id: '${f.fieldId}-speed',
      key: 'speed',
      label: 'Speed',
      type: FieldType.integer,
      config: const {srdReadKey: 'speed'},
    );
    if (cat.slug == 'npc') {
      yield _added(
        f,
        id: '${f.fieldId}-cr',
        key: 'cr',
        label: 'CR',
        type: FieldType.float_,
        config: const {srdReadKey: 'cr'},
      );
    }
    return;
  }
  // Feats are a card list like the Traits, just above them.
  final player = cat.slug == 'player-character';
  if (player && f.fieldKey == 'feats') return;
  if (player && f.fieldKey == 'trait_refs') {
    final feats = cat.fields.where((x) => x.fieldKey == 'feats').firstOrNull;
    final moved = feats == null ? null : _srdCopyField(feats, cat);
    if (moved != null) yield moved.copyWith(groupId: f.groupId);
  }
  final one = _srdCopyField(f, cat);
  if (one != null) yield one;
  // The built-in kept the lineage on the character model; the copy links
  // it beside Species, so its Level table reaches the character (Faz 7b).
  if (cat.slug == 'player-character' && f.fieldKey == 'species_ref') {
    yield f.copyWith(
      fieldId: '${f.fieldId}-subspecies',
      fieldKey: 'subspecies_ref',
      label: 'Subspecies',
      isRequired: false,
      validation: const FieldValidation(allowedTypes: ['subspecies']),
    );
  }
}

FieldSchema? _srdCopyField(FieldSchema f, EntityCategorySchema cat) {
  FieldSchema table(List<TableColumn> columns) => f.copyWith(
    fieldType: FieldType.table,
    styleConfig: TableSpec(columns: columns).toConfig(),
  );
  FieldSchema srd(FieldType type, String read) => f.copyWith(
    fieldType: type,
    defaultValue: null,
    styleConfig: {srdReadKey: read},
  );
  const level = TableColumn(
    key: 'level',
    label: 'Level',
    type: TableColumnType.number,
  );
  return switch (f.fieldType) {
    FieldType.crCalculator => null,
    FieldType.statBlock => f.copyWith(
      fieldType: FieldType.statTable,
      styleConfig: StatTableSpec(
        stats: [for (final a in kDnd5eAbilities) (key: a, label: a)],
        // Species / feat bonuses are plain values (DESIGN §16.2).
        showModifier: f.fieldKey != 'ability_bonuses',
      ).toConfig(),
    ),
    FieldType.proficiencyTable => f.copyWith(
      fieldType: FieldType.skillTable,
      defaultValue: null,
      styleConfig: _skillSpec(f, cat).toConfig(),
    ),
    // The player card's class levels give way to the main level (§16.1).
    FieldType.levelTable when f.fieldKey == 'class_levels' => f.copyWith(
      fieldType: FieldType.characterLevel,
      fieldKey: playerCardFieldKey(FieldType.characterLevel),
      label: 'Level',
      gridColumnSpan: 1,
    ),
    // The slot grid's slots arrive in the Pool (D38); the class's Level
    // table grants them (Faz 7b).
    FieldType.spellSlotGrid => f.copyWith(
      fieldType: FieldType.autoResources,
      fieldKey: playerCardFieldKey(FieldType.autoResources),
      label: 'Pool',
    ),
    FieldType.slot => f.copyWith(
      fieldType: FieldType.resource,
      styleConfig: const ResourceSpec(boxes: true).toConfig(),
    ),
    // The level system (Faz 7b, DESIGN §16.3): read from the SRD shapes.
    FieldType.classFeatures => srd(FieldType.progressionTable, srdClassFeatures),
    FieldType.spellsAtLevel => srd(FieldType.progressionTable, srdSpellsAtLevel),
    FieldType.resourcePoolGrants => srd(FieldType.grantHolder, srdResourcePools),
    // Its slots are the class's Level table rows.
    FieldType.spellSlotProgression => null,
    FieldType.levelTable => table(const [
      level,
      TableColumn(key: 'value', label: 'Value', type: TableColumnType.number),
    ]),
    FieldType.rangedSenseList => table(const [
      TableColumn(
        key: 'sense_ref',
        label: 'Sense',
        type: TableColumnType.relation,
        targets: ['sense'],
      ),
      TableColumn(
        key: 'range_ft',
        label: 'Range (ft)',
        type: TableColumnType.number,
      ),
    ]),
    FieldType.spellEffectList => table(const [
      TableColumn(
        key: 'kind',
        label: 'Kind',
        type: TableColumnType.choice,
        options: ['damage', 'heal', 'condition', 'buff', 'debuff'],
      ),
      TableColumn(key: 'dice', label: 'Dice', type: TableColumnType.dice),
      TableColumn(
        key: 'type_ref',
        label: 'Damage Type',
        type: TableColumnType.relation,
        targets: ['damage-type'],
      ),
      TableColumn(
        key: 'save_ability_ref',
        label: 'Save',
        type: TableColumnType.relation,
        targets: ['ability'],
      ),
      TableColumn(
        key: 'save_effect',
        label: 'Save Effect',
        type: TableColumnType.choice,
        options: ['none', 'half', 'negate', 'partial'],
      ),
    ]),
    FieldType.equipmentChoiceGroups ||
    FieldType.playerChoices ||
    FieldType.subspeciesOptions => f.copyWith(
      fieldType: FieldType.markdown,
      defaultValue: null,
    ),
    _ => f,
  };
}

/// An SRD skill / save table as a Skill table: the template holds the
/// names and their default stat, read from the category's stat table; a
/// mark adds the card's proficiency bonus (D32).
SkillTableSpec _skillSpec(FieldSchema f, EntityCategorySchema cat) =>
    SkillTableSpec(
      rows: [
        for (final r in storedTableRows(f.defaultValue))
          {tableRowId: r['name'], 'name': r['name'], 'ability': r['ability']},
      ],
      stat: cat.fields
          .where((x) => x.fieldType == FieldType.statBlock)
          .firstOrNull
          ?.fieldKey,
      bonus: cat.fields.any((x) => x.fieldKey == 'proficiency_bonus')
          ? 'proficiency_bonus'
          : null,
    );

/// The SRD copy's presets (DESIGN §16.1): skills, saving throws and ability
/// scores, each built from the first such field (the player card's first)
/// and bound to every such field. The fields keep their SRD keys (a
/// monster's `skill_bonuses`), so SRD cards read as they are.
WorldSchema _withSrdPresets(WorldSchema schema, String now) {
  String? kindOf(FieldSchema f) => switch (f.fieldType) {
    FieldType.skillTable => f.fieldKey.startsWith('sav') ? 'saves' : 'skills',
    FieldType.statTable when f.fieldKey == 'stat_block' => 'stats',
    FieldType.combatStats => 'combat',
    _ => null,
  };
  final presets = <String, FieldSchema>{};
  for (final c in [
    ...schema.categories.where((c) => c.isPlayerCard == true),
    ...schema.categories.where((c) => c.isPlayerCard != true),
  ]) {
    for (final f in c.fields) {
      final kind = kindOf(f);
      if (kind == null) continue;
      presets.putIfAbsent(
        kind,
        () => f.copyWith(
          fieldId: '${schema.schemaId}-preset-$kind',
          categoryId: '',
          groupId: null,
          orderIndex: 0,
          gridColumnSpan: 1,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }
  }
  return syncPresets(
    schema.copyWith(
      presets: [...presets.values],
      categories: [
        for (final c in schema.categories)
          c.copyWith(
            fields: [
              for (final f in c.fields)
                switch (kindOf(f)) {
                  final kind? => f.copyWith(presetId: presets[kind]!.fieldId),
                  null => f,
                },
            ],
          ),
      ],
    ),
  );
}

/// Built-in categories the SRD copy leaves out (SRD-FREE-ALANLAR §5.14):
/// their only users were fields the copy turned into text.
const _srdDroppedSlugs = {
  'duration-unit',
  'casting-time-unit',
  'casting-component',
  // The engine's keys (`state:raging`, `pool:rage_uses`); the pools are
  // named in the Grants. No SRD body slots; the guide holds the bundles.
  'character-state',
  'resource-pool',
  'body-slot',
  'starter-bundle',
};

/// Fields the SRD copy leaves out of a category it does not lay out
/// (§5.13, §5.14): empty, or the engine's. `icon_name` / `color` go from
/// every lookup.
const _srdDroppedKeys = {'icon_name', 'color'};
const _srdDroppedFields = {
  'condition': {'stacks', 'ends_on', 'grants_incapacitated'},
  'weapon-property': {'mechanic_kind'},
  'weapon-mastery': {'effect_kind', 'effect_value', 'save_ability'},
  'damage-type': {'is_physical', 'bypassable_by_magical'},
  'creature-type': {'default_skills_note'},
  'language': {'script'},
  'magic-item-category': {'crafting_tool_ref'},
  'sense': {'default_range_ft'},
  'ability': {'order_index'},
  'skill': {'examples'},
  // The Combat stats block holds the conditions and the initiative.
  'player-character': {'current_conditions', 'extra_hp', 'trinket_ref'},
  'npc': {'initiative_modifier'},
};

/// The categories the SRD copy lays out as the SRD writes them
/// (SRD-FREE-ALANLAR §5): the fields that stay, in the SRD's order, as
/// `(key, span, label)`. A labelled key is a new text line beside the
/// first field; the free SRD package writes its value (`free_srd_pack.dart`).
const _srdLayouts = <String, List<(String, int, String?)>>{
  'spell': [
    ('level', 1, null),
    ('school_ref', 1, null),
    ('class_refs', 2, null),
    ('casting_time', 2, 'Casting Time'),
    ('range', 2, 'Range'),
    ('components', 2, 'Components'),
    ('duration', 2, 'Duration'),
    ('is_ritual', 1, null),
    ('requires_concentration', 1, null),
    ('description', 1, null),
  ],
  'feat': [
    ('category_ref', 1, null),
    ('prerequisite', 2, null),
    ('benefits', 2, null),
    ('granted_spells_at_level', 2, null),
    ('resource_pool_grants', 2, null),
  ],
  'trait': [
    ('trait_kind', 1, null),
    ('description', 2, null),
    ('resource_pool_grants', 2, null),
  ],
  'species': [
    ('creature_type_ref', 1, null),
    ('size', 1, 'Size'),
    ('speed_ft', 1, null),
    ('traits', 2, 'Traits'),
    ('resource_pool_grants', 2, null),
  ],
  'subspecies': [
    ('parent_species_ref', 1, null),
    ('granted_spells_at_level', 2, null),
    ('resource_pool_grants', 2, null),
  ],
  'class': [
    ('complexity', 1, null),
    ('primary_ability', 1, 'Primary Ability'),
    ('hit_die', 1, null),
    ('saving_throw_refs', 1, null),
    ('skill_proficiencies', 2, 'Skill Proficiencies'),
    ('weapon_proficiencies', 1, 'Weapon Proficiencies'),
    ('tool_proficiencies', 1, 'Tool Proficiencies'),
    ('armor_training_refs', 1, null),
    ('casting_ability_ref', 1, null),
    ('equipment_choice_groups', 2, null),
    ('becoming', 2, 'Becoming a …'),
    ('features', 2, null),
    ('cantrips_known_by_level', 1, null),
    ('prepared_spells_by_level', 1, null),
  ],
  'subclass': [
    ('parent_class_ref', 1, null),
    ('granted_at_level', 1, null),
    ('flavor_description', 2, null),
    ('features', 2, null),
  ],
  'background': [
    ('ability_score_options', 2, null),
    ('origin_feat_ref', 1, null),
    ('granted_skill_refs', 1, null),
    ('tool_proficiency', 1, 'Tool Proficiency'),
    ('equipment_choice_groups', 2, null),
    ('grants', 2, 'Grants'),
  ],
  'monster': _srdStatBlock,
  'animal': _srdStatBlock,
  'creature-action': [
    ('action_type', 1, null),
    ('damage_dice', 1, null),
    ('description', 2, null),
  ],
  'magic-item': [
    ('magic_category_ref', 1, null),
    ('rarity_ref', 1, null),
    ('requires_attunement', 1, null),
    ('attunement_prereq', 1, null),
    ('base_item_ref', 1, null),
    ('charges_max', 1, null),
    ('charge_regain', 1, null),
    ('effects', 2, null),
    ('cost_gp', 1, null),
    ('weight_lb', 1, null),
  ],
  'weapon': [
    ('category_ref', 1, null),
    ('damage_dice', 1, null),
    ('damage_type_ref', 1, null),
    ('property_refs', 1, null),
    ('mastery_ref', 1, null),
    ('normal_range_ft', 1, null),
    ('long_range_ft', 1, null),
    ('versatile_damage_dice', 1, null),
    ('ammunition_type_ref', 1, null),
    ('cost_gp', 1, null),
    ('weight_lb', 1, null),
  ],
  'armor': [
    ('category_ref', 1, null),
    ('armor_class', 1, 'Armor Class'),
    ('strength_requirement', 1, null),
    ('stealth_disadvantage', 1, null),
    ('cost_gp', 1, null),
    ('weight_lb', 1, null),
  ],
  'tool': [
    ('category_ref', 1, null),
    ('variant_of_ref', 1, null),
    ('ability_ref', 1, null),
    ('utilize_description', 2, null),
    ('craft', 2, 'Craft'),
    ('cost_gp', 1, null),
    ('weight_lb', 1, null),
  ],
  'adventuring-gear': [
    ('cost_cp', 1, null),
    ('weight_lb', 1, null),
    ('utilize_description', 2, null),
    ('focus_kind_ref', 1, null),
  ],
  'pack': [
    ('cost_gp', 1, null),
    ('weight_lb', 1, null),
    ('contents', 2, null),
  ],
};

/// A monster's stat block (§5.10): AC · HP · Speed · Initiative, the
/// ability scores, defenses, senses, CR, then the traits and actions.
const _srdStatBlock = [
  ('size_ref', 1, null),
  ('creature_type_ref', 1, null),
  ('tags_line', 1, null),
  ('alignment_ref', 1, null),
  ('combat_stats', 2, null),
  ('hp_dice', 1, null),
  ('speed', 1, 'Speed'),
  ('stat_block', 2, null),
  ('save_bonuses', 2, null),
  ('skill_bonuses', 2, null),
  ('resistance_refs', 1, null),
  ('vulnerability_refs', 1, null),
  ('damage_immunity_refs', 1, null),
  ('condition_immunity_refs', 1, null),
  ('senses', 2, null),
  ('passive_perception', 1, null),
  ('language_refs', 1, null),
  ('telepathy_ft', 1, null),
  ('cr', 1, null),
  ('proficiency_bonus', 1, null),
  ('trait_refs', 1, null),
  ('action_refs', 1, null),
  ('bonus_action_refs', 1, null),
  ('reaction_refs', 1, null),
  ('legendary_action_uses', 1, null),
  ('legendary_action_refs', 1, null),
  ('gear_refs', 1, null),
];

/// The groups a stat block's fields move to, and the groups' order, so the
/// card reads in the SRD's order: Speed with AC and HP, the saves and
/// skills with the ability scores, all of them before the defenses.
const _srdStatBlockGroups = {
  'speed': grpCombat,
  'save_bonuses': grpAbilityScores,
  'skill_bonuses': grpAbilityScores,
};
const _srdStatBlockGroupOrder = [
  grpIdentity,
  grpCombat,
  grpAbilityScores,
  grpResistances,
  grpSensesLanguages,
  grpMeta,
  grpTraitsActions,
  grpSpells,
];

/// The new lines a layout writes as other than one line of text.
const _srdLineTypes = {
  'traits': FieldType.markdown,
  'becoming': FieldType.markdown,
  'grants': FieldType.grantHolder,
};

/// The SRD copy's own names for the fields a layout keeps: the SRD's
/// headings, and Grants for the field that now carries the granted cards.
const _srdLabels = <String, Map<String, String>>{
  'feat': {
    'prerequisite': 'Prerequisite',
    'benefits': 'Benefits',
    'resource_pool_grants': 'Grants',
  },
  'trait': {'description': 'Description', 'resource_pool_grants': 'Grants'},
  'species': {'speed_ft': 'Speed', 'resource_pool_grants': 'Grants'},
  'subspecies': {'resource_pool_grants': 'Grants'},
  'class': {
    'hit_die': 'Hit Point Die',
    'casting_ability_ref': 'Spellcasting Ability',
    'equipment_choice_groups': 'Starting Equipment',
    'features': 'Features',
    'cantrips_known_by_level': 'Cantrips',
  },
  'subclass': {'features': 'Features'},
  'monster': {'senses': 'Senses'},
  'animal': {'senses': 'Senses'},
  'creature-action': {'description': 'Description'},
  'magic-item': {
    'attunement_prereq': 'Attunement Prerequisite',
    'effects': 'Effects',
  },
  'pack': {'contents': 'Contents'},
  'tool': {'utilize_description': 'Utilize'},
  'adventuring-gear': {'utilize_description': 'Utilize'},
  'background': {
    'ability_score_options': 'Ability Scores',
    'origin_feat_ref': 'Feat',
    'granted_skill_refs': 'Skill Proficiencies',
    'equipment_choice_groups': 'Equipment',
  },
};

/// [cat]'s fields in the SRD copy, numbered in card order (the copy adds
/// fields beside the ones it converts).
List<FieldSchema> _srdCopyCategoryFields(EntityCategorySchema cat) {
  final sorted = [...cat.fields]
    ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
  var out = [for (final f in sorted) ..._srdCopyFields(f, cat)];
  if (_srdLayouts[cat.slug] case final layout?) {
    final byKey = {for (final f in out) f.fieldKey: f};
    out = [
      for (final (key, span, label) in layout)
        if (label == null)
          byKey[key]!.copyWith(
            gridColumnSpan: span,
            label: _srdLabels[cat.slug]?[key] ?? byKey[key]!.label,
          )
        else
          _added(
            out.first,
            id: '${cat.categoryId}-$key',
            key: key,
            label: label,
            type: _srdLineTypes[key] ?? FieldType.text,
            span: span,
          ),
    ];
  }
  final statBlock = identical(_srdLayouts[cat.slug], _srdStatBlock);
  return [
    for (final (i, f) in out.indexed)
      f.copyWith(
        orderIndex: i,
        groupId: statBlock
            ? _srdStatBlockGroups[f.fieldKey] ?? f.groupId
            : f.groupId,
      ),
  ];
}

/// [source] copied as a new free template [id] named [name]. Works for the
/// built-in template (SRD copy, DESIGN §16) and for a free one (the lineage
/// root is kept). Category and field ids are kept: they are scoped to the
/// schema. The original hash is frozen here, at creation.
WorldSchema copyAsFreeTemplate(
  WorldSchema source, {
  required String id,
  required String name,
  required String now,
}) {
  final fromBuiltin = !isFreeTemplate(source);
  final copy = source.copyWith(
    schemaId: id,
    name: name,
    freeRootId: source.freeRootId ?? source.schemaId,
    createdAt: now,
    updatedAt: now,
    originalHash: null,
    // DESIGN §14: the Combat Stats preset (`_withSrdPresets`), sorted by its
    // Initiative (a Dice value), maps from Location.
    encounterConfig: fromBuiltin
        ? EncounterConfig(
            combatPresetId: '$id-preset-combat',
            battlemapFields: builtinBattlemapFields,
          )
        : source.encounterConfig,
    categories: [
      for (final c in source.categories)
        if (!fromBuiltin || !_srdDroppedSlugs.contains(c.slug))
          _copyCategory(c, id, fromBuiltin),
    ],
  );
  final out = fromBuiltin ? _withSrdPresets(copy, now) : copy;
  return out.copyWith(originalHash: computeWorldSchemaContentHash(out));
}

EntityCategorySchema _copyCategory(
  EntityCategorySchema c,
  String id,
  bool fromBuiltin,
) {
  final fields = fromBuiltin ? _srdCopyCategoryFields(c) : c.fields;
  final statBlock =
      fromBuiltin && identical(_srdLayouts[c.slug], _srdStatBlock);
  return c.copyWith(
    fieldGroups: statBlock
        ? [
            for (final g in c.fieldGroups)
              g.copyWith(orderIndex: _srdStatBlockGroupOrder.indexOf(g.groupId)),
          ]
        : c.fieldGroups,
    schemaId: id,
    allowedInSections: fromBuiltin && _noCombatSlugs.contains(c.slug)
        ? [
            for (final s in c.allowedInSections)
              if (s != encounterSection) s,
          ]
        : c.allowedInSections,
    isPlayerCard: fromBuiltin
        ? (c.slug == 'player-character' ? true : null)
        : c.isPlayerCard,
    tier: fromBuiltin ? builtinTier(c.slug) : c.tier,
    fields: fields,
    // A filter on a field the copy dropped goes with it.
    filterFieldKeys: [
      for (final k in c.filterFieldKeys)
        if (fields.any((f) => f.fieldKey == k)) k,
    ],
    summaryChips: fromBuiltin && c.slug == 'player-character'
        ? _srdChips
        : c.summaryChips,
    guide: fromBuiltin && c.slug == 'player-character' ? _srdGuide : c.guide,
    // Multiclass: each class keeps its own level (DESIGN §11.2).
    levelMode: fromBuiltin && c.slug == 'class'
        ? LevelMode.separate.name
        : c.levelMode,
  );
}

/// The SRD copy's summary chips: the built-in character card's.
const List<Map<String, dynamic>> _srdChips = [
  {'field': 'combat_stats', 'icon': 'favorite'},
  {'field': 'species_ref', 'icon': 'pets'},
  {'field': 'class_refs', 'icon': 'shield_moon_outlined'},
  {'field': 'level', 'icon': 'trending_up'},
  {'field': 'combat_stats', 'sub': 'ac', 'icon': 'security'},
  {'field': ownerChipField, 'icon': 'person_outline'},
];

/// The SRD copy's creation guide (DESIGN §13.2), in the SRD 5.2.1 order:
/// class, origin, ability scores, alignment, details. Template content,
/// so English like the SRD cards.
const List<Map<String, dynamic>> _srdGuide = [
  {
    'id': 'srd-class',
    'field': 'class_refs',
    'text': '**Choose a class.** Its level 1 features come from the class\'s '
        'level table and are added to your sheet. Note its hit die, primary '
        'ability and saving throw proficiencies.',
  },
  {
    'id': 'srd-background',
    'field': 'background_ref',
    'text': '**Choose a background.** It lists three abilities to increase, '
        'an Origin feat, two skill proficiencies, a tool proficiency and '
        'starting equipment. You apply these in the next steps.',
  },
  {
    'id': 'srd-species',
    'field': 'species_ref',
    'text': '**Choose a species.** Its traits (size, speed, senses and the '
        'rest) are added from the species card. If it has lineages, pick '
        'one under Subspecies.',
  },
  {
    'id': 'srd-languages',
    'field': 'languages',
    'text': '**Choose languages.** You know Common plus two languages of '
        'your choice from the Standard Languages table.',
  },
  {
    'id': 'srd-abilities',
    'field': 'stat_block',
    'text': '**Determine ability scores.** Assign 15, 14, 13, 12, 10 and 8 '
        '(or use point buy, or roll 4d6 and drop the lowest). Then apply '
        'your background: +2 to one of its abilities and +1 to another, or '
        '+1 to all three. No score goes above 20.',
  },
  {
    'id': 'srd-alignment',
    'field': 'alignment_ref',
    'text': '**Choose an alignment.**',
  },
  {
    'id': 'srd-saves',
    'field': 'saving_throws',
    'text': '**Saving throws.** Mark the two your class gives. Your '
        'Proficiency Bonus is +2 at level 1.',
  },
  {
    'id': 'srd-skills',
    'field': 'skills',
    'text': '**Skills.** Mark your background\'s two skills and the ones you '
        'choose from your class\'s list.',
  },
  {
    'id': 'srd-feat',
    'field': 'feats',
    'text': '**Origin feat.** Add the feat your background gives.',
  },
  {
    'id': 'srd-combat',
    'field': 'combat_stats',
    'text': '**Hit points and Armor Class.** Max HP = your class\'s hit die '
        'maximum + your Constitution modifier. AC is 10 + your Dexterity '
        'modifier unless your armor or a feature says otherwise. Initiative '
        'is your Dexterity modifier.',
  },
  {
    'id': 'srd-equipment',
    'field': 'inventory',
    'text': '**Equipment.** Take your class\'s and background\'s starting '
        'equipment, or their gold instead (write it under Currency).',
  },
  {
    'id': 'srd-higher-levels',
    'field': 'level',
    'text': srdStartingAtHigherLevels,
  },
  {
    'id': 'srd-spells',
    'field': 'spells_known',
    'text': '**Spells** (spellcasters only). Choose your cantrips and level 1 '
        'spells. Spell save DC = 8 + your spellcasting ability modifier + '
        'Proficiency Bonus; spell attack bonus = that modifier + '
        'Proficiency Bonus.',
  },
  {
    'id': 'srd-details',
    'field': 'personality_traits',
    'text': '**Details.** Name your character, then fill in personality, '
        'ideals, bonds, flaws, appearance and backstory.',
  },
];

/// Content hash for the free template update check (ROADMAP Faz 3): the usual
/// content hash minus the Templates tab's tags and cover, so a new cover
/// doesn't ask every world to update.
String freeTemplateContentHash(WorldSchema schema) =>
    computeWorldSchemaContentHash(
      schema.copyWith(
        metadata: {
          for (final e in schema.metadata.entries)
            if (e.key != 'tags' && e.key != 'cover_image_path') e.key: e.value,
        },
      ),
    );

/// [template] plus the map image library of [world] when only the world has
/// it: the battle map adds that category to a world by itself, so it is
/// neither a template change nor something an update may take away.
WorldSchema keepingMapImages(WorldSchema template, WorldSchema world) {
  bool isLibrary(EntityCategorySchema c) => c.slug == kMapImageCategorySlug;
  final library = world.categories.where(isLibrary).firstOrNull;
  if (library == null || template.categories.any(isLibrary)) return template;
  return template.copyWith(
    categories: [
      ...template.categories,
      library.copyWith(orderIndex: template.categories.length),
    ],
  );
}

/// The template [world] should be offered as an update, or null: the world
/// isn't free (B2), prompts are muted, its template is gone (V2), or the
/// template already matches the world or the version the user ignored.
WorldSchema? pendingTemplateUpdate(
  WorldSchema world,
  List<WorldSchema> templates, {
  String? dismissedHash,
  bool muted = false,
}) {
  if (!isFreeTemplate(world) || muted) return null;
  final template = templates
      .where((t) => t.schemaId == world.schemaId)
      .firstOrNull;
  if (template == null) return null;
  final hash = freeTemplateContentHash(template);
  if (hash == dismissedHash ||
      freeTemplateContentHash(keepingMapImages(template, world)) ==
          freeTemplateContentHash(world)) {
    return null;
  }
  return template;
}

/// V5: in a free world the cards of a deleted category stay stored but are
/// not shown; adding the category back brings them back. Built-in worlds
/// pass through untouched.
Map<String, Entity> withoutDeletedCategories(
  Map<String, Entity> all,
  WorldSchema schema,
) {
  if (!isFreeTemplate(schema)) return all;
  final slugs = {for (final c in schema.categories) c.slug};
  return {
    for (final e in all.entries)
      if (slugs.contains(e.value.categorySlug)) e.key: e.value,
  };
}

/// A new free template holding only the player card (V1), with its two
/// ready fields: Level and Pool (DESIGN §10.1, D38).
WorldSchema emptyFreeTemplate({
  required String id,
  required String name,
  required String playerCardName,
  String levelLabel = 'Level',
  String poolLabel = 'Pool',
  required String now,
}) {
  FieldSchema own(FieldType type, String label, int order) => FieldSchema(
    fieldId: '$id-${playerCardFieldKey(type)}',
    categoryId: '$id-player',
    fieldKey: playerCardFieldKey(type),
    label: label,
    fieldType: type,
    orderIndex: order,
    createdAt: now,
    updatedAt: now,
  );
  final schema = WorldSchema(
    schemaId: id,
    name: name,
    freeRootId: id,
    createdAt: now,
    updatedAt: now,
    categories: [
      EntityCategorySchema(
        categoryId: '$id-player',
        schemaId: id,
        name: playerCardName,
        slug: 'player-character',
        icon: 'person_outline',
        color: '#4caf50',
        isPlayerCard: true,
        fields: [
          own(FieldType.characterLevel, levelLabel, 0),
          own(FieldType.autoResources, poolLabel, 1),
        ],
        summaryChips: [
          {
            'field': playerCardFieldKey(FieldType.characterLevel),
            'icon': 'trending_up',
          },
          {'field': ownerChipField, 'icon': 'person_outline'},
        ],
        createdAt: now,
        updatedAt: now,
      ),
    ],
  );
  return schema.copyWith(originalHash: computeWorldSchemaContentHash(schema));
}

/// A new free character's values (D35): level 1, an empty Combat stats
/// block (not the built-in default map), and the guide open on its first
/// step when the template has one (DESIGN §13.3).
Map<String, dynamic> freeCharacterSeed(EntityCategorySchema playerCard) => {
  for (final f in playerCard.fields)
    if (f.fieldType == FieldType.characterLevel)
      f.fieldKey: 1
    else if (isCombatBlock(f))
      f.fieldKey: <String, dynamic>{},
  if (guideOf(playerCard).isNotEmpty)
    guideKey: guideProgressJson((step: 0, open: true)),
};

// ---------------------------------------------------------- creation guide

/// One step of the player card's creation guide (DESIGN §13.2): a field to
/// scroll to, or none (V16), and a markdown text.
typedef GuideStep = ({String id, String? field, String text});

Map<String, dynamic> guideStepJson(GuideStep s) => {
  'id': s.id,
  'field': ?s.field,
  'text': s.text,
};

/// [card]'s guide steps in order. A step keeps a field that is gone; the
/// sheet then shows only its text.
List<GuideStep> guideOf(EntityCategorySchema card) => [
  for (final m in card.guide ?? const <Map<String, dynamic>>[])
    (
      id: '${m['id'] ?? ''}',
      field: m['field'] is String ? m['field'] as String : null,
      text: '${m['text'] ?? ''}',
    ),
];

/// The character's place in the guide (DESIGN §13.3): `{step, open}`.
const guideKey = '_guide';

typedef GuideProgress = ({int step, bool open});

Map<String, dynamic> guideProgressJson(GuideProgress p) => {
  'step': p.step,
  'open': p.open,
};

/// Where [fields] left a guide of [length] steps, the step kept inside it;
/// null when the character never had it or the guide is empty.
GuideProgress? guideProgressOf(Map<String, dynamic> fields, int length) {
  final v = fields[guideKey];
  if (v is! Map || length == 0) return null;
  final step = v['step'];
  return (
    step: (step is num ? step.toInt() : 0).clamp(0, length - 1),
    open: v['open'] == true,
  );
}

/// The character's main level, or null when the player card has no Level
/// field (the sheet then shows none, D34).
int? characterLevelOf(EntityCategorySchema playerCard, Entity character) {
  final f = playerCard.fields
      .where((f) => f.fieldType == FieldType.characterLevel)
      .firstOrNull;
  if (f == null) return null;
  final v = character.fields[f.fieldKey];
  return v is num ? v.toInt() : int.tryParse('${v ?? ''}');
}

/// A free template's player card (DESIGN §10.1).
EntityCategorySchema? freePlayerCard(WorldSchema schema) =>
    schema.categories.where((c) => c.isPlayerCard == true).firstOrNull;

// ---------------------------------------------------------- summary chips

/// A summary chip showing the character's user (the built-in "User" chip).
const ownerChipField = '_owner';

/// One of the player card's summary chips: a field, one value of its Combat
/// stats block ([sub]; HP when null), or the user ([ownerChipField]).
typedef SheetChip = ({String field, String? sub, String icon});

Map<String, dynamic> sheetChipJson(SheetChip c) => {
  'field': c.field,
  'sub': ?c.sub,
  'icon': c.icon,
};

/// Field types a summary chip can show: short values.
const chipFieldTypes = {
  FieldType.text,
  FieldType.integer,
  FieldType.float_,
  FieldType.boolean_,
  FieldType.enum_,
  FieldType.dice,
  FieldType.tagList,
  FieldType.relation,
  FieldType.resource,
  FieldType.characterLevel,
  FieldType.combatStats,
};

/// [card]'s summary chips whose field is still there.
List<SheetChip> sheetChipsOf(EntityCategorySchema card) => [
  for (final m in card.summaryChips ?? const <Map<String, dynamic>>[])
    if (m['field'] case final String field
        when field == ownerChipField ||
            card.fields.any((f) => f.fieldKey == field))
      (field: field, sub: m['sub'] as String?, icon: '${m['icon'] ?? ''}'),
];

/// Every chip [card] can show, by label (a block's HP and each value apart).
List<({SheetChip chip, String label})> sheetChipChoices(
  EntityCategorySchema card,
) {
  final out = <({SheetChip chip, String label})>[];
  final fields = [...card.fields]
    ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
  for (final f in fields) {
    if (!chipFieldTypes.contains(f.fieldType)) continue;
    SheetChip chip([String? sub]) => (field: f.fieldKey, sub: sub, icon: '');
    if (isCombatBlock(f)) {
      final spec = CombatStatsSpec.of(f);
      out.add((chip: chip(), label: '${f.label} › ${spec.hpLabel}'));
      for (final v in spec.values) {
        out.add((chip: chip(v.key), label: '${f.label} › ${v.label}'));
      }
    } else if (f.fieldType != FieldType.combatStats) {
      out.add((chip: chip(), label: f.label));
    }
  }
  return out;
}

/// [chip]'s label and what it shows on [fields]; [name] gives a card's
/// name for a ref (null: unknown). Null for the user chip and a field gone.
({String label, String value})? sheetChipValue(
  EntityCategorySchema card,
  SheetChip chip,
  Map<String, dynamic> fields,
  String? Function(Object? ref) name,
) {
  final f = card.fields.where((f) => f.fieldKey == chip.field).firstOrNull;
  if (f == null) return null;
  final v = fields[f.fieldKey];
  String text(Object? v, {bool cards = false}) => switch (v) {
    null || '' => '—',
    bool b => b ? '✓' : '—',
    List l when cards => _orDash(l.map(name).nonNulls.join(', ')),
    List l => _orDash(l.join(', ')),
    _ when cards => name(v) ?? '—',
    _ => '$v',
  };
  if (isCombatBlock(f)) {
    final m = v is Map ? v : const {};
    final spec = CombatStatsSpec.of(f);
    final sub = spec.values.where((x) => x.key == chip.sub).firstOrNull;
    if (sub == null) {
      final hp = combatNumber(m[combatHpKey]);
      final max = combatNumber(m[combatMaxHpKey]);
      return (
        label: spec.hpLabel,
        value: max == null ? text(hp) : '${hp ?? '—'} / $max',
      );
    }
    return (
      label: sub.label,
      value: text(m[sub.key], cards: sub.type == CombatValueType.cards),
    );
  }
  if (f.fieldType == FieldType.resource) {
    final r = resourceValue(v);
    return (
      label: f.label,
      value: r.max == null ? text(r.current) : '${r.current ?? '—'} / ${r.max}',
    );
  }
  return (
    label: f.label,
    value: text(v, cards: f.fieldType == FieldType.relation),
  );
}

String _orDash(String s) => s.isEmpty ? '—' : s;
