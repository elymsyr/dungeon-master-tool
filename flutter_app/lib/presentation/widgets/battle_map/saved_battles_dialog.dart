import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/providers/combat_provider.dart';
import '../../../domain/entities/saved_battle.dart';
import '../../../domain/value_objects/asset_ref.dart';
import '../../l10n/app_localizations.dart';
import '../../screens/battle_map/battle_map_notifier.dart';
import '../../theme/dm_tool_colors.dart';
import '../asset_ref_image.dart';

/// Asks for a name and saves the encounter under it.
Future<void> showSaveBattleDialog(
  BuildContext context,
  WidgetRef ref,
  String encounterId,
) async {
  final l = L10n.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final combat = ref.read(combatProvider.notifier);
  final encounter = ref
      .read(combatProvider)
      .encounters
      .where((e) => e.id == encounterId)
      .firstOrNull;
  if (encounter == null) return;
  // Fog and drawings that are still waiting to be written.
  await ref.read(battleMapProvider(encounterId).notifier).save();
  if (!context.mounted) return;
  final name = await _askName(context, l.bmSaveBattle, encounter.name);
  if (name == null || !context.mounted) return;
  if (combat.savedBattleNamed(name) != null &&
      !await _confirm(context, l.bmReplaceBattle(name), l.bmReplace)) {
    return;
  }
  combat.saveBattle(encounterId, name);
  messenger.showSnackBar(SnackBar(content: Text(l.bmBattleSaved(name))));
}

/// The world's saved battles: tap one to put it on the table.
Future<void> showLoadBattleDialog(BuildContext context) => showDialog<void>(
  context: context,
  builder: (_) => const _SavedBattles(),
);

class _SavedBattles extends ConsumerWidget {
  const _SavedBattles();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final battles = ref.watch(combatProvider.select((s) => s.savedBattles));
    return AlertDialog(
      title: Text(l.bmLoadBattle, style: const TextStyle(fontSize: 16)),
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      content: SizedBox(
        width: 440,
        child: battles.isEmpty
            ? Text(l.bmNoSavedBattles, style: const TextStyle(fontSize: 13))
            : ListView.separated(
                shrinkWrap: true,
                itemCount: battles.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (_, i) => _tile(context, ref, palette, battles[i]),
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.btnCancel),
        ),
      ],
    );
  }

  Widget _tile(
    BuildContext context,
    WidgetRef ref,
    DmToolColors palette,
    SavedBattle battle,
  ) {
    final l = L10n.of(context)!;
    final combat = ref.read(combatProvider.notifier);
    final map = battle.data['mapPath'] as String?;
    final tokens = (battle.data['combatants'] as List?)?.length ?? 0;
    final date = MaterialLocalizations.of(
      context,
    ).formatShortDate(battle.savedAt);
    Widget noPicture() => ColoredBox(
      color: palette.sidebarLabelSecondary.withValues(alpha: 0.1),
      child: const Center(child: Icon(Icons.map_outlined, size: 20)),
    );
    return Material(
      color: palette.featureCardBg,
      shape: RoundedRectangleBorder(
        borderRadius: palette.br,
        side: BorderSide(color: palette.featureCardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Navigator.pop(context);
          combat.loadBattle(battle.id);
        },
        child: Row(
          children: [
            SizedBox(
              width: 72,
              height: 56,
              child: map == null || map.isEmpty
                  ? noPicture()
                  : AssetRefImage(
                      ref: AssetRef(map),
                      cacheWidth: 144,
                      placeholder: noPicture(),
                      errorWidget: noPicture(),
                    ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    battle.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${l.bmBattleTokens(tokens)} · $date',
                    style: TextStyle(
                      fontSize: 11,
                      color: palette.sidebarLabelSecondary,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.edit, size: 18),
              tooltip: l.sessionRename,
              onPressed: () async {
                final name = await _askName(
                  context,
                  l.sessionRename,
                  battle.name,
                );
                if (name == null) return;
                final other = combat.savedBattleNamed(name);
                // Renaming onto another battle would leave two of one name.
                if (other != null && other.id != battle.id) {
                  if (!context.mounted ||
                      !await _confirm(
                        context,
                        l.bmReplaceBattle(name),
                        l.bmReplace,
                      )) {
                    return;
                  }
                  combat.deleteBattle(other.id);
                }
                combat.renameBattle(battle.id, name);
              },
            ),
            IconButton(
              icon: Icon(Icons.delete, size: 18, color: palette.dangerBtnBg),
              tooltip: l.btnDelete,
              onPressed: () async {
                if (await _confirm(
                  context,
                  l.bmDeleteBattle(battle.name),
                  l.btnDelete,
                )) {
                  combat.deleteBattle(battle.id);
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

Future<String?> _askName(
  BuildContext context,
  String title,
  String initial,
) async {
  final name = await showDialog<String>(
    context: context,
    builder: (_) => _NameDialog(title: title, initial: initial),
  );
  return name == null || name.trim().isEmpty ? null : name.trim();
}

class _NameDialog extends StatefulWidget {
  final String title;
  final String initial;

  const _NameDialog({required this.title, required this.initial});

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
    return AlertDialog(
      title: Text(widget.title, style: const TextStyle(fontSize: 16)),
      content: TextField(
        controller: _name,
        autofocus: true,
        maxLength: 80,
        decoration: InputDecoration(labelText: l.bmBattleName),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.btnCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _name.text),
          child: Text(l.btnSave),
        ),
      ],
    );
  }
}

Future<bool> _confirm(
  BuildContext context,
  String message,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(message, style: const TextStyle(fontSize: 13)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(L10n.of(ctx)!.btnCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
