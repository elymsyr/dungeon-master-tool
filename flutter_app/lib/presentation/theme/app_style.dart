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

extension DmStyle on DmToolColors {
  /// A corner of [x] pixels, as the user's corner setting draws it.
  double rad(double x) => switch (corner) {
    CornerStyle.none => 0,
    CornerStyle.small => math.min(x, 6),
    CornerStyle.large => math.min(x * 2, math.max(x, 24)),
  };

  BorderRadius r(double x) => BorderRadius.circular(rad(x));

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
