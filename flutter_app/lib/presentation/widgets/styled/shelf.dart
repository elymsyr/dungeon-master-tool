import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/dm_tool_colors.dart';
import 'kit.dart';
import 'library.dart';

/// A titled run of things inside a longer page (marketplace, profile): ruled
/// entries in the Rulebook, a wide picture and a grid in the Gallery.
class StyledShelf extends StatelessWidget {
  const StyledShelf({
    super.key,
    required this.items,
    this.title,
    this.trailing,
    this.lead = false,
    this.aspect = 1.5,
  });
  final List<LibraryItem> items;
  final String? title;
  final Widget? trailing;

  /// Show the first item large.
  final bool lead;

  /// Width over height of the covers.
  final double aspect;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null) StyledSection(title!, trailing: trailing),
        LayoutBuilder(
          builder: (context, box) => p.isBook
              ? Column(
                  children: [
                    for (final (i, it) in items.indexed)
                      BookEntry(
                        it,
                        lead: lead && i == 0,
                        wide: box.maxWidth >= 600,
                        banner: true,
                      ),
                  ],
                )
              : _gallery(box.maxWidth),
        ),
      ],
    );
  }

  Widget _gallery(double width) {
    const gap = 14.0;
    final big = lead && !items.first.art.isEmpty;
    final rest = big ? items.skip(1).toList() : items;
    final cols = math.max(2, (width / 230).floor());
    final w = (width - gap * (cols - 1)) / cols - 0.01;
    return Column(
      children: [
        if (big) ...[
          SizedBox(
            height: (width / 1.55).clamp(200.0, 360.0),
            child: ShelfHero(items.first),
          ),
          const SizedBox(height: 18),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: Wrap(
            spacing: gap,
            runSpacing: 16,
            children: [
              for (final it in rest)
                SizedBox(
                  width: w,
                  height: w / aspect + 46,
                  child: StyledPoster(it),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One item as a wide picture with its words on the foot (Gallery).
class ShelfHero extends StatelessWidget {
  const ShelfHero(this.item, {super.key});
  final LibraryItem item;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return ClipRRect(
      borderRadius: p.r(14),
      child: Stack(
        fit: StackFit.expand,
        children: [
          StyledArt(item.art, iconSize: 64, cacheWidth: 1100),
          const ArtFade(from: 0.3),
          Positioned(
            left: 16,
            right: 16,
            bottom: 14,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (item.badges.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(children: item.badges),
                  ),
                StyledTitle(item.title, size: 25, maxLines: 1),
                const SizedBox(height: 2),
                if (item.note != null)
                  StyledCaption(item.note!, color: p.accentInk, strong: true),
                StyledCaption(item.subtitle),
                if (item.description.isNotEmpty)
                  StyledCaption(
                    item.description,
                    maxLines: 2,
                    color: p.tabActiveText,
                  ),
              ],
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: InkWell(onTap: item.onOpen),
          ),
          if (item.actions.isNotEmpty)
            Positioned(
              right: 8,
              top: 8,
              child: Glass(
                child: SizedBox.square(
                  dimension: 38,
                  child: StyledMoreButton(
                    actions: item.actions,
                    child: Icon(Icons.more_horiz, color: p.tabActiveText),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A row of pills that scrolls sideways when it runs out of room.
class PillRow extends StatelessWidget {
  const PillRow({super.key, required this.children, this.trailing});
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(spacing: 8, children: children),
        ),
      ),
      if (trailing != null) ...[const SizedBox(width: 8), trailing!],
    ],
  );
}
