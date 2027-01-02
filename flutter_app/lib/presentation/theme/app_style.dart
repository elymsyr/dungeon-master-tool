import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'dm_tool_colors.dart';

/// How the parts of the app are drawn: buttons, boxes, inputs, bars, type.
/// Picked on its own, next to the colour palette and the corner size.
enum LayoutStyle {
  /// The look the app already had: outlined boxes, tabs along the bottom.
  klasik,

  /// Printed page: rules instead of boxes, underlined inputs, serif.
  kitap,

  /// Gallery: soft borderless panels, pill buttons, floating bar.
  vitrin,
}

enum CornerStyle { none, small, large }

/// Black or white, whichever reads better on a filled [bg].
Color inkOn(Color bg) =>
    bg.computeLuminance() > 0.18 ? Colors.black : Colors.white;

/// Every row of a list asks for the same few colours, and finding one takes a
/// dozen luminances.
final _readableCache = <(Color, Color, double), Color>{};

Color _readable(Color c, Color bg, double ratio) {
  final key = (c, bg, ratio);
  final known = _readableCache[key];
  if (known != null) return known;
  final b = bg.computeLuminance();
  double contrast(Color x) {
    final a = x.computeLuminance();
    return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
  }

  final target = inkOn(bg);
  var out = c;
  for (var t = 0.1; contrast(out) < ratio && t <= 1; t += 0.1) {
    out = Color.lerp(c, target, t)!;
  }
  if (_readableCache.length > 600) _readableCache.clear();
  return _readableCache[key] = out;
}

extension DmStyle on DmToolColors {
  /// A corner of [x] pixels, as the user's corner setting draws it.
  double rad(double x) => switch (corner) {
    CornerStyle.none => 0,
    CornerStyle.small => math.min(x, 6),
    CornerStyle.large => math.min(x * 2, math.max(x, 24)),
  };

  BorderRadius r(double x) => BorderRadius.circular(rad(x));

  bool get isBook => layout == LayoutStyle.kitap;
  bool get isGallery => layout == LayoutStyle.vitrin;
  bool get isStyled => layout != LayoutStyle.klasik;

  bool get isDarkPage => canvasBg.computeLuminance() < 0.4;

  /// [c] pushed towards white or black until it can be read on [on].
  Color readable(Color c, {Color? on, double ratio = 4.5}) =>
      _readable(c, on ?? canvasBg, ratio);

  /// [c] readable both on the page and on a panel.
  Color legible(Color c, [double ratio = 4.5]) => readable(
    readable(c, ratio: ratio),
    on: featureCardBg,
    ratio: ratio,
  );

  /// Accent, danger and heading colours safe to use for text.
  Color get accentInk => legible(featureCardAccent);

  /// Fill and label of the one main action on a panel.
  Color get primaryFill => isStyled ? tabActiveText : actionBtnBg;
  Color get onPrimaryFill => isStyled ? canvasBg : actionBtnText;
  Color get dangerInk => legible(dangerBtnBg);
  Color get headInk => legible(srdHeadingRed);

  /// The dark binding of the rulebook: navigation sits on it.
  Color get bindingBg => isDarkPage
      ? Color.alphaBlend(Colors.black.withValues(alpha: 0.45), canvasBg)
      : tabActiveText;
  Color get onBinding =>
      bindingBg.computeLuminance() < 0.4 ? const Color(0xFFF3F1EA) : Colors.black;

  /// The plain face for small functional text. The rulebook keeps its serif
  /// for what is read and sets buttons, captions and labels in the sans.
  String? get uiFont => isBook ? 'StyleAlegreyaSans' : fontFamily;

  /// For text styles that start from nothing (a dropdown's value), which
  /// would otherwise fall back to the platform face.
  String? get bodyFont => isStyled ? fontFamily : null;

  /// The face of card headings.
  String? get headingFont => fontFamily ?? (useSerif ? 'Georgia' : null);

  /// Filled buttons and floating bars are pills in the gallery with large corners.
  BorderRadius get buttonRadius =>
      layout == LayoutStyle.vitrin && corner == CornerStyle.large
      ? BorderRadius.circular(99)
      : br;

  /// A row of a list (a world, a package, a character, a template).
  BoxDecoration rowDecoration({bool selected = false}) {
    final tint = featureCardAccent.withValues(alpha: 0.10);
    switch (layout) {
      case LayoutStyle.klasik:
        return BoxDecoration(
          color: selected
              ? Color.alphaBlend(tint, featureCardBg)
              : featureCardBg,
          borderRadius: br,
          border: Border.all(
            color: selected ? featureCardAccent : featureCardBorder,
            width: selected ? 2 : 1,
          ),
        );
      case LayoutStyle.kitap:
        // A ruled line under each entry; a selected one is framed.
        return BoxDecoration(
          color: selected ? tint : Colors.transparent,
          border: selected
              ? Border.all(color: featureCardAccent)
              : Border(bottom: BorderSide(color: sidebarDivider)),
          borderRadius: selected ? cbr : null,
        );
      case LayoutStyle.vitrin:
        return BoxDecoration(
          color: selected
              ? Color.alphaBlend(tint, featureCardBg)
              : featureCardBg,
          borderRadius: cbr,
          border: Border.all(
            color: selected ? featureCardAccent : Colors.transparent,
            width: selected ? 1.5 : 1,
          ),
        );
    }
  }

  /// A box that groups content (a settings block, a card section).
  BoxDecoration panelDecoration() => switch (layout) {
    LayoutStyle.klasik => BoxDecoration(
      color: featureCardBg,
      border: Border.all(color: featureCardBorder),
      borderRadius: br,
    ),
    LayoutStyle.kitap => BoxDecoration(
      border: Border.all(color: sidebarDivider),
      borderRadius: cbr,
    ),
    LayoutStyle.vitrin => BoxDecoration(
      color: featureCardBg,
      borderRadius: cbr,
    ),
  };
}

extension DmContextStyle on BuildContext {
  /// A corner of [x] pixels, following the user's corner setting.
  BorderRadius dmRadius(double x) =>
      Theme.of(this).extension<DmToolColors>()?.r(x) ?? BorderRadius.circular(x);
}
