// Navigation of the Rulebook and Gallery layouts.
import 'package:flutter/material.dart';

import '../../theme/dm_tool_colors.dart';
import 'reading_text.dart';
import 'kit.dart';

class NavEntry {
  const NavEntry(this.icon, this.label, {this.badge = false});
  final IconData icon;
  final String label;
  final bool badge;
}

class _Dot extends StatelessWidget {
  const _Dot();
  @override
  Widget build(BuildContext context) => Container(
    width: 7,
    height: 7,
    margin: const EdgeInsets.only(left: 4),
    decoration: BoxDecoration(
      color: paletteOf(context).featureCardAccent,
      shape: BoxShape.circle,
    ),
  );
}

/// Phone navigation: bookmarks hanging from the binding (Rulebook), or a
/// glass bar floating over the page (Gallery). More than five entries scroll.
class StyledBottomNav extends StatefulWidget {
  const StyledBottomNav({
    super.key,
    required this.entries,
    required this.selected,
    required this.onSelect,
    this.trailing,
  });
  final List<NavEntry> entries;
  final int selected;
  final ValueChanged<int> onSelect;

  /// Stays at the thumb while the entries scroll (the dice).
  final Widget? trailing;

  @override
  State<StyledBottomNav> createState() => _StyledBottomNavState();
}

class _StyledBottomNavState extends State<StyledBottomNav> {
  final _keys = <int, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(StyledBottomNav old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) _reveal();
  }

  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final ctx = _keys[widget.selected]?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.5,
        duration: const Duration(milliseconds: 200),
      );
    }
  });

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final scrolls = widget.entries.length > 5;
    final cells = [
      for (final (i, e) in widget.entries.indexed)
        KeyedSubtree(
          key: _keys[i] ??= GlobalKey(),
          child: Semantics(
            selected: i == widget.selected,
            button: true,
            child: InkWell(
              onTap: () => widget.onSelect(i),
              child: TightText(
                child: p.isBook
                    ? _bookmark(p, e, i == widget.selected, scrolls)
                    : _glassCell(p, e, i == widget.selected, scrolls),
              ),
            ),
          ),
        ),
    ];
    final row = scrolls
        // Fades out at both ends, so a cut word reads as "there is more".
        ? ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (r) {
              final edge = (18 / r.width).clamp(0.0, 0.4);
              return LinearGradient(
                colors: const [
                  Color(0x00000000),
                  Color(0xFF000000),
                  Color(0xFF000000),
                  Color(0x00000000),
                ],
                stops: [0, edge, 1 - edge, 1],
              ).createShader(r);
            },
            // A new width (first layout, another font) keeps the open tab in
            // view.
            child: NotificationListener<ScrollMetricsNotification>(
              onNotification: (_) {
                _reveal();
                return false;
              },
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(children: cells),
              ),
            ),
          )
        : Row(children: [for (final c in cells) Expanded(child: c)]);
    if (p.isBook) {
      return Material(
        color: p.bindingBg,
        child: SafeArea(
          top: false,
          child: widget.trailing == null
              ? row
              : Row(
                  children: [
                    Expanded(child: row),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(6, 0, 12, 0),
                      child: widget.trailing,
                    ),
                  ],
                ),
        ),
      );
    }
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: Row(
          children: [
            Expanded(
              child: Glass(
                radius: p.corner == CornerStyle.large
                    ? BorderRadius.circular(32)
                    : p.cbr,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: row,
              ),
            ),
            if (widget.trailing != null) ...[
              const SizedBox(width: 8),
              widget.trailing!,
            ],
          ],
        ),
      ),
    );
  }

  Widget _bookmark(DmToolColors p, NavEntry e, bool on, bool scrolls) =>
      Container(
        height: 58,
        padding: EdgeInsets.symmetric(horizontal: scrolls ? 13 : 2),
        // The ribbon hangs over the line of words without moving it.
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 20,
              height: on ? 15 : 0,
              decoration: BoxDecoration(
                color: p.readable(p.srdHeadingRed, on: p.bindingBg, ratio: 2.2),
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(p.rad(3)),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Center(
                // A scrolling bar is as wide as its words.
                widthFactor: scrolls ? 1 : null,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        e.label,
                        maxLines: 1,
                        style: TextStyle(
                          fontFamily: p.headingFont,
                          fontSize: 15.5,
                          fontWeight: on ? FontWeight.bold : FontWeight.normal,
                          color: p.onBinding.withValues(alpha: on ? 1 : 0.72),
                        ),
                      ),
                      if (e.badge) const _Dot(),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );

  Widget _glassCell(DmToolColors p, NavEntry e, bool on, bool scrolls) =>
      Container(
        height: 60,
        width: scrolls ? 72 : null,
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Badge(
              isLabelVisible: e.badge,
              smallSize: 8,
              backgroundColor: p.featureCardAccent,
              child: Icon(
                e.icon,
                size: 23,
                color: on ? p.accentInk : p.sidebarLabelSecondary,
              ),
            ),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                e.label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: on ? p.tabActiveText : p.sidebarLabelSecondary,
                ),
              ),
            ),
          ],
        ),
      );
}

