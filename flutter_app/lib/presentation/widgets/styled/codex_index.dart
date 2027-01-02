// The list of a world's cards in the Rulebook and Gallery layouts: a table of
// contents with dotted leaders, or rows led by a picture. The same widget is
// the Codex page of a phone and the index beside the page on wide screens.
import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../../l10n/app_localizations.dart';
import '../../theme/dm_tool_colors.dart';
import 'reading_text.dart';
import 'kit.dart';

/// A filter that opens its own dialog; [count] > 0 when it is on.
class CodexFilter {
  const CodexFilter(this.icon, this.label, this.count, this.onTap, this.onClear);
  final IconData icon;
  final String label;
  final int count;
  final VoidCallback? onTap;
  final VoidCallback onClear;
}

class CodexRecent {
  const CodexRecent(this.name, this.art, this.onTap);
  final String name;
  final ArtSource art;
  final VoidCallback onTap;
}

class CodexIndex extends StatelessWidget {
  const CodexIndex({
    super.key,
    required this.page,
    required this.search,
    required this.searching,
    required this.count,
    required this.categories,
    required this.category,
    required this.onCategory,
    required this.filters,
    required this.sortLabel,
    required this.sorts,
    required this.onCreate,
    required this.recent,
    required this.scroll,
    required this.itemCount,
    required this.itemBuilder,
    required this.emptyText,
  });

  /// A page of its own (phone), not a column beside a page.
  final bool page;
  final TextEditingController search;
  final bool searching;
  final String count, sortLabel, emptyText;

  /// Quick picks; null is everything.
  final List<(String?, String)> categories;
  final String? category;
  final ValueChanged<String?> onCategory;
  final List<CodexFilter> filters;
  final List<StyledAction> sorts;
  final VoidCallback? onCreate;
  final List<CodexRecent> recent;
  final ScrollController scroll;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final l10n = L10n.of(context)!;
    final m = page ? 20.0 : 16.0;
    final pad = MediaQuery.paddingOf(context);
    return CustomScrollView(
      controller: scroll,
      scrollCacheExtent: const ScrollCacheExtent.pixels(500),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(m, page ? pad.top + 4 : 14, m, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _head(p, l10n),
                SizedBox(height: page ? 14 : 8),
                _searchField(p, l10n),
                if (recent.isNotEmpty && !searching) ...[
                  SizedBox(height: page ? 18 : 12),
                  _recent(p, l10n),
                ],
                SizedBox(height: page ? 12 : 8),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: m),
            child: StyledTabs<String?>(
              tabs: categories,
              current: category,
              onSelect: onCategory,
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(m, 6, m, 4),
            child: _filterLine(p),
          ),
        ),
        if (itemCount == 0)
          SliverToBoxAdapter(
            child: StyledEmpty(icon: Icons.search_off, text: emptyText),
          )
        else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              page ? 20 : 16,
              0,
              page ? 20 : 16,
              pad.bottom + 20,
            ),
            sliver: SliverList.builder(
              itemCount: itemCount,
              itemBuilder: itemBuilder,
            ),
          ),
      ],
    );
  }

  Widget _head(DmToolColors p, L10n l10n) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Expanded(
        child: StyledTitle(
          l10n.tabDatabase,
          size: page ? null : (p.isBook ? 26 : 20),
          color: p.isBook ? p.headInk : null,
          maxLines: 1,
        ),
      ),
      if (onCreate != null)
        p.isBook
            ? BookLink(l10n.codexNewCard, onTap: onCreate, size: page ? 17 : 15)
            : StyledSoftButton(
                icon: Icons.add,
                label: page ? l10n.codexNewCard : null,
                tooltip: l10n.codexNewCard,
                onTap: onCreate,
                height: page ? 42 : 36,
              ),
    ],
  );

  Widget _searchField(DmToolColors p, L10n l10n) {
    final line = OutlineInputBorder(
      borderRadius: p.buttonRadius,
      borderSide: BorderSide.none,
    );
    return TextField(
      controller: search,
      style: TextStyle(
        fontFamily: p.headingFont,
        fontSize: page ? (p.isBook ? 18 : 15) : (p.isBook ? 16 : 13.5),
        color: p.tabActiveText,
      ),
      decoration: InputDecoration(
        hintText: page ? l10n.codexSearchHint : l10n.lblSearch,
        hintStyle: TextStyle(
          fontStyle: p.isBook ? FontStyle.italic : null,
          color: p.sidebarLabelSecondary,
        ),
        prefixIcon: Icon(
          Icons.search,
          size: 21,
          color: p.sidebarLabelSecondary,
        ),
        prefixIconConstraints: BoxConstraints(
          minWidth: p.isBook ? 32 : 46,
          minHeight: 40,
        ),
        suffixIcon: searching
            ? IconButton(
                icon: const Icon(Icons.close, size: 18),
                onPressed: search.clear,
              )
            : null,
        isDense: true,
        filled: p.isGallery,
        fillColor: p.sidebarFilterBg,
        contentPadding: EdgeInsets.symmetric(vertical: page ? 13 : 9),
        border: p.isGallery ? line : null,
        enabledBorder: p.isGallery
            ? line
            : UnderlineInputBorder(
                borderSide: BorderSide(color: p.tabActiveText, width: 1.5),
              ),
        focusedBorder: p.isGallery
            ? line
            : UnderlineInputBorder(
                borderSide: BorderSide(color: p.headInk, width: 2.5),
              ),
      ),
    );
  }

  Widget _recent(DmToolColors p, L10n l10n) {
    final caption = StyledCaption(
      l10n.codexRecent,
      strong: true,
      size: page ? null : 13,
    );
    if (p.isBook) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          caption,
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final (i, r) in recent.indexed) ...[
                  if (i > 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 9),
                      child: Text('·', style: TextStyle(color: p.headInk)),
                    ),
                  BookLink(
                    r.name,
                    onTap: r.onTap,
                    color: p.tabActiveText,
                    size: page ? 16 : 14.5,
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    }
    final d = page ? 68.0 : 48.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        caption,
        const SizedBox(height: 8),
        SizedBox(
          height: d + 22,
          child: TightText(child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: recent.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final r = recent[i];
              return InkWell(
                onTap: r.onTap,
                borderRadius: p.r(10),
                child: SizedBox(
                  width: d,
                  child: Column(
                    children: [
                      StyledPlate(r.art, width: d, height: d, radius: 10),
                      const SizedBox(height: 4),
                      Text(
                        r.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: p.tabActiveText,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          )),
        ),
      ],
    );
  }

  Widget _filterLine(DmToolColors p) {
    final quiet = p.sidebarLabelSecondary;
    Widget word(String text, {bool on = false, IconData? icon}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: on ? p.accentInk : quiet),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: TextStyle(
              fontFamily: p.uiFont,
              fontSize: p.isBook ? 14.5 : 12.5,
              fontWeight: FontWeight.bold,
              color: on ? p.accentInk : quiet,
            ),
          ),
        ],
      ),
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          StyledCaption(count, size: p.isBook ? 14.5 : 12.5),
          const SizedBox(width: 14),
          for (final f in filters) ...[
            InkWell(
              onTap: f.onTap,
              child: word(
                f.count > 0 ? '${f.label} (${f.count})' : f.label,
                on: f.count > 0,
                icon: f.icon,
              ),
            ),
            if (f.count > 0)
              InkWell(
                onTap: f.onClear,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(Icons.close, size: 15, color: p.accentInk),
                ),
              ),
            const SizedBox(width: 12),
          ],
          StyledMoreButton(
            actions: sorts,
            child: word(sortLabel, icon: Icons.sort),
          ),
        ],
      ),
    );
  }
}

