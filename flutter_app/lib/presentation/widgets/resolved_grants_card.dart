import 'package:flutter/material.dart';

import '../../domain/entities/character/effective_character.dart';
import '../../domain/entities/entity.dart';
import '../theme/dm_tool_colors.dart';
import '../screens/database/entity_card.dart';
import '../l10n/app_localizations.dart';
import 'srd_text.dart';
import 'styled/card_page.dart';

/// Read-only summary of grants computed by [CharacterResolver] but not always
/// mirrored on the PC entity's raw ref fields — senses, damage resistances /
/// immunities / vulnerabilities, and condition immunities.
///
/// Tamamen pasif: burada tıklanacak bir şey yok. Sayılabilir sınıf kaynakları
/// (Rage, Bardic Inspiration, Sorcery Points…) buradan çıkarıldı, sayfanın
/// "Class Resources" grubunda `ClassResourcesTracker` olarak yaşıyorlar.
class ResolvedGrantsCard extends StatelessWidget {
  final EffectiveCharacter effective;
  final Map<String, Entity> entities;
  final DmToolColors palette;

  /// Character level — drives the per-level HP bonus note (Tough +2/level).
  final int characterLevel;

  /// Resolver-granted skill / tool proficiency ids that are NOT already
  /// checked on the editable proficiency table (e.g. a feat's direct
  /// `proficiency_grant` effect that never wrote back to `skills.rows`).
  /// Pre-diffed by the caller so the card surfaces only the otherwise-hidden
  /// grants instead of duplicating the whole proficiency list.
  final List<String> extraSkillProfIds;
  final List<String> extraToolProfIds;

  const ResolvedGrantsCard({
    super.key,
    required this.effective,
    required this.entities,
    required this.palette,
    this.characterLevel = 1,
    this.extraSkillProfIds = const [],
    this.extraToolProfIds = const [],
  });

  /// Satır rengini temaya oturtur: ham Material tonunun **rengini** korur
  /// (satırlar birbirinden ayırt edilebilsin diye), doygunluk/parlaklığı
  /// kart zeminine göre seçer ve bir miktar tema accent'ine karıştırır.
  /// Böylece koyu/açık her palette aynı okunabilirlikte çıkıyor.
  Color _tone(Color raw) {
    final dark = ThemeData.estimateBrightnessForColor(palette.featureCardBg) ==
        Brightness.dark;
    final h = HSLColor.fromColor(raw);
    final toned = h
        .withSaturation((h.saturation * 0.85).clamp(0.35, 0.8))
        .withLightness(dark ? 0.62 : 0.42)
        .toColor();
    return Color.lerp(toned, palette.featureCardAccent, 0.18)!;
  }

  static final _uuidRe = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');

  String _nameOf(BuildContext context, String id) {
    final e = entities[id];
    if (e != null) return srdName(context, e);
    // Unresolved entity ref (e.g. official-package content that hasn't loaded
    // yet) — don't leak a raw UUID onto the sheet. Synthetic ids (`pool:…`,
    // etc.) aren't UUIDs, so they still pass through for prettifying.
    if (_uuidRe.hasMatch(id)) return 'Unknown';
    return id;
  }

