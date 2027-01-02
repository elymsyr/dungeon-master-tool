import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../widgets/styled/battle.dart';
import '../../widgets/styled/kit.dart';
import '../../widgets/field_widgets/entity_link.dart' show navigateToEntity;
import '../../../application/providers/character_provider.dart';
import '../../../application/providers/combat_provider.dart';
import '../../../application/providers/entity_provider.dart';
import '../../../application/providers/online_worlds_provider.dart';
import '../../../application/providers/role_provider.dart';
import '../../../application/providers/world_characters_provider.dart';
import '../../../core/utils/screen_type.dart';
import '../../widgets/dice/dice_fab.dart';
import '../../../domain/entities/character.dart';
import '../../../domain/entities/entity.dart';
import '../../../domain/entities/schema/encounter_config.dart';
import '../../../domain/entities/schema/world_schema.dart';
import '../../../domain/entities/session.dart';
import '../../../domain/services/free_encounter.dart';
import '../../../domain/services/free_template.dart' show isFreeTemplate;
import '../../dialogs/add_condition_dialog.dart';
import '../../dialogs/entity_selector_dialog.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/dm_tool_colors.dart';
import '../../widgets/battle_map/battle_map_controls.dart';
import '../../widgets/battle_map/saved_battles.dart';
import '../../widgets/battle_map/battle_map_style.dart';
import '../../widgets/condition_badge.dart';
import '../../widgets/dispose_on_unmount.dart';
import '../../widgets/hp_bar.dart';
import '../../widgets/markdown_text_area.dart';
import '../battle_map/battle_map_screen.dart';
import '../../widgets/srd_text.dart';
import '../../../application/providers/content_translator_provider.dart';
import '../../widgets/styled/reading_text.dart';
import '../../widgets/perf/text_outline.dart';

/// Session tab: the battle map fills it. The encounter (combatant list)
/// opens from the left, its controls sit in a bottom bar that is always on
/// screen, and the event log floats bottom right like a game chat.
class SessionScreen extends ConsumerStatefulWidget {
  const SessionScreen({super.key});

  @override
  ConsumerState<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends ConsumerState<SessionScreen> {
  // Left encounter panel; null = default: open on desktop/tablet, closed on
  // a phone, where it covers the map.
  bool? _encounterOpen;
  // Desktop/tablet: width of the encounter panel, dragged from its right edge.
  double _panelWidth = 400;
  // Shown / hidden from the combat bar; null = default: shown on
  // desktop/tablet, hidden on a phone, where it takes map room.
  bool? _logVisible;

  @override
  Widget build(BuildContext context) {
    // Savaşçı/durum adları SRD çevirisiyle gösterilir; tablo yüklenince yeniden çiz.
    ref.watch(contentTranslatorProvider);
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final phone = getScreenType(context) == ScreenType.phone;
    // Rulebook and Gallery give the turn order a whole phone screen.
    final styled = palette.isStyled;
    final turnScreen = phone && styled;
    final open = _encounterOpen ?? (!phone || turnScreen);
    final logVisible = _logVisible ?? !phone;

    // İlk encounter yoksa oluştur
    final isEmpty = ref.watch(combatProvider.select((s) => s.encounters.isEmpty));
    if (isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(combatProvider.notifier).createEncounter('Encounter 1');
      });
    }

