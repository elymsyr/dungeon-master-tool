// A long form taken one step at a time in the Rulebook and Gallery layouts:
// only the open step is on the page, the way on and back is at the thumb and
// the whole list is one tap away (always open at the side on wide screens).
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/dm_tool_colors.dart';
import 'kit.dart';
import 'nav.dart';
import 'world_frame.dart';

class Chapter {
  const Chapter(this.label, this.child, {this.done = false});
  final String label;
  final Widget child;

  /// Nothing is missing in it.
  final bool done;
}

String romanNumeral(int n) {
  const parts = [(10, 'X'), (9, 'IX'), (5, 'V'), (4, 'IV'), (1, 'I')];
  final out = StringBuffer();
  for (final (v, s) in parts) {
    while (n >= v) {
      out.write(s);
      n -= v;
    }
  }
  return out.toString();
}

class StyledChapters extends StatefulWidget {
  const StyledChapters({
    super.key,
    required this.title,
    required this.chapters,
    required this.current,
    required this.onSelect,
    required this.onNext,
    required this.onBack,
    required this.onClose,
    required this.finishLabel,
    this.busy = false,
  });
  final String title, finishLabel;
  final List<Chapter> chapters;
  final int current;
  final ValueChanged<int> onSelect;
  final VoidCallback onNext, onBack, onClose;
  final bool busy;

  @override
  State<StyledChapters> createState() => _StyledChaptersState();
}

class _StyledChaptersState extends State<StyledChapters> {
  final _scroll = ScrollController();

  /// The furthest step seen: a step is only ticked once it was visited.
  late int _seen = widget.current;

  StyledChapters get w => widget;
  Chapter get _open => w.chapters[w.current];
  bool get _last => w.current == w.chapters.length - 1;
  bool _ticked(int i) => i != w.current && i <= _seen && w.chapters[i].done;

