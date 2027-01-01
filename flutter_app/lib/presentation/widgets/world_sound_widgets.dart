import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../application/providers/campaign_provider.dart';
import '../../application/providers/online_worlds_provider.dart';
import '../../application/providers/soundpack_catalog_provider.dart';
import '../../application/providers/soundpad_provider.dart';
import '../../application/providers/world_soundpad_provider.dart';
import '../../application/services/world_soundpad_service.dart';
import '../../domain/entities/audio/soundpack_catalog.dart';
import '../../domain/entities/audio/world_soundpad.dart';
import '../l10n/app_localizations.dart';
import '../screens/soundpad/soundpad_library_screen.dart';
import '../theme/dm_tool_colors.dart';
import 'pill_tab_bar.dart';
import 'styled/kit.dart';
import 'styled/pane.dart';
import 'styled/reading_text.dart';

IconData _iconOf(WorldSoundKind kind) => switch (kind) {
      WorldSoundKind.theme => Icons.music_note,
      WorldSoundKind.ambience => Icons.water,
      WorldSoundKind.sfx => Icons.volume_up,
    };

/// DM soundpad'inin üstü: dünya sesleri, + ve yükleme ilerlemesi. Online
/// dünyada listede olmayan bir ses çalınca kendiliğinden eklenir.
class WorldSoundBar extends ConsumerWidget {
  const WorldSoundBar({super.key, required this.palette});

  final DmToolColors palette;

  static Set<String> _playing(SoundpadState s) => {
        if (s.musicPlaying && s.activeThemeId != null)
          'theme:${s.activeThemeId}',
        for (final a in s.ambienceSlots)
          if (a.ambienceId != null) 'ambience:${a.ambienceId}',
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final worldId = ref.watch(activeCampaignProvider);
    if (worldId == null) return const SizedBox.shrink();
    final sounds = ref.watch(worldSoundsProvider(worldId)).valueOrNull;
    final online = ref.watch(
        onlineWorldIdsProvider.select((ids) => ids.contains(worldId)));
    final upload = ref.watch(worldSoundUploadProvider);

    // Yalnız yeni başlayan sesler: listeden çıkarılan geri gelmesin.
    ref.listen(soundpadStateProvider, (before, now) {
      if (!online || sounds == null) return;
      final started =
          _playing(now).difference(before == null ? {} : _playing(before));
      if (now.sfx != null && now.sfx?.seq != before?.sfx?.seq) {
        started.add('sfx:${now.sfx!.id}');
      }
      started.removeAll({for (final s in sounds) s.key});
      for (final sound in ref.read(localSoundsProvider)) {
        if (started.contains(sound.key)) {
          addSoundToWorld(context, ref, worldId, sound);
        }
      }
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (palette.isStyled)
          PaneHeader(
            l10n.tabSoundpad,
            trailing: StyledSoftButton(
              icon: Icons.library_add_outlined,
              label: '${l10n.soundpadWorldSounds} ${sounds?.length ?? 0}',
              tooltip: l10n.soundpadAddToWorld,
              height: 42,
              onTap: () => showDialog<void>(
                context: context,
                builder: (_) => _WorldSoundsDialog(worldId: worldId),
              ),
            ),
          )
        else
        // Öbür yan panellerin başlığıyla aynı ölçü.
        Container(
          height: 38,
          padding: const EdgeInsets.only(left: 12, right: 4),
          decoration: BoxDecoration(
            color: palette.tabBg,
            border: Border(bottom: BorderSide(color: palette.sidebarDivider)),
          ),
          child: Row(
            children: [
              Icon(Icons.headphones, size: 18, color: palette.tabActiveText),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${l10n.soundpadWorldSounds} (${sounds?.length ?? 0})',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: palette.tabActiveText,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                tooltip: l10n.soundpadAddToWorld,
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.add, size: 18, color: palette.tabActiveText),
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => _WorldSoundsDialog(worldId: worldId),
                ),
              ),
            ],
          ),
        ),
        if (upload != null && upload.total > 0) ...[
          LinearProgressIndicator(value: upload.done / upload.total),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: Text(
              l10n.soundpadUploading(upload.done, upload.total),
              style: TextStyle(fontSize: 11, color: palette.tabText),
            ),
          ),
        ],
      ],
    );
  }
}

/// Ekler; olmazsa nedenini söyler.
Future<void> addSoundToWorld(
  BuildContext context,
  WidgetRef ref,
  String worldId,
  LocalSound sound,
) async {
  final l10n = L10n.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  String? error;
  try {
    await ref.read(worldSoundActionsProvider).add(worldId, sound);
  } on WorldSoundTooLargeException {
    error = l10n.soundpadTooLarge(sound.name);
  } on WorldSoundQuotaException {
    error = l10n.soundpadQuotaFull;
  } on WorldSoundUnreadableException catch (e) {
    error = l10n.soundpadUnreadable(p.basename(e.path));
  } catch (e) {
    error = l10n.hubErrorGeneric('$e');
  }
  if (error != null) {
    messenger.showSnackBar(SnackBar(content: Text(error)));
  }
}