  /// One line of the styled sheet: no chips, the label and its values.
  Widget _factRow(String label, List<String> values) => Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: FactLine(
          CardFact(label, [for (final v in values) CardValue(v)]),
        ),
      );

  /// Optional range suffix for sense chips (`Darkvision 120 ft`). Returns the
  /// raw name when no override is present so other chip kinds stay untouched.
  String _nameWithRange(BuildContext context, String id) {
    final name = _nameOf(context, id);
    final r = effective.senseRanges[id];
    if (r == null || r <= 0) return name;
    return '$name $r ft';
  }

  String _chipLabel(BuildContext context, String id,
      {bool withRange = false}) {
    final name =
        withRange ? _nameWithRange(context, id) : _nameOf(context, id);
    final sources = effective.grantSources[id];
    if (sources == null || sources.isEmpty) return name;
    return '$name — ${sources.join(', ')}';
  }

  Widget _chipRow(
    String label,
    List<String> ids,
    Color chipColor, {
    bool withRange = false,
  }) {
    if (ids.isEmpty) return const SizedBox.shrink();
    if (palette.isStyled) {
      return Builder(
        builder: (context) => _factRow(label, [
          for (final id in ids) _chipLabel(context, id, withRange: withRange),
        ]),
      );
    }
    chipColor = _tone(chipColor);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: palette.sidebarLabelSecondary,
              ),
            ),
          ),
          for (final id in ids)
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: chipColor.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(palette.chipBorderRadius),
                border: Border.all(
                  color: chipColor.withValues(alpha: 0.4),
                  width: 0.5,
                ),
              ),
              child: Builder(
                builder: (context) => Text(
                  _chipLabel(context, id, withRange: withRange),
                  style: TextStyle(
                    fontSize: 12,
                    color: palette.srdInk,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Extra-speed row (fly/swim/climb/burrow). Renders as text chips of
  /// `mode N ft` since speeds aren't entity ids.
  Widget _extraSpeedsRow(BuildContext context, Map<String, int> speeds, Color chipColor) {
    if (speeds.isEmpty) return const SizedBox.shrink();
    chipColor = _tone(chipColor);
    final entries = speeds.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    if (entries.isEmpty) return const SizedBox.shrink();
    if (palette.isStyled) {
      return _factRow(L10n.of(context)!.grantsExtraSpeeds, [
        for (final e in entries) '${e.key} ${e.value} ft',
      ]);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              L10n.of(context)!.grantsExtraSpeeds,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: palette.sidebarLabelSecondary,
              ),
            ),
          ),
          for (final e in entries)
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: chipColor.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(palette.chipBorderRadius),
                border: Border.all(
                  color: chipColor.withValues(alpha: 0.4),
                  width: 0.5,
                ),
              ),
              child: Text(
                '${e.key} ${e.value} ft',
                style: TextStyle(
                  fontSize: 12,
                  color: palette.srdInk,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Generic label + plain-text chips row (values aren't entity ids). Used for
  /// the HP / initiative bonus notes. Hidden when [chips] is empty.
  Widget _textChipRow(String label, List<String> chips, Color chipColor) {
    if (chips.isEmpty) return const SizedBox.shrink();
    if (palette.isStyled) return _factRow(label, chips);
    chipColor = _tone(chipColor);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: palette.sidebarLabelSecondary,
              ),
            ),
          ),
          for (final c in chips)
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: chipColor.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(palette.chipBorderRadius),
                border: Border.all(
                  color: chipColor.withValues(alpha: 0.4),
                  width: 0.5,
                ),
              ),
              child: Text(
                c,
                style: TextStyle(fontSize: 12, color: palette.srdInk),
              ),
            ),
        ],
      ),
    );
  }

  /// Compose the feat HP-bonus note chips from the per-level + flat bonuses.
  /// Empty when the character carries no feat HP bonus.
  List<String> _hpBonusChips() {
    final perLevel = effective.hpBonusPerLevel;
    final flat = effective.hpBonusFlat;
    final total = perLevel * characterLevel + flat;
    if (total == 0) return const [];
    final sign = total > 0 ? '+' : '';
    if (perLevel != 0 && flat != 0) {
      return ['$sign$total max HP ($flat + $perLevel/level × $characterLevel)'];
    }
    if (perLevel != 0) {
      return ['$sign$total max HP ($perLevel/level × $characterLevel)'];
    }
    return ['$sign$total max HP'];
  }

  /// "Other Effects" — the `mechanicalNotes` lines collected from every
  /// granted card. These are the rules the engine does not compute
  /// (advantage riders, rerolls, reaction abilities, …) surfaced verbatim so
  /// the player still sees them on the sheet.
  Widget _mechanicalNotesBlock(BuildContext context, List<String> notes) {
    if (notes.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            L10n.of(context)!.grantsOtherEffects,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: palette.sidebarLabelSecondary,
            ),
          ),
          const SizedBox(height: 4),
          for (final note in notes)
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 2),
              child: Text(
                '• $note',
                style: TextStyle(
                  fontSize: palette.isBook ? 16 : (palette.isGallery ? 14 : 12),
                  color: palette.srdInk,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Render unarmored AC formula entries (Barbarian/Monk/Sorcerer Draconic
  /// Resilience). Sheet's AC field is manual — this row surfaces the formula
  /// so the player knows what to set it to when not wearing armor.
  Widget _unarmoredFormulasBlock(BuildContext context, List<Map<String, dynamic>> formulas) {
    if (formulas.isEmpty) return const SizedBox.shrink();
    final unarmoredColor = _tone(Colors.blueGrey);
    String describe(Map<String, dynamic> eff) {
      final payload = eff['payload'];
      if (payload is! Map) return L10n.of(context)!.grantsUnarmoredAc;
      final base = payload['base'];
      final mods = payload['ability_mods'];
      final shield = payload['shield_allowed'] == true;
      final parts = <String>[];
      if (base != null) parts.add('$base');
      if (mods is List) {
        for (final m in mods) {
          parts.add('${m.toString()}_mod');
        }
      }
      final formula = parts.join(' + ');
      return shield ? '$formula (+shield)' : formula;
    }
    if (palette.isStyled) {
      return _factRow(
        L10n.of(context)!.grantsUnarmoredAc,
        [for (final f in formulas) describe(f)],
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              L10n.of(context)!.grantsUnarmoredAc,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: palette.sidebarLabelSecondary,
              ),
            ),
          ),
          for (final eff in formulas)
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: unarmoredColor.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(palette.chipBorderRadius),
                border: Border.all(
                  color: unarmoredColor.withValues(alpha: 0.4),
                  width: 0.5,
                ),
              ),
              child: Text(
                describe(eff),
                style: TextStyle(
                  fontSize: 12,
                  color: palette.srdInk,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Render each conditionalGrants entry as a chip prefixed by the gating
  /// state. Groups entries by `kind` so the player sees one labelled row per
  /// (kind, state) bucket. Uses the kind's normal chip colour.
  Widget _conditionalGrantsBlock(BuildContext context, List<Map<String, dynamic>> grants) {
    if (grants.isEmpty) return const SizedBox.shrink();
    const colourForKind = <String, Color>{
      'damage_resistance': Colors.green,
      'damage_immunity': Colors.blue,
      'damage_vulnerability': Colors.deepOrange,
      'condition_immunity_grant': Colors.purple,
    };
    final l10n = L10n.of(context)!;
    final labelForKind = <String, String>{
      'damage_resistance': l10n.grantsResistances,
      'damage_immunity': l10n.grantsImmunities,
      'damage_vulnerability': l10n.grantsVulnerabilities,
      'condition_immunity_grant': l10n.grantsConditionImm,
    };
    // Bucket by (kind, state) → ordered id list.
    final buckets = <String, List<String>>{};
    final order = <String>[];
    for (final g in grants) {
      final kind = g['kind']?.toString() ?? '';
      final state = g['state']?.toString() ?? '';
      final ids = g['ids'];
      if (ids is! List) continue;
      final key = '$kind|$state';
      final list = buckets.putIfAbsent(key, () {
        order.add(key);
        return <String>[];
      });
      for (final id in ids) {
        if (id is String && !list.contains(id)) list.add(id);
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final key in order)
          () {
            final parts = key.split('|');
            final kind = parts[0];
            final state = parts.length > 1 ? parts[1] : '';
            final label = labelForKind[kind] ?? kind;
            final stateLabel = state.replaceFirst('state:', '');
            final fullLabel =
                stateLabel.isEmpty ? label : L10n.of(context)!.grantsWhileState(label, stateLabel);
            return _chipRow(
              fullLabel,
              buckets[key]!,
              colourForKind[kind] ?? Colors.grey,
            );
          }(),
      ],
    );
  }

  /// Resolver warnings (unapplied effect kinds, dropped rows). Rendered so
  /// "I authored an effect and nothing happened" is visible instead of silent.
  Widget _warningsBlock(BuildContext context, List<String> warnings) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            L10n.of(context)!.grantsRuleWarnings,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: palette.sidebarLabelSecondary,
            ),
          ),
          const SizedBox(height: 4),
          for (final w in warnings)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.warning_amber_rounded,
                      size: 14, color: Colors.amber),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      w,
                      style: TextStyle(fontSize: 12, color: palette.srdInk),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final senses = effective.senseEntityIds;
    final res = effective.damageResistanceIds;
    final imm = effective.damageImmunityIds;
    final vuln = effective.damageVulnerabilityIds;
    final cimm = effective.conditionImmunityIds;
    final traits = effective.autoGrantedTraitIds;
    final actions = effective.grantedActionIds;
    final bonusActions = effective.grantedBonusActionIds;
    final reactions = effective.grantedReactionIds;
    final extraSpeeds = effective.extraSpeeds;
    final conditional = effective.conditionalGrants;
    final mechanicalNotes = effective.mechanicalNotes;
    final unarmoredFormulas = effective.unarmoredFormulas;
    // Spells a level table / feat hands out automatically. Unlike traits and
    // actions these are never mirrored onto the PC's `spells_known` — the set
    // is derived from the class & subclass level tables, so a copy on the
    // character would go stale the moment the level or subclass changes.
    // Read-time only, exactly like the resistance / sense rows above.
    final alwaysPrepared = effective.alwaysPreparedSpellIds;
    final grantedSpells = effective.grantedSpellIds;
    final grantedCantrips = effective.grantedCantripIds;
    final freeCast = effective.freeCastSpellIds;
    final ritualBook = effective.ritualBookSpellIds;
    final activeConditions = effective.activeConditionIds;
    final hpChips = _hpBonusChips();
    final initiative = effective.initiativeBonus;
    final initChips = initiative != 0
        ? <String>['${initiative > 0 ? '+' : ''}$initiative initiative']
        : const <String>[];
    final armorProf = effective.proficiencies.armorCategoryIds;
    final weaponProf = effective.proficiencies.weaponCategoryIds;
    final warnings = effective.warnings;
    if (senses.isEmpty &&
        warnings.isEmpty &&
        res.isEmpty &&
        imm.isEmpty &&
        vuln.isEmpty &&
        cimm.isEmpty &&
        traits.isEmpty &&
        actions.isEmpty &&
        bonusActions.isEmpty &&
        reactions.isEmpty &&
        extraSpeeds.isEmpty &&
        conditional.isEmpty &&
        mechanicalNotes.isEmpty &&
        unarmoredFormulas.isEmpty &&
        alwaysPrepared.isEmpty &&
        grantedSpells.isEmpty &&
        grantedCantrips.isEmpty &&
        freeCast.isEmpty &&
        ritualBook.isEmpty &&
        activeConditions.isEmpty &&
        hpChips.isEmpty &&
        initChips.isEmpty &&
        extraSkillProfIds.isEmpty &&
        extraToolProfIds.isEmpty &&
        armorProf.isEmpty &&
        weaponProf.isEmpty) {
      return const SizedBox.shrink();
    }

    final l10n = L10n.of(context)!;
    // The styled sheet heads and frames the group itself.
    final styled = palette.isStyled;
    return Padding(
      padding: EdgeInsets.only(bottom: styled ? 0 : 12),
      child: Container(
        decoration: palette.isBook
            ? null
            : BoxDecoration(
                color: palette.featureCardBg,
                borderRadius: palette.isGallery
                    ? palette.r(12)
                    : BorderRadius.circular(palette.cardBorderRadius),
                border: palette.isGallery
                    ? null
                    : Border.all(color: palette.featureCardBorder, width: 0.5),
              ),
        padding: palette.isBook
            ? EdgeInsets.zero
            : styled
            ? const EdgeInsets.fromLTRB(16, 13, 16, 8)
            : const EdgeInsets.fromLTRB(12, 10, 12, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!styled) ...[
            EntityCardSectionHeading(
              title: L10n.of(context)!.grantsResolved,
              palette: palette,
              leadingIcon: Icons.shield_outlined,
            ),
            const SizedBox(height: 8),
            ],
            _chipRow(l10n.grantsSenses, senses, Colors.indigo, withRange: true),
            _extraSpeedsRow(context, extraSpeeds, Colors.lightBlue),
            _textChipRow(l10n.grantsHpBonus, hpChips, Colors.pink),
            _textChipRow(l10n.battleInitiative, initChips, Colors.lightGreen),
            _chipRow(l10n.grantsSkillProf, extraSkillProfIds, Colors.lime),
            _chipRow(l10n.grantsToolProf, extraToolProfIds, Colors.brown),
            _chipRow(l10n.grantsArmorProf, armorProf, Colors.blueGrey),
            _chipRow(l10n.grantsWeaponProf, weaponProf, Colors.orange),
            _chipRow(l10n.grantsResistances, res, Colors.green),
            _chipRow(l10n.grantsImmunities, imm, Colors.blue),
            _chipRow(l10n.grantsVulnerabilities, vuln, Colors.deepOrange),
            _chipRow(l10n.grantsConditionImm, cimm, Colors.purple),
            _conditionalGrantsBlock(context, conditional),
            _chipRow(l10n.slTraits, traits, Colors.teal),
            _chipRow(l10n.grantsActions, actions, Colors.red),
            _chipRow(l10n.grantsBonusActions, bonusActions, Colors.amber),
            _chipRow(l10n.grantsReactions, reactions, Colors.cyan),
            _mechanicalNotesBlock(context, mechanicalNotes),
            _unarmoredFormulasBlock(context, unarmoredFormulas),
            _chipRow(l10n.spellsCantrips, grantedCantrips, Colors.lightGreen),
            _chipRow(l10n.grantsAlwaysPrepared, alwaysPrepared, Colors.indigoAccent),
            _chipRow(l10n.grantsSpells, grantedSpells, Colors.purple),
            _chipRow(l10n.grantsFreeCasts, freeCast, Colors.deepPurple),
            _chipRow(l10n.grantsRitualBook, ritualBook, Colors.brown),
            _chipRow(l10n.grantsActiveConditions, activeConditions, Colors.redAccent),
            if (warnings.isNotEmpty) _warningsBlock(context, warnings),
          ],
        ),
      ),
    );
  }
}
