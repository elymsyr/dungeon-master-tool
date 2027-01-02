// The shell around an open world, package or player view in the Rulebook and
// Gallery layouts. On a phone the navigation is at the foot and the dice sit
// beside it on every tab, so nothing floats over the text. On wide screens the
// Rulebook keeps its spine on the left and the Gallery a glass row on top;
// both can open an index on the left and a panel on the right.
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/dm_tool_colors.dart';
import '../dice/dice_fab.dart';
import 'kit.dart';
import 'nav.dart';

/// Wide enough for the spine or the glass row with panels at the sides.
bool styledWide(BuildContext context) {
  final s = MediaQuery.sizeOf(context);
  return s.shortestSide >= 600 && s.width >= 900;
}

/// The dice, at the thumb: a wax seal on the binding or a round glass button.
class DiceSeal extends StatelessWidget {
  const DiceSeal({super.key, this.size});
  final double? size;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final d = size ?? (p.isBook ? 44 : 60);
    final bg = p.isBook
        ? p.readable(p.srdHeadingRed, on: p.bindingBg, ratio: 2.2)
        : p.tabActiveText;
    final ink = inkOn(bg);
    return DiceFab(
      builder: (open) => Tooltip(
        message: L10n.of(context)!.diceRollerTooltip,
        child: Material(
          color: bg,
          shape: p.corner == CornerStyle.none
              ? const RoundedRectangleBorder()
              : const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: open,
            child: SizedBox.square(
              dimension: d,
              child: Icon(Icons.casino_outlined, size: d * 0.5, color: ink),
            ),
          ),
        ),
      ),
    );
  }
}

/// A side panel that can be opened (PDF, soundpad, characters).
class FramePanel {
  const FramePanel(this.icon, this.label, this.onTap, {this.open = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool open;
}

class StyledWorldFrame extends StatelessWidget {
  const StyledWorldFrame({
    super.key,
    required this.title,
    required this.onBack,
    required this.backTooltip,
    required this.entries,
    required this.selected,
    required this.onSelect,
    required this.tools,
    required this.more,
    required this.body,
    this.overArt = false,
    this.onMenu,
    this.index,
    this.indexOpen = false,
    this.onToggleIndex,
    this.panels = const [],
    this.panel,
    this.panelOpen = false,
    this.dice = true,
  });
  final String title, backTooltip;
  final VoidCallback onBack;
  final List<NavEntry> entries;
  final int selected;
  final ValueChanged<int> onSelect;

  /// Icon buttons of the top row, and the rest behind "...".
  final List<Widget> tools;
  final List<StyledAction> Function() more;
  final Widget body;

  /// The page starts with a picture, so the top row lies over it without the
  /// world's name (Gallery, phone).
  final bool overArt;

  /// Phone on its side: the navigation opens from the top row.
  final VoidCallback? onMenu;

  final Widget? index, panel;
  final bool indexOpen, panelOpen, dice;
  final VoidCallback? onToggleIndex;
  final List<FramePanel> panels;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return styledWide(context)
        ? (p.isBook ? _bookWide(context, p) : _galleryWide(context, p))
        : _phone(context, p);
  }

  Widget _name(DmToolColors p, double size, {int lines = 1}) => Text(
    title,
    maxLines: lines,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontFamily: p.headingFont,
      fontSize: size,
      height: 1.15,
      fontWeight: FontWeight.bold,
    ),
  );

