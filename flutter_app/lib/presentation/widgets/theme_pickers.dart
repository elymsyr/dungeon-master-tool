import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/providers/theme_provider.dart';
import '../../application/providers/ui_state_provider.dart';
import '../l10n/app_localizations.dart';
import '../theme/dm_tool_colors.dart';
import '../theme/palettes.dart';

/// The three independent appearance choices: style, colours, corners.
class ThemePickers extends ConsumerWidget {
  const ThemePickers({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final l10n = L10n.of(context)!;
    final colors = ref.watch(themeProvider);
    final layout = ref.watch(layoutStyleProvider);
    final corner = ref.watch(cornerStyleProvider);
    final ui = ref.read(uiStateProvider.notifier);

    Widget title(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.bold,
          color: palette.tabActiveText,
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        title(l10n.lblLayoutStyle),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final style in LayoutStyle.values) ...[
              if (style.index > 0) const SizedBox(width: 8),
              Expanded(
                child: _Choice(
                  key: ValueKey('layout-${style.name}'),
                  label: switch (style) {
                    LayoutStyle.klasik => l10n.layoutKlasik,
                    LayoutStyle.kitap => l10n.layoutKitap,
                    LayoutStyle.vitrin => l10n.layoutVitrin,
                  },
                  selected: style == layout,
                  onTap: () =>
                      ui.update((s) => s.copyWith(layoutStyle: style.name)),
                  child: _StylePreview(
                    theme: buildThemeData(
                      colors,
                      layout: style,
                      corner: corner,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 24),
        title(l10n.lblPalette),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final name in themeNames)
              SizedBox(
                width: 96,
                child: _Choice(
                  key: ValueKey('palette-$name'),
                  label: _paletteName(l10n, name),
                  selected: name == colors,
                  onTap: () => ref.read(themeProvider.notifier).setTheme(name),
                  child: _Swatch(themePalettes[name]!),
                ),
              ),
          ],
        ),
        const SizedBox(height: 24),
        title(l10n.lblCorners),
        SegmentedButton<CornerStyle>(
          showSelectedIcon: false,
          segments: [
            for (final c in CornerStyle.values)
              ButtonSegment(
                value: c,
                label: Text(switch (c) {
                  CornerStyle.none => l10n.cornerNone,
                  CornerStyle.small => l10n.cornerSmall,
                  CornerStyle.large => l10n.cornerLarge,
                }),
              ),
          ],
          selected: {corner},
          onSelectionChanged: (v) =>
              ui.update((s) => s.copyWith(cornerStyle: v.first.name)),
        ),
      ],
    );
  }

  static String _paletteName(L10n l10n, String id) => switch (id) {
    'obsidian' => l10n.paletteObsidian,
    'turquoise' => l10n.paletteTurquoise,
    'night' => l10n.paletteNight,
    'parchment' => l10n.paletteParchment,
    'moss' => l10n.paletteMoss,
    'indigo' => l10n.paletteIndigo,
    _ => l10n.paletteDark,
  };
}

class _Choice extends StatelessWidget {
  const _Choice({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.child,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        borderRadius: palette.cbr,
        onTap: onTap,
        child: Column(
          children: [
            Container(
              foregroundDecoration: BoxDecoration(
                borderRadius: palette.cbr,
                border: Border.all(
                  color: selected
                      ? palette.featureCardAccent
                      : palette.sidebarDivider,
                  width: selected ? 2 : 1,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(borderRadius: palette.cbr),
              child: child,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: selected ? palette.tabActiveText : palette.tabText,
                fontWeight: selected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A heading, a list row and a button, drawn in that style's own theme.
class _StylePreview extends StatelessWidget {
  const _StylePreview({required this.theme});
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final p = theme.extension<DmToolColors>()!;
    return Theme(
      data: theme,
      child: Container(
        height: 112,
        color: p.canvasBg,
        padding: const EdgeInsets.all(8),
        child: ExcludeSemantics(
          child: IgnorePointer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Aa',
                  style: TextStyle(
                    fontFamily: p.fontFamily,
                    fontSize: 20,
                    height: 1,
                    fontWeight: FontWeight.bold,
                    color: p.srdHeadingRed,
                  ),
                ),
                Container(height: 26, decoration: p.rowDecoration()),
                SizedBox(
                  height: 28,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: FilledButton(
                      onPressed: () {},
                      child: const Text('OK'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch(this.p);
  final DmToolColors p;

  @override
  Widget build(BuildContext context) => Container(
    height: 44,
    color: p.canvasBg,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final c in [p.featureCardAccent, p.srdHeadingRed, p.tabActiveText])
          Container(
            width: 12,
            height: 12,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(
              color: c,
              borderRadius: BorderRadius.circular(p.chipBorderRadius),
            ),
          ),
      ],
    ),
  );
}
