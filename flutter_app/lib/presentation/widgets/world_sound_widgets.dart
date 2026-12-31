import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../application/providers/campaign_provider.dart';
import '../../application/providers/online_worlds_provider.dart';
import '../../application/providers/soundpad_provider.dart';
import '../../application/providers/world_soundpad_provider.dart';
import '../../application/services/world_soundpad_service.dart';
import '../../domain/entities/audio/world_soundpad.dart';
import '../l10n/app_localizations.dart';
import '../screens/soundpad/soundpad_library_screen.dart';
import '../theme/dm_tool_colors.dart';

IconData _iconOf(WorldSoundKind kind) => switch (kind) {
      WorldSoundKind.theme => Icons.music_note,
      WorldSoundKind.ambience => Icons.water,
      WorldSoundKind.sfx => Icons.volume_up,
    };

/// DM soundpad'inin üstü: dünyadaki sesler düğmesi (+), yükleme ilerlemesi ve
/// listede olmayan bir ses çalarken uyarı.
class WorldSoundBar extends ConsumerWidget {
  const WorldSoundBar({super.key, required this.palette});

  final DmToolColors palette;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final worldId = ref.watch(activeCampaignProvider);
    if (worldId == null) return const SizedBox.shrink();
    final sounds = ref.watch(worldSoundsProvider(worldId)).valueOrNull;
    final online = ref.watch(
        onlineWorldIdsProvider.select((ids) => ids.contains(worldId)));
    final upload = ref.watch(worldSoundUploadProvider);
    final state = ref.watch(soundpadStateProvider);
    final local = ref.watch(localSoundsProvider);

    // Çalan ama oyuncuların duymadığı sesler.
    final unshared = <LocalSound>[];
    if (online && sounds != null) {
      final shared = {for (final s in sounds) s.key};
      final playing = {
        if (state.activeThemeId != null) 'theme:${state.activeThemeId}',
        for (final a in state.ambienceSlots)
          if (a.ambienceId != null) 'ambience:${a.ambienceId}',
        if (state.sfx != null) 'sfx:${state.sfx!.id}',
      };
      unshared.addAll(local.where(
          (s) => playing.contains(s.key) && !shared.contains(s.key)));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: OutlinedButton.icon(
            icon: const Icon(Icons.add, size: 16),
            label: Text(
                '${l10n.soundpadWorldSounds} (${sounds?.length ?? 0})'),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => _WorldSoundsDialog(worldId: worldId),
            ),
          ),
        ),
        if (upload != null && upload.total > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: Text(
              l10n.soundpadUploading(upload.done, upload.total),
              style: TextStyle(fontSize: 11, color: palette.tabText),
            ),
          ),
        if (unshared.isNotEmpty)
          Container(
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: palette.featureCardBg,
              borderRadius: palette.cbr,
              border: Border.all(color: palette.featureCardAccent),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.soundpadNotShared(
                      unshared.map((s) => s.name).join(', ')),
                  style:
                      TextStyle(fontSize: 12, color: palette.tabActiveText),
                ),
                TextButton(
                  onPressed: () async {
                    for (final s in unshared) {
                      await addSoundToWorld(context, ref, worldId, s);
                    }
                  },
                  child: Text(l10n.soundpadWorldAdd),
                ),
              ],
            ),
          ),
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

class _WorldSoundsDialog extends ConsumerStatefulWidget {
  const _WorldSoundsDialog({required this.worldId});

  final String worldId;

  @override
  ConsumerState<_WorldSoundsDialog> createState() => _WorldSoundsDialogState();
}

class _WorldSoundsDialogState extends ConsumerState<_WorldSoundsDialog> {
  /// Eklenmekte olan anahtarlar.
  final Set<String> _busy = {};

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final worldId = widget.worldId;
    final sounds =
        ref.watch(worldSoundsProvider(worldId)).valueOrNull ?? const [];
    final added = {for (final s in sounds) s.key};
    final rest = [
      for (final s in ref.watch(localSoundsProvider))
        if (!added.contains(s.key)) s,
    ];
    final upload = ref.watch(worldSoundUploadProvider);
    final secondary =
        TextStyle(fontSize: 12, color: palette.sidebarLabelSecondary);

    String sourceOf(WorldSound s) => s.author == null
        ? l10n.soundpadSourceYou
        : l10n.soundpadSourceStore(s.author!);

    return AlertDialog(
      title: Text(l10n.soundpadWorldSounds),
      content: SizedBox(
        width: 420,
        child: ListView(
          shrinkWrap: true,
          children: [
            Text(l10n.soundpadWorldSoundsHint, style: secondary),
            if (upload != null && upload.total > 0) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(value: upload.done / upload.total),
              Text(l10n.soundpadUploading(upload.done, upload.total),
                  style: secondary),
            ],
            if (sounds.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(l10n.soundpadWorldEmpty, style: secondary),
              ),
            for (final s in sounds)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(_iconOf(s.kind), size: 18),
                title: Text(s.name),
                subtitle: Text(sourceOf(s)),
                trailing: IconButton(
                  tooltip: l10n.soundpadRemoveFromWorld,
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () =>
                      ref.read(worldSoundActionsProvider).remove(
                          worldId, s.key),
                ),
              ),
            const Divider(),
            if (rest.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(l10n.soundpadWorldAllAdded, style: secondary),
              ),
            for (final s in rest)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(_iconOf(s.kind), size: 18),
                title: Text(s.name),
                subtitle: _SoundMeta(sound: s),
                trailing: _busy.contains(s.key)
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : IconButton(
                        tooltip: l10n.soundpadWorldAdd,
                        icon: Icon(Icons.add_circle_outline,
                            color: palette.featureCardAccent),
                        // Sırayla: iki ekleme aynı listeyi ezmesin.
                        onPressed: _busy.isNotEmpty
                            ? null
                            : () async {
                                setState(() => _busy.add(s.key));
                                await addSoundToWorld(
                                    context, ref, worldId, s);
                                if (mounted) {
                                  setState(() => _busy.remove(s.key));
                                }
                              },
                      ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => SoundpadLibraryScreen.open(context),
          child: Text(l10n.soundpadMineTitle),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.btnClose),
        ),
      ],
    );
  }
}

/// Kaynak ve yüklenecek boyut.
class _SoundMeta extends ConsumerWidget {
  const _SoundMeta({required this.sound});

  final LocalSound sound;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final pack = ref.watch(soundSourceProvider(sound.key));
    if (pack != null) {
      return Text(l10n.soundpadSourceStore(pack.author ?? pack.id));
    }
    return FutureBuilder<int>(
      future: sound.sizeInBytes(),
      builder: (context, snap) => Text([
        l10n.soundpadSourceYou,
        if (snap.data != null)
          '${(snap.data! / (1024 * 1024)).toStringAsFixed(1)} MB',
      ].join(' · ')),
    );
  }
}
