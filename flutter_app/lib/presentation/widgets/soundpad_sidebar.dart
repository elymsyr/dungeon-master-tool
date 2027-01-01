import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/providers/soundpad_provider.dart';
import '../../application/providers/ui_state_provider.dart';
import '../../core/utils/screen_type.dart';
import '../../data/services/soundpad_engine.dart';
import '../../domain/entities/audio/audio_models.dart';
import '../../domain/entities/audio/world_soundpad.dart';
import '../l10n/app_localizations.dart';
import '../screens/soundpad/soundpad_library_screen.dart';
import '../theme/dm_tool_colors.dart';
import 'dice/dice_fab.dart';
import 'styled/kit.dart';
import 'styled/pane.dart';
import 'styled/reading_text.dart';
import 'styled/world_frame.dart';
import 'world_sound_widgets.dart';

/// Sağ sidebar veya mobil tab olarak gösterilen Soundpad paneli.
/// Tek scroll: Music → SFX → Ambience + alt global controls.
class SoundpadSidebar extends ConsumerWidget {
  final DmToolColors palette;

  const SoundpadSidebar({super.key, required this.palette});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;

    final pane = Column(
      children: [
        WorldSoundBar(palette: palette),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SectionHeader(label: l10n.soundpadTabMusic, palette: palette),
                _MusicSection(palette: palette),
                _SectionHeader(label: l10n.soundpadTabSfx, palette: palette),
                _SfxSection(palette: palette),
                _SectionHeader(label: l10n.soundpadTabAmbience, palette: palette),
                _AmbienceSection(palette: palette),
              ],
            ),
          ),
        ),
        _GlobalControls(palette: palette),
      ],
    );
    return palette.isStyled ? ReadingText(child: pane) : pane;
  }
}

// =============================================================================
// Section Header / Divider
// =============================================================================

class _SectionHeader extends StatelessWidget {
  final String label;
  final DmToolColors palette;

  const _SectionHeader({required this.label, required this.palette});

  @override
  Widget build(BuildContext context) {
    if (palette.isStyled) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: StyledSection(label),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: palette.featureCardAccent,
        ),
      ),
    );
  }
}

// =============================================================================
// Music Section
// =============================================================================

class _MusicSection extends ConsumerWidget {
  final DmToolColors palette;
  const _MusicSection({required this.palette});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final activeThemeId =
        ref.watch(soundpadStateProvider.select((s) => s.activeThemeId));
    final intensityLevel =
        ref.watch(soundpadStateProvider.select((s) => s.intensityLevel));
    final notifier = ref.read(soundpadStateProvider.notifier);
    final themesAsync = ref.watch(soundpadMergedThemesProvider);
    final stateName =
        ref.watch(soundpadStateProvider.select((s) => s.activeStateName));
    // Temada olmayan yoğunluk katmanı için kaydırıcı gösterme.
    final tracks = themesAsync
        .valueOrNull?[activeThemeId]?.states[stateName]?.tracks;
    var maxIntensity = 0;
    while (maxIntensity < 3 &&
        (tracks?.containsKey('level${maxIntensity + 1}') ?? false)) {
      maxIntensity++;
    }

    return Padding(
      padding: palette.isStyled
              ? const EdgeInsets.fromLTRB(16, 0, 16, 0)
              : const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          themesAsync.when(
            data: (themes) => _ThemeSelector(
              themes: themes,
              activeThemeId: activeThemeId,
              palette: palette,
              l10n: l10n,
              onSelect: notifier.selectTheme,
            ),
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ),
            error: (e, _) => Text(L10n.of(context)!.hubErrorGeneric('$e'),
                style: TextStyle(color: palette.tokenBorderHostile)),
          ),
          if (activeThemeId != null) ...[
            _StateSection(activeThemeId: activeThemeId, palette: palette),
            if (maxIntensity > 0)
              _IntensitySlider(
                level: math.min(intensityLevel, maxIntensity),
                max: maxIntensity,
                palette: palette,
                l10n: l10n,
                onChanged: notifier.setIntensity,
              ),
          ] else if (themesAsync.valueOrNull?.isEmpty ?? false)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                l10n.soundpadNoThemes,
                style: TextStyle(
                    fontSize: 12,
                    color: palette.tabText.withValues(alpha: 0.6)),
              ),
            ),
        ],
      ),
    );
  }
}

