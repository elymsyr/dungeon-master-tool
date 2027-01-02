import 'package:flutter/material.dart';

import 'dm_tool_colors.dart';

part 'palettes_classic.dart';

/// Python ThemeManager.DEFAULT_PALETTE birebir karşılığı.
const _dark = DmToolColors(
  canvasBg: Color(0xFF181818),
  gridColor: Color(0xFF2B2B2B),
  nodeBgNote: Color(0xFFFFF9C4),
  nodeBgEntity: Color(0xFF2B2B2B),
  nodeText: Color(0xFF212121),
  lineColor: Color(0xFF787878),
  lineSelected: Color(0xFF42A5F5),
  htmlText: Color(0xFFE0E0E0),
  htmlLink: Color(0xFF42A5F5),
  htmlHeader: Color(0xFFFFB74D),
  htmlCodeBg: Color(0x4D808080),
  uiFloatingBg: Color(0xE6282828),
  uiFloatingBorder: Color(0xFF555555),
  uiFloatingText: Color(0xFFEEEEEE),
  uiFloatingHoverBg: Color(0xFF42A5F5),
  uiFloatingHoverText: Color(0xFFFFFFFF),
  uiAutosaveTextSaved: Color(0xFF81C784),
  uiAutosaveTextEditing: Color(0xFFFFB74D),
  tokenBorderPlayer: Color(0xFF4CAF50),
  tokenBorderHostile: Color(0xFFEF5350),
  tokenBorderFriendly: Color(0xFF42A5F5),
  tokenBorderNeutral: Color(0xFFBDBDBD),
  tokenBorderActive: Color(0xFFFFB74D),
  hpBarHigh: Color(0xFF2E7D32),
  hpBarMed: Color(0xFFFBC02D),
  hpBarLow: Color(0xFFC62828),
  hpWidgetBg: Color(0x4D000000),
  hpBtnDecreaseBg: Color(0xFFC62828),
  hpBtnIncreaseBg: Color(0xFF2E7D32),
  conditionDefaultBg: Color(0xFF5C6BC0),
  conditionText: Color(0xFFFFFFFF),
  fogTempPath: Color(0xFFFFFF00),
  pinNpc: Color(0xFFFF9800),
  pinMonster: Color(0xFFD32F2F),
  pinLocation: Color(0xFF2E7D32),
  pinPlayer: Color(0xFF4CAF50),
  pinDefault: Color(0xFF007ACC),
  dmNoteBorder: Color(0xFFD32F2F),
  dmNoteTitle: Color(0xFFE57373),
  sidebarLabelSecondary: Color(0xFFB8B8B8),
  sidebarDivider: Color(0xFF444444),
  sidebarFilterBg: Color(0xFF3A3A3A),
  tabBg: Color(0xFF2D2D2D),
  tabActiveBg: Color(0xFF1E1E1E),
  tabHoverBg: Color(0xFF3E3E3E),
  tabText: Color(0xFFD0D0D0),
  tabActiveText: Color(0xFFFFFFFF),
  tabIndicator: Color(0xFF007ACC),
  dangerBtnBg: Color(0xFFD32F2F),
  successBtnBg: Color(0xFF388E3C),
  uiPopupBg: Color(0xFF252526),
  uiPopupBorder: Color(0xFF444444),
  uiPopupText: Color(0xFFCCCCCC),
  uiPopupSelected: Color(0xFF094771),
  featureCardBg: Color(0xFF1E1E1E), // dark.qss: #1e1e1e
  featureCardBorder: Color(0xFF3E3E3E), // dark.qss: #3e3e3e
  featureCardAccent: Color(0xFF42A5F5), // dark.qss: #42a5f5
  // Dark theme: cool slate parchment + steel-blue accent (no red).
  srdParchment: Color(0xFF1F1F1F),
  srdInk: Color(0xFFE0E0E0),
  srdHeadingRed: Color(0xFF42A5F5),
  srdRule: Color(0xFF42A5F5),
  srdSubtitle: Color(0xFF9AA0A6),
  mapBg: Color(0xFF000000),
);

