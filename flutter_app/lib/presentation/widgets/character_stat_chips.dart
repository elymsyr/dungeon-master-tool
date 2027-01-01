import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/providers/auth_provider.dart';
import '../../application/providers/content_translator_provider.dart';
import '../../application/providers/entity_provider.dart';
import '../../application/providers/free_character_provider.dart';
import '../../application/providers/role_provider.dart';
import '../../application/providers/world_membership_provider.dart';
import '../../application/services/builtin_srd_entities.dart';
import '../../application/services/package_source_entities.dart';
import '../../domain/entities/character.dart';
import '../../domain/entities/character_ext.dart';
import '../../domain/entities/entity.dart';
import '../../domain/entities/schema/builtin/builtin_dnd5e_v2_schema.dart'
    show builtinDnd5eV2SchemaId;
import '../../domain/entities/schema/entity_category_schema.dart';
import '../../domain/services/content_translator.dart';
import '../../domain/services/entity_ref.dart';
import '../../domain/services/free_template.dart';
import '../theme/dm_tool_colors.dart';
import '../l10n/app_localizations.dart';

/// Six summary stats shown on character header / sidebar / tab cards in
/// place of the freeform tag list: HP / max HP, Species, Class, Level,
/// Armor Class, and User. User is a forward-looking slot for Sprint E
/// (multi-user campaigns) — for now it renders an em-dash.
///
/// Resolution prefers the character's bound campaign (when it matches the
/// active campaign) and falls back to the bundled SRD entity map so
/// builtin-only characters still surface species/class names.
class CharacterStatLine {
  final IconData icon;
  final String label;
  final String value;
  const CharacterStatLine({
    required this.icon,
    required this.label,
    required this.value,
  });
}

/// Extracts the canonical race and class entity ids the stat-chip strip
/// needs to resolve names. Pulled out so callers that prefer scoped
/// `.select()` watches can resolve the two names without forcing a full
/// entity-map watch (see E5 in performance_hotspots_wizard_editor_hub.md).
class CharacterRaceClassIds {
  final String? raceId;
  final String? classId;

  /// Yumuşak ref zarfından (`{slug|_lookup, name}`) okunan ham ad. Paketlenmiş
  /// dünyalardan gelen PC'lerde `species_ref` / `class_refs` id'ye çözülmemiş
  /// zarf olarak duruyor; id yoksa çip bu adı gösteriyor ("—" yerine).
  final String? raceName;
  final String? className;
  const CharacterRaceClassIds({
    this.raceId,
    this.classId,
    this.raceName,
    this.className,
  });
}

/// [entities] verilirse yumuşak ref zarfları da gerçek id'ye çözülür.
/// Paketlenmiş dünyadan gelen PC `species_ref`/`class_refs` alanlarını zarf
/// olarak taşıyor; id'siz kalınca yalnız ad gösterilmekle kalmıyor, id'ye
/// bağlı yüzeyler (alt-tür seçici) hiç açılmıyordu.
CharacterRaceClassIds characterRaceClassIds(
  Character character, [
  Map<String, Entity>? entities,
]) {
  final fields = character.entity.fields;
  // (id, zarftaki ad) — ikisi de bulunamazsa (null, null).
  (String?, String?) first(Iterable<String> keys) {
    String? name;
    for (final k in keys) {
      for (final v in [
        fields[k],
        if (fields[k] is List) ...(fields[k] as List),
      ]) {
        if (v is String && v.isNotEmpty) return (v, null);
        if (v is Map) {
          if (entities != null) {
            final id = resolveEntityRef(v, entities);
            if (id != null) return (id, null);
          }
          if (v['name'] is String && (v['name'] as String).isNotEmpty) {
            name ??= v['name'] as String;
          }
        }
      }
    }
    return (null, name);
  }

  final (raceId, raceName) = first(const ['species_ref', 'race']);
  final (classId, className) = first(const ['class_refs', 'class_']);
  return CharacterRaceClassIds(
    raceId: raceId,
    classId: classId,
    raceName: raceName,
    className: className,
  );
}

/// True when [s] looks like a generated entity id (UUID) rather than a
/// human-readable name — used to avoid rendering a raw id when a subspecies
/// can't be resolved to its entity.
bool _looksLikeId(String s) => RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(s);