/// Dünyaya ses alma: türe göre üç sekme, her ses tek satır.
class _WorldSoundsDialog extends ConsumerStatefulWidget {
  const _WorldSoundsDialog({required this.worldId});

  final String worldId;

  @override
  ConsumerState<_WorldSoundsDialog> createState() => _WorldSoundsDialogState();
}

/// Penceredeki bir satır; [local] null ise ses başka cihazdan eklenmiş,
/// burada yalnız çıkarılabilir.
typedef _Entry = ({
  String key,
  String name,
  WorldSoundKind kind,
  LocalSound? local
});

class _WorldSoundsDialogState extends ConsumerState<_WorldSoundsDialog> {
  /// Eklenmeyi bekleyen anahtarlar.
  final Set<String> _busy = {};

  WorldSoundKind _tab = WorldSoundKind.theme;

  Future<void> _set(_Entry e, bool on) async {
    if (!on) {
      await ref.read(worldSoundActionsProvider).remove(widget.worldId, e.key);
      return;
    }
    setState(() => _busy.add(e.key));
    await addSoundToWorld(context, ref, widget.worldId, e.local!);
    if (mounted) setState(() => _busy.remove(e.key));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final worldId = widget.worldId;
    final sounds =
        ref.watch(worldSoundsProvider(worldId)).valueOrNull ?? const [];
    final added = {for (final s in sounds) s.key};
    final local = ref.watch(localSoundsProvider);
    final localKeys = {for (final s in local) s.key};
    final online = ref.watch(
        onlineWorldIdsProvider.select((ids) => ids.contains(worldId)));
    final upload = ref.watch(worldSoundUploadProvider);
    final catalog = ref.watch(soundpackCatalogProvider).valueOrNull ?? const [];
    final secondary =
        TextStyle(fontSize: 12, color: palette.sidebarLabelSecondary);

    final entries = <_Entry>[
      for (final s in local)
        (key: s.key, name: s.name, kind: s.kind, local: s),
      for (final s in sounds)
        if (!localKeys.contains(s.key))
          (key: s.key, name: s.name, kind: s.kind, local: null),
    ].where((e) => e.kind == _tab).toList();

    String? source(_Entry e) {
      if (e.local == null) return null;
      final pack = ref.watch(soundSourceProvider(e.key));
      if (pack == null) return l10n.soundpadSourceYou;
      final author =
          catalog.where((c) => c.id == pack.id).firstOrNull?.author ??
              pack.author;
      return l10n.soundpadSourceStore(displayPackAuthor(author) ?? pack.id);
    }

    return ReadingText(child: AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      title: Text('${l10n.soundpadWorldSounds} (${sounds.length})'),
      content: SizedBox(
        width: 420,
        height: MediaQuery.sizeOf(context).height * 0.65,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
                online
                    ? l10n.soundpadWorldOnlineHint
                    : l10n.soundpadWorldOfflineHint,
                style: secondary),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: 340,
                child: PillTabBar<WorldSoundKind>(
                  phone: true,
                  showLabels: true,
                  showBorderBottom: false,
                  currentTab: _tab,
                  onTabChanged: (t) => setState(() => _tab = t),
                  tabs: [
                    PillTab(
                        id: WorldSoundKind.theme,
                        icon: _iconOf(WorldSoundKind.theme),
                        label: l10n.soundpadTabMusic),
                    PillTab(
                        id: WorldSoundKind.ambience,
                        icon: _iconOf(WorldSoundKind.ambience),
                        label: l10n.soundpadTabAmbience),
                    PillTab(
                        id: WorldSoundKind.sfx,
                        icon: _iconOf(WorldSoundKind.sfx),
                        label: l10n.soundpadTabSfx),
                  ],
                ),
              ),
            ),
            if (upload != null && upload.total > 0) ...[
              LinearProgressIndicator(value: upload.done / upload.total),
              Text(l10n.soundpadUploading(upload.done, upload.total),
                  style: secondary),
            ],
            Expanded(
              child: ListView(
                children: [
                  if (entries.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(l10n.soundpadWorldEmpty,
                          textAlign: TextAlign.center, style: secondary),
                    ),
                  for (final e in entries)
                    CheckboxListTile(
                      key: ValueKey(e.key),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: added.contains(e.key),
                      title: Text(e.name,
                          style: TextStyle(
                              fontSize: 13, color: palette.tabActiveText)),
                      subtitle: switch (source(e)) {
                        final String text => Text(text, style: secondary),
                        null => null,
                      },
                      secondary: _busy.contains(e.key)
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : null,
                      onChanged: _busy.isNotEmpty ||
                              (e.local == null && !added.contains(e.key))
                          ? null
                          : (v) => _set(e, v ?? false),
                    ),
                  Align(
                    child: TextButton.icon(
                      onPressed: () =>
                          SoundpadLibraryScreen.open(context, _tab),
                      icon: const Icon(Icons.add, size: 16),
                      label: Text(switch (_tab) {
                        WorldSoundKind.theme => l10n.soundpadCreateTheme,
                        WorldSoundKind.ambience => l10n.soundpadAddAmbience,
                        WorldSoundKind.sfx => l10n.soundpadAddSfx,
                      }),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.btnClose),
        ),
      ],
    ));
  }
}