    final body = LayoutBuilder(builder: (context, constraints) {
      final panelWidth = turnScreen
          ? constraints.maxWidth
          : phone
          ? min(constraints.maxWidth * 0.8, 320.0)
          : _panelWidth.clamp(280.0, max(280.0, constraints.maxWidth * 0.6)).toDouble();
      final mapLeft = open && !phone ? panelWidth : 0.0;
      // Buttons sit straight on the map, clear of the phone map bar and the
      // dice button; the log sits above them and the dice button on the right.
      final barBottom = (phone ? kBattleMapMobileToolbarHeight : 0.0) + 8;
      final barHeight = phone ? kPhoneCombatBarHeight : 40.0;
      final chatWidth = min(constraints.maxWidth - 24, 320.0);
      return Stack(
        children: [
          // Map — pushed aside by the panel on wide screens, under it on a
          // phone. Always the first child, so it never remounts.
          // Laid out but not drawn while the turn list covers it.
          Positioned(
            left: mapLeft,
            top: 0,
            right: 0,
            bottom: 0,
            child: TickerMode(
              enabled: !(turnScreen && open),
              child: Offstage(
                offstage: turnScreen && open,
                child: const ClipRect(child: _SessionBattleMap()),
              ),
            ),
          ),
          if (open)
            Positioned(
              left: 0,
              top: 0,
              bottom: turnScreen
                  ? 0
                  : phone
                  ? barBottom + barHeight + 4
                  : 0,
              width: panelWidth,
              child: Material(
                color: Theme.of(context).scaffoldBackgroundColor,
                shape: turnScreen
                    ? null
                    : Border(right: BorderSide(color: palette.sidebarDivider)),
                child: Consumer(builder: (context, ref, _) {
                  final (encounters, enc) = ref.watch(combatProvider.select(
                    (s) => (s.encounters, s.activeEncounter),
                  ));
                  return styled
                      ? _styledBattle(palette, encounters, enc, phone: phone)
                      : _buildEncounterPanel(palette, encounters, enc, phone: phone);
                }),
              ),
            ),
          if (open && !phone)
            Positioned(
              left: panelWidth - 4,
              top: 0,
              bottom: 0,
              width: 8,
              child: MouseRegion(
                cursor: SystemMouseCursors.resizeColumn,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onHorizontalDragUpdate: (d) => setState(() => _panelWidth = panelWidth + d.delta.dx),
                ),
              ),
            ),
          // Event log, over everything.
          if (logVisible && !(phone && open))
            Positioned(
              right: 12,
              bottom: max(barBottom + barHeight + 4, kAboveDiceFab + (styled ? 10 : 0)),
              width: chatWidth,
              child: const _SessionChat(),
            ),
          // The styled panel carries these in its own header.
          if (!(styled && open))
          Positioned(
            left: mapLeft + 8,
            bottom: barBottom,
            child: ConstrainedBox(
              // The phone's dice button sits down in the map bar, so the
              // combat bar has the whole width there.
              constraints: BoxConstraints(maxWidth: max(0.0, constraints.maxWidth - mapLeft - 8 - (phone ? 8 : kDiceFabLane))),
              child: Consumer(builder: (context, ref, _) {
                final round = ref.watch(combatProvider.select((s) => s.activeEncounter?.round ?? 1));
                // Its own backdrop: the buttons stay readable over a bright map.
                final bar = BattleMapFloating(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: _buildCombatBar(palette, round, open: open, phone: phone),
                );
                // A fixed height, so what sits above the bar can clear it.
                return phone ? SizedBox(height: barHeight, child: bar) : bar;
              }),
            ),
          ),
        ],
      );
    });
    if (!turnScreen) return body;
    // The list and the map are two sides of one tab, both named in plain sight.
    final l10n = L10n.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 2, 20, 8),
          child: StyledSwitch<bool>(
            current: open,
            options: [
              (true, Icons.format_list_numbered, l10n.sessionCombat),
              (false, Icons.grid_on, l10n.sessionBattleMap),
            ],
            onSelect: (v) => setState(() => _encounterOpen = v),
          ),
        ),
        Expanded(
          // Nothing scrolls under the top row here; the switch is in between.
          child: NotificationListener<ScrollNotification>(
            onNotification: (_) => true,
            child: body,
          ),
        ),
      ],
    );
  }

  // ============================================================
  // ENCOUNTER PANELİ — soldan açılır
  // ============================================================
  Widget _buildEncounterPanel(
      DmToolColors palette, List<Encounter> encounters, Encounter? enc, {required bool phone}) {
    final l10n = L10n.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // === Encounter satırı ===
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 4),
          child: Row(
            children: [
              Expanded(
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: enc?.id,
                    isDense: true,
                    isExpanded: true,
                    style: TextStyle(fontFamily: palette.bodyFont, fontSize: 13, color: palette.tabActiveText, fontWeight: FontWeight.w600),
                    dropdownColor: palette.uiPopupBg,
                    items: encounters.map((e) =>
                      DropdownMenuItem(value: e.id, child: Text(e.name, style: const TextStyle(fontSize: 13)))
                    ).toList(),
                    onChanged: (id) { if (id != null) ref.read(combatProvider.notifier).switchEncounter(id); },
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.add, size: 20),
                onPressed: () => ref.read(combatProvider.notifier).createEncounter('Encounter ${encounters.length + 1}'),
                tooltip: l10n.sessionNewEncounter,
              ),
              IconButton(
                icon: const Icon(Icons.edit, size: 18),
                onPressed: enc == null ? null : () => _renameEncounter(enc),
                tooltip: l10n.sessionRename,
              ),
              IconButton(
                icon: Icon(Icons.delete, size: 18, color: palette.dangerBtnBg),
                onPressed: encounters.length > 1 && enc != null ? () => ref.read(combatProvider.notifier).deleteEncounter(enc.id) : null,
                tooltip: l10n.btnDelete,
              ),
            ],
          ),
        ),

        Divider(height: 1, color: palette.sidebarDivider),

        // === Combatants (DragTarget her zaman aktif) ===
        Expanded(
          child: DragTarget<String>(
            onWillAcceptWithDetails: (details) => ref.read(combatProvider.notifier).canAddToEncounter(details.data),
            onAcceptWithDetails: (details) => ref.read(combatProvider.notifier).addCombatantFromEntity(details.data),
            builder: (context, candidateData, rejectedData) {
              return Stack(
                fit: StackFit.expand,
                children: [
                  enc == null || enc.combatants.isEmpty
                      ? Center(child: Text(phone ? l10n.sessionNoCombatantsShort : l10n.sessionNoCombatants, textAlign: TextAlign.center, style: TextStyle(color: palette.sidebarLabelSecondary, fontSize: 12)))
                      : phone
                          ? _buildMobileCombatList(palette, enc)
                          : _buildCombatTable(palette, enc),
                  if (candidateData.isNotEmpty)
                    IgnorePointer(
                      child: Container(
                        decoration: BoxDecoration(border: Border.all(color: palette.tabIndicator, width: 2)),
                      ),
                    ),
                ],
              );
            },
          ),
        ),

      ],
    );
  }

  // ============================================================
  // SAVAŞ BUTONLARI — haritanın üstünde, panel kapalıyken de görünür
  // ============================================================

  /// Panel toggle · round · Next turn · Roll initiative · Add ▾ · ⋮, with no
  /// background of their own.
  Widget _buildCombatBar(DmToolColors palette, int round, {required bool open, required bool phone}) {
    final l10n = L10n.of(context)!;
    final row = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // The styled phone has the switch on top for this.
          if (!(phone && palette.isStyled))
          IconButton(
            icon: Icon(open ? Icons.menu_open : Icons.menu, size: 18),
            tooltip: l10n.sessionCombat,
            style: phone ? battleMapPhoneIconStyle : null,
            visualDensity: phone ? null : VisualDensity.compact,
            onPressed: () => setState(() => _encounterOpen = !open),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              phone ? l10n.sessionRoundShort(round) : l10n.sessionRound(round),
              style: TextStyle(fontSize: phone ? 11 : 12, fontWeight: FontWeight.bold, color: palette.uiFloatingText),
            ),
          ),
          SizedBox(width: phone ? 2 : 6),
          ..._combatButtons(palette, compact: phone),
          // The phone has no top bar: showing the map to players sits here.
          if (phone)
            Consumer(builder: (context, ref, _) {
              final id = ref.watch(combatProvider.select((s) => s.activeEncounter?.id));
              return id == null ? const SizedBox.shrink() : BattleMapCastButton(encounterId: id);
            }),
        ],
      );
    // A phone shrinks the row rather than hiding a button off its edge
    // ("Sıradaki" is much wider than "Next").
    return phone
        ? FittedBox(fit: BoxFit.scaleDown, child: row)
        : SingleChildScrollView(scrollDirection: Axis.horizontal, child: row);
  }

  void _onCombatAction(String action) {
    switch (action) {
      case 'quick_add': _showQuickAddDialog();
      case 'save_battle' || 'close_battle':
        final id = ref.read(combatProvider).activeEncounter?.id;
        if (id == null) return;
        unawaited(action == 'save_battle'
            ? showSaveBattleDialog(context, ref, id)
            : closeBattleMap(context, ref, id));
      case 'add': _showAddDialog();
      case 'add_players': _showAddPlayersDialog();
      case 'reset_init': _promptResetInitiative();
      case 'clear_all': ref.read(combatProvider.notifier).clearAll();
    }
  }

  /// Next turn · Roll initiative · Add ▾ · ⋮ — shared by desktop and phone.
  /// [compact] (phone) drops the labels except on Next.
  List<Widget> _combatButtons(DmToolColors palette, {required bool compact}) {
    final l10n = L10n.of(context)!;
    final height = compact ? 32.0 : 36.0;
    final text = TextStyle(fontSize: compact ? 11 : 12);
    final compactIcon = battleMapPhoneIconStyle;
    final logVisible = _logVisible ?? !compact;
    // A free template without anything to roll has no roll button (V18).
    final canRoll = canRollEncounter(ref.watch(worldSchemaProvider));
    return [
      FilledButton.icon(
        onPressed: () => ref.read(combatProvider.notifier).nextTurn(),
        icon: const Icon(Icons.skip_next, size: 18),
        label: Text(compact ? l10n.sessionNext : l10n.sessionNextTurn, style: text),
        style: FilledButton.styleFrom(
          backgroundColor: palette.isStyled ? palette.tabActiveText : palette.actionBtnBg,
          foregroundColor: palette.isStyled ? palette.canvasBg : palette.actionBtnText,
          minimumSize: Size(0, height),
          padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 14),
          tapTargetSize: compact ? MaterialTapTargetSize.shrinkWrap : null,
        ),
      ),
      SizedBox(width: compact ? 2 : 6),
      if (!canRoll)
        const SizedBox.shrink()
      else if (compact)
        IconButton(
          onPressed: _promptRollInitiative,
          icon: const Icon(Icons.casino, size: 18),
          tooltip: l10n.sessionRollInitiative,
          style: compactIcon,
        )
      else ...[
        OutlinedButton.icon(
          onPressed: _promptRollInitiative,
          icon: const Icon(Icons.casino, size: 18),
          label: Text(l10n.sessionRollInitiative, style: text),
          style: OutlinedButton.styleFrom(
            minimumSize: Size(0, height),
            padding: const EdgeInsets.symmetric(horizontal: 14),
          ),
        ),
        const SizedBox(width: 6),
      ],
      PopupMenuButton<String>(
        tooltip: l10n.sessionAdd,
        onSelected: _onCombatAction,
        itemBuilder: (_) => [
          PopupMenuItem(value: 'quick_add', child: _popupItem(Icons.bolt, l10n.sessionQuickAdd, palette.successBtnBg)),
          PopupMenuItem(value: 'add', child: _popupItem(Icons.person_add, l10n.sessionAddFromDatabase, palette.primaryBtnBg)),
          PopupMenuItem(value: 'add_players', child: _popupItem(Icons.group_add, l10n.sessionAddPlayersMenu, palette.primaryBtnBg)),
        ],
        icon: compact ? const Icon(Icons.person_add, size: 18) : null,
        style: compact ? compactIcon : null,
        // PopupMenuButton handles the tap; IgnorePointer keeps the button
        // looking enabled without stealing it.
        child: compact
            ? null
            : IgnorePointer(
                child: OutlinedButton.icon(
                  onPressed: () {},
                  icon: const Icon(Icons.add_circle_outline, size: 18),
                  label: Text(l10n.sessionAdd, style: text),
                  style: OutlinedButton.styleFrom(
                    minimumSize: Size(0, height),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                ),
              ),
      ),
      IconButton(
        onPressed: () => setState(() => _logVisible = !logVisible),
        icon: Icon(logVisible ? Icons.speaker_notes : Icons.speaker_notes_off, size: 18),
        tooltip: l10n.sessionEventLog,
        style: compact ? compactIcon : null,
      ),
      PopupMenuButton<String>(
        tooltip: l10n.sessionActions,
        icon: const Icon(Icons.more_vert, size: 18),
        style: compact ? compactIcon : null,
        onSelected: _onCombatAction,
        itemBuilder: (_) => [
          _menuRow('save_battle', Icons.bookmark_add_outlined, l10n.bmSaveBattle),
          _menuRow('close_battle', Icons.close, l10n.bmCloseBattle, color: palette.dangerBtnBg),
          _menuRow('reset_init', Icons.replay, l10n.sessionResetInitiative),
          _menuRow('clear_all', Icons.delete_sweep, l10n.sessionClearAll),
        ],
      ),
    ];
  }

  /// Player chars in the active world. Online: pull from
  /// `worldCharactersProvider` (mirror covers other-player chars the local
  /// `characterListProvider` doesn't hydrate). Offline: filter the local
  /// list by worldId.
  List<Character> _ownedWorldCharacters() {
    final worldId = ref.read(activeCampaignIdProvider).valueOrNull;
    final onlineIds = ref.read(onlineWorldIdsProvider);
    if (worldId != null && onlineIds.contains(worldId)) {
      final rows =
          ref.read(worldCharactersProvider(worldId)).valueOrNull ?? const [];
      final out = <Character>[];
      for (final r in rows) {
        try {
          final decoded = jsonDecode(r.payloadJson);
          if (decoded is Map<String, dynamic>) {
            out.add(Character.fromJson(decoded).copyWith(
              worldId: r.worldId,
              ownerId: r.ownerId,
            ));
          }
        } catch (_) {/* skip malformed */}
      }
      return out;
    }
    final list = ref.read(characterListProvider).valueOrNull ?? const [];
    return list.where((c) => c.worldId == worldId).toList();
  }

  /// Minimal theme-aware dialog opened from Actions → Add Players. Compact
  /// list: "Add all" row + one row per owned char. No extra chrome.
  Future<void> _showAddPlayersDialog() async {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final l10n = L10n.of(context)!;
    final chars = _ownedWorldCharacters();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) {
        return ReadingText(child: Dialog(
          backgroundColor: palette.uiPopupBg,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: palette.br,
            side: BorderSide(color: palette.featureCardBorder),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Text(
                    l10n.sessionAddPlayersTitle,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: palette.sidebarLabelSecondary,
                    ),
                  ),
                ),
                Divider(height: 1, color: palette.sidebarDivider),
                if (chars.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    child: Text(
                      l10n.sessionNoOwnedChars,
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.sidebarLabelSecondary,
                      ),
                    ),
                  )
                else ...[
                  _addPlayersRow(
                    palette: palette,
                    icon: Icons.group_add,
                    label: l10n.sessionAddAll,
                    onTap: () {
                      for (final c in chars) {
                        ref
                            .read(combatProvider.notifier)
                            .addCombatantForCharacter(c);
                      }
                      Navigator.pop(ctx);
                    },
                  ),
                  Divider(height: 1, color: palette.sidebarDivider),
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: chars.length,
                      itemBuilder: (_, i) {
                        final c = chars[i];
                        return _addPlayersRow(
                          palette: palette,
                          icon: Icons.person,
                          label: c.entity.name,
                          onTap: () {
                            ref
                                .read(combatProvider.notifier)
                                .addCombatantForCharacter(c);
                            Navigator.pop(ctx);
                          },
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
        ));
      },
    );
  }

  Widget _addPlayersRow({
    required DmToolColors palette,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Icon(icon, size: 16, color: palette.tabActiveText),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  color: palette.tabActiveText,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A dropdown row like the Add menu's, in the menu's own text colour.
  PopupMenuItem<String> _menuRow(String value, IconData icon, String label,
      {Color? color}) {
    return PopupMenuItem(
      value: value,
      child: Builder(
        builder: (context) => _popupItem(
          icon,
          label,
          color ??
              Theme.of(context).extension<DmToolColors>()!.uiPopupText,
          labelColor: color,
        ),
      ),
    );
  }

  Widget _popupItem(IconData icon, String label, Color iconColor, {Color? labelColor}) {
    return Row(
      children: [
        Icon(icon, size: 18, color: iconColor),
        const SizedBox(width: 10),
        Text(label, style: TextStyle(fontSize: 13, color: labelColor)),
      ],
    );
  }

  // ============================================================
  // COMBAT TABLE
  // ============================================================

  /// Sentinel `subFieldKey` for the special "Conditions" column. Lets the
  /// user position the condition badges anywhere in the table column list
  /// from the encounter settings editor instead of the legacy "always at
  /// the end" placement. Detected by both the header and row builders.
  static const String conditionsColumnKey = encounterConditionsColumn;

  /// Returns the column list for the combat tracker, falling back to a
  /// hardcoded legacy default (Init / AC / HP) when the loaded schema's
  /// `encounterConfig.columns` is empty — guarantees the table still shows
  /// the basic combat stats on legacy / un-configured campaigns. The
  /// fallback intentionally omits `level`: it used to live here and would
  /// silently re-appear after a user removed it from the template, which
  /// looked like a bug.
  static const List<EncounterColumnConfig> _fallbackCombatColumns = [
    EncounterColumnConfig(subFieldKey: 'initiative', label: 'Init', editable: true, width: 48),
    EncounterColumnConfig(subFieldKey: 'ac',         label: 'AC',  editable: true, width: 36),
    EncounterColumnConfig(subFieldKey: 'hp',         label: 'HP',  editable: true, showButtons: true, width: 130),
  ];

  static List<EncounterColumnConfig> _effectiveColumns(EncounterConfig cfg) =>
      cfg.columns.isNotEmpty ? cfg.columns : _fallbackCombatColumns;

  /// True when the user has explicitly placed a Conditions column via the
  /// encounter settings editor. Used by the renderer to skip the legacy
  /// "always at the end" Conditions block — the user-positioned one
  /// already shows them.
  static bool _hasConditionsColumn(List<EncounterColumnConfig> cols) =>
      cols.any((c) => c.subFieldKey == conditionsColumnKey);

  /// Sub-field labels of the schema's condition-stats field, for badge
  /// tooltips.
  static List<Map<String, String>>? _conditionSubFields(WorldSchema schema) {
    final key = schema.encounterConfig.conditionStatsFieldKey;
    for (final cat in schema.categories) {
      for (final f in cat.fields) {
        if (f.fieldKey == key) return f.subFields;
      }
    }
    return null;
  }

  /// The conditions column is often narrower than its name: show an icon then,
  /// rather than a cut-off word.
  Widget _conditionsHeader(DmToolColors palette, String label) {
    final style = TextStyle(
        fontSize: 10, fontWeight: FontWeight.w600, color: palette.tabText);
    return LayoutBuilder(builder: (context, constraints) {
      final painter = TextPainter(
        text: TextSpan(
            text: label,
            style: DefaultTextStyle.of(context).style.merge(style)),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final fits = painter.width <= constraints.maxWidth;
      painter.dispose();
      return fits
          ? Text(label, maxLines: 1, style: style)
          : Tooltip(
              message: label,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Icon(Icons.label_outline,
                    size: 12, color: palette.tabText),
              ),
            );
    });
  }

  Widget _buildCombatTable(DmToolColors palette, Encounter enc) {
    final l10n = L10n.of(context)!;
    // `watch` (not `read`) so the table rebuilds when the lazy template
    // sync flow swaps the world schema in place — otherwise edits to the
    // template's columns / labels never reach this screen until a full
    // restart.
    final schema = ref.watch(worldSchemaProvider);
    final cfg = encounterConfigOf(schema);
    final cols = _effectiveColumns(cfg);
    // When the user has placed a conditions column explicitly via the
    // table-columns editor, that column owns the condition badges and the
    // legacy "always at the end" block is skipped. Otherwise the legacy
    // block keeps showing up so existing campaigns don't lose conditions.
    // A free template has no legacy block (DESIGN §14.5).
    final free = isFreeTemplate(schema);
    final hasConditions = free || _hasConditionsColumn(cols);

    return Column(
      children: [
        // Header — Name + dynamic columns (with optional Conditions column).
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          color: palette.tabBg,
          child: Row(
            children: [
              Expanded(flex: 6, child: Text(l10n.sessionName, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: palette.tabText))),
              ...cols.map((col) {
                if (col.subFieldKey == conditionsColumnKey) {
                  // Conditions column lives in the user-chosen position;
                  // give it `Expanded` so the badges have room to wrap.
                  return Expanded(
                    flex: 2,
                    child: _conditionsHeader(palette,
                        col.label.isEmpty ? l10n.sessionConditions : col.label),
                  );
                }
                return SizedBox(
                  width: col.width > 0 ? col.width.toDouble() : 60,
                  child: Text(col.label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: palette.tabText), textAlign: TextAlign.center),
                );
              }),
              if (!hasConditions) ...[
                const SizedBox(width: 8),
                Expanded(flex: 2, child: _conditionsHeader(palette, l10n.sessionConditions)),
              ],
              const SizedBox(width: 28),
            ],
          ),
        ),
        // Rows — drops land on the panel's DragTarget. A free template's
        // DM drags rows by the name (DESIGN §14.3).
        Expanded(
          child: _combatantList(
            free: free,
            count: enc.combatants.length,
            itemBuilder: (context, index) => _CombatantRow(
              key: ValueKey(enc.combatants[index].id),
              combatant: enc.combatants[index],
              index: index,
              turnIndex: enc.turnIndex,
              palette: palette,
              draggable: free,
              onModifyStat: (c, subKey, delta, stats, cfg) => _modifyStat(c, subKey, delta, stats, cfg),
              onSetStat: (c, subKey, newVal, cfg) => _setStat(c, subKey, newVal, cfg),
              onShowAddCondition: (combatantId, _) => showAddConditionDialog(context, ref, combatantId),
            ),
          ),
        ),
      ],
    );
  }

  /// The combatant rows; reorderable in a free template.
  Widget _combatantList({
    required bool free,
    required int count,
    required IndexedWidgetBuilder itemBuilder,
    EdgeInsets? padding,
  }) {
    if (!free) {
      return ListView.builder(padding: padding, itemCount: count, itemBuilder: itemBuilder);
    }
    return ReorderableListView.builder(
      padding: padding,
      buildDefaultDragHandles: false,
      itemCount: count,
      itemBuilder: itemBuilder,
      onReorderItem: (from, to) =>
          ref.read(combatProvider.notifier).reorderCombatant(from, to),
    );
  }

  /// Adjust a combat-stat subfield by [delta]. Only mutates the combatant
  /// snapshot — the source entity is never touched (encounter is a COPY).
  void _modifyStat(Combatant c, String subKey, int delta, Map<String, dynamic> stats, EncounterConfig cfg) {
    if (subKey == 'hp') {
      ref.read(combatProvider.notifier).modifyHp(c.id, delta);
      return;
    }
    final currentVal = int.tryParse(stats[subKey]?.toString() ?? '') ?? 0;
    final maxKey = 'max_$subKey';
    final maxVal = int.tryParse(stats[maxKey]?.toString() ?? '') ?? 9999;
    final newVal = (currentVal + delta).clamp(0, maxVal);
    ref.read(combatProvider.notifier)
        .setStat(c.id, subKey, newVal.toString());
  }

  /// Set a combat-stat subfield to a raw string. Combatant-only write.
  void _setStat(Combatant c, String subKey, String newVal, EncounterConfig cfg) {
    ref.read(combatProvider.notifier).setStat(c.id, subKey, newVal);
  }

  /// Roll initiative for every combatant. d20 fixed — no dice picker. PC
  /// chars roll 1d20 + modifier; monsters with a flat `initiative_score`
  /// skip the roll and use that score directly.
  void _promptRollInitiative() {
    ref.read(combatProvider.notifier).rollInitiatives();
  }

  /// Reset every combatant's initiative back to its flat modifier (no roll).
  void _promptResetInitiative() {
    ref.read(combatProvider.notifier).resetInitModifiers();
  }

  Widget _buildMobileCombatList(DmToolColors palette, Encounter enc) {
    final schema = ref.read(worldSchemaProvider);
    final cfg = encounterConfigOf(schema);
    // Once per list build, not per item.
    final condSubFields = _conditionSubFields(schema);
    // Free template: its own columns as chips, long-press to drag the card.
    final free = isFreeTemplate(schema);
    final freeCols = [
      if (free)
        for (final col in cfg.columns)
          if (col.subFieldKey != cfg.initiativeSubField &&
              col.subFieldKey != 'hp' &&
              col.subFieldKey != conditionsColumnKey)
            col,
    ];
    final showConditions = !free || _hasConditionsColumn(cfg.columns);

    return _combatantList(
      free: free,
      padding: const EdgeInsets.symmetric(vertical: 4),
      count: enc.combatants.length,
      itemBuilder: (context, index) {
        final c = enc.combatants[index];
        // Encounter is a COPY — read stats from combatant snapshot, not the
        // live entity. Source entity may not be in `entities` map (other
        // player's owned char) and never updates after add anyway.
        final statsMap = Map<String, dynamic>.from(c.stats);

        final card = _MobileCombatCard(
          key: free ? null : ValueKey(c.id),
          combatant: c,
          isActive: index == enc.turnIndex,
          palette: palette,
          statsMap: statsMap,
          freeColumns: free ? freeCols : null,
          showConditions: showConditions,
          showInit: cfg.initiativeSubField.isNotEmpty,
          onModifyStat: (subKey, delta) => _modifyStat(c, subKey, delta, statsMap, cfg),
          onDelete: () => ref.read(combatProvider.notifier).deleteCombatant(c.id),
          onAddCondition: (id) => showAddConditionDialog(context, ref, id),
          onRemoveCondition: (id, name) => ref.read(combatProvider.notifier).removeCondition(id, name),
          onUpdateConditionDuration: (id, name, dur) => ref.read(combatProvider.notifier).updateConditionDuration(id, name, dur),
          conditionStatsSubFields: condSubFields,
          getConditionStats: (entityId) {
            if (entityId == null) return {};
            final allEntities = ref.read(entityProvider);
            final e = allEntities[entityId];
            final raw = e?.fields[cfg.conditionStatsFieldKey];
            return raw is Map ? Map<String, dynamic>.from(raw) : {};
          },
        );
        if (!free) return card;
        return ReorderableDelayedDragStartListener(
          key: ValueKey(c.id),
          index: index,
          child: card,
        );
      },
    );
  }

  /// Rulebook and Gallery: the turn order with everything the classic panel
  /// and its bar can do.
  Widget _styledBattle(
    DmToolColors palette,
    List<Encounter> encounters,
    Encounter? enc, {
    required bool phone,
  }) {
    final l10n = L10n.of(context)!;
    final notifier = ref.read(combatProvider.notifier);
    final logVisible = _logVisible ?? !phone;
    final log = phone
        ? ref.watch(combatProvider.select((s) => s.eventLog))
        : null;
    return DragTarget<String>(
      onWillAcceptWithDetails: (d) => notifier.canAddToEncounter(d.data),
      onAcceptWithDetails: (d) => notifier.addCombatantFromEntity(d.data),
      builder: (context, candidates, _) => DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: candidates.isEmpty
              ? null
              : Border.all(color: palette.accentInk, width: 2),
        ),
        child: StyledBattle(
          compact: !phone,
          round: enc?.round ?? 1,
          turn: enc?.turnIndex ?? -1,
          fighters: [
            if (enc != null)
              for (final c in enc.combatants) _fighter(palette, c),
          ],
          encounter: enc?.name ?? l10n.sessionNoActiveEncounter,
          encounters: [
            for (final e in encounters)
              StyledAction(
                e.id == enc?.id ? Icons.check : Icons.flag_outlined,
                e.name,
                () => notifier.switchEncounter(e.id),
              ),
            StyledAction(
              Icons.add,
              l10n.sessionNewEncounter,
              () => notifier.createEncounter(
                'Encounter ${encounters.length + 1}',
              ),
            ),
            if (enc != null)
              StyledAction(
                Icons.edit_outlined,
                l10n.sessionRename,
                () => _renameEncounter(enc),
              ),
            if (enc != null && encounters.length > 1)
              StyledAction(
                Icons.delete_outline,
                l10n.btnDelete,
                () => notifier.deleteEncounter(enc.id),
                danger: true,
              ),
          ],
          add: [
            StyledAction(
              Icons.menu_book_outlined,
              l10n.sessionAddFromDatabase,
              _showAddDialog,
            ),
            StyledAction(
              Icons.bolt,
              l10n.sessionQuickAdd,
              () => _onCombatAction('quick_add'),
            ),
            StyledAction(
              Icons.group_add_outlined,
              l10n.sessionAddPlayersMenu,
              () => _onCombatAction('add_players'),
            ),
          ],
          // A free template without anything to roll has no roll button (V18).
          onRoll: canRollEncounter(ref.watch(worldSchemaProvider))
              ? _promptRollInitiative
              : null,
          tools: [
            if (!phone)
              IconButton(
                icon: const Icon(Icons.menu_open),
                tooltip: l10n.mainCloseSidebar,
                onPressed: () => setState(() => _encounterOpen = false),
              ),
            if (enc != null) BattleMapCastButton(encounterId: enc.id),
            if (!phone)
              IconButton(
                icon: Icon(
                  logVisible
                      ? Icons.speaker_notes_outlined
                      : Icons.speaker_notes_off_outlined,
                ),
                tooltip: l10n.sessionEventLog,
                onPressed: () => setState(() => _logVisible = !logVisible),
              ),
          ],
          more: [
            StyledAction(
              Icons.bookmark_add_outlined,
              l10n.bmSaveBattle,
              () => _onCombatAction('save_battle'),
            ),
            StyledAction(
              Icons.replay,
              l10n.sessionResetInitiative,
              () => _onCombatAction('reset_init'),
            ),
            StyledAction(
              Icons.close,
              l10n.bmCloseBattle,
              () => _onCombatAction('close_battle'),
              danger: true,
            ),
            StyledAction(
              Icons.delete_sweep_outlined,
              l10n.sessionClearAll,
              () => _onCombatAction('clear_all'),
              danger: true,
            ),
          ],
          emptyText: phone
              ? l10n.sessionNoCombatantsShort
              : l10n.sessionNoCombatants,
          onNext: notifier.nextTurn,
          onReorder: isFreeTemplate(ref.read(worldSchemaProvider))
              ? notifier.reorderCombatant
              : null,
          log: log,
          onLog: phone ? notifier.addLog : null,
        ),
      ),
    );
  }

  BattleFighter _fighter(DmToolColors palette, Combatant c) {
    final l10n = L10n.of(context)!;
    final schema = ref.read(worldSchemaProvider);
    final cfg = encounterConfigOf(schema);
    final cols = _effectiveColumns(cfg);
    final free = isFreeTemplate(schema);
    final notifier = ref.read(combatProvider.notifier);
    final entity = ref.read(entityProvider)[c.entityId];
    int num(Object? v) => int.tryParse(v?.toString() ?? '') ?? 0;
    final hp = num(c.stats['hp']);

    void edit(String label, String key, String initial) => _editText(
      label: label,
      initial: initial,
      onSubmit: (v) => _setStat(c, key, v, cfg),
    );

    late final BattleFighter fighter;
    return fighter = BattleFighter(
      id: c.id,
      name: srdCombatantName(context, c),
      art: ArtSource(
        path: entity == null
            ? ''
            : entity.imagePath.isNotEmpty
            ? entity.imagePath
            : (entity.images.firstOrNull ?? ''),
        icon: Icons.person,
      ),
      init: free && cfg.initiativeSubField.isEmpty ? null : c.init,
      hp: hp,
      maxHp: num(c.stats['max_hp'] ?? c.stats['hp']),
      stats: [
        for (final col in cols)
          if (col.subFieldKey != 'hp' &&
              col.subFieldKey != cfg.initiativeSubField &&
              col.subFieldKey != 'initiative' &&
              col.subFieldKey != conditionsColumnKey)
            BattleStat(
              col.label,
              c.stats[col.subFieldKey]?.toString() ?? '',
              () => edit(
                col.label,
                col.subFieldKey,
                c.stats[col.subFieldKey]?.toString() ?? '',
              ),
            ),
      ],
      conditionNames: [
        for (final x in c.conditions) srdConditionName(context, x.name),
      ],
      conditions: [
        for (final x in c.conditions)
          ConditionBadge(
            condition: x,
            combatantId: c.id,
            palette: palette,
            conditionStats: () {
              final raw = ref
                  .read(entityProvider)[x.entityId]
                  ?.fields[cfg.conditionStatsFieldKey];
              return raw is Map ? Map<String, dynamic>.from(raw) : null;
            }(),
            conditionStatsSubFields: _conditionSubFields(schema),
            onRemove: () => notifier.removeCondition(c.id, x.name),
            onUpdateDuration: (d) =>
                notifier.updateConditionDuration(c.id, x.name, d),
          ),
      ],
      onHp: () async {
        final change = await showHpPad(
          context,
          fighter: fighter,
          onEdit: () => _editHp(c, entity, cfg),
        );
        if (change != null) notifier.modifyHp(c.id, change);
      },
      onInit: () => edit(
        l10n.battleInitiative,
        cfg.initiativeSubField.isEmpty ? 'initiative' : cfg.initiativeSubField,
        '',
      ),
      onCondition: free && !_hasConditionsColumn(cols)
          ? null
          : () => showAddConditionDialog(context, ref, c.id),
      onOpen: entity == null
          ? null
          : () => navigateToEntity(ref, entity.id, context: context),
      actions: [
        StyledAction(
          Icons.favorite_border,
          l10n.editNamed('HP'),
          () => _editHp(c, entity, cfg),
        ),
        StyledAction(
          Icons.person_remove_outlined,
          l10n.battleRemove,
          () => notifier.deleteCombatant(c.id),
          danger: true,
        ),
      ],
    );
  }

  void _editHp(Combatant c, Entity? entity, EncounterConfig cfg) =>
      showHpEditDialog(
        context,
        ref,
        c,
        cfg,
        Map<String, dynamic>.from(c.stats),
        hpDiceSpecOf(c.stats, entity),
        'HP',
        _setStat,
      );

  void _editText({
    required String label,
    required String initial,
    required void Function(String value) onSubmit,
  }) => showInlineEdit(
    context,
    label: label,
    initial: initial,
    onSubmit: onSubmit,
  );

  // ============================================================
  // HELPERS
  // ============================================================

  void _showQuickAddDialog() {
    final schema = ref.read(worldSchemaProvider);
    final cfg = encounterConfigOf(schema);
    final columns = [
      for (final c in cfg.columns)
        if (c.subFieldKey != conditionsColumnKey) c,
    ];
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final l10n = L10n.of(context)!;

    final nameController = TextEditingController();
    final nameFocus = FocusNode();
    int quantity = 1;
    // Dinamik alan controller'ları — encounterConfig columns'dan + max_hp
    final statControllers = <String, TextEditingController>{};
    for (final col in columns) {
      statControllers[col.subFieldKey] = TextEditingController();
    }
    final hasMaxHpColumn = columns.any((c) => c.subFieldKey == 'max_hp');
    if (!hasMaxHpColumn) {
      statControllers['max_hp'] = TextEditingController();
    }

    // Dialog mount + IME açılışını aynı frame'e bindirmek mobilde
    // gözle görülür gecikme yaratıyor; transition bitince focus iste.
    Future.delayed(const Duration(milliseconds: 180), () {
      if (nameFocus.canRequestFocus) nameFocus.requestFocus();
    });

    showDialog(
      context: context,
      builder: (ctx) => DisposeOnUnmount(
        owned: [nameController, ...statControllers.values],
        child: StatefulBuilder(
        builder: (ctx, setDialogState) {
          return ReadingText(child: AlertDialog(
            title: Text(l10n.sessionQuickAdd, style: const TextStyle(fontSize: 14)),
            content: SizedBox(
              width: 340,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Name
                    TextField(
                      controller: nameController,
                      focusNode: nameFocus,
                      decoration: InputDecoration(labelText: l10n.sessionName),
                      style: const TextStyle(fontSize: 13),
                    ),
                    const SizedBox(height: 12),
                    // Quantity
                    Row(
                      children: [
                        Text(l10n.sessionQuantity, style: TextStyle(fontSize: 12, color: palette.tabText)),
                        const Spacer(),
                        IconButton(
                          icon: const Icon(Icons.remove, size: 18),
                          onPressed: quantity > 1
                              ? () => setDialogState(() => quantity--)
                              : null,
                          visualDensity: VisualDensity.compact,
                        ),
                        Container(
                          width: 40,
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          decoration: BoxDecoration(
                            color: palette.featureCardBg,
                            borderRadius: palette.chr,
                          ),
                          child: Text('$quantity', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: palette.tabActiveText)),
                        ),
                        IconButton(
                          icon: const Icon(Icons.add, size: 18),
                          onPressed: quantity < 20
                              ? () => setDialogState(() => quantity++)
                              : null,
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Divider(color: palette.sidebarDivider),
                    const SizedBox(height: 4),
                    Text(l10n.sessionCombatStats, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: palette.tabText)),
                    const SizedBox(height: 8),
                    // Dinamik stat alanları
                    ...columns.map((col) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TextField(
                        controller: statControllers[col.subFieldKey],
                        decoration: InputDecoration(
                          labelText: col.label,
                          hintText: col.subFieldKey == 'hp' ? '10' : '0',
                        ),
                        keyboardType: TextInputType.number,
                        style: const TextStyle(fontSize: 13),
                      ),
                    )),
                    // Max HP (columns'da yoksa ekstra göster)
                    if (!hasMaxHpColumn)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: TextField(
                          controller: statControllers['max_hp'],
                          decoration: InputDecoration(
                            labelText: l10n.sessionMaxHp,
                            hintText: l10n.sessionHpHintSameAs,
                          ),
                          keyboardType: TextInputType.number,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(l10n.btnCancel),
              ),
              FilledButton.icon(
                onPressed: () {
                  final name = nameController.text.trim();
                  if (name.isEmpty) return;

                  // Stat map oluştur
                  final stats = <String, String>{};
                  for (final col in columns) {
                    final val = statControllers[col.subFieldKey]?.text.trim() ?? '';
                    if (val.isNotEmpty) stats[col.subFieldKey] = val;
                  }

                  // Quantity kadar ekle
                  final notifier = ref.read(combatProvider.notifier);
                  if (quantity == 1) {
                    notifier.addDirectRow(name, stats: stats);
                  } else {
                    for (int i = 1; i <= quantity; i++) {
                      notifier.addDirectRow('$name $i', stats: stats);
                    }
                  }

                  Navigator.pop(ctx);
                },
                icon: const Icon(Icons.add, size: 16),
                label: Text(quantity > 1 ? l10n.sessionAddWithQuantity(quantity) : l10n.sessionAdd, style: const TextStyle(fontSize: 12)),
                style: FilledButton.styleFrom(
                  backgroundColor: palette.isStyled ? palette.primaryFill : palette.successBtnBg,
                  foregroundColor: palette.isStyled ? palette.onPrimaryFill : palette.successBtnText,
                ),
              ),
            ],
          ));
        },
      ),
      ),
    );
  }

  void _renameEncounter(Encounter enc) {
    final controller = TextEditingController(text: enc.name);
    final l10n = L10n.of(context)!;
    showDialog(
      context: context,
      builder: (ctx) => DisposeOnUnmount(
        owned: [controller],
        child: ReadingText(child: AlertDialog(
        title: Text(l10n.sessionRenameEncounterTitle, style: const TextStyle(fontSize: 14)),
        content: TextField(controller: controller, autofocus: true, decoration: InputDecoration(labelText: l10n.sessionName)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.btnCancel)),
          FilledButton(onPressed: () {
            final name = controller.text.trim();
            if (name.isNotEmpty && name != enc.name) {
              ref.read(combatProvider.notifier).renameEncounter(enc.id, name);
            }
            Navigator.pop(ctx);
          }, child: Text(l10n.sessionRename)),
        ],
      )),
      ),
    );
  }

  void _showAddDialog() async {
    final combatSlugs = ref.read(combatProvider.notifier).combatCapableSlugs.toList();
    final result = await showEntitySelectorDialog(
      context: context,
      ref: ref,
      allowedTypes: combatSlugs,
      multiSelect: true,
    );
    if (result != null) {
      for (final id in result) {
        ref.read(combatProvider.notifier).addCombatantFromEntity(id);
      }
    }
  }
}