List<CharacterStatLine> characterStatLines(
  Character character,
  Map<String, Entity> entities, {
  int? effectiveAc,
  String? ownerLabel,
  L10n? l10n,
  ContentTranslator tx = ContentTranslator.identity,
}) {
  final ids = characterRaceClassIds(character, entities);
  final rid = ids.raceId;
  final cid = ids.classId;
  // SRD içerik çevirisi: bu cihazın dilinde, yalnızca görüntü.
  String? shown(String? id) => switch (id == null ? null : entities[id]) {
        final e? => tx.forCard(isSrdCard(e.source)).tr(e.categorySlug, e.name),
        _ => null,
      };
  final raceName = shown(rid) ??
      (ids.raceName == null ? null : tx.tr('species', ids.raceName!)) ??
      '—';
  final className = shown(cid) ??
      (ids.className == null ? null : tx.tr('class', ids.className!)) ??
      '—';
  // `subspecies_id` holds the subspecies entity id (new model) or, for legacy
  // saves, the option name. Resolve the entity name; fall back to the raw value
  // only when it's a readable name, never a bare id.
  final subRaw = character.entity.fields['subspecies_id'];
  final subspeciesName = subRaw is String && subRaw.isNotEmpty
      ? (shown(subRaw) ?? (_looksLikeId(subRaw) ? '' : subRaw))
      : '';
  return characterStatLinesWithNames(
    character,
    raceName: raceName,
    className: className,
    subspeciesName: subspeciesName,
    effectiveAc: effectiveAc,
    ownerLabel: ownerLabel,
    l10n: l10n,
  );
}

/// E5: alternate entry point used by surfaces that have already resolved
/// the race/class names via `.select()`. Skips the full entity-map watch
/// (which is the expensive part for character headers / list tiles that
/// only need two strings).
List<CharacterStatLine> characterStatLinesWithNames(
  Character character, {
  required String raceName,
  required String className,
  String subspeciesName = '',
  int? effectiveAc,
  String? ownerLabel,
  L10n? l10n,
}) {
  // Pure function (tested without a widget tree): English unless the caller passes its locale.
  final t = l10n ?? lookupL10n(const Locale('en'));
  final fields = character.entity.fields;

  int asInt(Object? raw) {
    if (raw is int) return raw;
    if (raw is String) return int.tryParse(raw) ?? 0;
    return 0;
  }

  // Most templates author hp / max_hp / ac / level inside the
  // `combat_stats` Map field rather than at the flat-field root. Read both
  // and prefer whichever produces a non-zero value.
  var hp = asInt(fields['hp']);
  var maxHp = asInt(fields['max_hp']);
  final combat = fields['combat_stats'];
  int? combatAc;
  int? combatLevel;
  if (combat is Map) {
    if (hp == 0) hp = asInt(combat['hp']);
    if (maxHp == 0) maxHp = asInt(combat['max_hp']);
    if (combat['ac'] != null) combatAc = asInt(combat['ac']);
    if (combat['level'] != null) combatLevel = asInt(combat['level']);
  }
  // Prefer the resolver-computed AC (armor + Dex + shield + acBonus +
  // unarmored formulas) so equipping armor/shield refreshes the chip
  // without manual edits to combat_stats. Fall back to the manually
  // authored field when no resolver value is supplied (sidebar/list tiles
  // that don't invoke the effective provider).
  final ac = asInt(fields['ac']);
  final String acDisplay;
  if (effectiveAc != null && effectiveAc > 0) {
    acDisplay = '$effectiveAc';
  } else if (ac > 0) {
    acDisplay = '$ac';
  } else if (combatAc != null && combatAc > 0) {
    acDisplay = '$combatAc';
  } else {
    acDisplay = '—';
  }

  var level = asInt(fields['level']);
  if (level == 0 && combatLevel != null) level = combatLevel;

  // Prefer the resolved name passed in; else fall back to the raw stored value
  // only when it's a readable name (legacy saves), never a bare entity id.
  var subspeciesLabel = subspeciesName;
  if (subspeciesLabel.isEmpty) {
    final raw = fields['subspecies_id'];
    if (raw is String && raw.isNotEmpty && !_looksLikeId(raw)) {
      subspeciesLabel = raw;
    }
  }

  return [
    CharacterStatLine(
      icon: Icons.favorite,
      label: t.statHp,
      value: maxHp > 0 ? '$hp / $maxHp' : '$hp',
    ),
    CharacterStatLine(
      icon: Icons.pets,
      label: t.statSpecies,
      value: raceName,
    ),
    if (subspeciesLabel.isNotEmpty)
      CharacterStatLine(
        icon: Icons.diversity_3,
        label: t.statAncestry,
        value: subspeciesLabel,
      ),
    CharacterStatLine(
      icon: Icons.shield_moon_outlined,
      label: t.wizardStepClass,
      value: className,
    ),
    CharacterStatLine(
      icon: Icons.trending_up,
      label: t.lblLevel,
      value: level > 0 ? '$level' : '—',
    ),
    CharacterStatLine(
      icon: Icons.security,
      label: t.statAc,
      value: acDisplay,
    ),
    CharacterStatLine(
      icon: Icons.person_outline,
      label: t.statUser,
      value: ownerLabel ?? '—',
    ),
  ];
}