  Widget _phone(BuildContext context, DmToolColors p) {
    final landscape = onMenu != null;
    final back = IconButton(
      icon: Icon(landscape ? Icons.menu : Icons.arrow_back),
      tooltip: landscape ? L10n.of(context)!.mainMenu : backTooltip,
      onPressed: onMenu ?? onBack,
    );
    final bar = SafeArea(
      bottom: false,
      child: StyledTopBar(
        leading: overArt && p.isGallery
            ? back
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  back,
                  Flexible(child: _name(p, p.isBook ? 18 : 14.5)),
                  const SizedBox(width: 14),
                ],
              ),
        actions: [
          ...tools,
          if (landscape && dice)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4),
              child: DiceSeal(size: 36),
            ),
          StyledMoreButton(builder: more),
        ],
      ),
    );
    return Scaffold(
      extendBody: p.isGallery,
      extendBodyBehindAppBar: p.isGallery,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kStyledTopBar),
        child: bar,
      ),
      body: p.isGallery
          ? _ScrimOnScroll(
              page: (selected, overArt),
              child: RepaintBoundary(child: body),
            )
          : RepaintBoundary(child: body),
      bottomNavigationBar: landscape || entries.length < 2
          ? null
          : StyledBottomNav(
              entries: entries,
              selected: selected,
              onSelect: onSelect,
              trailing: dice ? const DiceSeal() : null,
            ),
    );
  }

  /// Index, page and panel next to each other. The index gives way when the
  /// panel would leave the page too narrow.
  Widget _columns(Widget Function(Widget) frame, {Widget? divider}) =>
      LayoutBuilder(
        builder: (context, box) {
          final crowded = panelOpen && box.maxWidth < 1180;
          return Row(
            children: [
              if (index != null && indexOpen && !crowded) ...[
                frame(index!),
                ?divider,
              ],
              Expanded(child: RepaintBoundary(child: body)),
              if (panel != null) ...[
                if (panelOpen) ?divider,
                Offstage(offstage: !panelOpen, child: frame(panel!)),
              ],
            ],
          );
        },
      );

  Widget _bookWide(BuildContext context, DmToolColors p) {
    Widget aside(FramePanel e) => InkWell(
      onTap: e.onTap,
      child: SizedBox(
        height: 40,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Row(
            children: [
              Icon(
                e.icon,
                size: 18,
                color: p.onBinding.withValues(alpha: e.open ? 1 : 0.7),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  e.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: p.uiFont,
                    fontSize: 15.5,
                    fontWeight: e.open ? FontWeight.bold : FontWeight.normal,
                    color: p.onBinding.withValues(alpha: e.open ? 1 : 0.72),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Scaffold(
      body: Row(
        children: [
          BookSpine(
            head: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  onTap: onBack,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10, right: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.arrow_back,
                          size: 16,
                          color: p.onBinding.withValues(alpha: 0.75),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            backTooltip,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: p.uiFont,
                              fontSize: 14,
                              fontWeight: FontWeight.normal,
                              color: p.onBinding.withValues(alpha: 0.75),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                _name(p, 21, lines: 3),
              ],
            ),
            entries: entries,
            selected: selected,
            onSelect: onSelect,
            extra: [
              if (index != null && onToggleIndex != null)
                aside(
                  FramePanel(
                    Icons.toc,
                    L10n.of(context)!.codexIndex,
                    onToggleIndex!,
                    open: indexOpen,
                  ),
                ),
              for (final e in panels) aside(e),
            ],
            foot: [
              if (dice)
                const Padding(
                  padding: EdgeInsets.fromLTRB(8, 0, 90, 12),
                  child: DiceSeal(size: 48),
                ),
              ...tools,
              IconTheme.merge(
                data: IconThemeData(color: p.onBinding),
                child: StyledMoreButton(
                  builder: more,
                  child: Padding(
                    padding: const EdgeInsets.all(9),
                    child: Icon(
                      Icons.more_horiz,
                      size: 20,
                      color: p.onBinding.withValues(alpha: 0.85),
                    ),
                  ),
                ),
              ),
            ],
          ),
          Expanded(
            child: SafeArea(
              left: false,
              child: _columns(
                (w) => w,
                divider: VerticalDivider(width: 1, color: p.sidebarDivider),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _galleryWide(BuildContext context, DmToolColors p) {
    final narrow = MediaQuery.sizeOf(context).width < 1280;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            StyledTopBar(
              leading: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back),
                    tooltip: backTooltip,
                    onPressed: onBack,
                  ),
                  if (index != null && onToggleIndex != null)
                    IconButton(
                      icon: Icon(indexOpen ? Icons.menu_open : Icons.menu),
                      tooltip: L10n.of(context)!.codexIndex,
                      onPressed: onToggleIndex,
                    ),
                  const SizedBox(width: 4),
                  Flexible(child: _name(p, 15)),
                  const SizedBox(width: 16),
                ],
              ),
              center: entries.length < 2
                  ? const SizedBox(width: 8)
                  : GlassNav(
                      entries: entries,
                      selected: selected,
                      onSelect: onSelect,
                      iconsOnly: narrow,
                    ),
              actions: [
                for (final e in panels)
                  IconButton(
                    icon: Icon(e.icon),
                    tooltip: e.label,
                    color: e.open ? p.accentInk : null,
                    onPressed: e.onTap,
                  ),
                if (panels.isNotEmpty)
                  Container(
                    width: 1,
                    height: 20,
                    margin: const EdgeInsets.symmetric(horizontal: 5),
                    color: p.sidebarDivider,
                  ),
                ...tools,
                StyledMoreButton(builder: more),
              ],
            ),
            Expanded(
              child: Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
                    child: _columns(
                      (w) => Container(
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          color: p.featureCardBg,
                          borderRadius: p.r(12),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: w,
                      ),
                    ),
                  ),
                  if (dice)
                    const Positioned(
                      right: 28,
                      bottom: 28,
                      child: DiceSeal(size: 54),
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

/// Darkens the page under the floating top row once it has scrolled there.
class _ScrimOnScroll extends StatefulWidget {
  const _ScrimOnScroll({required this.page, required this.child});

  /// Which page is open: each keeps its own scroll position.
  final Object page;
  final Widget child;

  @override
  State<_ScrimOnScroll> createState() => _ScrimOnScrollState();
}

class _ScrimOnScrollState extends State<_ScrimOnScroll> {
  final _on = ValueNotifier(false);
  final _scrolled = <Object, bool>{};

  @override
  void didUpdateWidget(_ScrimOnScroll old) {
    super.didUpdateWidget(old);
    if (old.page != widget.page) _on.value = _scrolled[widget.page] ?? false;
  }

  @override
  void dispose() {
    _on.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bg = paletteOf(context).canvasBg;
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.axis == Axis.vertical) {
          _on.value = _scrolled[widget.page] = n.metrics.pixels > 90;
        }
        return false;
      },
      child: Stack(
        children: [
          widget.child,
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: MediaQuery.paddingOf(context).top + 84,
            child: IgnorePointer(
              child: ValueListenableBuilder(
                valueListenable: _on,
                builder: (_, on, child) => AnimatedOpacity(
                  opacity: on ? 1 : 0,
                  duration: const Duration(milliseconds: 180),
                  child: child,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0, 0.6, 1],
                      colors: [
                        bg,
                        bg.withValues(alpha: 0.8),
                        bg.withValues(alpha: 0),
                      ],
                    ),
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
