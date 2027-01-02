import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// A [Column] for long forms inside a `SingleChildScrollView`: what fills the
/// first screen is built at once, the rest in the frames right after, a few
/// pieces at a time, as many as the device manages without dropping a frame.
///
/// Opening a page this way costs many small frames instead of one long one.
/// Unlike a lazy list everything ends up built, so the scrollbar and the scroll
/// speed don't change as uneven rows come into view.
class SpreadColumn extends StatefulWidget {
  const SpreadColumn({
    super.key,
    required this.children,
    this.first = 6,
    this.page,
    this.crossAxisAlignment = CrossAxisAlignment.stretch,
    this.boundaries = false,
  });

  final List<Widget> children;

  /// How many children the first frame builds; enough to fill a screen.
  final int first;

  /// What the column shows. Another page starts from the first screen again.
  final Object? page;
  final CrossAxisAlignment crossAxisAlignment;

  /// Gives each child a [RepaintBoundary], so a scroll frame only recomposites.
  final bool boundaries;

  @override
  State<SpreadColumn> createState() => _SpreadColumnState();
}

class _SpreadColumnState extends State<SpreadColumn> {
  late int _built = widget.first;
  late final int _depth;

  bool get _done => _built >= widget.children.length;

  @override
  void initState() {
    super.initState();
    final outer = context.findAncestorStateOfType<_SpreadColumnState>();
    _depth = outer == null ? 0 : outer._depth + 1;
  }

  @override
  void didUpdateWidget(SpreadColumn old) {
    super.didUpdateWidget(old);
    if (old.page != widget.page) _built = widget.first;
  }

  @override
  void dispose() {
    _Turns.waiting.remove(this);
    super.dispose();
  }

  void _grow(int n) => setState(() => _built += n);

  @override
  Widget build(BuildContext context) {
    _Turns.started();
    if (!_done) _Turns.ask(this);
    return Column(
      crossAxisAlignment: widget.crossAxisAlignment,
      children: [
        for (final c in widget.children.take(
          math.min(_built, widget.children.length),
        ))
          widget.boundaries ? RepaintBoundary(child: c) : c,
      ],
    );
  }
}

/// One column grows per frame, however many are on the page: the inner ones
/// first, so that what is already on screen is not pushed down later.
abstract final class _Turns {
  static final waiting = <_SpreadColumnState>[];
  static final _frame = Stopwatch();
  static bool _asked = false;
  static int _step = 2;

  static void started() {
    if (!_frame.isRunning) _frame.start();
  }

  static void ask(_SpreadColumnState s) {
    if (!waiting.contains(s)) waiting.add(s);
    if (_asked) return;
    _asked = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _next());
  }

  static void _next() {
    _asked = false;
    final cost = _frame.elapsedMilliseconds;
    _frame
      ..stop()
      ..reset();
    if (cost < 4) {
      _step = math.min(_step + 1, 8);
    } else if (cost > 8) {
      _step = math.max(_step ~/ 2, 1);
    }
    waiting.removeWhere((s) => !s.mounted || s._done);
    if (waiting.isEmpty) return;
    var next = waiting.first;
    for (final s in waiting) {
      if (s._depth > next._depth) next = s;
    }
    waiting.remove(next);
    next._grow(_step);
    // The others are not rebuilt by this and keep their place in the line.
    if (waiting.isNotEmpty && !_asked) {
      _asked = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _next());
    }
  }
}
