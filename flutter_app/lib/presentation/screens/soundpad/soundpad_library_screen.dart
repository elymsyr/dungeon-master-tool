import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

import '../../../application/providers/soundpad_provider.dart';
import '../../../application/providers/world_soundpad_provider.dart';
import '../../../application/services/world_soundpad_service.dart';
import '../../../domain/entities/audio/world_soundpad.dart';
import '../../../domain/value_objects/media_kind.dart';
import '../../dialogs/theme_builder_dialog.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/dm_tool_colors.dart';

/// Kullanıcının bütün sesleri: mağazadan indirdikleri ve kendi ekledikleri.
/// Kaynak burada görünür, dinlenir, eklenir ve silinir.
class SoundpadLibraryScreen extends ConsumerStatefulWidget {
  const SoundpadLibraryScreen({super.key});

  static void open(BuildContext context) =>
      Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
          builder: (_) => const SoundpadLibraryScreen()));

  @override
  ConsumerState<SoundpadLibraryScreen> createState() =>
      _SoundpadLibraryScreenState();
}

class _SoundpadLibraryScreenState extends ConsumerState<SoundpadLibraryScreen> {
  /// Dinlenen sesin anahtarı; kendi oynatıcısı, dünyada çalana dokunmaz.
  String? _playing;
  AudioSource? _source;

  @override
  void dispose() {
    _releasePreview();
    super.dispose();
  }

  void _releasePreview() {
    final source = _source;
    _source = null;
    if (source == null) return;
    try {
      SoLoud.instance.disposeSource(source); // çalan sesi de durdurur
    } catch (_) {}
  }

  Future<void> _toggleListen(LocalSound sound) async {
    final stop = _playing == sound.key;
    _releasePreview();
    setState(() => _playing = stop ? null : sound.key);
    if (stop) return;
    final path = sound.paths.firstOrNull;
    if (path == null) return;
    try {
      final source = await SoLoud.instance.loadFile(path);
      if (!mounted || _playing != sound.key) {
        SoLoud.instance.disposeSource(source);
        return;
      }
      _source = source;
      source.allInstancesFinished.first.then((_) {
        if (mounted && _source == source) setState(() => _playing = null);
      });
      await SoLoud.instance.play(source);
    } catch (e) {
      if (!mounted) return;
      setState(() => _playing = null);
      _snack(L10n.of(context)!.hubErrorGeneric('$e'));
    }
  }

