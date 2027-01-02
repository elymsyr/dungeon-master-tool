import 'dart:math';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/providers/theme_provider.dart';
import '../../application/providers/ui_state_provider.dart';
import '../l10n/app_localizations.dart';
import '../theme/dm_tool_colors.dart';
import '../theme/palettes.dart';
import 'perf/spread_column.dart';
import 'styled/kit.dart';

/// The three independent appearance choices: style, colours, corners. Any one
/// goes with any other, so each choice is drawn with the other two as set.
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
    DmToolColors drawn({String? c, LayoutStyle? l, CornerStyle? r}) =>
        styledPalette(c ?? colors, l ?? layout, r ?? corner);

    Widget title(String text, [Widget? trailing]) => palette.isStyled
        ? StyledSection(text, trailing: trailing)
        : Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: palette.tabActiveText,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
          );

    return LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth >= 560 ? 8 : 4;
        // Row by row: the samples are set in seven typefaces, and the first use of
        // one takes a while.
        return SpreadColumn(
          first: 2,
          children: [
            title(l10n.lblLayoutStyle),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final style in LayoutStyle.values) ...[
                  if (style.index > 0) const SizedBox(width: 10),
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
                      child: _MiniScreen(drawn(l: style)),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 26),
            title(
              l10n.lblPalette,
              TextButton.icon(
                key: const ValueKey('palette-shuffle'),
                onPressed: () => _shuffle(ref, colors),
                icon: const Icon(Icons.casino_outlined, size: 18),
                label: Text(l10n.themeShuffle),
                style: TextButton.styleFrom(foregroundColor: palette.accentInk),
              ),
            ),
            for (final dark in [true, false]) ...[
              Padding(
                padding: EdgeInsets.only(top: dark ? 0 : 16, bottom: 8),
                child: StyledCaption(
                  dark ? l10n.palettesDark : l10n.palettesLight,
                  strong: true,
                ),
              ),
              for (final (i, row) in [
                for (final name in themeNames)
                  if (themePalettes[name]!.isDarkPage == dark) name,
              ].slices(columns).indexed)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [
                      for (final name in row)
                        Expanded(
                          child: _Choice(
                            key: ValueKey('palette-$name'),
                            label: _paletteName(l10n, name),
                            selected: name == colors,
                            onTap: () =>
                                ref.read(themeProvider.notifier).setTheme(name),
                            child: _Swatch(drawn(c: name)),
                          ),
                        ),
                      for (var i = row.length; i < columns; i++) const Spacer(),
                    ],
                  ),
                ),
            ],
            const SizedBox(height: 26),
            title(l10n.lblCorners),
            Row(
              children: [
                for (final c in CornerStyle.values) ...[
                  if (c.index > 0) const SizedBox(width: 10),
                  Expanded(
                    child: _Choice(
                      key: ValueKey('corner-${c.name}'),
                      label: switch (c) {
                        CornerStyle.none => l10n.cornerNone,
                        CornerStyle.small => l10n.cornerSmall,
                        CornerStyle.large => l10n.cornerLarge,
                      },
                      selected: c == corner,
                      onTap: () =>
                          ui.update((s) => s.copyWith(cornerStyle: c.name)),
                      child: _CornerPreview(drawn(r: c)),
                    ),
                  ),
                ],
              ],
            ),
          ],
        );
      },
    );
  }

  static String _paletteName(L10n l10n, String id) => switch (id) {
    'obsidian' => l10n.paletteObsidian,
    'turquoise' => l10n.paletteTurquoise,
    'night' => l10n.paletteNight,
    'parchment' => l10n.paletteParchment,
    'moss' => l10n.paletteMoss,
    'indigo' => l10n.paletteIndigo,
    'light' => l10n.paletteLight,
    'ocean' => l10n.paletteOcean,
    'emerald' => l10n.paletteEmerald,
    'midnight' => l10n.paletteMidnight,
    'soft' => l10n.paletteSoft,
    'baldur' => l10n.paletteBaldur,
    'grim' => l10n.paletteGrim,
    'frost' => l10n.paletteFrost,
    'amethyst' => l10n.paletteAmethyst,
    'sunset' => l10n.paletteSunset,
    'nord' => l10n.paletteNord,
    'rose' => l10n.paletteRose,
    'terminal' => l10n.paletteTerminal,
    'terra' => l10n.paletteTerra,
    'jade' => l10n.paletteJade,
    'mono' => l10n.paletteMono,
    'carmine' => l10n.paletteCarmine,
    _ => l10n.paletteDark,
  };

  /// The goblin picks: all three at once.
  static void _shuffle(WidgetRef ref, String colors) {
    final r = Random();
    final names = [...themeNames]..remove(colors);
    ref.read(themeProvider.notifier).setTheme(names[r.nextInt(names.length)]);
    ref
        .read(uiStateProvider.notifier)
        .update(
          (s) => s.copyWith(
            layoutStyle:
                LayoutStyle.values[r.nextInt(LayoutStyle.values.length)].name,
            cornerStyle:
                CornerStyle.values[r.nextInt(CornerStyle.values.length)].name,
          ),
        );
  }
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
                fontFamily: palette.isStyled ? palette.uiFont : null,
                fontSize: palette.isBook ? 14 : 12,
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

/// A phone screen in miniature, drawn the way that style lays a page out.
class _MiniScreen extends StatelessWidget {
  const _MiniScreen(this.p);
  final DmToolColors p;

  Widget _bar(double w, Color c, {double h = 4}) => Container(
    width: w,
    height: h,
    decoration: BoxDecoration(
      color: c,
      borderRadius: BorderRadius.circular(h / 2),
    ),
  );

