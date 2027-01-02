import 'package:flutter/material.dart';

import '../../theme/dm_tool_colors.dart';

/// Lifts the small print of a dense tool (forms, editors, dialogs) in the
/// Rulebook and Gallery, whose faces run smaller than the classic one and
/// whose pages are read at arm's length. Large text keeps its size.
class ReadingText extends StatelessWidget {
  const ReadingText({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).extension<DmToolColors>();
    final mq = MediaQuery.of(context);
    if (p == null || !p.isStyled || mq.textScaler is _ReadingScaler) return child;
    return MediaQuery(
      data: mq.copyWith(
        textScaler: _ReadingScaler(mq.textScaler, p.isBook ? 1.22 : 1.1),
      ),
      child: child,
    );
  }
}

/// Text in a place that cannot grow (a tab bar, six scores in a row): it
/// follows the phone's text size only part of the way.
class TightText extends StatelessWidget {
  const TightText({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      MediaQuery.withClampedTextScaling(maxScaleFactor: 1.1, child: child);
}

class _ReadingScaler extends TextScaler {
  const _ReadingScaler(this.base, this.boost);
  final TextScaler base;
  final double boost;

  static const _small = 13.0, _large = 21.0;

  @override
  double scale(double fontSize) {
    final size = fontSize <= _small
        ? fontSize * boost
        : fontSize >= _large
        ? fontSize
        // Joins the two without a jump.
        : _small * boost +
              (fontSize - _small) *
                  (_large - _small * boost) /
                  (_large - _small);
    return base.scale(size);
  }

  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => base.textScaleFactor;

  @override
  bool operator ==(Object other) =>
      other is _ReadingScaler && other.base == base && other.boost == boost;

  @override
  int get hashCode => Object.hash(base, boost);
}
