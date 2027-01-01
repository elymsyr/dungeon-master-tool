import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/providers/combat_provider.dart';
import '../../../application/providers/projection_provider.dart';
import '../../../application/services/pending_write_buffer.dart';
import '../../../domain/entities/projection/projection_item.dart';
import '../../../domain/entities/saved_battle.dart';
import '../../../domain/value_objects/asset_ref.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/dm_tool_colors.dart';
import '../asset_ref_image.dart';
import 'battle_map_style.dart';
import '../styled/kit.dart';
import '../styled/reading_text.dart';

/// What an empty battle map shows: a button that opens a new map and, under
/// it, the world's saved battles (tap to put one on the table).
class BattleStartCard extends ConsumerWidget {
  final VoidCallback onLoadMap;

  /// Tokens are already on the map: the card stays at the top, out of their way.
  final bool crowded;
  final bool phone;

  const BattleStartCard({
    required this.onLoadMap,
    required this.crowded,
    required this.phone,
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final battles = ref.watch(combatProvider.select((s) => s.savedBattles));
    return Padding(
      // Clear of the combat bar (and the phone's map bar) under it.
      padding: EdgeInsets.fromLTRB(12, 8, 12, phone ? 100 : 60),
      child: Align(
        alignment: Alignment(0, crowded ? -1 : 0),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: BattleMapFloating(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (palette.isStyled)
                  StyledBigButton(
                    icon: Icons.add_photo_alternate_outlined,
                    label: l.bmLoadBattleMap,
                    onTap: onLoadMap,
                  )
                else
                FilledButton.icon(
                  onPressed: onLoadMap,
                  icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                  label: Text(l.bmLoadBattleMap),
                  style: FilledButton.styleFrom(
                    backgroundColor: palette.actionBtnBg,
                    foregroundColor: palette.actionBtnText,
                    shape: RoundedRectangleBorder(borderRadius: palette.br),
                    minimumSize: const Size.fromHeight(44),
                  ),
                ),
                if (battles.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      l.bmNoSavedBattles,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: palette.isStyled ? 14 : 12,
                        color: palette.isStyled
                            ? palette.sidebarLabelSecondary
                            : palette.uiFloatingText.withValues(alpha: 0.65),
                      ),
                    ),
                  )
                else ...[
                  // Same heading style as the sheets' cards.
                  Padding(
                    padding: const EdgeInsets.fromLTRB(2, 14, 2, 6),
                    child: Text(
                      l.bmSavedBattles,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: palette.tabIndicator,
                      ),
                    ),
                  ),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: EdgeInsets.zero,
                      itemCount: battles.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (_, i) => _BattleTile(battle: battles[i]),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BattleTile extends ConsumerWidget {
  final SavedBattle battle;

  const _BattleTile({required this.battle});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final combat = ref.read(combatProvider.notifier);
    final map = battle.data['mapPath'] as String?;
    final tokens = (battle.data['combatants'] as List?)?.length ?? 0;
    final date = MaterialLocalizations.of(
      context,
    ).formatShortDate(battle.savedAt);
    Widget noPicture() => ColoredBox(
      color: palette.uiFloatingText.withValues(alpha: 0.08),
      child: Center(
        child: Icon(
          Icons.map_outlined,
          size: 20,
          color: palette.uiFloatingText.withValues(alpha: 0.65),
        ),
      ),
    );
    return Material(
      type: MaterialType.transparency,
      shape: RoundedRectangleBorder(
        borderRadius: palette.br,
        side: BorderSide(color: palette.uiFloatingBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => combat.loadBattle(battle.id),
        child: SizedBox(
          height: 52,
          child: Row(
            children: [
              SizedBox(
                width: 60,
                height: 52,
                child: map == null || map.isEmpty
                    ? noPicture()
                    : AssetRefImage(
                        ref: AssetRef(map),
                        width: 60,
                        height: 52,
                        fit: BoxFit.cover,
                        cacheWidth: 180,
                        placeholder: noPicture(),
                        errorWidget: noPicture(),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      battle.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: palette.uiFloatingText,
                      ),
                    ),
                    Text(
                      '${l.bmBattleTokens(tokens)} · $date',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: palette.uiFloatingText.withValues(alpha: 0.65),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(
                  Icons.delete_outline,
                  size: 20,
                  color: palette.dangerBtnBg,
                ),
                tooltip: l.btnDelete,
                onPressed: () async {
                  if (await _choose(context, l.bmDeleteBattle(battle.name), [
                        l.btnDelete,
                      ], danger: true) ==
                      0) {
                    combat.deleteBattle(battle.id);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Writes the fog and drawings that are still waiting, so the encounter holds
/// what the map shows.
Future<void> _flushMap(WidgetRef ref, String encounterId) => ref
    .read(pendingWriteBufferProvider)
    .flushPrefix('battlemap:$encounterId:');

/// Asks for a name and saves the encounter under it. False when it was not
/// saved.
Future<bool> showSaveBattleDialog(
  BuildContext context,
  WidgetRef ref,
  String encounterId,
) async {
  final l = L10n.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final combat = ref.read(combatProvider.notifier);
  await _flushMap(ref, encounterId);
  if (!context.mounted) return false;
  final encounter = ref
      .read(combatProvider)
      .encounters
      .where((e) => e.id == encounterId)
      .firstOrNull;
  if (encounter == null) return false;
  final name = await showDialog<String>(
    context: context,
    builder: (_) => _NameDialog(initial: encounter.name),
  );
  if (name == null || name.trim().isEmpty || !context.mounted) return false;
  if (combat.savedBattleNamed(name) != null &&
      await _choose(context, l.bmReplaceBattle(name.trim()), [l.bmReplace]) !=
          0) {
    return false;
  }
  combat.saveBattle(encounterId, name);
  messenger.showSnackBar(SnackBar(content: Text(l.bmBattleSaved(name.trim()))));
  return true;
}

/// Takes the battle off the table, back to the list. Asks first when that
/// would lose something.
Future<void> closeBattleMap(
  BuildContext context,
  WidgetRef ref,
  String encounterId,
) async {
  final l = L10n.of(context)!;
  final combat = ref.read(combatProvider.notifier);
  final projection = ref.read(projectionControllerProvider.notifier);
  final shown = ref
      .read(projectionControllerProvider)
      .items
      .whereType<BattleMapProjection>()
      .where((p) => p.encounterId == encounterId)
      .firstOrNull;
  await _flushMap(ref, encounterId);
  if (!context.mounted) return;
  if (!combat.isBattleSaved(encounterId)) {
    final choice = await _choose(context, l.bmCloseUnsaved, [
      l.btnSave,
      l.bmCloseDiscard,
    ]);
    if (choice == null || !context.mounted) return;
    if (choice == 0 &&
        !await showSaveBattleDialog(context, ref, encounterId)) {
      return;
    }
  }
  // The players stop seeing a battle that is no longer there.
  if (shown != null) projection.removeItem(shown.id);
  combat.closeBattle(encounterId);
}

class _NameDialog extends StatefulWidget {
  final String initial;

  const _NameDialog({required this.initial});

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.initial)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initial.length,
    );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: palette.br,
      borderSide: BorderSide(color: color),
    );
    return _frame(
      palette,
      title: Text(
        l.bmSaveBattle,
        style: TextStyle(fontSize: 15, color: palette.uiFloatingText),
      ),
      content: TextField(
        controller: _name,
        autofocus: true,
        maxLength: 80,
        style: TextStyle(fontSize: 13, color: palette.uiFloatingText),
        decoration: InputDecoration(
          labelText: l.bmBattleName,
          enabledBorder: border(palette.uiPopupBorder),
          focusedBorder: border(palette.tabIndicator),
        ),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
      actions: [
        _button(palette, l.btnCancel, () => Navigator.pop(context)),
        _button(
          palette,
          l.btnSave,
          () => Navigator.pop(context, _name.text),
          fill: palette.actionBtnBg,
          text: palette.actionBtnText,
        ),
      ],
    );
  }
}

/// A question with one full-width button per [actions] and Cancel under them;
/// the index of the one pressed, null for Cancel. The first action is the
/// filled one, [danger] paints it red.
Future<int?> _choose(
  BuildContext context,
  String message,
  List<String> actions, {
  bool danger = false,
}) => showDialog<int>(
  context: context,
  builder: (ctx) {
    final palette = Theme.of(ctx).extension<DmToolColors>()!;
    return _frame(
      palette,
      content: SizedBox(
        width: 280,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              message,
              style: TextStyle(fontSize: 13, color: palette.uiFloatingText),
            ),
            const SizedBox(height: 16),
            for (final (i, label) in actions.indexed) ...[
              _button(
                palette,
                label,
                () => Navigator.pop(ctx, i),
                fill: i > 0
                    ? null
                    : danger
                    ? palette.dangerBtnBg
                    : palette.actionBtnBg,
                text: danger ? palette.dangerBtnText : palette.actionBtnText,
                outline: i > 0,
              ),
              const SizedBox(height: 6),
            ],
            _button(
              palette,
              L10n.of(ctx)!.btnCancel,
              () => Navigator.pop(ctx),
            ),
          ],
        ),
      ),
    );
  },
);

/// A dialog in the theme's popup colours and corners.
Widget _frame(
  DmToolColors palette, {
  Widget? title,
  required Widget content,
  List<Widget>? actions,
}) => ReadingText(child: AlertDialog(
  backgroundColor: palette.uiPopupBg,
  shape: RoundedRectangleBorder(
    borderRadius: palette.br,
    side: BorderSide(color: palette.uiPopupBorder),
  ),
  title: title,
  content: content,
  actions: actions,
));

/// A dialog button: filled when [fill] is given, [outline]d, or plain text.
Widget _button(
  DmToolColors palette,
  String label,
  VoidCallback onPressed, {
  Color? fill,
  Color? text,
  bool outline = false,
}) {
  final shape = RoundedRectangleBorder(borderRadius: palette.br);
  if (outline) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: palette.uiFloatingText,
        side: BorderSide(color: palette.uiPopupBorder),
        shape: shape,
      ),
      child: Text(label),
    );
  }
  return fill == null
      ? TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            foregroundColor: palette.uiFloatingText,
            shape: shape,
          ),
          child: Text(label),
        )
      : FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: fill,
            foregroundColor: text,
            shape: shape,
          ),
          child: Text(label),
        );
}