class _StateSection extends ConsumerWidget {
  final String activeThemeId;
  final DmToolColors palette;
  const _StateSection({required this.activeThemeId, required this.palette});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final activeStateName =
        ref.watch(soundpadStateProvider.select((s) => s.activeStateName));
    final themes = ref.watch(soundpadMergedThemesProvider).valueOrNull ?? {};
    final theme = themes[activeThemeId];
    if (theme == null) return const SizedBox.shrink();
    final notifier = ref.read(soundpadStateProvider.notifier);
    if (theme.states.length < 2) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: theme.states.keys.map((stateName) {
          final isActive = stateName == activeStateName;
          final label =
              stateName[0].toUpperCase() + stateName.substring(1);
          if (palette.isStyled) {
            return ChoicePill(
              label,
              on: isActive,
              tooltip: l10n.soundpadMusicState,
              onTap: () => notifier.selectState(stateName),
            );
          }
          return ChoiceChip(
            label: Text(
              label,
              style: TextStyle(fontSize: 12, color: palette.tabActiveText),
            ),
            tooltip: l10n.soundpadMusicState,
            selected: isActive,
            selectedColor: palette.featureCardAccent,
            backgroundColor: palette.tabBg,
            side: BorderSide(
                color: isActive
                    ? palette.featureCardAccent
                    : palette.sidebarDivider),
            onSelected: (_) => notifier.selectState(stateName),
          );
        }).toList(),
      ),
    );
  }
}

class _ThemeSelector extends StatelessWidget {
  final Map<String, SoundpadTheme> themes;
  final String? activeThemeId;
  final DmToolColors palette;
  final L10n l10n;
  final ValueChanged<String?> onSelect;

  const _ThemeSelector({
    required this.themes,
    required this.activeThemeId,
    required this.palette,
    required this.l10n,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    // Açılır menü yerine dokununca çalan düğmeler.
    if (palette.isStyled && themes.length <= 24) {
      if (themes.isEmpty) return const SizedBox.shrink();
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final e in themes.entries)
            ChoicePill(
              e.value.name,
              icon: e.key == activeThemeId
                  ? Icons.graphic_eq
                  : Icons.play_arrow,
              on: e.key == activeThemeId,
              onTap: () => onSelect(e.key == activeThemeId ? null : e.key),
            ),
        ],
      );
    }
    return DropdownButtonFormField<String?>(
      initialValue: activeThemeId,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: l10n.soundpadSelectTheme,
        labelStyle: TextStyle(fontSize: 13, color: palette.tabText),
        isDense: true,
        // Outlined with a floating label: a fill would show only half of it.
        filled: false,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        border: OutlineInputBorder(borderRadius: palette.br),
        enabledBorder: OutlineInputBorder(
          borderRadius: palette.br,
          borderSide: BorderSide(color: palette.sidebarDivider),
        ),
      ),
      dropdownColor: palette.canvasBg,
      style: TextStyle(fontFamily: palette.bodyFont, fontSize: 13, color: palette.tabActiveText),
      items: [
        DropdownMenuItem<String?>(
          value: null,
          child: Text('-- ${l10n.soundpadSelectTheme} --',
              style: TextStyle(color: palette.tabText)),
        ),
        ...themes.entries.map((e) => DropdownMenuItem<String?>(
              value: e.key,
              child: Text(e.value.name),
            )),
      ],
      onChanged: onSelect,
    );
  }
}

class _IntensitySlider extends StatelessWidget {
  final int level;
  final int max;
  final DmToolColors palette;
  final L10n l10n;
  final ValueChanged<int> onChanged;