  Widget _heading(double size) => Text(
    'Aa',
    style: TextStyle(
      fontFamily: p.headingFont,
      fontSize: size,
      height: 1,
      fontWeight: FontWeight.bold,
      color: p.isGallery ? p.tabActiveText : p.headInk,
    ),
  );

  LinearGradient get _art => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color.lerp(p.featureCardAccent, p.canvasBg, 0.25)!,
      Color.lerp(p.srdHeadingRed, p.canvasBg, 0.55)!,
    ],
  );

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      height: 168,
      color: p.canvasBg,
      child: switch (p.layout) {
        LayoutStyle.klasik => _klasik(),
        LayoutStyle.kitap => _kitap(),
        LayoutStyle.vitrin => _vitrin(),
      },
    ),
  );

  Widget _klasik() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        height: 20,
        color: p.tabBg,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: _bar(34, p.tabActiveText),
      ),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _heading(17),
              const SizedBox(height: 7),
              for (var i = 0; i < 3; i++)
                Container(
                  height: 24,
                  margin: const EdgeInsets.only(bottom: 5),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  alignment: Alignment.centerLeft,
                  decoration: p.rowDecoration(selected: i == 0),
                  child: _bar(30.0 - i * 5, p.sidebarLabelSecondary),
                ),
            ],
          ),
        ),
      ),
      Container(
        height: 20,
        color: p.tabBg,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (var i = 0; i < 4; i++)
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: i == 0 ? p.featureCardAccent : p.sidebarDivider,
                  borderRadius: p.r(2),
                ),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _kitap() {
    final seal = p.readable(p.srdHeadingRed, on: p.bindingBg, ratio: 2.2);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(9, 12, 9, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _heading(30),
                const SizedBox(height: 7),
                Container(height: 2, color: p.headInk),
                for (var i = 0; i < 3; i++)
                  Container(
                    height: 23,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: p.sidebarDivider),
                      ),
                    ),
                    child: Row(
                      children: [
                        _bar(32.0 - i * 6, p.tabActiveText, h: 3),
                        const Spacer(),
                        _bar(8, p.sidebarLabelSecondary, h: 3),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        Container(
          height: 26,
          color: p.bindingBg,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              Align(
                alignment: Alignment.topCenter,
                child: Container(width: 8, height: 12, color: seal),
              ),
              const SizedBox(width: 9),
              _bar(12, p.onBinding.withValues(alpha: 0.6), h: 3),
              const SizedBox(width: 7),
              _bar(12, p.onBinding.withValues(alpha: 0.6), h: 3),
              const Spacer(),
              Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: seal,
                  shape: p.corner == CornerStyle.none
                      ? BoxShape.rectangle
                      : BoxShape.circle,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _vitrin() => Stack(
    children: [
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        height: 84,
        child: DecoratedBox(
          decoration: BoxDecoration(gradient: _art),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0.35, 1],
                colors: [p.canvasBg.withValues(alpha: 0), p.canvasBg],
              ),
            ),
          ),
        ),
      ),
      Positioned(left: 9, top: 56, child: _heading(22)),
      Positioned(
        left: 8,
        right: 8,
        top: 88,
        child: Row(
          children: [
            for (var i = 0; i < 2; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: Container(
                  height: 42,
                  decoration: BoxDecoration(
                    color: p.featureCardBg,
                    borderRadius: p.r(7),
                  ),
                  padding: const EdgeInsets.all(7),
                  alignment: Alignment.bottomLeft,
                  child: _bar(18, p.sidebarLabelSecondary, h: 3),
                ),
              ),
            ],
          ],
        ),
      ),
      Positioned(
        left: 7,
        right: 7,
        bottom: 7,
        child: Row(
          children: [
            Expanded(
              child: Container(
                height: 20,
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                    p.tabActiveText.withValues(alpha: 0.1),
                    p.featureCardBg,
                  ),
                  borderRadius: p.r(10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (var i = 0; i < 3; i++)
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: i == 0 ? p.accentInk : p.sidebarLabelSecondary,
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 5),
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: p.tabActiveText,
                borderRadius: p.corner == CornerStyle.none
                    ? null
                    : BorderRadius.circular(10),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

/// The page, a panel on it, and the three inks of a palette.
class _Swatch extends StatelessWidget {
  const _Swatch(this.p);
  final DmToolColors p;

  @override
  Widget build(BuildContext context) => Container(
    height: 62,
    color: p.canvasBg,
    padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
    child: ExcludeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Aa',
            style: TextStyle(
              fontFamily: p.headingFont,
              fontSize: 20,
              height: 1,
              fontWeight: FontWeight.bold,
              color: p.tabActiveText,
            ),
          ),
          Row(
            children: [
              for (final c in [p.accentInk, p.headInk, p.featureCardBg])
                Expanded(
                  child: Container(
                    height: 10,
                    margin: const EdgeInsets.only(right: 3),
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: p.r(3),
                      border: c == p.featureCardBg
                          ? Border.all(color: p.sidebarDivider)
                          : null,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// One corner of a box, large enough to see the curve.
class _CornerPreview extends StatelessWidget {
  const _CornerPreview(this.p);
  final DmToolColors p;

  @override
  Widget build(BuildContext context) => Container(
    height: 62,
    color: p.canvasBg,
    child: ClipRect(
      child: Stack(
        children: [
          Positioned(
            left: 18,
            top: 16,
            right: -30,
            bottom: -30,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: p.featureCardBg,
                borderRadius: p.r(14),
                border: Border.all(color: p.accentInk, width: 2),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