/// Compact mobile combat card showing combatant stats in a card layout.
class _MobileCombatCard extends StatelessWidget {
  Widget _badge(Widget child) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: palette.tabBg, borderRadius: palette.chr),
        child: child,
      );

  final Combatant combatant;
  final bool isActive;
  final DmToolColors palette;
  final Map<String, dynamic> statsMap;
  final void Function(String subKey, int delta) onModifyStat;
  final VoidCallback onDelete;
  final void Function(String combatantId) onAddCondition;
  final void Function(String combatantId, String conditionName) onRemoveCondition;
  final void Function(String combatantId, String condName, int? newDuration) onUpdateConditionDuration;
  final List<Map<String, String>>? conditionStatsSubFields;
  final Map<String, dynamic> Function(String? entityId) getConditionStats;
  /// Free template: these columns instead of the AC badge.
  final List<EncounterColumnConfig>? freeColumns;
  final bool showConditions;
  /// False in a free template without a sort value.
  final bool showInit;

  const _MobileCombatCard({
    super.key,
    required this.combatant,
    required this.isActive,
    required this.palette,
    required this.statsMap,
    required this.onModifyStat,
    required this.onDelete,
    required this.onAddCondition,
    required this.onRemoveCondition,
    required this.onUpdateConditionDuration,
    required this.getConditionStats,
    this.conditionStatsSubFields,
    this.freeColumns,
    this.showConditions = true,
    this.showInit = true,
  });

  @override
  Widget build(BuildContext context) {
    final hp = int.tryParse(statsMap['hp']?.toString() ?? '') ?? 0;
    final maxHp = int.tryParse(statsMap['max_hp']?.toString() ?? '') ?? (hp > 0 ? hp : 1);
    final ac = statsMap['ac']?.toString() ?? '-';
    // Show the rolled/current initiative (`combatant.init`), not the entity's
    // dice spec stored in stats — matches the desktop encounter table.
    final init = combatant.init.toString();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: isActive ? palette.tokenBorderActive.withValues(alpha: 0.08) : palette.featureCardBg,
        borderRadius: palette.cbr,
        border: Border.all(
          color: isActive ? palette.tokenBorderActive : palette.featureCardBorder,
          width: isActive ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top row: Name + Init badge + AC + delete
          Row(
            children: [
              // Initiative badge
              if (showInit) ...[
              Container(
                width: 28, height: 28,
                decoration: BoxDecoration(
                  color: palette.tabBg,
                  borderRadius: palette.chr,
                ),
                child: Center(
                  child: Text(init, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: palette.tabActiveText)),
                ),
              ),
              const SizedBox(width: 8),
              ],
              // Name
              Expanded(
                child: Text(
                  srdCombatantName(context, combatant),
                  style: TextStyle(fontSize: 14, fontWeight: isActive ? FontWeight.bold : FontWeight.w500, color: palette.tabActiveText),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              for (final col in freeColumns ?? const <EncounterColumnConfig>[]) ...[
                _badge(Text('${col.label} ${statsMap[col.subFieldKey] ?? '—'}', style: TextStyle(fontSize: 11, color: palette.tabActiveText, fontWeight: FontWeight.w600))),
                const SizedBox(width: 4),
              ],
              // AC badge
              if (freeColumns == null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: palette.tabBg,
                  borderRadius: palette.chr,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.shield, size: 12, color: palette.tabText),
                    const SizedBox(width: 2),
                    Text(ac, style: TextStyle(fontSize: 11, color: palette.tabActiveText, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              // Delete
              GestureDetector(
                onTap: onDelete,
                child: Icon(Icons.close, size: 16, color: palette.sidebarLabelSecondary),
              ),
            ],
          ),
          const SizedBox(height: 6),
          // HP bar with +/- buttons
          Row(
            children: [
              InkWell(
                onTap: () => onModifyStat('hp', -1),
                child: Container(
                  width: 28, height: 28,
                  decoration: BoxDecoration(color: palette.hpBtnDecreaseBg, borderRadius: palette.br),
                  child: Center(child: Text('-', style: TextStyle(fontSize: 16, color: palette.hpBtnText, fontWeight: FontWeight.bold))),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(child: HpBar(hp: hp, maxHp: maxHp > 0 ? maxHp : 1, palette: palette)),
              const SizedBox(width: 4),
              InkWell(
                onTap: () => onModifyStat('hp', 1),
                child: Container(
                  width: 28, height: 28,
                  decoration: BoxDecoration(color: palette.hpBtnIncreaseBg, borderRadius: palette.br),
                  child: Center(child: Text('+', style: TextStyle(fontSize: 16, color: palette.hpBtnText, fontWeight: FontWeight.bold))),
                ),
              ),
            ],
          ),
          // Conditions
          if (showConditions && combatant.conditions.isNotEmpty) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 4,
              runSpacing: 2,
              children: combatant.conditions.map((cond) => ConditionBadge(
                condition: cond,
                combatantId: combatant.id,
                palette: palette,
                conditionStats: getConditionStats(cond.entityId),
                conditionStatsSubFields: conditionStatsSubFields,
                onRemove: () => onRemoveCondition(combatant.id, cond.name),
                onUpdateDuration: (dur) => onUpdateConditionDuration(combatant.id, cond.name, dur),
              )).toList(),
            ),
          ],
        ],
      ),
    );
  }
}