final _parchment =
    _dark.copyWith(
            borderRadius: 2,
            cardBorderRadius: 2,
            chipBorderRadius: 3,
            useSerif: true,
            primaryBtnBg: const Color(0xFF5D4037),
            primaryBtnText: const Color(0xFFFDFBF7),
            actionBtnBg: const Color(0xFFFF8F00),
            actionBtnText: const Color(0xFF000000),
            buttonDefaultBg: const Color(0xFFF2E5CB),
            buttonDefaultText: const Color(0xFF3E2723),
            buttonHoverBg: const Color(0xFFE5DACE),
            buttonPressBg: const Color(0xFFD7CCC8),
            featureCardBg: const Color(0xFFFDF5E3),
            featureCardBorder: const Color(0xFF8D6E63),
            featureCardAccent: const Color(0xFF5D4037),
            // Parchment theme: aged paper + warm brown heading (no red).
            srdParchment: const Color(0xFFF5EBD0),
            srdInk: const Color(0xFF2B1B14),
            srdHeadingRed: const Color(0xFF5D4037),
            srdRule: const Color(0xFF8D6E63),
            srdSubtitle: const Color(0xFF8D6E63),
            canvasBg: const Color(0xFFF5EBD0),
            gridColor: const Color(0x263E2723),
            nodeBgNote: const Color(0xFFFDFBF7),
            nodeBgEntity: const Color(0xFFFDF5E3),
            nodeText: const Color(0xFF3E2723),
            lineColor: const Color(0xFF6D4C41),
            lineSelected: const Color(0xFF3E2723),
            htmlText: const Color(0xFF2B1B14),
            htmlLink: const Color(0xFF1565C0),
            htmlHeader: const Color(0xFF3E2723),
            uiFloatingBg: const Color(0xE6FDF5E3),
            uiFloatingBorder: const Color(0xFF6D4C41),
            uiFloatingText: const Color(0xFF2B1B14),
            uiFloatingHoverBg: const Color(0xFF6D4C41),
            dmNoteBorder: const Color(0xFF6D4C41),
            dmNoteTitle: const Color(0xFF3E2723),
            tabBg: const Color(0xFFE5DACE),
            tabActiveBg: const Color(0xFFFDF5E3),
            tabHoverBg: const Color(0xFFD7CCC8),
            tabText: const Color(0xFF3E2723),
            tabActiveText: const Color(0xFF2B1B14),
            tabIndicator: const Color(0xFF3E2723),
            sidebarLabelSecondary: const Color(0xFF3E2723),
            sidebarDivider: const Color(0xFF8D6E63),
            sidebarFilterBg: const Color(0xFFE5DACE),
            uiPopupBg: const Color(0xFFFDFBF7),
            uiPopupBorder: const Color(0xFF8D6E63),
            uiPopupText: const Color(0xFF2B1B14),
            uiPopupSelected: const Color(0xFFE5DACE),
          )
          as DmToolColors;

