// One choice of a single-pick list (species, class, a tool variant): a radio
// tile in the classic layout, a name you can tap with its mark at the right
// edge in the Rulebook and the Gallery.
import 'package:flutter/material.dart';

import '../../theme/dm_tool_colors.dart';
import '../expandable_markdown.dart';
import '../../theme/markdown_theme.dart';
import '../source_badge.dart';
import 'kit.dart';

class OptionRow extends StatelessWidget {
  const OptionRow({
    super.key,
    required this.title,
    required this.selected,
    required this.onTap,
    this.description = '',
    this.source = '',
    this.image = '',
    this.note,
    this.locked = false,
    this.multi = false,
    this.disabled = false,
    this.onLongPress,
    this.child,
  });
  final String title, description, source, image;
  final bool selected, locked;
  final VoidCallback onTap;

  /// Styled layouts only: one of several that can be picked together, one
  /// that cannot be picked now, and things shown under the text.
  final bool multi, disabled;
  final VoidCallback? onLongPress;
  final Widget? child;

  /// A short remark at the right of the name ("Unlocks at level 3").
  final String? note;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return p.isStyled ? _styled(context, p) : _classic(context);
  }

  Widget _classic(BuildContext context) {
    final off = locked ? Theme.of(context).disabledColor : null;
    return RadioListTile<bool>(
      value: true,
      // ignore: deprecated_member_use
      groupValue: selected ? true : null,
      // ignore: deprecated_member_use
      onChanged: locked ? null : (_) => onTap(),
      dense: true,
      title: Row(
        children: [
          Flexible(
            child: Text(
              title,
              style: off == null ? null : TextStyle(color: off),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(child: SourceBadge(source)),
          if (note != null) ...[
            const Spacer(),
            Text(
              note!,
              style: TextStyle(
                fontSize: 11,
                fontStyle: FontStyle.italic,
                color: Theme.of(context).disabledColor,
              ),
            ),
          ],
        ],
      ),
      subtitle: description.isEmpty
          ? null
          : ExpandableMarkdown(
              data: description,
              styleSheet: off == null
                  ? null
                  : dmMarkdownStyle(context).copyWith(p: TextStyle(color: off)),
            ),
    );
  }

  Widget _styled(BuildContext context, DmToolColors p) {
    final off = locked || disabled;
    final ink = p.tabActiveText.withValues(alpha: off ? 0.45 : 1);
    final soft = p.sidebarLabelSecondary.withValues(alpha: off ? 0.6 : 1);
    final mark = locked
        ? Icon(Icons.lock_outline, size: 19, color: soft)
        : AnimatedSwitcher(
            duration: const Duration(milliseconds: 150),
            child: Icon(
              selected
                  ? (multi ? Icons.check_box : Icons.check_circle)
                  : (multi
                        ? Icons.check_box_outline_blank
                        : Icons.circle_outlined),
              key: ValueKey(selected),
              size: 24,
              color: selected ? p.accentInk : soft.withValues(alpha: 0.55),
            ),
          );
    final sources = [if (source.trim().isNotEmpty) source, ?note].join('  ·  ');
    final body = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (image.isNotEmpty) ...[
          StyledPlate(
            ArtSource(path: image),
            width: 56,
            height: p.isBook ? 70 : 56,
          ),
          const SizedBox(width: 14),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontFamily: p.headingFont,
                  fontSize: p.isBook ? 21 : 16.5,
                  height: 1.2,
                  fontWeight: FontWeight.bold,
                  color: ink,
                ),
              ),
              if (description.isNotEmpty) ...[
                const SizedBox(height: 3),
                ExpandableMarkdown(
                  data: description,
                  collapsedTextStyle: TextStyle(
                    fontFamily: p.fontFamily,
                    fontSize: p.isBook ? 16 : 14,
                    height: 1.35,
                    color: p.tabActiveText.withValues(
                      alpha: off ? 0.45 : 0.78,
                    ),
                  ),
                ),
              ],
              if (sources.isNotEmpty) ...[
                const SizedBox(height: 4),
                StyledCaption(sources, size: p.isBook ? 13.5 : 12),
              ],
              if (child != null) ...[const SizedBox(height: 8), child!],
            ],
          ),
        ),
        const SizedBox(width: 12),
        Padding(padding: const EdgeInsets.only(top: 1), child: mark),
      ],
    );
    final tint = Color.alphaBlend(
      p.featureCardAccent.withValues(alpha: 0.12),
      p.isBook ? p.canvasBg : p.featureCardBg,
    );
    final tap = off ? null : onTap;
    if (p.isBook) {
      return Material(
        color: selected ? tint : Colors.transparent,
        child: InkWell(
          onTap: tap,
          onLongPress: onLongPress,
          child: Container(
            padding: EdgeInsets.symmetric(
              vertical: 12,
              horizontal: selected ? 12 : 0,
            ),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: p.sidebarDivider)),
            ),
            child: body,
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? tint : p.featureCardBg,
        shape: RoundedRectangleBorder(
          borderRadius: p.r(12),
          side: BorderSide(
            color: selected ? p.accentInk : Colors.transparent,
            width: 1.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: tap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
            child: body,
          ),
        ),
      ),
    );
  }
}

