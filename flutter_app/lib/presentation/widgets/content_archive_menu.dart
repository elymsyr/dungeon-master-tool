import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../application/providers/campaign_provider.dart';
import '../../application/providers/character_provider.dart';
import '../../application/providers/global_loading_provider.dart';
import '../../application/providers/package_provider.dart';
import '../../application/providers/template_provider.dart';
import '../../application/services/content_transfer/content_archive.dart';
import '../../application/services/content_transfer/content_codec.dart';
import '../../application/services/content_transfer/content_item.dart';
import '../l10n/app_localizations.dart';
import 'compactable_button.dart';

/// `.dmtz` dışa/içe aktarma düğmesi — hub'ın sekmeleri aynısını kullanır,
/// yalnız [type] değişir.
///
/// İçe aktarma seçili öğeden bağımsız: dosyanın manifest'i ne tür olduğunu
/// zaten söylüyor, bu yüzden hangi sekmeden açılırsa açılsın çalışır.
///
/// **Görünüm komşularından geliyor, burada sabit değer yok.** Tetikleyici
/// gerçek bir [OutlinedButton] — yükseklik, kenarlık, köşe yarıçapı, dolgu ve
/// hover/press renkleri `outlinedButtonTheme`'den okunuyor, yani yanındaki
/// "Kopyala" düğmesiyle her temada birebir aynı. Menü `showMenu` ile
/// açılıyor; uygulamanın öbür dokuz menüsü gibi `popupMenuTheme`'e uyuyor.
/// (`PopupMenuButton`'ın kendi tetikleyicisi bir `IconButton`'dır: kenarlıksız,
/// zeminsiz ve farklı yükseklikte — satırda sırıtıyordu.)
class ContentArchiveMenu extends ConsumerWidget {
  const ContentArchiveMenu({
    super.key,
    required this.type,
    this.selectedId,
    this.selectedName,
    this.showImport = true,
  });

  final ContentItemType type;
  final String? selectedId;
  final String? selectedName;

  /// Karakter düzenleyicide false: kullanıcı kuralı "karakteri yalnızca dünya
  /// içinden import edebiliriz", menü onu delmemeli.
  final bool showImport;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final canExport = selectedId != null || selectedName != null;

    // Tek eylem kalınca menü açmak gereksiz — karakter düzenleyicide düğme
    // doğrudan dışa aktarıyor ve yanındaki geri/ileri `IconButton`'larının
    // ölçülerini alıyor.
    if (!showImport) {
      return IconButton(
        icon: const Icon(Icons.file_upload_outlined, size: 18),
        tooltip: l10n.contentArchiveExport,
        onPressed: canExport ? () => _export(context, ref) : null,
        iconSize: 18,
        visualDensity: VisualDensity.compact,
      );
    }