final _obsidian =
    _dark.copyWith(
            borderRadius: 0,
            cardBorderRadius: 0,
            chipBorderRadius: 0,
            primaryBtnBg: const Color(0xFF6B0F18),
            primaryBtnText: const Color(0xFFFFFFFF),
            actionBtnBg: const Color(0xFFA8121C),
            actionBtnText: const Color(0xFFFFFFFF),
            buttonDefaultBg: const Color(0xFF1A1A1A),
            buttonDefaultText: const Color(0xFFE6E6E6),
            buttonHoverBg: const Color(0xFF262626),
            buttonPressBg: const Color(0xFF0E0E0E),
            featureCardBg: const Color(0xFF141414),
            featureCardBorder: const Color(0xFF000000),
            featureCardAccent: const Color(0xFFB0151C),
            tabIndicator: const Color(0xFFB0151C),
            canvasBg: const Color(0xFF080808),
            gridColor: const Color(0xFF1F1F1F),
            nodeBgNote: const Color(0xFFD7CCC8),
            nodeBgEntity: const Color(0xFF101010),
            nodeText: const Color(0xFF3E2723),
            lineColor: const Color(0xFF3A3A3A),
            lineSelected: const Color(0xFFB0151C),
            htmlText: const Color(0xFFD7D7D7),
            htmlLink: const Color(0xFFC8202A),
            htmlHeader: const Color(0xFF7A0E16),
            uiFloatingBg: const Color(0xFF161616),
            uiFloatingHoverBg: const Color(0xFFA8121C),
            // Obsidian: volcanic glass — near-black slate, crimson edge, sans-serif.
            srdParchment: const Color(0xFF0B0B0B),
            srdInk: const Color(0xFFD7D7D7),
            srdHeadingRed: const Color(0xFFC8202A),
            srdRule: const Color(0xFFA8121C),
            srdSubtitle: const Color(0xFF8C8C8C),
            cardHeadingUppercase: true,
          )
          as DmToolColors;

/// The colours a palette is made of; everything else is derived from these.
class _Seed {
  const _Seed({
    required this.dark,
    required this.bg,
    required this.panel,
    required this.chip,
    required this.ink,
    required this.mute,
    required this.line,
    required this.accent,
    required this.head,
    required this.primary,
  });
  final bool dark;
  final Color bg, panel, chip, ink, mute, line, accent, head, primary;
}

const _seeds = <String, _Seed>{
  'moss': _Seed(dark: false, bg: Color(0xFFE9ECE6), panel: Color(0xFFF6F8F4),
      chip: Color(0xFFDDE3D9), ink: Color(0xFF17211D), mute: Color(0xFF55645C),
      line: Color(0xFFAFBBB1), accent: Color(0xFF2E5E46), head: Color(0xFF8E1B1B),
      primary: Color(0xFF2E5E46)),
  'turquoise': _Seed(dark: true, bg: Color(0xFF0B0B0D), panel: Color(0xFF17171A),
      chip: Color(0xFF232328), ink: Color(0xFFF4F4F6), mute: Color(0xFFA3A3AD),
      line: Color(0xFF33333B), accent: Color(0xFF4FD6C4), head: Color(0xFF6FE0D0),
      primary: Color(0xFF0E7C70)),
  'night': _Seed(dark: true, bg: Color(0xFF14171F), panel: Color(0xFF1E2330),
      chip: Color(0xFF272E3E), ink: Color(0xFFE8E4D8), mute: Color(0xFFA2A9B8),
      line: Color(0xFF39404F), accent: Color(0xFF8FB8E8), head: Color(0xFFE3B261),
      primary: Color(0xFF3D6394)),
  'indigo': _Seed(dark: false, bg: Color(0xFFEEF1F8), panel: Color(0xFFFFFFFF),
      chip: Color(0xFFDFE5F4), ink: Color(0xFF17213C), mute: Color(0xFF505B78),
      line: Color(0xFFBAC4DB), accent: Color(0xFF2F4FA8), head: Color(0xFF7B2C68),
      primary: Color(0xFF2F4FA8)),
};