  const _IntensitySlider({
    required this.level,
    required this.max,
    required this.palette,
    required this.l10n,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final labels = [
      l10n.soundpadIntensityBase,
      l10n.soundpadIntensityLow,
      l10n.soundpadIntensityMedium,
      l10n.soundpadIntensityHigh,
    ];
    final style = TextStyle(fontSize: 11, color: palette.tabText);

    return Row(
      children: [
        Text(l10n.soundpadIntensity, style: style),
        Expanded(
          child: Slider(
            value: level.toDouble(),
            max: max.toDouble(),
            divisions: max,
            onChanged: (v) => onChanged(v.round()),
          ),
        ),
        Text(labels[level], style: style),
      ],
    );
  }
}

// =============================================================================
// SFX Section
// =============================================================================

class _SfxSection extends ConsumerWidget {
  final DmToolColors palette;
  const _SfxSection({required this.palette});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(soundpadStateProvider.notifier);
    final libraryAsync = ref.watch(soundpadMergedLibraryProvider);

    return libraryAsync.when(
      data: (library) {
        if (library.sfx.isEmpty) {
          return Padding(
            padding: palette.isStyled
              ? const EdgeInsets.fromLTRB(16, 0, 16, 0)
              : const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () =>
                    SoundpadLibraryScreen.open(context, WorldSoundKind.sfx),
                icon: const Icon(Icons.add, size: 16),
                label: Text(L10n.of(context)!.soundpadAddSfx),
              ),
            ),
          );
        }
        return Padding(
          padding: palette.isStyled
              ? const EdgeInsets.fromLTRB(16, 0, 16, 0)
              : const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final sfx in library.sfx)
                _SfxButton(
                  sfx: sfx,
                  palette: palette,
                  onTap: () => notifier.playSfx(sfx.id),
                ),
            ],
          ),
        );
      },
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(12),
        child: Text(L10n.of(context)!.hubErrorGeneric('$e')),
      ),
    );
  }
}

class _SfxButton extends StatelessWidget {
  final SfxEntry sfx;
  final DmToolColors palette;
  final VoidCallback onTap;

  const _SfxButton(
      {required this.sfx, required this.palette, required this.onTap});

  @override
  Widget build(BuildContext context) {
    if (palette.isStyled) {
      return ChoicePill(sfx.name, icon: Icons.bolt, onTap: onTap);
    }
    return Material(
      color: palette.tabBg,
      borderRadius: palette.cbr,
      child: InkWell(
        borderRadius: palette.cbr,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          decoration: BoxDecoration(
            borderRadius: palette.cbr,
            border: Border.all(color: palette.sidebarDivider),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.bolt, size: 14, color: palette.featureCardAccent),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  sfx.name,
                  style:
                      TextStyle(fontSize: 12, color: palette.tabActiveText),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// Ambience Section
// =============================================================================

class _AmbienceSection extends ConsumerWidget {
  final DmToolColors palette;
  const _AmbienceSection({required this.palette});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ambienceSlots =
        ref.watch(soundpadStateProvider.select((s) => s.ambienceSlots));
    final notifier = ref.read(soundpadStateProvider.notifier);
    final libraryAsync = ref.watch(soundpadMergedLibraryProvider);

    return libraryAsync.when(
      data: (library) {
        final filled = <MapEntry<int, AmbienceSlotState>>[];
        for (var i = 0; i < ambienceSlots.length; i++) {
          if (ambienceSlots[i].ambienceId != null) {
            filled.add(MapEntry(i, ambienceSlots[i]));
          }
        }
        final canAdd = filled.length < SoundpadEngine.ambienceSlotCount;

        return Padding(
          padding: palette.isStyled
              ? const EdgeInsets.fromLTRB(16, 0, 16, 0)
              : const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...filled.map((entry) {
                final idx = entry.key;
                final slot = entry.value;
                final ambience = library.ambience.firstWhere(
                  (a) => a.id == slot.ambienceId,
                  orElse: () => AmbienceEntry(
                      id: slot.ambienceId!,
                      name: slot.ambienceId!,
                      files: const []),
                );
                return _AmbienceCompactRow(
                  key: ValueKey('amb-$idx-${slot.ambienceId}'),
                  name: ambience.name,
                  volume: slot.volume,
                  palette: palette,
                  onVolumeChanged: (v) => notifier.setAmbienceVolume(idx, v),
                  onClear: () => notifier.setAmbienceSlot(idx, null),
                );
              }),
              if (library.ambience.isEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => SoundpadLibraryScreen.open(
                        context, WorldSoundKind.ambience),
                    icon: const Icon(Icons.add, size: 16),
                    label: Text(L10n.of(context)!.soundpadAddAmbience),
                  ),
                )
              else if (canAdd) ...[
                _AddAmbienceButton(
                  ambienceList: library.ambience,
                  usedIds: filled
                      .map((e) => e.value.ambienceId!)
                      .toSet(),
                  palette: palette,
                  onPick: (pickedId) {
                    final emptyIdx = ambienceSlots
                        .indexWhere((s) => s.ambienceId == null);
                    if (emptyIdx >= 0) {
                      notifier.setAmbienceSlot(emptyIdx, pickedId);
                    }
                  },
                ),
              ],
            ],
          ),
        );
      },
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(12),
        child: Text(L10n.of(context)!.hubErrorGeneric('$e')),
      ),
    );
  }
}