/// The icons a free template's summary chip can take (the template
/// editor's picker), by material name.
const List<(String, IconData)> kChipIconChoices = [
  ('favorite', Icons.favorite),
  ('pets', Icons.pets),
  ('diversity_3', Icons.diversity_3),
  ('shield_moon_outlined', Icons.shield_moon_outlined),
  ('trending_up', Icons.trending_up),
  ('security', Icons.security),
  ('person_outline', Icons.person_outline),
  ('shield', Icons.shield),
  ('bolt', Icons.bolt),
  ('auto_awesome', Icons.auto_awesome),
  ('auto_fix_high', Icons.auto_fix_high),
  ('star', Icons.star),
  ('speed', Icons.speed),
  ('directions_run', Icons.directions_run),
  ('local_fire_department', Icons.local_fire_department),
  ('psychology', Icons.psychology),
  ('visibility', Icons.visibility),
  ('school', Icons.school),
  ('menu_book', Icons.menu_book),
  ('history_edu', Icons.history_edu),
  ('military_tech', Icons.military_tech),
  ('emoji_events', Icons.emoji_events),
  ('monetization_on', Icons.monetization_on),
  ('healing', Icons.healing),
  ('fitness_center', Icons.fitness_center),
  ('backpack', Icons.backpack),
  ('casino', Icons.casino),
  ('explore', Icons.explore),
  ('public', Icons.public),
  ('groups', Icons.groups),
];

IconData chipIconFromName(String name) =>
    kChipIconChoices.where((c) => c.$1 == name).firstOrNull?.$2 ??
    Icons.label_outline;

/// A free character's summary chips: its player card's own, fields and
/// icons picked in the template editor. The user chip reads [ownerLabel].
List<CharacterStatLine> freeChipLines(
  EntityCategorySchema card,
  Map<String, dynamic> fields,
  Map<String, Entity> entities, {
  required L10n l10n,
  ContentTranslator tx = ContentTranslator.identity,
  String? ownerLabel,
}) {
  String? name(Object? raw) {
    final id = resolveEntityRef(raw, entities);
    final e = id == null ? null : entities[id];
    if (e != null) {
      return tx.forCard(isSrdCard(e.source)).tr(e.categorySlug, e.name);
    }
    return raw is Map && raw['name'] is String ? raw['name'] as String : null;
  }

  return [
    for (final chip in sheetChipsOf(card))
      if (chip.field == ownerChipField)
        CharacterStatLine(
          icon: chipIconFromName(chip.icon),
          label: l10n.statUser,
          value: ownerLabel ?? '—',
        )
      else if (sheetChipValue(card, chip, fields, name) case final v?)
        CharacterStatLine(
          icon: chipIconFromName(chip.icon),
          label: tx.tr(ContentTranslator.schemaScope, v.label),
          value: v.value,
        ),
  ];
}

/// The chips a character card shows: a free template's own
/// ([freeChipLines]), the built-in template's six otherwise
/// ([characterStatLines]).
List<CharacterStatLine> characterChipLines(
  BuildContext context,
  WidgetRef ref,
  Character character,
  Map<String, Entity> entities, {
  String? ownerLabel,
}) {
  final l10n = L10n.of(context)!;
  final tx = ref.watch(contentTranslatorProvider);
  if (character.templateId != builtinDnd5eV2SchemaId) {
    final free = ref.watch(
      freeCharacterSchemaProvider((
        worldId: character.worldId,
        templateId: character.templateId,
      )),
    );
    if (free.isLoading) return const [];
    final card = switch (free.valueOrNull) {
      final schema? => freePlayerCard(schema),
      null => null,
    };
    if (card != null) {
      return freeChipLines(
        card,
        character.entity.fields,
        entities,
        l10n: l10n,
        tx: tx,
        ownerLabel: ownerLabel,
      );
    }
  }
  return characterStatLines(
    l10n: l10n,
    tx: tx,
    character,
    entities,
    ownerLabel: ownerLabel,
  );
}

/// Resolves the human-readable owner label for [character]'s `User` chip.
/// Decodes the owner from the in-memory [Character]; for sources that carry
/// the canonical `owner_id` separately (e.g. `WorldCharacterRow`) prefer
/// [resolveOwnerLabelById] — `payload_json`'a gömülü owner claim/release/
/// assign RPC'lerinden sonra stale kalır.
String resolveCharacterOwnerLabel(WidgetRef ref, Character character) =>
    resolveOwnerLabelById(ref, character.normalizedOwnerId, character.worldId);