DmToolColors _fromSeed(_Seed s) => _dark.copyWith(
      canvasBg: s.bg,
      gridColor: s.line.withValues(alpha: 0.5),
      nodeBgNote: s.dark ? const Color(0xFFFFF9C4) : const Color(0xFFFFFFFF),
      nodeBgEntity: s.panel,
      nodeText: s.dark ? const Color(0xFF212121) : s.ink,
      lineColor: s.mute,
      lineSelected: s.accent,
      htmlText: s.ink,
      htmlLink: s.accent,
      htmlHeader: s.head,
      htmlCodeBg: s.chip,
      uiFloatingBg: s.panel.withValues(alpha: 0.92),
      uiFloatingBorder: s.line,
      uiFloatingText: s.ink,
      uiFloatingHoverBg: s.primary,
      uiAutosaveTextSaved: s.dark ? const Color(0xFF81C784) : const Color(0xFF2E7D32),
      uiAutosaveTextEditing: s.dark ? const Color(0xFFFFB74D) : const Color(0xFF9A5B00),
      hpWidgetBg: s.dark ? const Color(0x4D000000) : const Color(0x1A000000),
      dmNoteBorder: s.dark ? const Color(0xFFD32F2F) : const Color(0xFF8E1B1B),
      dmNoteTitle: s.dark ? const Color(0xFFE57373) : const Color(0xFF8E1B1B),
      sidebarLabelSecondary: s.mute,
      sidebarDivider: s.line,
      sidebarFilterBg: s.chip,
      tabBg: s.dark ? s.panel : s.chip,
      tabActiveBg: s.panel,
      tabHoverBg: s.chip,
      tabText: s.mute,
      tabActiveText: s.ink,
      tabIndicator: s.accent,
      dangerBtnBg: const Color(0xFFB3261E),
      dangerBtnText: Colors.white,
      successBtnBg: const Color(0xFF2E7D32),
      successBtnText: Colors.white,
      hpBtnText: Colors.white,
      uiPopupBg: s.panel,
      uiPopupBorder: s.line,
      uiPopupText: s.ink,
      uiPopupSelected: Color.alphaBlend(s.accent.withValues(alpha: 0.22), s.panel),
      featureCardBg: s.panel,
      featureCardBorder: s.line,
      featureCardAccent: s.accent,
      srdParchment: s.bg,
      srdInk: s.ink,
      srdHeadingRed: s.head,
      srdRule: s.head,
      srdSubtitle: s.mute,
      primaryBtnBg: s.primary,
      primaryBtnText: Colors.white,
      buttonDefaultBg: s.chip,
      buttonDefaultText: s.ink,
      buttonHoverBg: s.line,
      buttonPressBg: s.panel,
      mapBg: s.dark ? const Color(0xFF000000) : const Color(0xFF222222),
    ) as DmToolColors;

/// Colours only; layout and corners are applied by [styledPalette].
/// `dark`, `obsidian`, `parchment` and [_classicPalettes] are the app's earlier
/// themes with their colours unchanged.
final Map<String, DmToolColors> themePalettes = {
  'dark': _dark,
  'obsidian': _obsidian,
  'parchment': _parchment,
  ..._classicPalettes,
  for (final e in _seeds.entries) e.key: _fromSeed(e.value),
};

/// A saved theme name as a palette id.
String paletteId(String name) =>
    themePalettes.containsKey(name) ? name : 'dark';

/// The corners an earlier theme came with, for users who saved it before
/// corners became their own setting.
CornerStyle cornerOfOldTheme(String name) => switch (name) {
  'obsidian' || 'grim' || 'mono' => CornerStyle.none,
  'rose' || 'soft' || 'carmine' => CornerStyle.large,
  _ => CornerStyle.small,
};

/// The palette with the layout's and the corner setting's values filled in.
/// [LayoutStyle.klasik] keeps the palette's own look apart from the corners.
DmToolColors styledPalette(String name, LayoutStyle layout, CornerStyle corner) =>
    _styled[(name, layout, corner)] ??= _style(name, layout, corner);

final _styled = <(String, LayoutStyle, CornerStyle), DmToolColors>{};