class _AmbienceCompactRow extends StatelessWidget {
  final String name;
  final double volume;
  final DmToolColors palette;
  final ValueChanged<double> onVolumeChanged;
  final VoidCallback onClear;

  const _AmbienceCompactRow({
    super.key,
    required this.name,
    required this.volume,
    required this.palette,
    required this.onVolumeChanged,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    if (palette.isStyled) {
      return Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(14, 6, 2, 6),
        decoration: palette.panelDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.graphic_eq, size: 18, color: palette.accentInk),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: palette.uiFont,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: palette.tabActiveText,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  color: palette.tabText,
                  onPressed: onClear,
                  tooltip: L10n.of(context)!.btnRemove,
                ),
              ],
            ),
            Slider(value: volume, onChanged: onVolumeChanged),
          ],
        ),
      );
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: palette.tabBg,
        borderRadius: palette.cbr,
        border: Border.all(color: palette.sidebarDivider),
      ),
      child: Row(
        children: [
          Icon(Icons.graphic_eq, size: 14, color: palette.tabText),
          const SizedBox(width: 6),
          SizedBox(
            width: 78,
            child: Text(
              name,
              style: TextStyle(fontSize: 12, color: palette.tabActiveText),
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2,
                thumbShape:
                    const RoundSliderThumbShape(enabledThumbRadius: 6),
              ),
              child: Slider(
                value: volume,
                onChanged: onVolumeChanged,
              ),
            ),
          ),
          SizedBox(
            width: 32,
            child: Text(
              '${(volume * 100).round()}%',
              style: TextStyle(fontSize: 10, color: palette.tabText),
              textAlign: TextAlign.end,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 16),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            visualDensity: VisualDensity.compact,
            color: palette.tabText,
            onPressed: onClear,
            tooltip: L10n.of(context)!.btnRemove,
          ),
        ],
      ),
    );
  }
}

class _AddAmbienceButton extends StatelessWidget {
  final List<AmbienceEntry> ambienceList;
  final Set<String> usedIds;
  final DmToolColors palette;
  final ValueChanged<String> onPick;