/// Resolves the owner label from a canonical `owner_id` column.
/// Returns `'You'` when the signed-in user owns it, otherwise looks up the
/// owner in the world's member roster for a display name / @username,
/// falls back to a truncated uid, and finally `'—'` when no owner is set.
///
/// Cheap when there's no owner / pre-auth — no member-roster watch is
/// established unless a [worldId] is supplied.
String resolveOwnerLabelById(
    WidgetRef ref, String? ownerId, String? worldId) {
  if (ownerId == null || ownerId.isEmpty) return '—';
  final auth = ref.watch(authProvider);
  if (auth != null && auth.uid == ownerId) return 'You';
  if (worldId != null) {
    final members = ref.watch(worldMembersProvider(worldId)).valueOrNull;
    if (members != null) {
      final m = members.firstWhereOrNull((m) => m.userId == ownerId);
      if (m != null) {
        if (m.displayName != null && m.displayName!.isNotEmpty) {
          return m.displayName!;
        }
        if (m.username != null && m.username!.isNotEmpty) {
          return '@${m.username!}';
        }
      }
    }
  }
  return ownerId.length >= 8 ? ownerId.substring(0, 8) : ownerId;
}

/// Reads the right entity map for [character]: campaign-bound entities
/// when the character's world is open, otherwise the bundled SRD pack.
Map<String, Entity> readCharacterEntities(WidgetRef ref, Character character) {
  final builtin = ref.watch(builtinSrdEntitiesProvider);
  Map<String, Entity> base = builtin;
  if (character.worldId != null) {
    final activeId = ref.watch(activeCampaignIdProvider).valueOrNull;
    if (activeId == character.worldId) {
      final campaign = ref.watch(entityProvider);
      base = mergeWithBuiltinSrd(campaign, builtin, useCampaign: true);
    }
  }
  // Layer the character's standalone source packages so official-package
  // species/class/subclass refs resolve in the header chips (issue: blank
  // chips for worldless chars built from official content).
  return withCharacterPackages(ref.watch, base, character);
}

/// Compact chip strip rendering [characterStatLines]. Used by the editor
/// header (full size) and the sidebar / characters tab tile (compact).
///
/// `scrollHorizontally` swaps the default [Wrap] for a single-line
/// horizontally-scrollable [Row]. Used by the editor header on phones where
/// a long species/class name would otherwise force a chip wider than the
/// portrait column and trigger a RenderFlex overflow.
class CharacterStatChips extends StatelessWidget {
  final List<CharacterStatLine> lines;
  final DmToolColors palette;
  final bool compact;
  final bool scrollHorizontally;

  const CharacterStatChips({
    super.key,
    required this.lines,
    required this.palette,
    this.compact = false,
    this.scrollHorizontally = false,
  });

  @override
  Widget build(BuildContext context) {
    // Icon-only grid laid directly onto the card (no background, no border).
    // Hover/long-press surfaces the label via Tooltip so users can still
    // disambiguate the icons.
    final fontSize = compact ? 12.0 : 16.0;
    final iconSize = compact ? 13.0 : 18.0;
    final gap = compact ? 3.0 : 6.0;
    final spacing = compact ? 10.0 : 18.0;
    Widget chipRow(CharacterStatLine l, {bool flexValue = false}) {
      final valueText = Text(
        l.value,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.fade,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          color: palette.tabActiveText,
        ),
      );
      return Tooltip(
        message: l.label,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(l.icon,
                size: iconSize, color: palette.sidebarLabelSecondary),
            SizedBox(width: gap),
            flexValue ? Flexible(child: valueText) : valueText,
          ],
        ),
      );
    }
    final chips = [for (final l in lines) chipRow(l)];
    // Compact surfaces (sidebar/list tiles) and explicit scroll requests
    // both use a single-row horizontal scroll viewport. Lets long species /
    // owner / ancestry strings extend past the parent width without
    // triggering a RenderFlex overflow — the user can swipe/scroll to see
    // hidden chips. Wrap is reserved for the editor's full-size header
    // where multi-row layout is intentional.
    if (compact && palette.isStyled && !scrollHorizontally) {
      // Kitap ve Vitrin: satırda kesilen bilgi kalmasın, boş olan yazılmasın.
      return Wrap(
        spacing: spacing,
        runSpacing: 4,
        children: [
          for (final l in lines)
            if (l.value.isNotEmpty && l.value != '-' && l.value != '—')
              chipRow(l, flexValue: true),
        ],
      );
    }
    if (compact || scrollHorizontally) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < chips.length; i++) ...[
              if (i > 0) SizedBox(width: spacing),
              chips[i],
            ],
          ],
        ),
      );
    }
    // Default (full-size, non-scroll) header: a Wrap gives unbounded width
    // to each child Row, so when constrained the inner Text would overflow.
    // Use flexValue chips so the Text shrinks instead of overflowing.
    return Wrap(
      spacing: spacing,
      runSpacing: compact ? 4 : 8,
      children: [for (final l in lines) chipRow(l, flexValue: true)],
    );
  }
}
