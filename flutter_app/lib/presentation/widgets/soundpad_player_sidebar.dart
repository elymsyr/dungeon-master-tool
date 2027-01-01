import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/providers/soundpad_provider.dart';
import '../../application/providers/ui_state_provider.dart';
import '../../application/providers/world_soundpad_provider.dart';
import '../theme/dm_tool_colors.dart';
import '../l10n/app_localizations.dart';
import 'styled/pane.dart';
import 'styled/world_frame.dart';
import 'styled/reading_text.dart';

/// Player için sade soundpad sidebar — DM'in tetiklediği tema/parçayı
/// görüntüler ve sadece **master volume** ayarına izin verir. Track
/// seçimi, play/pause, upload yok.
class SoundpadPlayerSidebar extends ConsumerStatefulWidget {
  final DmToolColors palette;
  const SoundpadPlayerSidebar({super.key, required this.palette});

  @override
  ConsumerState<SoundpadPlayerSidebar> createState() =>
      _SoundpadPlayerSidebarState();
}

class _SoundpadPlayerSidebarState extends ConsumerState<SoundpadPlayerSidebar> {
  /// Susturmadan önceki ses seviyesi.
  double _before = 0.7;

  void _setVolume(double v) => ref
      .read(uiStateProvider.notifier)
      .update((s) => s.copyWith(volume: v));

  /// İndirme ilerlemesi ve "şimdi değil".
  Widget _download(BuildContext context, DmToolColors palette) {
    final l10n = L10n.of(context)!;
    final d = ref.watch(worldSoundDownloadProvider);
    final mb = (d.bytes / (1024 * 1024)).toStringAsFixed(1);
    final String text;
    String? action;
    bool? skip;
    if (d.skipped) {
      text = l10n.soundpadDownloadSkipped(mb);
      action = l10n.soundpadDownload;
      skip = false;
    } else if (d.running && d.total > 0) {
      text = l10n.soundpadDownloading(d.done, d.total, mb);
      action = l10n.soundpadNotNow;
      skip = true;
    } else if (d.missing > 0) {
      text = l10n.soundpadMissing(d.missing);
    } else {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (d.running && d.total > 0)
            LinearProgressIndicator(value: d.done / d.total),
          const SizedBox(height: 4),
          Text(text,
              style: TextStyle(fontSize: 12, color: palette.tabActiveText)),
          if (action != null)
            TextButton(
              onPressed: () =>
                  ref.read(worldSoundSkipProvider.notifier).state = skip!,
              child: Text(action),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final state = ref.watch(soundpadStateProvider);
    final notifier = ref.read(soundpadStateProvider.notifier);
    final volume = ref.watch(uiStateProvider.select((s) => s.volume));
    final theme = state.activeThemeId == null
        ? null
        : notifier.themes[state.activeThemeId];
    final library = ref.watch(soundpadMergedLibraryProvider).valueOrNull;
    final ambienceIds = {
      for (final slot in state.ambienceSlots)
        if (slot.ambienceId != null) slot.ambienceId!,
    };
    final stateName = state.activeStateName;
    // Çalan her şey tek listede: simge, ad, (varsa) müziğin durumu.
    final rows = <({IconData icon, String name, String? detail})>[
      if (state.musicPlaying)
        (
          icon: Icons.music_note,
          name: theme?.name ?? state.activeThemeId ?? '',
          detail: (theme?.states.length ?? 0) > 1 && stateName != null
              ? stateName[0].toUpperCase() + stateName.substring(1)
              : null,
        ),
      for (final a in library?.ambience ?? const [])
        if (ambienceIds.contains(a.id))
          (icon: Icons.water, name: a.name, detail: null),
    ];
    final playing = rows.isNotEmpty;

    return ReadingText(child: Container(
      color: palette.isStyled ? null : palette.tabBg,
      child: Column(
        children: [
          if (palette.isStyled)
            PaneHeader(L10n.of(context)!.tabSoundpad)
          else
          Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              border: Border(
                  bottom: BorderSide(color: palette.sidebarDivider)),
            ),
            child: Row(
              children: [
                Icon(Icons.headphones,
                    size: 18, color: palette.tabActiveText),
                const SizedBox(width: 8),
                Text(L10n.of(context)!.tabSoundpad,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: palette.tabActiveText,
                    )),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _download(context, palette),
                  Row(
                    children: [
                      Icon(playing ? Icons.graphic_eq : Icons.music_off,
                          size: 16,
                          color: playing
                              ? palette.successBtnBg
                              : palette.sidebarLabelSecondary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          playing
                              ? L10n.of(context)!.nowPlaying
                              : L10n.of(context)!.soundpadNothingPlaying,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: palette.sidebarLabelSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final r in rows)
                    Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: palette.featureCardBg,
                        borderRadius: palette.cbr,
                        border: Border.all(color: palette.featureCardBorder),
                      ),
                      child: Row(
                        children: [
                          Icon(r.icon,
                              size: 18, color: palette.featureCardAccent),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              r.name,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: palette.tabActiveText,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (r.detail != null)
                            Text(r.detail!,
                                style: TextStyle(
                                    fontSize: 11, color: palette.tabText)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          // Volume slider — yalnızca master output. DM'in track seçimi
          // değişmez, sadece bu cihazın output ses seviyesi.
          Container(
            // Vitrin'de geniş ekranda zar bu köşede durur.
            padding: palette.isGallery && styledWide(context)
                ? const EdgeInsets.fromLTRB(12, 12, 84, 12)
                : const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: palette.isStyled ? null : palette.tabBg,
              border: Border(top: BorderSide(color: palette.sidebarDivider)),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: volume == 0
                      ? L10n.of(context)!.soundpadUnmute
                      : L10n.of(context)!.soundpadMute,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                      volume == 0 ? Icons.volume_off : Icons.volume_up,
                      size: 18,
                      color: palette.tabActiveText),
                  onPressed: () {
                    if (volume == 0) {
                      _setVolume(_before);
                    } else {
                      _before = volume;
                      _setVolume(0);
                    }
                  },
                ),
                Expanded(
                  child: Slider(value: volume, onChanged: _setVolume),
                ),
                SizedBox(
                  width: 36,
                  child: Text(
                    '${(volume * 100).round()}%',
                    style: TextStyle(
                        fontSize: 11, color: palette.tabActiveText),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ));
  }
}
