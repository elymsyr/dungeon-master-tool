import 'dart:io';

import 'package:flutter/material.dart';

import '../../domain/entities/audio/world_soundpad.dart';
import '../l10n/app_localizations.dart';
import '../theme/dm_tool_colors.dart';
import 'banner_metrics.dart';
import 'styled/kit.dart';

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
    if (palette.isStyled) return _row(context, l10n, palette);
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

  /// A track in a list: the cover is the play button.
  Widget _row(BuildContext context, L10n l10n, DmToolColors p) {
    final art = coverFile != null
        ? Image.file(File(coverFile!), fit: BoxFit.cover, cacheWidth: 300,
            errorBuilder: (_, _, _) => const StyledArt(ArtSource(icon: null)))
        : StyledArt(ArtSource(asset: coverAsset, icon: null), cacheWidth: 300);
    return Container(
      padding: EdgeInsets.symmetric(vertical: p.isBook ? 12 : 8),
      decoration: BoxDecoration(
        border: p.isBook
            ? Border(bottom: BorderSide(color: p.sidebarDivider))
            : null,
      ),
      child: Row(
        children: [
          Tooltip(
            message: playing ? l10n.soundpadStopPreview : l10n.soundpadListen,
            child: ClipRRect(
              borderRadius: p.r(10),
              child: SizedBox(
                width: 84,
                height: 60,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    art,
                    Center(
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: p.canvasBg.withValues(alpha: 0.85),
                          borderRadius: p.corner == CornerStyle.none
                              ? null
                              : BorderRadius.circular(17),
                        ),
                        child: loading
                            ? const Padding(
                                padding: EdgeInsets.all(9),
                                child: CircularProgressIndicator(
                                    strokeWidth: 2),
                              )
                            : Icon(playing ? Icons.stop : Icons.play_arrow,
                                size: 22, color: p.tabActiveText),
                      ),
                    ),
                    Material(
                      type: MaterialType.transparency,
                      child: InkWell(onTap: onListen),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StyledTitle(name, size: p.isBook ? 19 : 15, maxLines: 1),
                const SizedBox(height: 2),
                StyledCaption(
                  [soundKindLabel(l10n, kind), if (meta.isNotEmpty) meta]
                      .join(' · '),
                ),
                if (description.isNotEmpty)
                  StyledCaption(description, color: p.tabActiveText),
              ],
            ),
          ),
          const SizedBox(width: 10),
          ...actions,
        ],
      ),
    );
  }
}