/// A heading inside a step or a dialog: small and bold in the classic layout.
class StepHeading extends StatelessWidget {
  const StepHeading(this.text, {super.key, this.trailing, this.top = 0});
  final String text;
  final Widget? trailing;
  final double top;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    if (p.isStyled) {
      return Padding(
        padding: EdgeInsets.only(top: top == 0 ? 10 : top + 8),
        child: StyledSection(text, trailing: trailing),
      );
    }
    return Padding(
      padding: EdgeInsets.only(top: top, bottom: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: p.tabActiveText,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// A heading in text that also serves the classic layout, which draws it at
/// [classic] pixels.
TextStyle headStyle(DmToolColors p, double classic) => p.isStyled
    ? TextStyle(
        fontFamily: p.headingFont,
        fontSize: p.isBook ? 20 : 16.5,
        height: 1.2,
        fontWeight: FontWeight.bold,
        color: p.isBook ? p.headInk : p.tabActiveText,
      )
    : TextStyle(
        fontSize: classic,
        fontWeight: FontWeight.w600,
        color: p.tabActiveText,
      );

/// The quiet line under a heading.
TextStyle hintStyle(DmToolColors p, double classic) => TextStyle(
  fontFamily: p.isStyled ? p.uiFont : null,
  fontSize: p.isBook
      ? 15
      : p.isGallery
      ? 13
      : classic,
  color: p.sidebarLabelSecondary,
);

/// A small choice among many (a skill, a language): 40 px high, so it can be
/// hit with a thumb.
class StyledPill extends StatelessWidget {
  const StyledPill(
    this.label, {
    super.key,
    this.suffix = '',
    this.selected = false,
    this.disabled = false,
    this.tooltip = '',
    this.onTap,
  });
  final String label, suffix, tooltip;
  final bool selected, disabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final fill = p.isBook ? p.headInk : p.tabActiveText;
    final ink = selected
        ? p.canvasBg
        : p.tabActiveText.withValues(alpha: disabled ? 0.4 : 1);
    final shape = RoundedRectangleBorder(
      borderRadius: p.isBook ? p.r(6) : p.buttonRadius,
      side: p.isBook
          ? BorderSide(color: selected ? fill : p.sidebarDivider)
          : BorderSide.none,
    );
    final style = TextStyle(
      fontFamily: p.uiFont,
      fontSize: p.isBook ? 16.5 : 14,
      fontWeight: selected ? FontWeight.bold : FontWeight.w500,
      color: ink,
    );
    final pill = Material(
      color: selected
          ? fill
          : p.isBook
          ? Colors.transparent
          : p.featureCardBg,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: disabled && !selected ? null : onTap,
        child: Container(
          constraints: BoxConstraints(minHeight: onTap == null ? 32 : 40),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                Icon(Icons.check, size: 16, color: ink),
                const SizedBox(width: 5),
              ],
              Flexible(child: Text(label, style: style)),
              if (suffix.isNotEmpty) ...[
                const SizedBox(width: 6),
                Text(
                  suffix,
                  style: style.copyWith(
                    fontWeight: FontWeight.normal,
                    color: ink.withValues(alpha: ink.a * 0.7),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return tooltip.isEmpty ? pill : Tooltip(message: tooltip, child: pill);
  }
}