  void _snack(String text) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(text)));

  /// Arama metni; üç sekmede de geçerli.
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final sounds = ref.watch(localSoundsProvider);
    final loading = ref.watch(soundpadThemesProvider).isLoading ||
        ref.watch(soundpadLibraryProvider).isLoading;
    final totalSize = ref.watch(soundpadTotalSizeProvider).valueOrNull;
    final tabs = [
      (
        kind: WorldSoundKind.theme,
        label: l10n.soundpadTabMusic,
        empty: l10n.soundpadNoThemes,
        add: l10n.soundpadCreateTheme,
        onAdd: _createTheme,
      ),
      (
        kind: WorldSoundKind.ambience,
        label: l10n.soundpadTabAmbience,
        empty: l10n.soundpadNoAmbience,
        add: l10n.soundpadAddAmbience,
        onAdd: () => _addSound('ambience'),
      ),
      (
        kind: WorldSoundKind.sfx,
        label: l10n.soundpadTabSfx,
        empty: l10n.soundpadNoSfx,
        add: l10n.soundpadAddSfx,
        onAdd: () => _addSound('sfx'),
      ),
    ];
    final query = _query.trim().toLowerCase();

    Widget page(WorldSoundKind kind, String empty) {
      final all = [for (final s in sounds) if (s.kind == kind) s];
      final items = [
        for (final s in all)
          if (s.name.toLowerCase().contains(query)) s,
      ];
      if (items.isEmpty) {
        return Center(
          child: Text(all.isEmpty ? empty : l10n.soundpadNoMatch,
              style: TextStyle(
                  fontSize: 13, color: palette.sidebarLabelSecondary)),
        );
      }
      return ListView(
        // Alt boşluk: ekle düğmesi son satırı örtmesin.
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 88),
        children: [
          for (final s in items)
            _SoundTile(
              key: ValueKey(s.key),
              sound: s,
              playing: _playing == s.key,
              palette: palette,
              onListen: () => _toggleListen(s),
              onDelete: () => _delete(s),
            ),
        ],
      );
    }

    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.soundpadMineTitle),
          actions: [
            if (totalSize != null)
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Center(
                  child: Text(
                    l10n.soundpadTotalSize(
                        (totalSize / (1024 * 1024)).toStringAsFixed(1)),
                    style: TextStyle(
                        fontSize: 11, color: palette.sidebarLabelSecondary),
                  ),
                ),
              ),
          ],
          // Geniş ekranda sekmeler listeyle aynı sütunda kalır.
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(kTextTabBarHeight),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: TabBar(
                labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                tabs: [
                  for (final t in tabs)
                    // Dar ekranda uzun etiket kırpılmasın, küçülsün.
                    Tab(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('${t.label} '
                            '(${sounds.where((s) => s.kind == t.kind).length})'),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
        floatingActionButton: Builder(builder: (context) {
          final controller = DefaultTabController.of(context);
          return ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              final tab = tabs[controller.index];
              return FloatingActionButton.extended(
                onPressed: tab.onAdd,
                icon: const Icon(Icons.add),
                label: Text(tab.add),
              );
            },
          );
        }),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Column(
                    children: [
                      // Az sesle arama yer kaplamasın.
                      if (sounds.length > 6)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                          child: TextField(
                            onChanged: (v) => setState(() => _query = v),
                            decoration: InputDecoration(
                              isDense: true,
                              prefixIcon: const Icon(Icons.search, size: 18),
                              hintText: l10n.soundpadSearch,
                              border: OutlineInputBorder(
                                  borderRadius: palette.br),
                            ),
                          ),
                        ),
                      Expanded(
                        child: TabBarView(
                          children: [
                            for (final t in tabs) page(t.kind, t.empty),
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

  /// 10 MB'ı aşan dosya cihazda çalar ama dünyaya eklenemez.
  Future<void> _warnIfTooLarge(Iterable<String> paths) async {
    for (final path in paths) {
      final size = await LocalSound(
          kind: WorldSoundKind.sfx, id: '', name: '', files: [path])
          .sizeInBytes();
      if (size > MediaKind.worldAudio.maxBytes) {
        if (mounted) _snack(L10n.of(context)!.soundpadTooLargeAdded);
        return;
      }
    }
  }

  Future<void> _createTheme() async {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final result = await ThemeBuilderDialog.show(context, palette);
    if (result == null) return;
    final created = await ref
        .read(soundpadStateProvider.notifier)
        .createTheme(result.name, result.id, result.stateMap);
    if (!mounted) return;
    _snack(created.$1 ? l10n.soundpadThemeCreated(result.name) : created.$2);
    await _warnIfTooLarge(
        [for (final t in result.stateMap.values) ...t.values]);
  }

  Future<void> _addSound(String category) async {
    final l10n = L10n.of(context)!;
    final notifier = ref.read(soundpadStateProvider.notifier);
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      // m4a yok: ses motoru açamıyor.
      allowedExtensions: ['wav', 'mp3', 'ogg', 'flac'],
      allowMultiple: true,
    );
    if (result == null || result.files.isEmpty || !mounted) return;
    final paths = [for (final f in result.files) ?f.path];

    // Tek dosya ise isim sor, çoklu ise dosya adlarını kullan
    if (result.files.length == 1) {
      final name = await showDialog<String>(
        context: context,
        builder: (_) => _NameDialog(
            initial: result.files.first.name
                .replaceAll(RegExp(r'\.[^.]+$'), '')),
      );
      if (name == null || name.isEmpty) return;
      final added = await notifier.addSound(category, name, paths.first);
      if (!mounted) return;
      _snack(added.$1 ? l10n.soundpadSoundAdded : added.$2);
    } else {
      var added = 0;
      for (final file in result.files) {
        if (file.path == null) continue;
        final name = file.name.replaceAll(RegExp(r'\.[^.]+$'), '');
        final r = await notifier.addSound(category, name, file.path!);
        if (r.$1) added++;
      }
      if (!mounted) return;
      _snack(l10n.soundpadSoundsAdded(added));
    }
    await _warnIfTooLarge(paths);
  }

  Future<void> _delete(LocalSound sound) async {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final notifier = ref.read(soundpadStateProvider.notifier);
    final actions = ref.read(worldSoundActionsProvider);
    final used = await actions.worldsUsing(sound.key);
    if (!mounted) return;
    final theme = sound.kind == WorldSoundKind.theme;
    final body = [
      theme
          ? l10n.soundpadDeleteThemeBody(sound.name)
          : l10n.soundpadRemoveSoundBody(sound.name),
      if (used.isNotEmpty) l10n.soundpadUsedInWorlds(used.length),
    ].join('\n\n');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(theme
            ? l10n.soundpadDeleteThemeTitle
            : l10n.soundpadRemoveSoundTitle),
        content: Text(body),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.btnCancel)),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
                backgroundColor: palette.dangerBtnBg,
                foregroundColor: palette.dangerBtnText),
            child: Text(l10n.btnRemove),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (_playing == sound.key) await _toggleListen(sound);
    // Önce dünyalardan: dosya silinince yüklenecek bayt kalmıyor.
    await actions.removeEverywhere(sound.key);
    final result = theme
        ? await notifier.deleteTheme(sound.id)
        : await notifier.removeSound(sound.kind.name, sound.id);
    if (!mounted) return;
    _snack(result.$1
        ? (theme ? l10n.soundpadThemeDeleted : l10n.soundpadSoundRemoved)
        : result.$2);
  }
}