    return CompactableButton(
      onPressed: () => _openMenu(context, ref, canExport: canExport),
      icon: const Icon(Icons.import_export, size: 18),
      label: l10n.contentArchiveMenu,
    );
  }

  /// Menüyü düğmenin tam altına açar. Konum hesabı `PopupMenuButton`'ın
  /// kendi içinde yaptığının aynısı; tek fark tetikleyicinin bizim düğmemiz
  /// olması.
  Future<void> _openMenu(
    BuildContext context,
    WidgetRef ref, {
    required bool canExport,
  }) async {
    final l10n = L10n.of(context)!;
    final button = context.findRenderObject() as RenderBox?;
    final overlay =
        Navigator.of(context).overlay?.context.findRenderObject() as RenderBox?;
    if (button == null || overlay == null) return;
    final position = RelativeRect.fromRect(
      Rect.fromPoints(
        button.localToGlobal(Offset.zero, ancestor: overlay),
        button.localToGlobal(
          button.size.bottomRight(Offset.zero),
          ancestor: overlay,
        ),
      ),
      Offset.zero & overlay.size,
    );
    final isExport = await showMenu<bool>(
      context: context,
      position: position,
      items: [
        PopupMenuItem(
          value: true,
          enabled: canExport,
          child: Text(l10n.contentArchiveExport),
        ),
        PopupMenuItem(value: false, child: Text(l10n.contentArchiveImport)),
      ],
    );
    if (!context.mounted || isExport == null) return;
    isExport ? await _export(context, ref) : await _import(context, ref);
  }

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final l10n = L10n.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final fileName = contentArchiveFileName(selectedName ?? 'dmt');
    // Mobilde kaydetme diyaloğu baytları istiyor: önce geçiciye yaz, sonra sor.
    final mobile = Platform.isAndroid || Platform.isIOS;
    try {
      final out = mobile
          ? p.join((await getTemporaryDirectory()).path, fileName)
          : await _savePath(fileName);
      if (out == null) return;
      // Faz 9 — medyalı dünyada saniyeler sürüyor; kullanıcı bekliyor.
      final ok = await withLoading(
        ref.read(globalLoadingProvider.notifier),
        'content-archive-export',
        l10n.contentArchiveExporting(selectedName ?? p.basename(out)),
        () => exportContentArchive(
          codec: ref.read(contentCodecProvider),
          type: type,
          path: out,
          id: selectedId,
          name: selectedName,
        ),
      );
      String? path = out;
      if (mobile) {
        final tmp = File(out);
        try {
          if (ok) {
            path = await FilePicker.platform.saveFile(
              fileName: fileName,
              type: FileType.custom,
              allowedExtensions: const [kContentArchiveExtension],
              bytes: await tmp.readAsBytes(),
            );
          }
        } finally {
          if (await tmp.exists()) await tmp.delete();
        }
        if (path == null) return;
      }
      messenger.showSnackBar(SnackBar(
        content: Text(ok
            ? l10n.contentArchiveExported(path)
            : l10n.contentArchiveFailed('${selectedName ?? selectedId}')),
      ));
    } catch (e) {
      messenger
          .showSnackBar(SnackBar(content: Text(l10n.contentArchiveFailed('$e'))));
    }
  }

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final l10n = L10n.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const [kContentArchiveExtension],
    );
    final path = picked?.files.singleOrNull?.path;
    if (path == null) return;

    ContentArchive? archive;
    final loading = ref.read(globalLoadingProvider.notifier);
    const task = 'content-archive-import';
    loading.start(LoadingTask(id: task, message: l10n.contentArchiveImporting));
    try {
      archive = await ContentArchive.open(path);
      final codec = ref.read(contentCodecProvider);
      // Bu cihazdaki daha yeniyse sor: eski bir yedek sessizce geri almasın.
      if (await codec.newerLocal(archive.item.ref) != null) {
        loading.end(task);
        if (!context.mounted ||
            !await _confirmOlder(context, archive.item.ref.name)) {
          return;
        }
        loading.start(
            LoadingTask(id: task, message: l10n.contentArchiveImporting));
      }
      final result = await archive.applyTo(codec);
      // Hangi liste tazelenecekse o — uygulanan şey seçili sekmeye ait
      // olmak zorunda değil.
      switch (result.ref.type) {
        case ContentItemType.world:
          ref.invalidate(campaignInfoListProvider);
        case ContentItemType.package:
          ref.invalidate(packageListProvider);
        case ContentItemType.character:
          ref.invalidate(characterListProvider);
        case ContentItemType.template:
          ref.invalidate(userTemplatesProvider);
      }
      messenger.showSnackBar(SnackBar(
        content: Text(result.mediaSkipped == 0
            ? l10n.contentArchiveImported(result.ref.name)
            : l10n.contentArchiveImportedWithSkips(
                result.ref.name, result.mediaSkipped)),
      ));
    } on ContentArchiveException catch (e) {
      messenger.showSnackBar(SnackBar(
        content: Text(e.error == ContentArchiveError.unsupportedFormat
            ? l10n.contentArchiveUnsupported
            : l10n.contentArchiveFailed('${e.detail}')),
      ));
    } catch (e) {
      messenger
          .showSnackBar(SnackBar(content: Text(l10n.contentArchiveFailed('$e'))));
    } finally {
      loading.end(task);
      await archive?.close();
    }
  }

  Future<bool> _confirmOlder(BuildContext context, String name) async {
    final l10n = L10n.of(context)!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.contentArchiveOlderTitle),
        content: Text(l10n.contentArchiveOlderBody(name)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.btnCancel)),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.contentArchiveReplace)),
        ],
      ),
    );
    return ok == true;
  }

  Future<String?> _savePath(String fileName) async {
    final picked = await FilePicker.platform.saveFile(
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: const [kContentArchiveExtension],
    );
    if (picked == null) return null;
    return picked.toLowerCase().endsWith('.$kContentArchiveExtension')
        ? picked
        : '$picked.$kContentArchiveExtension';
  }
}
