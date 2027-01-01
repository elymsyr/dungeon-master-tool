import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import 'dm_tool_colors.dart';

/// flutter_markdown hardcodes a light `Colors.blue.shade100` blockquote
/// background, which glares in dark mode. Recolor it from the palette.
extension DmMarkdownBlockquote on MarkdownStyleSheet {
  MarkdownStyleSheet withDmBlockquote(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = Theme.of(context).extension<DmToolColors>();
    final sheet = copyWith(
      blockquoteDecoration: BoxDecoration(
        color: palette?.htmlCodeBg ?? scheme.surfaceContainerHighest,
        borderRadius: palette?.cbr ?? BorderRadius.circular(4),
      ),
    );
    if (palette == null || !palette.isStyled) return sheet;
    // The package's own link blue and heavy rule belong to no palette.
    return sheet.copyWith(
      a: TextStyle(
        color: palette.accentInk,
        fontWeight: FontWeight.w600,
        decoration: palette.isBook ? TextDecoration.underline : null,
        decorationColor: palette.accentInk.withValues(alpha: 0.5),
      ),
      horizontalRuleDecoration: BoxDecoration(
        border: Border(top: BorderSide(color: palette.featureCardBorder)),
      ),
    );
  }
}

/// Theme-derived markdown stylesheet with palette-aware blockquotes.
MarkdownStyleSheet dmMarkdownStyle(BuildContext context) {
  final sheet = MarkdownStyleSheet.fromTheme(
    Theme.of(context),
  ).withDmBlockquote(context);
  final palette = Theme.of(context).extension<DmToolColors>();
  if (palette == null || !palette.isStyled) return sheet;
  TextStyle head(double book, double gallery) => TextStyle(
    fontFamily: palette.headingFont,
    fontSize: palette.isBook ? book : gallery,
    height: 1.2,
    fontWeight: FontWeight.bold,
    color: palette.headInk,
  );
  return sheet.copyWith(
    h1: head(27, 23),
    h2: head(22, 19),
    h3: head(19, 16.5),
    h4: head(17, 15),
  );
}
