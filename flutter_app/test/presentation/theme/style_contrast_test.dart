import 'dart:math' as math;

import 'package:dungeon_master_tool/presentation/theme/dm_tool_colors.dart';
import 'package:dungeon_master_tool/presentation/theme/palettes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Structure, palette and corners are picked apart, so every mix has to be
/// readable, not only the ones the styles were drawn with.
void main() {
  double contrast(Color a, Color b) {
    final x = a.computeLuminance(), y = b.computeLuminance();
    return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
  }

  for (final name in themeNames) {
    for (final layout in [LayoutStyle.kitap, LayoutStyle.vitrin]) {
      test('$name + ${layout.name} can be read', () {
        final theme = buildThemeData(name, layout: layout);
        final p = theme.extension<DmToolColors>()!;
        final pairs = <String, (Color, Color, double)>{
          'ink on page': (p.tabActiveText, p.canvasBg, 7),
          'ink on panel': (p.tabActiveText, p.featureCardBg, 7),
          'caption on page': (p.sidebarLabelSecondary, p.canvasBg, 4.5),
          'caption on panel': (p.sidebarLabelSecondary, p.featureCardBg, 4.5),
          'accent on page': (p.accentInk, p.canvasBg, 4.4),
          'accent on panel': (p.accentInk, p.featureCardBg, 4),
          'heading on page': (p.headInk, p.canvasBg, 4.4),
          'danger on page': (p.dangerInk, p.canvasBg, 4.4),
          'danger on panel': (p.dangerInk, p.featureCardBg, 4),
          'binding': (p.onBinding, p.bindingBg, 7),
          'button': (p.buttonDefaultText, p.buttonDefaultBg, 4.5),
          'primary': (
            theme.colorScheme.onPrimary,
            theme.colorScheme.primary,
            4,
          ),
          'inverted button': (p.canvasBg, p.tabActiveText, 7),
        };
        final bad = [
          for (final e in pairs.entries)
            if (contrast(e.value.$1, e.value.$2) < e.value.$3)
              '${e.key}: ${contrast(e.value.$1, e.value.$2).toStringAsFixed(2)}',
        ];
        expect(bad, isEmpty);
      });
    }
  }
}