  @override
  void didUpdateWidget(StyledChapters old) {
    super.didUpdateWidget(old);
    if (old.current == w.current) return;
    if (w.current > _seen) _seen = w.current;
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final l10n = L10n.of(context)!;
    final close = MaterialLocalizations.of(context).closeButtonTooltip;
    final onClose = w.busy ? null : w.onClose;

    final page = SingleChildScrollView(
      controller: _scroll,
      padding: EdgeInsets.fromLTRB(
        pageMargin(context),
        8,
        pageMargin(context),
        40,
      ),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _head(p),
              KeyedSubtree(key: ValueKey(w.current), child: _open.child),
            ],
          ),
        ),
      ),
    );

    if (styledWide(context)) {
      if (p.isBook) {
        return Scaffold(
          body: Row(
            children: [
              BookSpine(
                head: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      onTap: onClose,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 10, right: 8),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.close,
                              size: 16,
                              color: p.onBinding.withValues(alpha: 0.75),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              close,
                              style: TextStyle(
                                fontFamily: p.uiFont,
                                fontSize: 14,
                                fontWeight: FontWeight.normal,
                                color: p.onBinding.withValues(alpha: 0.75),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Text(
                      w.title,
                      style: TextStyle(
                        fontFamily: p.headingFont,
                        fontSize: 22,
                        height: 1.15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                entries: const [],
                selected: -1,
                onSelect: (_) {},
                extra: [
                  for (var i = 0; i < w.chapters.length; i++)
                    _entry(p, i, () => w.onSelect(i), ink: p.onBinding),
                ],
                foot: const [],
              ),
              Expanded(
                child: SafeArea(
                  left: false,
                  child: Column(
                    children: [
                      const SizedBox(height: 28),
                      Expanded(child: page),
                      _foot(p, l10n),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      }
      return Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              StyledTopBar(
                leading: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.close),
                      tooltip: close,
                      onPressed: onClose,
                    ),
                    _barTitle(p, 15),
                    const SizedBox(width: 16),
                  ],
                ),
              ),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 268,
                      margin: const EdgeInsets.fromLTRB(20, 6, 0, 14),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: p.featureCardBg,
                        borderRadius: p.r(12),
                      ),
                      child: SingleChildScrollView(child: _list(p, w.onSelect)),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Expanded(child: page),
                          _foot(p, l10n),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kStyledTopBar),
        child: SafeArea(
          bottom: false,
          child: StyledTopBar(
            leading: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: close,
                  onPressed: onClose,
                ),
                Flexible(child: _barTitle(p, p.isBook ? 18 : 14.5)),
                const SizedBox(width: 14),
              ],
            ),
            actions: [
              IconButton(
                icon: Icon(p.isBook ? Icons.toc : Icons.checklist),
                tooltip: l10n.chaptersAll,
                onPressed: _openList,
              ),
            ],
          ),
        ),
      ),
      body: page,
      bottomNavigationBar: _foot(p, l10n),
    );
  }

  Widget _sized(bool wide, Widget child) => wide
      ? SizedBox(width: 280, child: child)
      : Expanded(child: child);

  Widget _barTitle(DmToolColors p, double size) => Text(
    w.title,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontFamily: p.headingFont,
      fontSize: size,
      height: 1.15,
      fontWeight: FontWeight.bold,
    ),
  );

  Widget _head(DmToolColors p) {
    final n = w.chapters.length;
    if (p.isBook) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${romanNumeral(w.current + 1)} / ${romanNumeral(n)}',
              style: TextStyle(
                fontFamily: p.headingFont,
                fontSize: 17,
                color: p.sidebarLabelSecondary,
              ),
            ),
            const SizedBox(height: 4),
            StyledTitle(_open.label, size: 38, color: p.headInk),
            const SizedBox(height: 10),
            BookRule(heavy: true, color: p.headInk),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The list at the side already shows how far this is.
          if (!styledWide(context)) Row(
            children: [
              for (var i = 0; i < n; i++)
                Expanded(
                  child: Semantics(
                    label: w.chapters[i].label,
                    button: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: w.busy ? null : () => w.onSelect(i),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(i == 0 ? 0 : 2, 10, 2, 16),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          height: 5,
                          decoration: BoxDecoration(
                            color: i == w.current
                                ? p.tabActiveText
                                : _ticked(i)
                                ? p.featureCardAccent
                                : p.tabActiveText.withValues(alpha: 0.16),
                            borderRadius: p.r(3),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          StyledTitle(_open.label, size: 34),
        ],
      ),
    );
  }

  Widget _entry(DmToolColors p, int i, VoidCallback onTap, {Color? ink}) {
    final on = i == w.current;
    final c = ink ?? p.tabActiveText;
    return InkWell(
      onTap: w.busy ? null : onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 42),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 7),
        color: on && p.isGallery ? c.withValues(alpha: 0.08) : null,
        child: Row(
          children: [
            SizedBox(
              width: 34,
              child: Text(
                p.isBook ? romanNumeral(i + 1) : '${i + 1}',
                style: TextStyle(
                  fontFamily: p.isBook ? p.headingFont : p.uiFont,
                  fontSize: p.isBook ? 15 : 13.5,
                  color: c.withValues(alpha: on ? 1 : 0.55),
                ),
              ),
            ),
            Expanded(
              child: Text(
                w.chapters[i].label,
                maxLines: 2,
                style: TextStyle(
                  fontFamily: p.isBook ? p.headingFont : p.uiFont,
                  fontSize: p.isBook ? 17 : 14.5,
                  height: 1.15,
                  fontWeight: on ? FontWeight.bold : FontWeight.normal,
                  color: c.withValues(alpha: on ? 1 : 0.78),
                ),
              ),
            ),
            if (_ticked(i))
              Icon(Icons.check, size: 17, color: c.withValues(alpha: 0.7)),
          ],
        ),
      ),
    );
  }

  Widget _list(DmToolColors p, ValueChanged<int> onTap) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < w.chapters.length; i++) _entry(p, i, () => onTap(i)),
    ],
  );

  Future<void> _openList() async {
    final p = paletteOf(context);
    final to = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: p.isBook ? p.canvasBg : p.featureCardBg,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 12),
          child: _list(p, (i) => Navigator.pop(ctx, i)),
        ),
      ),
    );
    if (to != null && mounted) w.onSelect(to);
  }

  /// Back and on. The button names what comes next.
  Widget _foot(DmToolColors p, L10n l10n) {
    final next = _last ? w.finishLabel : w.chapters[w.current + 1].label;
    final wide = styledWide(context);
    final bg = p.isBook && !wide ? p.bindingBg : p.canvasBg;
    final ink = p.isBook && !wide ? p.onBinding : p.tabActiveText;
    final fill = p.isBook
        ? p.readable(p.srdHeadingRed, on: bg, ratio: 2.2)
        : p.tabActiveText;
    final onFill = fill.computeLuminance() < 0.4 ? Colors.white : Colors.black;
    return Material(
      color: bg,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: wide ? pageMargin(context) : 16,
            vertical: wide ? 14 : 10,
          ),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Row(
                children: [
                  TextButton(
                    onPressed: w.busy ? null : w.onBack,
                    style: TextButton.styleFrom(
                      foregroundColor: ink,
                      minimumSize: const Size(72, 48),
                      textStyle: TextStyle(
                        fontFamily: p.uiFont,
                        fontSize: p.isBook ? 17 : 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: Text(
                      w.current == 0 ? l10n.btnCancel : l10n.btnBack,
                    ),
                  ),
                  if (wide) const Spacer() else const SizedBox(width: 10),
                  _sized(
                    wide,
                    FilledButton(
                      onPressed: w.busy ? null : w.onNext,
                      style: FilledButton.styleFrom(
                        backgroundColor: fill,
                        foregroundColor: onFill,
                        minimumSize: const Size(0, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: p.buttonRadius,
                        ),
                        textStyle: TextStyle(
                          fontFamily: p.uiFont,
                          fontSize: p.isBook ? 17 : 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      child: w.busy
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Flexible(
                                  child: Text(
                                    next,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(
                                  _last ? Icons.check : Icons.arrow_forward,
                                  size: 18,
                                ),
                              ],
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
