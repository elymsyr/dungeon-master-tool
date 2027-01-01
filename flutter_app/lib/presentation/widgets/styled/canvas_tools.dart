import 'package:flutter/material.dart';

import '../../theme/dm_tool_colors.dart';
import 'kit.dart';
import 'world_frame.dart';

/// Where the tools of a map stand: clear of the top row, the navigation and
/// the dice, all of which may lie over it.
EdgeInsets canvasInsets(BuildContext context) {
  final p = paletteOf(context);
  final safe = MediaQuery.paddingOf(context);
  final wide = styledWide(context);
  return EdgeInsets.fromLTRB(
    16 + safe.left,
    12 + safe.top,
    (p.isGallery && wide ? 18 : 16) + safe.right,
    (p.isGallery && wide ? 78 : 16) + safe.bottom,
  );
}

/// A tool lying on a map: a square of the page (Rulebook), a dark or light
/// glass button (Gallery). With a [label] it is a pill.
class CanvasButton extends StatelessWidget {
  const CanvasButton({
    super.key,
    required this.icon,
    required this.onTap,
    required this.tooltip,
    this.label,
    this.on = false,
    this.child,
    this.size = 46,
  });
  final IconData icon;
  final VoidCallback? onTap;
  final String tooltip;
  final String? label;
  final bool on;

  /// Drawn in place of [icon] (a pen colour, a line width).
  final Widget? child;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final bg = on
        ? p.tabActiveText
        : p.isBook
        ? p.canvasBg
        : Color.alphaBlend(
            p.featureCardBg.withValues(alpha: 0.9),
            p.canvasBg,
          ).withValues(alpha: 0.92);
    final ink = on ? inkOn(bg) : p.tabActiveText;
    final r = p.buttonRadius;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: bg,
        elevation: p.isGallery ? 3 : 0,
        shape: RoundedRectangleBorder(
          borderRadius: r,
          side: BorderSide(
            color: p.isBook
                ? p.tabActiveText.withValues(alpha: 0.55)
                : p.tabActiveText.withValues(alpha: 0.12),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: size,
            constraints: BoxConstraints(minWidth: size),
            padding: EdgeInsets.symmetric(horizontal: label == null ? 0 : 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                child ?? Icon(icon, size: 21, color: ink),
                if (label != null) ...[
                  const SizedBox(width: 8),
                  Text(
                    label!,
                    style: TextStyle(
                      fontFamily: p.uiFont,
                      fontSize: p.isBook ? 16 : 14,
                      fontWeight: FontWeight.bold,
                      color: ink,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The tools of a map, one under the other at the thumb.
class CanvasToolColumn extends StatelessWidget {
  const CanvasToolColumn({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      for (final (i, c) in children.indexed) ...[
        if (i > 0) const SizedBox(height: 8),
        c,
      ],
    ],
  );
}

/// A short line lying on a map (what the next tap will do).
class CanvasNote extends StatelessWidget {
  const CanvasNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: p.tabActiveText,
        borderRadius: p.r(12),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: p.uiFont,
          fontSize: p.isBook ? 15 : 13.5,
          fontWeight: FontWeight.w600,
          color: inkOn(p.tabActiveText),
        ),
      ),
    );
  }
}

/// What a canvas shows before there is anything on it.
class CanvasEmpty extends StatelessWidget {
  const CanvasEmpty({
    super.key,
    required this.icon,
    required this.text,
    this.action,
  });
  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 340),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [StyledEmpty(icon: icon, text: text), ?action],
        ),
      ),
    ),
  );
}

/// Opens a sheet with the switches of a map.
Future<void> showCanvasSheet(
  BuildContext context, {
  required WidgetBuilder builder,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  constraints: const BoxConstraints(maxWidth: 520),
  builder: (ctx) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      child: builder(ctx),
    ),
  ),
);

/// A line with a switch at its end.
class SwitchLine extends StatelessWidget {
  const SwitchLine({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.dot,
  });
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final Color? dot;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return InkWell(
      onTap: () => onChanged(!value),
      child: SizedBox(
        height: 50,
        child: Row(
          children: [
            if (dot != null) ...[
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: p.bodyFont,
                  fontSize: p.isBook ? 18 : 15.5,
                  color: p.tabActiveText,
                ),
              ),
            ),
            Switch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}