/// Controller'ı diyalog taşır: kapanış animasyonu bitmeden atılırsa ekran
/// hata veriyor.
class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.initial});

  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() => Navigator.pop(context, _controller.text.trim());

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return AlertDialog(
      title: Text(l10n.soundpadAddSoundDialogTitle),
      content: TextField(
        controller: _controller,
        autofocus: true,
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.btnCancel)),
        FilledButton(onPressed: _submit, child: Text(l10n.btnAdd)),
      ],
    );
  }
}

class _SoundTile extends ConsumerWidget {
  const _SoundTile({
    super.key,
    required this.sound,
    required this.playing,
    required this.palette,
    required this.onListen,
    required this.onDelete,
  });

  final LocalSound sound;
  final bool playing;
  final DmToolColors palette;
  final VoidCallback onListen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final pack = ref.watch(soundSourceProvider(sound.key));
    final source = pack == null
        ? l10n.soundpadSourceYou
        : l10n.soundpadSourceStore(pack.author ?? pack.id);
    final detail = sound.kind == WorldSoundKind.theme
        ? l10n.soundpadStatesCount(
            sound.states.length, sound.states.keys.join(', '))
        : l10n.soundpadFilesCount(sound.files.length);
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      decoration: BoxDecoration(
        color: palette.featureCardBg,
        borderRadius: palette.br,
        border: Border.all(color: palette.featureCardBorder),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: playing ? l10n.soundpadStopPreview : l10n.soundpadListen,
            icon: Icon(
                playing ? Icons.stop_circle : Icons.play_circle_outline,
                color: palette.featureCardAccent),
            onPressed: onListen,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(sound.name,
                    style: TextStyle(
                        fontSize: 13, color: palette.tabActiveText)),
                Text('$source · $detail',
                    style: TextStyle(
                        fontSize: 11,
                        color: palette.sidebarLabelSecondary)),
              ],
            ),
          ),
          IconButton(
            tooltip: l10n.btnRemove,
            icon: Icon(Icons.delete_outline,
                size: 18, color: palette.dangerBtnBg),
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}
