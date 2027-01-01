import 'package:flutter/material.dart';

import '../../theme/dm_tool_colors.dart';

/// The frame a field draws itself in: a padded [Card] in the classic layout,
/// nothing in the Rulebook and the Gallery, where the page sets the margins.
class FieldCard extends StatelessWidget {
  const FieldCard({super.key, this.margin, this.child});
  final EdgeInsetsGeometry? margin;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).extension<DmToolColors>();
    if (p == null || !p.isStyled) return Card(margin: margin, child: child);
    final c = child;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Material(
        type: MaterialType.transparency,
        child: c is Padding ? c.child : c,
      ),
    );
  }
}