DmToolColors _style(String name, LayoutStyle layout, CornerStyle corner) {
  final (radius, card, chip) = switch (corner) {
    CornerStyle.none => (0.0, 0.0, 0.0),
    CornerStyle.small => (4.0, 6.0, 6.0),
    CornerStyle.large => (12.0, 18.0, 20.0),
  };
  var p = themePalettes[paletteId(name)]!.copyWith(
    layout: layout,
    corner: corner,
    borderRadius: radius,
    cardBorderRadius: card,
    chipBorderRadius: chip,
  ) as DmToolColors;
  if (layout == LayoutStyle.klasik) return p;
  // Earlier themes left some surfaces at the grey of the dark theme; on the
  // new structures those fills are larger and have to share the theme's hue.
  Color own(Color c, Color fallback, double tint) =>
      c == fallback && name != 'dark'
      ? Color.alphaBlend(p.tabActiveText.withValues(alpha: tint), p.featureCardBg)
      : c;
  p = p.copyWith(
    sidebarFilterBg: own(p.sidebarFilterBg, _dark.sidebarFilterBg, 0.1),
    tabBg: own(p.tabBg, _dark.tabBg, 0.04),
    tabActiveBg: own(p.tabActiveBg, _dark.tabActiveBg, 0.03),
    tabHoverBg: own(p.tabHoverBg, _dark.tabHoverBg, 0.1),
    sidebarDivider: own(p.sidebarDivider, _dark.sidebarDivider, 0.16),
    buttonDefaultBg: own(p.buttonDefaultBg, _dark.buttonDefaultBg, 0.1),
    uiPopupBg: own(p.uiPopupBg, _dark.uiPopupBg, 0.05),
    uiPopupBorder: own(p.uiPopupBorder, _dark.uiPopupBorder, 0.16),
    uiPopupText: p.uiPopupText == _dark.uiPopupText ? p.tabActiveText : null,
  ) as DmToolColors;
  // The new structures set small print straight on the page and on panels, so
  // both have to carry it; some earlier themes never needed that.
  p = p.copyWith(
    sidebarLabelSecondary: p.legible(p.sidebarLabelSecondary, 4.6),
    tabActiveText: p.legible(p.tabActiveText, 7.1),
    tabText: p.legible(p.tabText, 4.6),
    // An input says where it can be written; the reading page has none.
    cardBorderlessInputs: false,
    buttonDefaultText: p.readable(
      p.buttonDefaultText,
      on: p.buttonDefaultBg,
    ),
  ) as DmToolColors;
  return switch (layout) {
    LayoutStyle.klasik => p,
    LayoutStyle.kitap => p.copyWith(
        fontFamily: 'StyleAlegreya',
        useSerif: true,
        useBorders: true,
        cardShowRule: true,
        srdRule: p.srdHeadingRed,
        buttonPaddingH: 10,
        buttonPaddingV: 4,
      ) as DmToolColors,
    LayoutStyle.vitrin => p.copyWith(
        fontFamily: 'StyleManrope',
        useSerif: false,
        useBorders: false,
        cardShowRule: false,
        srdRule: p.sidebarDivider,
        buttonPaddingH: 14,
        buttonPaddingV: 4,
      ) as DmToolColors,
  };
}