/// The spine of the book on wide screens: brand, chapters, and the tools at
/// the foot, all on the binding.
class BookSpine extends StatelessWidget {
  const BookSpine({
    super.key,
    required this.head,
    required this.entries,
    required this.selected,
    required this.onSelect,
    this.foot = const [],
    this.extra = const [],
  });
  final Widget head;

  /// Under the chapters, after a rule: things that open beside the page.
  final List<Widget> extra;
  final List<NavEntry> entries;
  final int selected;
  final ValueChanged<int> onSelect;
  final List<Widget> foot;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final ribbon = p.readable(p.srdHeadingRed, on: p.bindingBg, ratio: 2.2);
    return Material(
      color: p.bindingBg,
      child: SafeArea(
        right: false,
        child: SizedBox(
          width: 196,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 12, 22),
                child: DefaultTextStyle.merge(
                  style: TextStyle(
                    fontFamily: p.headingFont,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: p.onBinding,
                  ),
                  child: head,
                ),
              ),
              for (final (i, e) in entries.indexed)
                InkWell(
                  onTap: () => onSelect(i),
                  child: SizedBox(
                    height: 46,
                    child: Row(
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: i == selected ? 14 : 0,
                          height: 24,
                          decoration: BoxDecoration(
                            color: ribbon,
                            borderRadius: BorderRadius.horizontal(
                              right: Radius.circular(p.rad(3)),
                            ),
                          ),
                        ),
                        SizedBox(width: i == selected ? 8 : 22),
                        Flexible(
                          child: Text(
                            e.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: p.headingFont,
                              fontSize: 18,
                              fontWeight: i == selected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              color: p.onBinding.withValues(
                                alpha: i == selected ? 1 : 0.72,
                              ),
                            ),
                          ),
                        ),
                        if (e.badge) const _Dot(),
                      ],
                    ),
                  ),
                ),
              if (extra.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 14, 22, 10),
                  child: BookRule(color: p.onBinding.withValues(alpha: 0.25)),
                ),
                ...extra,
              ],
              const Spacer(),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 8, 14),
                // Small print on the spine is light, whatever the palette.
                child: Theme(
                  data: Theme.of(context).copyWith(
                    extensions: [
                      p.copyWith(
                        sidebarLabelSecondary: p.onBinding.withValues(
                          alpha: 0.8,
                        ),
                        tabActiveText: p.onBinding,
                        tabText: p.onBinding,
                      ),
                    ],
                    popupMenuTheme: Theme.of(context).popupMenuTheme.copyWith(
                      iconColor: p.onBinding.withValues(alpha: 0.85),
                    ),
                  ),
                  child: IconButtonTheme(
                    data: IconButtonThemeData(
                      style: IconButton.styleFrom(
                        foregroundColor: p.onBinding.withValues(alpha: 0.85),
                        minimumSize: const Size(38, 38),
                        padding: EdgeInsets.zero,
                      ),
                    ),
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: foot,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The glass row of names in the Gallery's top bar on wide screens.
class GlassNav extends StatelessWidget {
  const GlassNav({
    super.key,
    required this.entries,
    required this.selected,
    required this.onSelect,
    this.iconsOnly = false,
  });
  final List<NavEntry> entries;
  final int selected;
  final ValueChanged<int> onSelect;
  final bool iconsOnly;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return Glass(
      padding: const EdgeInsets.all(3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, e) in entries.indexed)
            Tooltip(
              message: iconsOnly ? e.label : '',
              child: Material(
                color: i == selected ? p.tabActiveText : Colors.transparent,
                borderRadius: p.buttonRadius,
                child: InkWell(
                  borderRadius: p.buttonRadius,
                  onTap: () => onSelect(i),
                  child: Container(
                    height: 36,
                    alignment: Alignment.center,
                    padding: EdgeInsets.symmetric(
                      horizontal: iconsOnly ? 12 : 16,
                    ),
                    child: Row(
                      children: [
                        if (iconsOnly)
                          Icon(
                            e.icon,
                            size: 19,
                            color: i == selected
                                ? p.canvasBg
                                : p.tabActiveText,
                          )
                        else
                          Text(
                            e.label,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                              color: i == selected
                                  ? p.canvasBg
                                  : p.tabActiveText,
                            ),
                          ),
                        if (e.badge) const _Dot(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
