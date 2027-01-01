import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/providers/entity_provider.dart';
import '../../../domain/entities/entity.dart';
import '../../../domain/services/free_encounter.dart';
import '../../../domain/services/uvtt_map.dart';
import '../../../domain/value_objects/asset_ref.dart';
import '../../dialogs/entity_selector_dialog.dart';
import '../../screens/battle_map/battle_map_notifier.dart';
import '../../theme/dm_tool_colors.dart';
import '../asset_ref_image.dart';
import '../../l10n/app_localizations.dart';
import '../styled/reading_text.dart';

enum BattlemapSource { device, location }

/// Opens the battle map background picker — DM chooses between a fresh
/// device file or an already-uploaded image from a location entity's
/// `battlemaps` field. Location refs skip re-upload because they are already
/// `dmt-asset://` refs counted under `MediaKind.battleMap`.
///
/// [source] skips that choice when the caller already showed it (the phone's
/// map sheet and the empty map's buttons).
///
/// [add] combines the picked map with the current one
/// ([BattleMapNotifier.addMapImage]) instead of replacing it.
Future<void> openBattlemapPicker(
  BuildContext context,
  WidgetRef ref,
  BattleMapNotifier notifier, {
  bool add = false,
  Offset? at,
  BattlemapSource? source,
}) async {
  final box = context.findRenderObject() as RenderBox?;
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
  RelativeRect position;
  if (at != null && overlay != null) {
    // Where the menu that asked for it was, so the choices appear in place.
    final local = overlay.globalToLocal(at);
    position = RelativeRect.fromLTRB(local.dx, local.dy,
        overlay.size.width - local.dx, overlay.size.height - local.dy);
  } else if (box != null && overlay != null) {
    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
    final bottomRight = box.localToGlobal(
      box.size.bottomRight(Offset.zero),
      ancestor: overlay,
    );
    position = RelativeRect.fromLTRB(
      topLeft.dx,
      bottomRight.dy,
      overlay.size.width - bottomRight.dx,
      overlay.size.height - bottomRight.dy,
    );
  } else {
    position = const RelativeRect.fromLTRB(0, 0, 0, 0);
  }
  source ??= await showMenu<BattlemapSource>(
    context: context,
    position: position,
    items: [
      PopupMenuItem(
        value: BattlemapSource.device,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.folder_open, size: 16),
            const SizedBox(width: 10),
            Flexible(child: Text(L10n.of(context)!.bmPickFromDevice)),
          ],
        ),
      ),
      PopupMenuItem(
        value: BattlemapSource.location,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.place_outlined, size: 16),
            const SizedBox(width: 10),
            Flexible(child: Text(L10n.of(context)!.bmPickFromLocations)),
          ],
        ),
      ),
    ],
  );
  if (source == null || !context.mounted) return;

  if (source == BattlemapSource.device) {
    // Android and iOS grey out extensions they have no MIME type for, which
    // covers every Universal VTT one.
    final mobile = Platform.isAndroid || Platform.isIOS;
    const images = ['png', 'jpg', 'jpeg', 'bmp', 'webp'];
    final result = await FilePicker.platform.pickFiles(
      type: mobile ? FileType.any : FileType.custom,
      allowedExtensions: mobile ? null : [...images, ...kUvttExtensions],
    );
    final path = result?.files.single.path;
    if (path == null || !context.mounted) return;
    if (isUvttPath(path) ||
        !images.contains(path.split('.').last.toLowerCase())) {
      final messenger = ScaffoldMessenger.of(context);
      final invalid = L10n.of(context)!.bmUvttInvalid;
      try {
        await notifier.openUvttMap(context, path, add: add);
      } catch (e) {
        debugPrint('openUvttMap $path: $e');
        messenger.showSnackBar(SnackBar(content: Text(invalid)));
      }
      return;
    }
    await (add ? notifier.addMapImage : notifier.applyMapImage)(context, path);
    return;
  }

  final fields = battlemapFieldsOf(ref.read(worldSchemaProvider));
  final locId = await _pickLocationWithBattlemaps(context, ref, fields);
  if (locId == null || !context.mounted) return;
  final entity = ref.read(entityProvider)[locId];
  if (entity == null) return;
  final battlemaps = _battlemapsOf(entity, fields);
  if (battlemaps.isEmpty) return;
  final picked = await _pickBattlemapImage(context, battlemaps);
  if (picked == null || !context.mounted) return;
  await (add ? notifier.addMapImage : notifier.applyMapImage)(context, picked);
}

/// [e]'in battlemap alanlarındaki görseller (yerleşikte Location'ın Maps
/// grubu: `battlemaps` + `map` + `map_per_era`; free'de template ayarı,
/// DESIGN §14.6). Sıra korunur, tekrar edenler atılır.
List<String> _battlemapsOf(Entity e, Map<String, List<String>> fields) =>
    battlemapImages(e, fields[e.categorySlug] ?? const []);

Future<String?> _pickLocationWithBattlemaps(
  BuildContext context,
  WidgetRef ref,
  Map<String, List<String>> fields,
) async {
  final entities = ref.read(entityProvider);
  final eligible = [
    for (final e in entities.values)
      if (_battlemapsOf(e, fields).isNotEmpty) e,
  ];
  if (eligible.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(L10n.of(context)!.bmNoLocationMaps)),
    );
    return null;
  }
  final picked = await showEntitySelectorDialog(
    context: context,
    ref: ref,
    allowedTypes: fields.keys.toList(),
    excludeIds: [
      for (final e in entities.values)
        if (fields.containsKey(e.categorySlug) && _battlemapsOf(e, fields).isEmpty)
          e.id,
    ],
  );
  return picked == null || picked.isEmpty ? null : picked.first;
}

Future<String?> _pickBattlemapImage(
  BuildContext context,
  List<String> refs,
) async {
  return showDialog<String>(
    context: context,
    builder: (ctx) {
      final palette = Theme.of(ctx).extension<DmToolColors>()!;
      return ReadingText(child: AlertDialog(
        title: Text(L10n.of(context)!.bmChooseMap, style: const TextStyle(fontSize: 16)),
        content: SizedBox(
          width: 480,
          height: 480,
          child: GridView.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.4,
            ),
            itemCount: refs.length,
            itemBuilder: (c, i) {
              final r = refs[i];
              return InkWell(
                onTap: () => Navigator.pop(ctx, r),
                child: ClipRRect(
                  borderRadius: context.dmRadius(6),
                  child: AssetRefImage(
                    ref: AssetRef(r),
                    cacheWidth: 480,
                    placeholder: Container(
                      color: palette.sidebarLabelSecondary.withValues(alpha: 0.1),
                    ),
                    errorWidget: Container(
                      color: palette.sidebarLabelSecondary.withValues(alpha: 0.1),
                      child: const Center(child: Icon(Icons.broken_image)),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(L10n.of(context)!.btnCancel),
          ),
        ],
      ));
    },
  );
}
