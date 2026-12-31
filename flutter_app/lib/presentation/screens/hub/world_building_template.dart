import '../../../domain/entities/schema/encounter_config.dart';
import '../../../domain/entities/schema/entity_category_schema.dart';
import '../../../domain/entities/schema/field_schema.dart';
import '../../../domain/entities/schema/world_schema.dart';
import '../../../domain/entities/schema/world_schema_hash.dart';
import '../../../domain/services/free_template.dart' show ownerChipField;
import '../../l10n/app_localizations.dart';

/// The "World building" starter: eight empty categories and no game rules,
/// named in the app's language. It is stored as an ordinary free template, so
/// the user can rename, add and remove anything. Every card already has a
/// description, pictures and tags, so none of those are fields here.
WorldSchema worldBuildingTemplate(
  L10n l10n, {
  required String id,
  required String name,
  required String now,
}) {
  FieldSchema field(
    String cat,
    String key,
    String label,
    FieldType type, {
    List<String>? targets,
    List<String>? options,
    bool isList = false,
    FieldVisibility visibility = FieldVisibility.shared,
  }) => FieldSchema(
    fieldId: '$id-$cat-$key',
    categoryId: '$id-$cat',
    fieldKey: key,
    label: label,
    fieldType: type,
    isList: isList,
    visibility: visibility,
    validation: FieldValidation(
      allowedTypes: targets,
      allowedValues: options,
    ),
    createdAt: now,
    updatedAt: now,
  );

  /// A single card link.
  FieldSchema link(String cat, String key, String label, List<String> targets) =>
      field(cat, key, label, FieldType.relation, targets: targets);

  /// A list of card links.
  FieldSchema links(
    String cat,
    String key,
    String label,
    List<String> targets,
  ) => field(
    cat,
    key,
    label,
    FieldType.relation,
    targets: targets,
    isList: true,
  );

  FieldSchema choice(String cat, List<String> options) =>
      field(cat, 'type', l10n.wbType, FieldType.enum_, options: options);

  var order = 0;
  EntityCategorySchema category(
    String slug,
    String categoryName,
    String icon,
    String color,
    List<FieldSchema> fields,
  ) => EntityCategorySchema(
    categoryId: '$id-$slug',
    schemaId: id,
    name: categoryName,
    slug: slug,
    icon: icon,
    color: color,
    orderIndex: order++,
    fields: [
      for (final (i, f) in fields.indexed) f.copyWith(orderIndex: i),
    ],
    allowedInSections: const ['worldmap', 'mindmap', 'projection'],
    filterFieldKeys: [
      for (final f in fields)
        if (f.fieldType == FieldType.enum_) f.fieldKey,
    ],
    createdAt: now,
    updatedAt: now,
  );

  final categories = [
    category('location', l10n.wbLocation, 'location_on', '#66bb6a', [
      choice('location', [
        l10n.wbContinent,
        l10n.wbCountry,
        l10n.wbCity,
        l10n.wbVillage,
        l10n.wbBuilding,
        l10n.wbNature,
      ]),
      link('location', 'parent_location_ref', l10n.wbParentPlace, [
        'location',
      ]),
      link('location', 'ruling_community_ref', l10n.wbRuler, ['community']),
      // The world map reads this key.
      field('location', 'map_per_era', l10n.wbEraMaps, FieldType.imagePerEra),
    ]),
    category('character', l10n.wbCharacter, 'person', '#42a5f5', [
      field('character', 'role', l10n.wbRole, FieldType.text),
      link('character', 'people_ref', l10n.wbCharacterPeople, ['people']),
      links('character', 'community_refs', l10n.wbCommunities, ['community']),
      link('character', 'location_ref', l10n.wbWhere, ['location']),
      field(
        'character',
        'goal_secret',
        l10n.wbGoalSecret,
        FieldType.markdown,
        visibility: FieldVisibility.dmOnly,
      ),
    ]),
    category('community', l10n.wbCommunity, 'diversity_3', '#ffa726', [
      choice('community', [
        l10n.wbState,
        l10n.wbGuild,
        l10n.wbOrder,
        l10n.wbFamily,
      ]),
      link('community', 'leader_ref', l10n.wbLeader, ['character']),
      link('community', 'headquarters_ref', l10n.wbSeat, ['location']),
      links('community', 'ally_refs', l10n.wbAllies, ['community']),
      links('community', 'enemy_refs', l10n.wbEnemies, ['community']),
    ]),
    category('people', l10n.wbPeople, 'diversity_2', '#8d6e63', [
      links('people', 'homeland_refs', l10n.wbHomelands, ['location']),
      field('people', 'language', l10n.wbLanguage, FieldType.text),
      field('people', 'customs', l10n.wbCustoms, FieldType.markdown),
    ]),
    category('belief', l10n.wbBelief, 'auto_awesome', '#ab47bc', [
      choice('belief', [l10n.wbGod, l10n.wbReligion, l10n.wbCult]),
      field('belief', 'domain', l10n.wbDomain, FieldType.text),
      links('belief', 'follower_refs', l10n.wbFollowers, [
        'community',
        'people',
        'character',
      ]),
    ]),
    category('event', l10n.wbEvent, 'event', '#ef5350', [
      // Free text: a made-up calendar does not fit a date picker.
      field('event', 'date', l10n.wbDate, FieldType.text),
      link('event', 'place_ref', l10n.wbPlace, ['location']),
      links('event', 'participant_refs', l10n.wbParticipants, [
        'character',
        'community',
      ]),
      field('event', 'consequences', l10n.wbConsequences, FieldType.markdown),
    ]),
    category('artifact', l10n.wbArtifact, 'diamond', '#26c6da', [
      link('artifact', 'owner_ref', l10n.wbOwner, ['character', 'community']),
      link('artifact', 'location_ref', l10n.wbWhere, ['location']),
    ]),
    category('note', l10n.wbNote, 'menu_book', '#78909c', const []),
  ];

  // Every free template has a player card. It gets no level or pool here.
  final player = EntityCategorySchema(
    categoryId: '$id-player',
    schemaId: id,
    name: l10n.templatePlayerCardName,
    slug: 'player-character',
    icon: 'person_outline',
    color: '#4caf50',
    isPlayerCard: true,
    orderIndex: categories.length,
    summaryChips: const [
      {'field': ownerChipField, 'icon': 'person_outline'},
    ],
    createdAt: now,
    updatedAt: now,
  );

  final schema = WorldSchema(
    schemaId: id,
    name: name,
    description: l10n.wbTemplateDescription,
    freeRootId: id,
    encounterConfig: const EncounterConfig(
      battlemapFields: {
        'location': ['map_per_era'],
      },
    ),
    categories: [...categories, player],
    createdAt: now,
    updatedAt: now,
  );
  return schema.copyWith(originalHash: computeWorldSchemaContentHash(schema));
}