ThemeData buildThemeData(
  String themeName, {
  LayoutStyle layout = LayoutStyle.klasik,
  CornerStyle corner = CornerStyle.small,
}) {
  final palette = styledPalette(themeName, layout, corner);
  final isDark = palette.canvasBg.computeLuminance() < 0.4;
  final classic = layout == LayoutStyle.klasik;
  final brightness = isDark ? Brightness.dark : Brightness.light;

  final r = BorderRadius.circular(palette.borderRadius);
  final cr = BorderRadius.circular(palette.cardBorderRadius);
  final fontFamily =
      palette.fontFamily ?? (palette.useSerif ? 'Georgia' : null);
  final borderSide = palette.useBorders
      ? BorderSide(color: palette.sidebarDivider)
      : BorderSide.none;
  final buttonR = palette.buttonRadius;
  // Kitap and Vitrin: the main button is ink on the page (light on a dark
  // one), so what a dialog proposes stands out from what it lets go.
  final ink = layout == LayoutStyle.kitap;
  final filledBg = classic ? palette.buttonDefaultBg : palette.tabActiveText;
  final filledFg = classic ? palette.buttonDefaultText : palette.canvasBg;
  InputBorder inputBorder(Color? color) {
    if (classic) {
      return OutlineInputBorder(borderRadius: r, borderSide: borderSide);
    }
    if (layout == LayoutStyle.kitap) {
      return UnderlineInputBorder(
          borderSide: BorderSide(color: color ?? palette.tabText));
    }
    // Underline borders keep the floating label inside the filled box.
    return UnderlineInputBorder(
      borderRadius: r,
      borderSide:
          color != null ? BorderSide(color: color, width: 2) : BorderSide.none,
    );
  }

  // Explicit ColorScheme — colorSchemeSeed yerine manual tanım
  final colorScheme = ColorScheme(
    brightness: brightness,
    // Ticks, sliders and links take it, so it has to show on the page.
    primary: classic ? palette.primaryBtnBg : palette.accentInk,
    onPrimary: classic
        ? palette.primaryBtnText
        : inkOn(palette.accentInk),
    secondary: palette.featureCardAccent,
    onSecondary: palette.tabActiveText,
    error: palette.dangerBtnBg,
    onError: palette.dangerBtnText,
    surface: palette.canvasBg,
    onSurface: palette.tabActiveText,
    surfaceContainerHighest: palette.featureCardBg,
    // A bright accent can't carry light text: tint the tonal buttons instead.
    secondaryContainer:
        isDark && palette.featureCardAccent.computeLuminance() > 0.3
            ? Color.alphaBlend(
                palette.featureCardAccent.withValues(alpha: 0.28),
                palette.featureCardBg)
            : null,
    onSecondaryContainer:
        isDark && palette.featureCardAccent.computeLuminance() > 0.3
            ? palette.tabActiveText
            : null,
    // Small captions use it as ink; the styled layouts need it readable.
    outline: palette.isStyled
        ? palette.sidebarLabelSecondary
        : palette.sidebarDivider,
  );

  final base = ThemeData(
    brightness: brightness,
    colorScheme: colorScheme,
    useMaterial3: true,
    fontFamily: fontFamily,
    splashFactory: NoSplash.splashFactory,
  );

  return base.copyWith(
    scaffoldBackgroundColor: palette.canvasBg,
    cardColor: palette.tabActiveBg,
    dividerColor: palette.sidebarDivider,
    extensions: [palette],

    // AppBar
    appBarTheme: base.appBarTheme.copyWith(
      // The new styles have no bar: the page runs to the top edge.
      backgroundColor: classic ? palette.tabBg : palette.canvasBg,
      foregroundColor: palette.tabActiveText,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: fontFamily,
        fontSize: classic ? 16 : 20,
        fontWeight: FontWeight.bold,
        color: palette.tabActiveText,
      ),
    ),

    // Card
    cardTheme: base.cardTheme.copyWith(
      color: classic ? palette.nodeBgEntity : palette.featureCardBg,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
          borderRadius: cr, side: classic ? BorderSide.none : borderSide),
      elevation: isDark ? 0 : 1,
      margin: const EdgeInsets.symmetric(vertical: 4),
    ),

    // FilledButton — default gri buton, renkli butonlar explicit style ile
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled) && !classic) {
            return filledBg.withValues(alpha: 0.35);
          }
          if (states.contains(WidgetState.pressed) ||
              states.contains(WidgetState.hovered)) {
            return Color.alphaBlend(filledFg.withValues(alpha: 0.12), filledBg);
          }
          return filledBg;
        }),
        foregroundColor: classic
            ? WidgetStatePropertyAll(filledFg)
            : WidgetStateProperty.resolveWith((states) =>
                states.contains(WidgetState.disabled)
                    ? palette.tabText.withValues(alpha: 0.6)
                    : filledFg),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: buttonR)),
        side: classic && palette.useBorders ? WidgetStatePropertyAll(borderSide) : null,
        padding: WidgetStatePropertyAll(
          EdgeInsets.symmetric(
            horizontal: palette.buttonPaddingH,
            vertical: palette.buttonPaddingV,
          ),
        ),
        textStyle: WidgetStatePropertyAll(
          TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            fontFamily: fontFamily,
          ),
        ),
        elevation: const WidgetStatePropertyAll(0),
      ),
    ),

    // OutlinedButton — gri kenarlıklı
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.pressed)) {
            return palette.buttonPressBg;
          }
          if (states.contains(WidgetState.hovered)) {
            return palette.buttonHoverBg;
          }
          return Colors.transparent;
        }),
        // Kapalı düğme soluk: açık olandan ayırt edilsin.
        foregroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.disabled)
                ? palette.buttonDefaultText.withValues(alpha: 0.38)
                : palette.buttonDefaultText),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        side: WidgetStatePropertyAll(classic
            ? borderSide
            : BorderSide(color: palette.sidebarDivider)),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: buttonR)),
        padding: WidgetStatePropertyAll(
          EdgeInsets.symmetric(
            horizontal: palette.buttonPaddingH,
            vertical: palette.buttonPaddingV,
          ),
        ),
        textStyle: WidgetStatePropertyAll(
          TextStyle(fontSize: 13, fontFamily: fontFamily),
        ),
      ),
    ),

    // TextButton
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: classic
            ? palette.htmlLink
            : palette.readable(palette.accentInk, on: palette.uiPopupBg),
        shape: RoundedRectangleBorder(borderRadius: classic ? r : buttonR),
        textStyle: TextStyle(
          fontSize: 13,
          fontFamily: fontFamily,
          fontWeight: classic ? null : FontWeight.w600,
        ),
        splashFactory: NoSplash.splashFactory,
      ),
    ),

    // FAB — oluştur butonu ile aynı renk, kart köşesi
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: classic ? palette.primaryBtnBg : palette.tabActiveText,
      foregroundColor: classic ? palette.primaryBtnText : palette.canvasBg,
      elevation: classic ? null : 2,
      shape: RoundedRectangleBorder(borderRadius: classic ? cr : buttonR),
      extendedTextStyle: classic
          ? null
          : TextStyle(
              fontFamily: palette.headingFont,
              fontSize: palette.isBook ? 18 : 15,
              fontWeight: FontWeight.bold,
            ),
    ),

    // IconButton
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: palette.tabText,
        shape: RoundedRectangleBorder(borderRadius: r),
        splashFactory: NoSplash.splashFactory,
      ),
    ),

    // Input fields
    inputDecorationTheme: InputDecorationTheme(
      filled: !ink,
      fillColor: !classic
          ? palette.sidebarFilterBg
          : isDark
              ? palette.canvasBg.withValues(alpha: 0.5)
              : palette.nodeBgNote.withValues(alpha: 0.5),
      border: inputBorder(null),
      enabledBorder: inputBorder(null),
      focusedBorder: inputBorder(palette.tabIndicator),
      labelStyle: TextStyle(
        color: palette.tabText,
        fontSize: 13,
        fontFamily: fontFamily,
      ),
      hintStyle: TextStyle(
        color: palette.sidebarLabelSecondary,
        fontSize: 13,
        fontFamily: fontFamily,
      ),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    ),

    // Chip
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: palette.sidebarFilterBg,
      labelStyle: TextStyle(
        color: palette.tabText,
        fontSize: 11,
        fontFamily: fontFamily,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(palette.chipBorderRadius),
      ),
      side: borderSide,
    ),

    // ListTile
    listTileTheme: base.listTileTheme.copyWith(
      shape: RoundedRectangleBorder(borderRadius: r),
      dense: true,
    ),

    // Divider
    dividerTheme: DividerThemeData(
      color: palette.sidebarDivider,
      thickness: 1,
      space: 1,
    ),

    // Dialog
    dialogTheme: base.dialogTheme.copyWith(
      backgroundColor: palette.tabActiveBg,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(
            palette.cardBorderRadius == 0 ? 0 : palette.cardBorderRadius + 4),
      ),
      titleTextStyle: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.bold,
        color: palette.tabActiveText,
        fontFamily: fontFamily,
      ),
    ),

    // NavigationBar (mobile bottom nav)
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: buttonR)),
        backgroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? palette.primaryBtnBg : null),
        foregroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? palette.primaryBtnText
                : palette.tabActiveText),
      ),
    ),

    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: palette.tabBg,
      indicatorColor: palette.tabIndicator.withValues(alpha: 0.2),
      surfaceTintColor: Colors.transparent,
    ),

    // NavigationRail (tablet)
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: palette.tabBg,
      indicatorColor: palette.tabIndicator.withValues(alpha: 0.2),
      selectedIconTheme: IconThemeData(color: palette.tabIndicator),
      unselectedIconTheme: IconThemeData(color: palette.tabText),
    ),

    // PopupMenu
    popupMenuTheme: PopupMenuThemeData(
      color: palette.uiPopupBg,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(palette.cardBorderRadius),
      ),
      textStyle: TextStyle(
        color: palette.uiPopupText,
        fontSize: 13,
        fontFamily: fontFamily,
      ),
    ),

    // SnackBar
    snackBarTheme: SnackBarThemeData(
      backgroundColor: palette.tabBg,
      contentTextStyle: TextStyle(
        color: palette.tabActiveText,
        fontFamily: fontFamily,
      ),
      shape: RoundedRectangleBorder(borderRadius: r),
      behavior: SnackBarBehavior.floating,
    ),

    // TabBar (unused currently but for future)
    tabBarTheme: TabBarThemeData(
      labelColor: palette.tabActiveText,
      unselectedLabelColor: palette.tabText,
      indicatorColor: palette.tabIndicator,
    ),

    // Checkbox
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? palette.tabIndicator
            : Colors.transparent,
      ),
      checkColor: WidgetStatePropertyAll(palette.primaryBtnText),
      side: BorderSide(color: palette.tabText.withValues(alpha: 0.5)),
      // Rounder than this and a checkbox reads as a radio button.
      shape: RoundedRectangleBorder(borderRadius: palette.r(2)),
    ),

    // Switch
    switchTheme: classic
        ? SwitchThemeData(
          thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected)
                ? palette.tabIndicator
                : palette.tabText.withValues(alpha: 0.6),
          ),
          trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected)
                ? palette.tabIndicator.withValues(alpha: 0.4)
                : palette.sidebarDivider,
          ),
          trackOutlineColor: WidgetStatePropertyAll(palette.sidebarDivider),
        )
        : SwitchThemeData(
            thumbColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.selected)
                  ? inkOn(palette.accentInk)
                  : palette.tabText,
            ),
            trackColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.selected)
                  ? palette.accentInk
                  : Colors.transparent,
            ),
            trackOutlineColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.selected)
                  ? palette.accentInk
                  : palette.tabText.withValues(alpha: 0.7),
            ),
            trackOutlineWidth: const WidgetStatePropertyAll(1.5),
          ),

    // BottomSheet (mobile battlemap toolbar vs.)
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: classic
          ? palette.tabBg
          : palette.isBook
          ? palette.canvasBg
          : palette.featureCardBg,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: classic
          ? palette.tabBg
          : palette.isBook
          ? palette.canvasBg
          : palette.featureCardBg,
      modalBarrierColor: Colors.black.withValues(alpha: 0.4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: cr.topLeft),
      ),
    ),
  );
}

/// Dark palettes first, neighbours in hue next to each other.
const themeNames = [
  'dark',
  'obsidian',
  'midnight',
  'night',
  'nord',
  'ocean',
  'turquoise',
  'emerald',
  'jade',
  'terminal',
  'soft',
  'amethyst',
  'carmine',
  'sunset',
  'baldur',
  'grim',
  'light',
  'indigo',
  'frost',
  'mono',
  'moss',
  'parchment',
  'terra',
  'rose',
];
