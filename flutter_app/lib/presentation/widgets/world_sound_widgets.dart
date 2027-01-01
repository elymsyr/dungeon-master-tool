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
            icon: const Icon(Icons.groups_outlined, size: 18),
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
            margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            padding: const EdgeInsets.only(left: 8),
            decoration: BoxDecoration(
              color: palette.featureCardBg,
              borderRadius: palette.cbr,
              border: Border.all(color: palette.featureCardAccent),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.soundpadNotShared(
                        unshared.map((s) => s.name).join(', ')),
                    style:
                        TextStyle(fontSize: 12, color: palette.tabActiveText),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    for (final s in unshared) {
                      await addSoundToWorld(context, ref, worldId, s);
                    }
                  },
                  child: Text(l10n.soundpadShare),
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

/// Her ses bir anahtar: açıksa oyuncular duyar.
class _WorldSoundsDialog extends ConsumerStatefulWidget {
  const _WorldSoundsDialog({required this.worldId});

  final String worldId;

  @override
  ConsumerState<_WorldSoundsDialog> createState() => _WorldSoundsDialogState();
}

class _WorldSoundsDialogState extends ConsumerState<_WorldSoundsDialog> {
  /// Eklenmekte olan anahtarlar.
  final Set<String> _busy = {};

  Future<void> _add(LocalSound sound) async {
    setState(() => _busy.add(sound.key));
    await addSoundToWorld(context, ref, widget.worldId, sound);
    if (mounted) setState(() => _busy.remove(sound.key));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final worldId = widget.worldId;
    final sounds =
        ref.watch(worldSoundsProvider(worldId)).valueOrNull ?? const [];
    final shared = {for (final s in sounds) s.key: s};
    final local = ref.watch(localSoundsProvider);
    final localKeys = {for (final s in local) s.key};
    final upload = ref.watch(worldSoundUploadProvider);
    final secondary =
        TextStyle(fontSize: 12, color: palette.sidebarLabelSecondary);

    Widget row({
      required String keyName,
      required WorldSoundKind kind,
      required String name,
      required Widget subtitle,
      LocalSound? sound,
    }) {
      final on = shared.containsKey(keyName);
      return SwitchListTile(
        key: ValueKey(keyName),
        dense: true,
        contentPadding: EdgeInsets.zero,
        secondary: _busy.contains(keyName)
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2))
            : Icon(_iconOf(kind),
                size: 18,
                color: on ? palette.featureCardAccent : null),
        title: Text(name),
        subtitle: subtitle,
        value: on,
        // Sırayla: iki ekleme aynı listeyi ezmesin.
        onChanged: _busy.isNotEmpty
            ? null
            : (value) {
                if (!value) {
                  ref.read(worldSoundActionsProvider).remove(worldId, keyName);
                } else if (sound != null) {
                  _add(sound);
                }
              },
      );
    }

    List<Widget> group(WorldSoundKind kind, String title) {
      final rows = [
        for (final s in local)
          if (s.kind == kind)
            row(
              keyName: s.key,
              kind: kind,
              name: s.name,
              subtitle: _SoundMeta(sound: s),
              sound: s,
            ),
        // Başka cihazdan eklenenler: burada yalnız kapatılabilir.
        for (final s in sounds)
          if (s.kind == kind && !localKeys.contains(s.key))
            row(
              keyName: s.key,
              kind: kind,
              name: s.name,
              subtitle: Text(s.author == null
                  ? l10n.soundpadSourceYou
                  : l10n.soundpadSourceStore(s.author!)),
            ),
      ];
      if (rows.isEmpty) return const [];
      return [
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            title.toUpperCase(),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: palette.featureCardAccent,
            ),
          ),
        ),
        ...rows,
      ];
    }

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Text('${l10n.soundpadWorldSounds} (${sounds.length})'),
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
            if (local.isEmpty && sounds.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(l10n.soundpadWorldEmpty, style: secondary),
              ),
            ...group(WorldSoundKind.theme, l10n.soundpadTabMusic),
            ...group(WorldSoundKind.ambience, l10n.soundpadTabAmbience),
            ...group(WorldSoundKind.sfx, l10n.soundpadTabSfx),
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
