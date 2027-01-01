import 'dart:io';

import 'package:flutter/material.dart';

import '../../domain/entities/audio/world_soundpad.dart';
import '../l10n/app_localizations.dart';
import '../theme/dm_tool_colors.dart';
import 'banner_metrics.dart';

IconData soundKindIcon(WorldSoundKind kind) => switch (kind) {
      WorldSoundKind.theme => Icons.music_note,
      WorldSoundKind.ambience => Icons.water,
      WorldSoundKind.sfx => Icons.volume_up,
    };

/// Karttaki düğmelerin kutu boyu; hub kartlarındaki simge kutularıyla aynı.
const double kSoundActionSize = 32;

/// Kart üstü simge düğmesi: hub kartlarındaki paylaş/ayar düğmeleri gibi
/// 32x32 kutu, 16 px simge.
class SoundCardAction extends StatelessWidget {
  const SoundCardAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    return IconButton(
      tooltip: tooltip,
      icon: Icon(icon, size: 16, color: color ?? palette.tabText),
      onPressed: onPressed,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(
          minWidth: kSoundActionSize, minHeight: kSoundActionSize),
      style: const ButtonStyle(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
    );
  }
}

String soundKindLabel(L10n l10n, WorldSoundKind kind) => switch (kind) {
      WorldSoundKind.theme => l10n.soundpadTabMusic,
      WorldSoundKind.ambience => l10n.soundpadTabAmbience,
      WorldSoundKind.sfx => l10n.soundpadTabSfx,
    };

/// Mağaza paketinin uygulamayla gelen kapağı. Kapağı olmayan pakette
/// [SoundCard] simgeye düşer.
String soundpackCoverAsset(String packId) =>
    'assets/soundpack_covers/$packId.jpg';

String humanSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// Ses kartı; dünya ve paket kartlarıyla aynı düzen: üstte kapak, sağ üstte
/// tür rozeti, altında ad, kaynak/boyut, açıklama ve eylemler.
class SoundCard extends StatelessWidget {
  const SoundCard({
    super.key,
    required this.kind,
    required this.name,
    required this.meta,
    required this.playing,
    required this.onListen,
    this.loading = false,
    this.description = '',
    this.coverFile,
    this.coverAsset,
    this.actions = const [],
  });

  final WorldSoundKind kind;
  final String name;

  /// Kaynak ve boyut satırı.
  final String meta;
  final String description;
  final String? coverFile;
  final String? coverAsset;
  final bool playing;
  final bool loading;
  final VoidCallback onListen;

  /// Dinle düğmesinin karşısında, sağda duranlar.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final fallback = Center(
      child: Icon(soundKindIcon(kind),
          size: 40, color: palette.sidebarLabelSecondary),
    );
    final cover = coverFile != null
        ? Image.file(File(coverFile!),
            fit: BoxFit.cover,
            cacheWidth: kBannerCoverCacheWidth,
            errorBuilder: (_, _, _) => fallback)
        : coverAsset != null
            ? Image.asset(coverAsset!,
                fit: BoxFit.cover,
                cacheWidth: kBannerCoverCacheWidth,
                errorBuilder: (_, _, _) => fallback)
            : fallback;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: palette.featureCardBg,
        borderRadius: palette.br,
        border: Border.all(color: palette.featureCardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              AspectRatio(aspectRatio: kBannerCoverAspect, child: cover),
              Positioned(
                top: 6,
                right: 6,
                child: Tooltip(
                  message: soundKindLabel(l10n, kind),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(
                      color: palette.tabBg.withValues(alpha: 0.85),
                      borderRadius: palette.chr,
                      border: Border.all(color: palette.featureCardAccent),
                    ),
                    child: Icon(soundKindIcon(kind),
                        size: 14, color: palette.featureCardAccent),
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: palette.tabActiveText)),
                const SizedBox(height: 2),
                Text(meta,
                    style: TextStyle(
                        fontSize: 11, color: palette.sidebarLabelSecondary)),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style:
                          TextStyle(fontSize: 11, color: palette.tabText)),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: onListen,
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(borderRadius: palette.br),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        minimumSize: const Size(0, kSoundActionSize),
                        visualDensity: VisualDensity.standard,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: loading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : Icon(playing ? Icons.stop : Icons.play_arrow,
                              size: 18),
                      label: Text(
                          playing
                              ? l10n.soundpadStopPreview
                              : l10n.soundpadListen,
                          style: const TextStyle(fontSize: 12)),
                    ),
                    const Spacer(),
                    ...actions,
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
