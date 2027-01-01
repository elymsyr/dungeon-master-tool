import 'package:flutter/material.dart';
import '../../../../theme/markdown_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../application/character_creation/caster_progression.dart';
import '../../../../../application/character_creation/character_draft.dart';
import '../../../../../application/character_creation/character_draft_notifier.dart';
import '../../../../../application/character_creation/wizard_options.dart';
import '../../../../../application/services/builtin_srd_entities.dart';
import '../../../../../domain/entities/entity.dart';
import '../../../../dialogs/entity_preview_dialog.dart';
import '../../../../theme/dm_tool_colors.dart';
import '../../../../widgets/styled/option_row.dart';
import '../../../../widgets/expandable_markdown.dart';
import '../../../../widgets/source_badge.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../widgets/srd_text.dart';

/// Wizard step that lets spellcasting classes pick their starting
/// cantrips and prepared/known spells. Hidden (renders an empty notice)
/// for non-casters.
///
/// Caps prefer entity-populated `cantrips_known_by_level` /
/// `prepared_spells_by_level` tables, falling back to caster_kind-keyed
/// SRD defaults via [caster_progression] when those tables aren't
/// authored yet. Spell list is filtered by `class_refs` (must contain the
/// chosen class) and by `level` (≤ max preparable level at this character
/// level).
class SpellsStep extends ConsumerWidget {
  final CharacterDraft draft;
  final CharacterDraftNotifier notifier;

  const SpellsStep({super.key, required this.draft, required this.notifier});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final entities = ref.watch(wizardEntitiesProvider);

    final classEntity =
        draft.classId == null ? null : entities[draft.classId];
    if (classEntity == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(L10n.of(context)!.wizardPickClassFirst),
      );
    }

    // R5 / F-pass0-10: a third-caster archetype casts although its class does
    // not, so the step opens on the subclass's kind when it names one.
    final kind = effectiveCasterKind(classEntity,
        draft.subclassId == null ? null : entities[draft.subclassId]);
    if (kind == CasterKind.none) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          L10n.of(context)!.spellsNotCaster(classEntity.name),
          style: TextStyle(color: palette.sidebarLabelSecondary),
        ),
      );
    }

    final cantripCap = levelTableValue(
            classEntity.fields['cantrips_known_by_level'], draft.level) ??
        defaultCantripsKnown(kind, draft.level);
    final preparedCap = levelTableValue(
            classEntity.fields['prepared_spells_by_level'], draft.level) ??
        defaultPreparedSpells(kind, draft.level);
    final maxSpellLevel = maxPreparableSpellLevel(kind, draft.level);

    // W4: pull the slug-filtered + name-sorted list from the cached family
    // instead of re-running `entities.values.where(...)` per build.
    final allSpells = ref.watch(entitiesByCategoryProvider('spell'));
    // `class_refs` (SRD, UUID) ya da `tags` (paketler, sınıf adı) — ikisini de
    // kabul eden tek yüklem `wizard_options.spellMatchesClass`.
    final classSpells =
        allSpells.where((e) => spellMatchesClass(e, classEntity, entities));
    final cantrips = classSpells.where((e) => _level(e) == 0).toList();
    final leveled = classSpells
        .where((e) => _level(e) >= 1 && _level(e) <= maxSpellLevel)
        .toList()
      ..sort((a, b) {
        final lvlCmp = _level(a).compareTo(_level(b));
        if (lvlCmp != 0) return lvlCmp;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

    final fallbackInUse =
        classEntity.fields['cantrips_known_by_level'] is! Map ||
            classEntity.fields['prepared_spells_by_level'] is! Map;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          L10n.of(context)!.spellsCastingSummary(classEntity.name, _kindLabel(kind), _castingAbilityLabel(entities, classEntity)),
          style: hintStyle(palette, 12),
        ),
        if (fallbackInUse)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              L10n.of(context)!.spellsNoTables,
              style: TextStyle(
                fontSize: 11,
                fontStyle: FontStyle.italic,
                color: palette.sidebarLabelSecondary,
              ),
            ),
          ),
        const SizedBox(height: 8),
        if (cantripCap > 0)
          _SpellSection(
            title: L10n.of(context)!.spellsCantrips,
            cap: cantripCap,
            picked: draft.cantripIds,
            spells: cantrips,
            entities: entities,
            onToggle: (id) =>
                notifier.toggleCantrip(id, cap: cantripCap),
            palette: palette,
          ),
        if (preparedCap > 0)
          _SpellSection(
            title:
                L10n.of(context)!.spellsLeveledTitle('1${maxSpellLevel > 1 ? '–$maxSpellLevel' : ''}'),
            cap: preparedCap,
            picked: draft.preparedSpellIds,
            spells: leveled,
            entities: entities,
            showLevelChip: true,
            onToggle: (id) =>
                notifier.togglePreparedSpell(id, cap: preparedCap),
            palette: palette,
          ),
        if (cantripCap == 0 && preparedCap == 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              L10n.of(context)!.spellsNoPicksAtLevel('${draft.level}'),
              style: hintStyle(palette, 12),
            ),
          ),
      ],
    );
  }

  static int _level(Entity e) {
    final v = e.fields['level'];
    if (v is int) return v;
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }

  static String _kindLabel(CasterKind k) => switch (k) {
        CasterKind.full => 'Full caster',
        CasterKind.half => 'Half caster',
        CasterKind.third => 'Third caster',
        CasterKind.pact => 'Pact magic',
        CasterKind.none => 'Non-caster',
      };

  static String _castingAbilityLabel(
      Map<String, Entity> entities, Entity classEntity) {
    final ref = classEntity.fields['casting_ability_ref'];
    if (ref is String && entities.containsKey(ref)) {
      return entities[ref]!.name;
    }
    return '—';
  }
}