  const _AddAmbienceButton({
    required this.ambienceList,
    required this.usedIds,
    required this.palette,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    final available =
        ambienceList.where((a) => !usedIds.contains(a.id)).toList();
    final enabled = available.isNotEmpty;

    return SizedBox(
      width: double.infinity,
      child: PopupMenuButton<String>(
        enabled: enabled,
        tooltip: L10n.of(context)!.soundpadPickAmbience,
        color: palette.canvasBg,
        position: PopupMenuPosition.under,
        itemBuilder: (context) => available
            .map((a) => PopupMenuItem<String>(
                  value: a.id,
                  child: Text(
                    a.name,
                    style: TextStyle(
                        fontSize: 13, color: palette.tabActiveText),
                  ),
                ))
            .toList(),
        onSelected: onPick,
        child: palette.isStyled
            ? IgnorePointer(
                child: StyledSoftButton(
                  icon: Icons.add,
                  label: L10n.of(context)!.soundpadPickAmbience,
                  height: 46,
                  onTap: enabled ? () {} : null,
                ),
              )
            : Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: palette.tabBg,
            borderRadius: palette.cbr,
            border: Border.all(color: palette.sidebarDivider),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  L10n.of(context)!.soundpadPickAmbience,
                  style: TextStyle(
                    fontSize: 12,
                    color: enabled
                        ? palette.tabActiveText
                        : palette.tabText.withValues(alpha: 0.4),
                  ),
                ),
              ),
              Icon(Icons.arrow_drop_down,
                  size: 18,
                  color: enabled
                      ? palette.tabActiveText
                      : palette.tabText.withValues(alpha: 0.4)),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// Global Controls
// =============================================================================

class _GlobalControls extends ConsumerWidget {
  final DmToolColors palette;
  const _GlobalControls({required this.palette});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final notifier = ref.read(soundpadStateProvider.notifier);
    final volume = ref.watch(uiStateProvider.select((s) => s.volume));

    // Mobile/tablet show this as a tab whose bottom-right corner holds the
    // dice button: a taller row with a lane kept free for it.
    // Kitap ve Vitrin'de zar gezinme çubuğundadır.
    final lane = palette.isGallery && styledWide(context)
        ? 84.0
        : palette.isStyled
        ? 12.0
        : kDiceFabLane;
    final tab = getScreenType(context) != ScreenType.desktop;
    final state = ref.watch(soundpadStateProvider);
    final library = ref.watch(soundpadMergedLibraryProvider).valueOrNull;
    final theme = ref
        .watch(soundpadMergedThemesProvider)
        .valueOrNull?[state.activeThemeId];
    final ambienceIds = {
      for (final slot in state.ambienceSlots)
        if (slot.ambienceId != null) slot.ambienceId!,
    };
    final playing = [
      if (theme != null) theme.name,
      for (final a in library?.ambience ?? const <AmbienceEntry>[])
        if (ambienceIds.contains(a.id)) a.name,
    ];
    final controls = Container(
      height: tab ? kDiceFabRowHeight : null,
      padding: tab ? EdgeInsets.only(left: 12, right: lane) : EdgeInsets.fromLTRB(10, 10, palette.isStyled ? lane : 10, 10),
      decoration: BoxDecoration(
        color: palette.tabBg,
        border: Border(top: BorderSide(color: palette.sidebarDivider)),
      ),
      child: Row(
        children: [
          Icon(Icons.volume_down, size: tab ? 22 : 16, color: palette.tabText),
          Expanded(
            child: Slider(
              value: volume,
              onChanged: (v) => ref
                  .read(uiStateProvider.notifier)
                  .update((s) => s.copyWith(volume: v)),
            ),
          ),
          SizedBox(
            width: tab ? 40 : 32,
            child: Text(
              '${(volume * 100).round()}%',
              style: TextStyle(fontSize: tab ? 13 : 10, color: palette.tabText),
            ),
          ),
          IconButton(
            tooltip: l10n.soundpadStopAll,
            visualDensity: tab ? null : VisualDensity.compact,
            onPressed: notifier.stopAll,
            icon: Icon(Icons.stop, size: tab ? 26 : 20),
          ),
        ],
      ),
    );
    if (playing.isEmpty) return controls;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
          decoration: BoxDecoration(
            color: palette.featureCardBg,
            border: Border(top: BorderSide(color: palette.sidebarDivider)),
          ),
          child: Row(
            children: [
              Icon(Icons.graphic_eq, size: 16, color: palette.successBtnBg),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  playing.join(' · '),
                  style:
                      TextStyle(fontSize: 12, color: palette.tabActiveText),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        controls,
      ],
    );
  }
}