// =============================================================================
// Extracted combatant row — own ConsumerWidget so entity watch is per-row.
// Only rebuilds when THIS combatant's entity changes, not all entities.
// =============================================================================

class _CombatantRow extends ConsumerWidget {
  final Combatant combatant;
  final int index;
  final int turnIndex;
  final DmToolColors palette;
  final void Function(Combatant c, String subKey, int delta, Map<String, dynamic> stats, EncounterConfig cfg) onModifyStat;
  /// Sets a combat stat to a raw string value (for inline editing).
  final void Function(Combatant c, String subKey, String newVal, EncounterConfig cfg) onSetStat;
  final void Function(String combatantId, List<String> conditions) onShowAddCondition;
  /// Free template: the name is the drag handle (DESIGN §14.3).
  final bool draggable;

  const _CombatantRow({
    super.key,
    required this.combatant,
    required this.index,
    required this.turnIndex,
    required this.palette,
    this.draggable = false,
    required this.onModifyStat,
    required this.onSetStat,
    required this.onShowAddCondition,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = combatant;
    final isActive = index == turnIndex;
    // `watch` (not `read`) so combatant rows rebuild after a template
    // sync — otherwise their column layout / labels stay frozen on the
    // pre-update schema until a hot restart.
    final schema = ref.watch(worldSchemaProvider);
    final cfg = encounterConfigOf(schema);
    final cols = _SessionScreenState._effectiveColumns(cfg);

    // Encounter is a COPY — stats come from the combatant snapshot, not the
    // live entity.
    final statsMap = Map<String, dynamic>.from(c.stats);

    // HP dice spec for the roll button: snapshot copy first, then the
    // source entity's flat `hp_dice`. Watched per-row so the button appears
    // for freshly-added monsters without a snapshot copy too.
    final hpEntity = ref.watch(
      entityProvider.select((m) => c.entityId != null ? m[c.entityId] : null),
    );
    final hpDiceSpec = hpDiceSpecOf(statsMap, hpEntity);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: isActive ? palette.tokenBorderActive.withValues(alpha: 0.08) : null,
        border: Border(
          left: isActive ? BorderSide(color: palette.tokenBorderActive, width: 3) : BorderSide.none,
          bottom: BorderSide(color: palette.featureCardBorder.withValues(alpha: 0.3)),
        ),
      ),
      child: Row(
        children: [
          // Name — tapping the row (including the name) selects the
          // combatant and switches the bottom tab to Entity Stats.
          Expanded(
            flex: 6,
            child: _dragHandle(
              Text(
                srdCombatantName(context, c),
                maxLines: 2,
                style: TextStyle(
                  fontSize: 13,
                  color: palette.tabActiveText,
                  fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          // Dynamic columns from encounterConfig (with legacy fallback
          // when the loaded schema's columns list is empty).
          ...cols.map((col) {
            // Conditions sentinel column — render the same condition
            // wrap that the legacy "always at the end" block uses, but
            // at the user-chosen position. `Expanded` so the badges
            // have room to wrap regardless of `col.width`.
            if (col.subFieldKey == _SessionScreenState.conditionsColumnKey) {
              return Expanded(
                flex: 2,
                child: _buildConditionsCell(context, ref, c, cfg, schema),
              );
            }

            final val = statsMap[col.subFieldKey]?.toString() ?? '';

            if (col.showButtons) {
              final numVal = int.tryParse(val) ?? 0;
              final maxKey = 'max_${col.subFieldKey}';
              final maxVal = int.tryParse(statsMap[maxKey]?.toString() ?? '') ?? numVal;
              return SizedBox(
                width: col.width > 0 ? col.width.toDouble() : 130,
                child: Row(
                  children: [
                    InkWell(
                      onTap: () => onModifyStat(c, col.subFieldKey, -1, statsMap, cfg),
                      child: Container(width: 22, height: 22, decoration: BoxDecoration(color: palette.hpBtnDecreaseBg, borderRadius: palette.br),
                        child: Center(child: Text('-', style: TextStyle(fontSize: 14, color: palette.hpBtnText, fontWeight: FontWeight.bold)))),
                    ),
                    const SizedBox(width: 2),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => col.subFieldKey == 'hp'
                            ? showHpEditDialog(context, ref, c, cfg, statsMap, hpDiceSpec, col.label, onSetStat)
                            : showInlineEdit(
                                context,
                                label: col.label,
                                initial: val,
                                onSubmit: (v) =>
                                    onSetStat(c, col.subFieldKey, v, cfg),
                              ),
                        child: HpBar(hp: numVal, maxHp: maxVal > 0 ? maxVal : 1, palette: palette),
                      ),
                    ),
                    const SizedBox(width: 2),
                    InkWell(
                      onTap: () => onModifyStat(c, col.subFieldKey, 1, statsMap, cfg),
                      child: Container(width: 22, height: 22, decoration: BoxDecoration(color: palette.hpBtnIncreaseBg, borderRadius: palette.br),
                        child: Center(child: Text('+', style: TextStyle(fontSize: 14, color: palette.hpBtnText, fontWeight: FontWeight.bold)))),
                    ),
                  ],
                ),
              );
            }

            // Plain cell — tap to inline-edit.
            //
            // Special case: the initiative column should display the
            // **rolled** combatant init (`c.init`), not the entity's
            // dice spec. The dice spec is what we want to *edit*
            // though, so on tap we still pop the inline-edit dialog
            // with the spec as the initial value.
            final isInitCol = col.subFieldKey == cfg.initiativeSubField;
            final display = isInitCol ? c.init.toString() : val;
            return SizedBox(
              width: col.width > 0 ? col.width.toDouble() : 60,
              child: InkWell(
                onTap: () {
                  if (col.subFieldKey == 'hp') {
                    showHpEditDialog(context, ref, c, cfg, statsMap, hpDiceSpec, col.label, onSetStat);
                    return;
                  }
                  showInlineEdit(
                    context,
                    label: col.label,
                    // Initiative opens empty — the dice spec it would prefill
                    // is never what a DM wants to keep; they type the score.
                    initial: isInitCol ? '' : val,
                    onSubmit: (v) => onSetStat(c, col.subFieldKey, v, cfg),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  alignment: Alignment.center,
                  child: Text(
                    display.isEmpty ? '—' : display,
                    style: TextStyle(
                      fontSize: 12,
                      color: display.isEmpty
                          ? palette.sidebarLabelSecondary
                          : palette.tabActiveText,
                      fontWeight:
                          isInitCol ? FontWeight.bold : FontWeight.normal,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            );
          }),
          // Legacy "always at the end" Conditions slot — only shown when
          // the user has NOT placed a conditions column explicitly via
          // the encounter settings editor. Keeps existing campaigns
          // working without forcing them to opt-in.
          if (!isFreeTemplate(schema) &&
              !_SessionScreenState._hasConditionsColumn(cols)) ...[
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: _buildConditionsCell(context, ref, c, cfg, schema),
            ),
          ],
          // Delete
          IconButton(
            icon: Icon(Icons.close, size: 14, color: palette.sidebarLabelSecondary),
            onPressed: () => ref.read(combatProvider.notifier).deleteCombatant(c.id),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }

  Widget _dragHandle(Widget name) {
    if (!draggable) return name;
    return ReorderableDragStartListener(
      index: index,
      child: MouseRegion(cursor: SystemMouseCursors.grab, child: name),
    );
  }

  /// Renders the wrap of condition badges + the "add condition" button
  /// for [c]. Extracted so the same widget can be used in two places:
  /// (1) inline at the position of the user-placed conditions column, or
  /// (2) the legacy "always at the end" slot when no such column exists.
  Widget _buildConditionsCell(
    BuildContext context,
    WidgetRef ref,
    Combatant c,
    EncounterConfig cfg,
    WorldSchema schema,
  ) {
    final condSubFields = c.conditions.isEmpty
        ? null
        : _SessionScreenState._conditionSubFields(schema);
    return Wrap(
      spacing: 2,
      runSpacing: 2,
      children: [
        ...c.conditions.map((cond) {
          // Look up condition entity stats for tooltip
          Map<String, dynamic>? condStats;
          if (cond.entityId != null) {
            final condEntity = ref.watch(entityProvider.select((m) => m[cond.entityId]));
            final raw = condEntity?.fields[cfg.conditionStatsFieldKey];
            if (raw is Map) condStats = Map<String, dynamic>.from(raw);
          }
          return ConditionBadge(
            condition: cond,
            combatantId: c.id,
            palette: palette,
            conditionStats: condStats,
            conditionStatsSubFields: condSubFields,
            onRemove: () => ref.read(combatProvider.notifier).removeCondition(c.id, cond.name),
            onUpdateDuration: (dur) => ref.read(combatProvider.notifier).updateConditionDuration(c.id, cond.name, dur),
          );
        }),
        InkWell(
          onTap: () => onShowAddCondition(c.id, cfg.conditions),
          child: Container(
            width: 24, height: 24,
            decoration: BoxDecoration(border: Border.all(color: palette.sidebarDivider), borderRadius: palette.cbr),
            child: Icon(Icons.add, size: 12, color: palette.sidebarLabelSecondary),
          ),
        ),
      ],
    );
  }
}

/// HP editor: current + max HP fields, plus a roll button that renews max
/// HP from the creature's `hp_dice` spec and fills the bar by setting HP
/// equal to it. Both values are committed on Save via [onSetStat].
void showHpEditDialog(
  BuildContext context,
  WidgetRef ref,
  Combatant c,
  EncounterConfig cfg,
  Map<String, dynamic> statsMap,
  String? hpDiceSpec,
  String label,
  void Function(Combatant c, String key, String value, EncounterConfig cfg)
      onSetStat,
) {
  final hpController =
      TextEditingController(text: statsMap['hp']?.toString() ?? '');
  final maxHpController =
      TextEditingController(text: statsMap['max_hp']?.toString() ?? '');
  final l10n = L10n.of(context)!;

  void applyRoll() {
    final rolled = ref.read(combatProvider.notifier).rollHpDice(c.id);
    if (rolled == null) return;
    hpController.text = '$rolled';
    maxHpController.text = '$rolled';
  }

  showDialog<void>(
    context: context,
    builder: (ctx) => DisposeOnUnmount(
      owned: [hpController, maxHpController],
      child: ReadingText(child: AlertDialog(
      title: Text(L10n.of(context)!.editNamed(label), style: const TextStyle(fontSize: 14)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: hpController,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(labelText: label),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: maxHpController,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: l10n.sessionMaxHp,
              suffixIcon: hpDiceSpec != null
                  ? Tooltip(
                      message: l10n.sessionRollHpDice,
                      child: IconButton(
                        icon: const Icon(Icons.casino),
                        onPressed: applyRoll,
                      ),
                    )
                  : null,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(l10n.btnCancel),
        ),
        FilledButton(
          onPressed: () {
            final hp = hpController.text.trim();
            final maxHp = maxHpController.text.trim();
            // Max first so the hp clamp below never fights the new max.
            if (maxHp.isNotEmpty) onSetStat(c, 'max_hp', maxHp, cfg);
            if (hp.isNotEmpty) onSetStat(c, 'hp', hp, cfg);
            Navigator.pop(ctx);
          },
          child: Text(l10n.btnSave),
        ),
      ],
    )),
    ),
  );
}

/// Pops a tiny inline-edit dialog with a single text field. Used for
/// every editable cell in the encounter table — the user types a value
/// and the new string is written back to the entity's combat_stats via
/// [onSetStat].
void showInlineEdit(
  BuildContext context, {
  required String label,
  required String initial,
  required void Function(String value) onSubmit,
}) {
  final controller = TextEditingController(text: initial);
  showDialog<void>(
    context: context,
    builder: (ctx) => ReadingText(child: AlertDialog(
      title: Text(L10n.of(context)!.editNamed(label)),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: InputDecoration(labelText: label),
        onSubmitted: (v) {
          onSubmit(v);
          Navigator.pop(ctx);
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(L10n.of(context)!.btnCancel),
        ),
        FilledButton(
          onPressed: () {
            onSubmit(controller.text);
            Navigator.pop(ctx);
          },
          child: Text(L10n.of(context)!.btnSave),
        ),
      ],
    )),
  );
}

/// Resolve the HP dice spec shown on the row's roll button: the snapshot's
/// `hp_dice` copy first, then the source entity's flat `hp_dice` field.
/// Null → no roll button (nothing to roll).
String? hpDiceSpecOf(Map<String, dynamic> statsMap, Entity? entity) {
  final snapshot = statsMap['hp_dice']?.toString() ?? '';
  if (snapshot.trim().isNotEmpty) return snapshot;
  final v = entity?.fields['hp_dice'];
  return v?.toString();
}

/// Battle map of the active encounter, under the combatant list on desktop
/// and phone. Const, so combat ticks rebuilding the encounter panel don't
/// rebuild it; ValueKey(encId) remounts only on an encounter switch.
class _SessionBattleMap extends ConsumerWidget {
  const _SessionBattleMap();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final encId = ref.watch(combatProvider.select((s) => s.activeEncounter?.id));
    if (encId == null) {
      final palette = Theme.of(context).extension<DmToolColors>()!;
      return Center(child: Text(L10n.of(context)!.sessionNoActiveEncounter, textAlign: TextAlign.center, style: TextStyle(color: palette.sidebarLabelSecondary)));
    }
    return BattleMapScreen(key: ValueKey(encId), encounterId: encId);
  }
}

/// Event log as a game chat: no background, faded until its input has focus.
/// Enter anywhere on the session tab (outside other text fields) focuses it;
/// Enter sends and lets it fade again, as does clicking elsewhere.
class _SessionChat extends ConsumerStatefulWidget {
  const _SessionChat();

  @override
  ConsumerState<_SessionChat> createState() => _SessionChatState();
}

class _SessionChatState extends ConsumerState<_SessionChat> {
  final _input = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _focus.dispose();
    _input.dispose();
    super.dispose();
  }

  bool _onKey(KeyEvent e) {
    if (e is! KeyDownEvent || _focus.hasFocus) return false;
    if (e.logicalKey != LogicalKeyboardKey.enter &&
        e.logicalKey != LogicalKeyboardKey.numpadEnter) {
      return false;
    }
    // Only while the session tab is on screen with nothing modal over it,
    // and never while another text field is being typed in.
    if (!mounted || !Visibility.of(context)) return false;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused?.findAncestorWidgetOfExactType<EditableText>() != null) {
      return false;
    }
    _focus.requestFocus();
    return true;
  }

  InputDecoration _quickLogDecoration(BuildContext context, String hint) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final border = OutlineInputBorder(
      borderRadius: palette.br,
      borderSide: BorderSide(color: palette.uiFloatingBorder),
    );
    return InputDecoration(
      hintText: hint,
      isDense: true,
      filled: true,
      fillColor: palette.uiFloatingBg,
      hintStyle: TextStyle(
          fontSize: palette.isStyled ? 14 : 11,
          color: palette.uiFloatingText.withValues(alpha: 0.7)),
      enabledBorder: border,
      focusedBorder: border,
    );
  }

  void _send(String _) {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    ref.read(combatProvider.notifier).addLog(text);
    _input.clear();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final log = ref.watch(combatProvider.select((s) => s.eventLog));
    final active = _focus.hasFocus;
    // The lines sit on the map: white over a dark canvas; a light theme's
    // canvas is pale, so there each line gets the floating surface under it.
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final onLight = palette.canvasBg.computeLuminance() > 0.5;
    final lineStyle = TextStyle(
      fontSize: palette.isStyled ? 14 : 11,
      color: onLight ? palette.uiFloatingText : Colors.white,
      shadows:
          onLight ? null : mapTextOutline,
    );
    // Tap region: scrolling the log doesn't count as "tapped outside".
    return TextFieldTapRegion(
      child: AnimatedOpacity(
        opacity: active ? 1 : (palette.isStyled ? 0.85 : 0.55),
        duration: const Duration(milliseconds: 150),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Faded log lets the map take the pointer underneath.
            IgnorePointer(
              ignoring: !active,
              child: ConstrainedBox(
                // A phone has less map to spare.
                constraints: BoxConstraints(maxHeight: isPhone(context) ? 72 : 150),
                child: ListView.builder(
                  reverse: true,
                  shrinkWrap: true,
                  itemCount: log.length,
                  itemBuilder: (_, i) => Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: !onLight
                        ? Text(log[log.length - 1 - i], style: lineStyle)
                        : Align(
                            alignment: Alignment.centerLeft,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: palette.uiFloatingBg,
                                borderRadius: palette.br,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                child: Text(log[log.length - 1 - i],
                                    style: lineStyle),
                              ),
                            ),
                          ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            MarkdownTextArea(
              controller: _input,
              focusNode: _focus,
              maxLines: 1,
              // Sits on the map: the floating controls' surface, not the
              // app's see-through field.
              decoration: _quickLogDecoration(context, l10n.sessionQuickLogHint),
              textStyle: TextStyle(fontSize: palette.isStyled ? 14 : 11),
              onSubmitted: _send,
            ),
          ],
        ),
      ),
    );
  }
}