class _SpellSection extends StatelessWidget {
  final String title;
  final int cap;
  final List<String> picked;
  final List<Entity> spells;
  final Map<String, Entity> entities;
  final bool showLevelChip;
  final ValueChanged<String> onToggle;
  final DmToolColors palette;

  const _SpellSection({
    required this.title,
    required this.cap,
    required this.picked,
    required this.spells,
    required this.entities,
    this.showLevelChip = false,
    required this.onToggle,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final pickedSet = picked.toSet();
    final pickedCount = pickedSet.length;
    final remaining = cap - pickedCount;
    final atCap = remaining <= 0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: headStyle(palette, 13),
                ),
              ),
              Text(
                remaining > 0
                    ? L10n.of(context)!.wizardPickMore(
                        '$pickedCount', '$cap', '$remaining')
                    : '$pickedCount / $cap',
                style: TextStyle(
                  fontSize: palette.isStyled ? 14 : 11,
                  color: remaining > 0
                      ? palette.sidebarLabelSecondary
                      : palette.successBtnBg,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          if (spells.isEmpty)
            Text(
              L10n.of(context)!.spellsNoMatching,
              style: hintStyle(palette, 11),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final s in spells)
                  _SpellRow(
                    entity: s,
                    entities: entities,
                    selected: pickedSet.contains(s.id),
                    disabled: atCap && !pickedSet.contains(s.id),
                    showLevelChip: showLevelChip,
                    palette: palette,
                    onTap: () => onToggle(s.id),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _SpellRow extends StatelessWidget {
  final Entity entity;
  final Map<String, Entity> entities;
  final bool selected;
  final bool disabled;
  final bool showLevelChip;
  final DmToolColors palette;
  final VoidCallback onTap;

  const _SpellRow({
    required this.entity,
    required this.entities,
    required this.selected,
    required this.disabled,
    required this.showLevelChip,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final level = (entity.fields['level'] is int)
        ? entity.fields['level'] as int
        : int.tryParse(entity.fields['level']?.toString() ?? '') ?? 0;
    final description = entity.description.trim();
    if (palette.isStyled) {
      return OptionRow(
        title: srdName(context, entity),
        description: description,
        source: entity.source,
        image: entity.imagePath,
        note: showLevelChip ? '${L10n.of(context)!.lblLevel} $level' : null,
        multi: true,
        selected: selected,
        disabled: disabled,
        onTap: onTap,
        onLongPress: () =>
            showEntityPreview(context, entity, entities: entities),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
        color: Colors.transparent,
        borderRadius: palette.cbr,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: disabled ? null : onTap,
          onLongPress: () =>
              showEntityPreview(context, entity, entities: entities),
          borderRadius: palette.cbr,
          child: Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              border: Border.all(
                color: selected
                    ? palette.featureCardAccent
                    : palette.featureCardBorder,
                width: selected ? 2 : 1,
              ),
              borderRadius: palette.cbr,
            ),
            child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(
                selected
                    ? Icons.check_box
                    : Icons.check_box_outline_blank,
                size: 18,
                color: disabled
                    ? palette.sidebarLabelSecondary
                    : selected
                        ? palette.featureCardAccent
                        : null,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (showLevelChip)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1),
                          margin: const EdgeInsets.only(right: 8),
                          decoration: BoxDecoration(
                            color: palette.featureCardBg,
                            borderRadius: context.dmRadius(4),
                            border: Border.all(
                                color: palette.featureCardBorder),
                          ),
                          child: Text(
                            'L$level',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: palette.tabActiveText,
                            ),
                          ),
                        ),
                      Flexible(
                        child: Text(
                          srdName(context, entity),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: disabled
                                ? palette.sidebarLabelSecondary
                                : palette.tabActiveText,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(child: SourceBadge(entity.source)),
                      const Spacer(),
                    ],
                  ),
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    ExpandableMarkdown(
                      data: description,
                      styleSheet:
                          dmMarkdownStyle(context)
                              .copyWith(
                        p: hintStyle(palette, 11),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
          ),
        ),
      ),
    );
  }
}
