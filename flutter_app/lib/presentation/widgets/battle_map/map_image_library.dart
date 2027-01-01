import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../application/providers/campaign_provider.dart';
import '../../../application/providers/entity_provider.dart';
import '../../../application/services/map_image_upload.dart';
import '../../../core/utils/screen_type.dart';
import '../../../domain/entities/entity.dart';
import '../../../domain/entities/schema/entity_category_schema.dart';
import '../../../domain/value_objects/asset_ref.dart';
import '../../../domain/value_objects/map_image.dart';
import '../../l10n/app_localizations.dart';
import '../../screens/battle_map/battle_map_notifier.dart';
import '../../theme/dm_tool_colors.dart';
import '../asset_ref_image.dart';
import '../styled/reading_text.dart';

/// The picture of a map-image card; null when it has none.
String? mapImagePathOf(Entity e) => e.images.isNotEmpty
    ? e.images.first
    : (e.imagePath.isNotEmpty ? e.imagePath : null);

/// The reusable images of this world: tap one to place it on the map, or add
/// new ones from the device (saved as cards, so they can be used on every map).
Future<void> showMapImageLibrary(
  BuildContext context,
  WidgetRef ref,
  BattleMapNotifier notifier,
) async {
  final l10n = L10n.of(context)!;
  final schemaId = ref.read(worldSchemaProvider).schemaId;
  final now = DateTime.now().toUtc().toIso8601String();
  await ref
      .read(activeCampaignProvider.notifier)
      .ensureCategory(
        EntityCategorySchema(
          categoryId: kMapImageCategorySlug,
          schemaId: schemaId,
          name: l10n.bmImagesTitle,
          slug: kMapImageCategorySlug,
          icon: 'image',
          color: '#8d6e63',
          createdAt: now,
          updatedAt: now,
        ),
      );
  if (!context.mounted) return;
  final phone = isPhone(context);
  final library = _MapImageLibrary(notifier: notifier);
  if (phone) {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).extension<DmToolColors>()!.tabActiveBg,
      builder: (ctx) => FractionallySizedBox(heightFactor: 0.8, child: library),
    );
  } else {
    await showDialog<void>(
      context: context,
      builder: (ctx) =>
          ReadingText(child: Dialog(child: SizedBox(width: 640, height: 520, child: library))),
    );
  }
}

class _MapImageLibrary extends ConsumerStatefulWidget {
  final BattleMapNotifier notifier;

  const _MapImageLibrary({required this.notifier});

  @override
  ConsumerState<_MapImageLibrary> createState() => _MapImageLibraryState();
}

class _MapImageLibraryState extends ConsumerState<_MapImageLibrary> {
  String _query = '';
  bool _busy = false;

  Future<void> _place(String path) async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = await widget.notifier.addImage(path);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _busy = false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(L10n.of(context)!.bmImageFailed)));
  }

  Future<void> _addFromDevice() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['png', 'jpg', 'jpeg', 'bmp', 'webp', 'gif'],
      allowMultiple: true,
    );
    final files = [
      for (final f in result?.files ?? const <PlatformFile>[]) ?f.path,
    ];
    if (files.isEmpty || !mounted) return;
    final entities = ref.read(entityProvider.notifier);
    final stored = <String>[];
    for (final file in files) {
      final path = await localizeMapImage(
        ref.read,
        await fitMapImageForCloud(file),
      );
      final id = entities.create(
        kMapImageCategorySlug,
        name: p.basenameWithoutExtension(file),
      );
      final card = ref.read(entityProvider)[id];
      if (card != null) entities.update(card.copyWith(images: [path]));
      stored.add(path);
    }
    // One picked file goes straight onto the map; several stay in the library
    // to be placed one by one.
    if (stored.length == 1 && mounted) await _place(stored.single);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final q = _query.trim().toLowerCase();
    final cards = [
      for (final e in ref.watch(entityProvider).values)
        if (e.categorySlug == kMapImageCategorySlug &&
            mapImagePathOf(e) != null &&
            (q.isEmpty ||
                e.name.toLowerCase().contains(q) ||
                e.tags.any((t) => t.toLowerCase().contains(q))))
          e,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.bmImagesTitle,
                  style: Theme.of(context).dialogTheme.titleTextStyle,
                ),
              ),
              FilledButton.icon(
                onPressed: _busy ? null : _addFromDevice,
                icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                label: Text(l10n.bmImagesAdd),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: l10n.btnClose,
                icon: const Icon(Icons.close, size: 18),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            decoration: InputDecoration(
              isDense: true,
              prefixIcon: const Icon(Icons.search, size: 18),
              hintText: l10n.bmImagesSearch,
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 8),
          if (_busy) const LinearProgressIndicator(),
          Expanded(
            child: cards.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        l10n.bmImagesEmpty,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: palette.sidebarLabelSecondary,
                        ),
                      ),
                    ),
                  )
                : GridView.builder(
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 140,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          childAspectRatio: 0.85,
                        ),
                    itemCount: cards.length,
                    itemBuilder: (context, i) {
                      final card = cards[i];
                      return InkWell(
                        onTap: () => _place(mapImagePathOf(card)!),
                        borderRadius: palette.br,
                        child: Column(
                          children: [
                            Expanded(
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: palette.canvasBg,
                                  border: Border.all(
                                    color: palette.sidebarDivider,
                                  ),
                                  borderRadius: palette.cbr,
                                ),
                                child: AssetRefImage(
                                  ref: AssetRef(mapImagePathOf(card)!),
                                  fit: BoxFit.contain,
                                  cacheWidth: 280,
                                  errorWidget: const Icon(Icons.broken_image),
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              card.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