/// One card in the index.
class CodexRow extends StatelessWidget {
  const CodexRow({
    super.key,
    required this.name,
    required this.category,
    required this.source,
    required this.art,
    required this.color,
    this.page = false,
    this.letter,
    this.pinned = false,
    this.shared = false,
    this.onTap,
  });
  final String name, category, source;
  final ArtSource art;
  final Color color;
  final bool page, pinned, shared;

  /// Set on the first card of a letter (Rulebook).
  final String? letter;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final marks = [
      if (pinned) Icons.push_pin,
      if (shared) Icons.public,
    ];
    final markRow = [
      for (final m in marks)
        Padding(
          padding: const EdgeInsets.only(left: 5),
          child: Icon(m, size: 13, color: p.headInk),
        ),
    ];
    return p.isBook ? _entry(p, markRow) : _row(p, markRow);
  }

  Widget _entry(DmToolColors p, List<Widget> marks) => InkWell(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: BoxConstraints(minHeight: page ? 42 : 34),
      child: Row(
        children: [
          SizedBox(
            width: page ? 24 : 20,
            child: letter == null
                ? null
                : Text(
                    letter!,
                    style: TextStyle(
                      fontFamily: p.headingFont,
                      fontSize: page ? 22 : 18,
                      height: 1,
                      fontWeight: FontWeight.bold,
                      color: p.headInk,
                    ),
                  ),
          ),
          // The leader runs behind the whole line; the words cover it.
          Expanded(
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Positioned.fill(
                  top: page ? 21 : 18,
                  child: CustomPaint(painter: _Leader(p.sidebarLabelSecondary)),
                ),
                Container(
                  color: p.canvasBg,
                  padding: const EdgeInsets.only(right: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: p.headingFont,
                            fontSize: page ? 18 : 15.5,
                            color: p.tabActiveText,
                          ),
                        ),
                      ),
                      ...marks,
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: page ? 130 : 96),
            child: Text(
              category,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: p.headingFont,
                fontStyle: FontStyle.italic,
                fontSize: page ? 15.5 : 14,
                color: p.sidebarLabelSecondary,
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _row(DmToolColors p, List<Widget> marks) {
    final d = page ? 52.0 : 38.0;
    return InkWell(
      onTap: onTap,
      borderRadius: p.r(10),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: page ? 6 : 4),
        child: Row(
          children: [
            // A card without a picture wears its category's colour.
            if (art.isEmpty)
              Container(
                width: d,
                height: d,
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                    color.withValues(alpha: 0.18),
                    p.featureCardBg,
                  ),
                  borderRadius: p.r(10),
                ),
                child: Icon(
                  art.icon,
                  size: d * 0.42,
                  color: p.readable(color, on: p.featureCardBg, ratio: 3),
                ),
              )
            else
              StyledPlate(art, width: d, height: d, radius: 10),
            SizedBox(width: page ? 13 : 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: page ? 15.5 : 13.5,
                            height: 1.25,
                            fontWeight: FontWeight.bold,
                            color: p.tabActiveText,
                          ),
                        ),
                      ),
                      ...marks,
                    ],
                  ),
                  StyledCaption(
                    [category, if (source.isNotEmpty) source].join(' · '),
                    size: page ? 12.5 : 11.5,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Leader extends CustomPainter {
  const _Leader(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final dot = Paint()
      ..color = color.withValues(alpha: 0.55)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    // Dots sit on one grid, so the leaders of the rows line up. One call for
    // the line: a page shows some nine hundred dots.
    canvas.drawPoints(PointMode.points, [
      for (var x = size.width; x > 0; x -= 6) Offset(x, 1),
    ], dot);
  }

  @override
  bool shouldRepaint(_Leader old) => old.color != color;
}
