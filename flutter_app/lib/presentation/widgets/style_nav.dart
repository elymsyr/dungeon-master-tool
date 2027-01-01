import 'package:flutter/material.dart';

import '../theme/dm_tool_colors.dart';

/// The bottom navigation surface of the hub and the world screen, drawn the
/// way the chosen layout style draws bars.
class StyledNavBar extends StatelessWidget {
  const StyledNavBar({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).extension<DmToolColors>()!;
    switch (p.layout) {
      case LayoutStyle.klasik:
        return Material(
          color: p.tabBg,
          child: SafeArea(
            top: false,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: p.sidebarDivider)),
              ),
              child: child,
            ),
          ),
        );
      case LayoutStyle.kitap:
        return Material(
          color: p.canvasBg,
          child: SafeArea(
            top: false,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                    top: BorderSide(color: p.tabActiveText, width: 1.5)),
              ),
              child: child,
            ),
          ),
        );
      case LayoutStyle.vitrin:
        // A bar floating above the page.
        return ColoredBox(
          color: p.canvasBg,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
              child: Material(
                color: p.featureCardBg,
                borderRadius: p.r(18),
                clipBehavior: Clip.antiAlias,
                child: child,
              ),
            ),
          ),
        );
    }
  }
}

/// One destination in a [StyledNavBar]: the mark behind or above the selected
/// item and the colour of its icon and label.
class StyledNavItem extends StatelessWidget {
  const StyledNavItem({
    super.key,
    required this.selected,
    required this.onTap,
    required this.builder,
  });
  final bool selected;
  final VoidCallback onTap;
  final Widget Function(Color color) builder;

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).extension<DmToolColors>()!;
    final accent = p.featureCardAccent;
    // A deep accent (obsidian's red) is hard to read on its own tint: lift it.
    final deep = p.canvasBg.computeLuminance() < 0.4 &&
        accent.computeLuminance() < 0.12;
    final color = !selected
        ? p.tabText
        : p.layout == LayoutStyle.kitap
            ? p.tabActiveText
            : deep
                ? Color.lerp(accent, Colors.white, 0.35)!
                : accent;
    final radius = p.layout == LayoutStyle.vitrin ? p.r(14) : p.br;
    // Kitap marks the page with a bookmark strip; the others fill the item.
    final decoration = p.layout == LayoutStyle.kitap
        ? BoxDecoration(
            border: Border(
              top: BorderSide(
                color: selected ? p.srdHeadingRed : Colors.transparent,
                width: 3,
              ),
            ),
          )
        : BoxDecoration(
            color: selected ? accent.withValues(alpha: 0.18) : null,
            borderRadius: radius,
          );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
      child: DecoratedBox(
        decoration: decoration,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: p.layout == LayoutStyle.kitap ? null : radius,
            hoverColor: accent.withValues(alpha: 0.10),
            highlightColor: accent.withValues(alpha: 0.14),
            child: builder(color),
          ),
        ),
      ),
    );
  }
}
