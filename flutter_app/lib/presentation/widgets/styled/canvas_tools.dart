import 'package:flutter/material.dart';

import '../../theme/dm_tool_colors.dart';
import 'kit.dart';
import 'world_frame.dart';

/// Height of [CanvasBar] on a phone, with the gap above it.
const double _barRoom = 62;

/// Where the tools of a map stand: clear of the top row, the navigation, the
/// dice and the [CanvasBar], all of which may lie over it.
EdgeInsets canvasInsets(BuildContext context) {
  final p = paletteOf(context);
  final safe = MediaQuery.paddingOf(context);
  final wide = styledWide(context);
  return EdgeInsets.fromLTRB(
    16 + safe.left,
    12 + safe.top + (wide ? _barRoom : 0),
    (p.isGallery && wide ? 18 : 16) + safe.right,
    (p.isGallery && wide ? 78 : 16) + safe.bottom + (wide ? 0 : _barRoom),
  );
}

/// One named tool of a map.
class CanvasTool {
  const CanvasTool(
    this.icon,
    this.label,
    this.onTap, {
    this.on = false,
    this.sign,
  });
  final IconData icon;
  final String label;

  /// Called with the button's own context, for a menu that opens beside it.
  final void Function(BuildContext)? onTap;
  final bool on;

  /// Drawn in place of [icon] (a pen colour, a line width).
  final Widget? sign;
}

/// Everything a map can do, by name: a strip over the navigation on a phone, a
/// row on top on wide screens. Put it in a [Stack].
class CanvasBar extends StatelessWidget {
  const CanvasBar({super.key, required this.tools});
  final List<CanvasTool> tools;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final wide = styledWide(context);
    final safe = MediaQuery.paddingOf(context);
    final row = Row(
      mainAxisSize: wide ? MainAxisSize.min : MainAxisSize.max,
      children: [
        for (final t in tools)
          if (wide)
            CanvasBarCell.tool(t)
          else
            Expanded(child: CanvasBarCell.tool(t, expand: true)),
      ],
    );
    if (wide) {
      return Positioned(
        left: 16 + safe.left,
        top: 10 + safe.top,
        child: Glass(
          radius: p.r(14),
          padding: const EdgeInsets.all(3),
          child: row,
        ),
      );
    }
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: p.isBook
          ? Material(
              color: p.canvasBg,
              shape: Border(top: BorderSide(color: p.sidebarDivider)),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  4 + safe.left, 2, 4 + safe.right, 2 + safe.bottom),
                child: row,
              ),
            )
          : Padding(
              padding: EdgeInsets.fromLTRB(
                12 + safe.left, 0, 12 + safe.right, 8 + safe.bottom),
              child: Glass(
                radius: p.r(14),
                padding: const EdgeInsets.all(2),
                child: row,
              ),
            ),
    );
  }
}

/// A sign with its name under it. In hand it is ruled (Rulebook) or filled
/// (Gallery).
class CanvasBarCell extends StatelessWidget {
  const CanvasBarCell({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.expand = false,
    this.sign,
  });

  CanvasBarCell.tool(CanvasTool t, {super.key, this.expand = false})
    : icon = t.icon,
      label = t.label,
      onTap = t.onTap,
      active = t.on,
      sign = t.sign;

  final IconData icon;
  final String label;
  final void Function(BuildContext)? onTap;
  final bool active, expand;
  final Widget? sign;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final filled = active && p.isGallery;
    final ink = filled
        ? inkOn(p.tabActiveText)
        : active
        ? p.headInk
        : p.tabActiveText;
    final color = onTap == null ? ink.withValues(alpha: 0.35) : ink;
    return Material(
      color: filled ? p.tabActiveText : Colors.transparent,
      borderRadius: p.r(14),
      child: InkWell(
        borderRadius: p.r(14),
        onTap: onTap == null ? null : () => onTap!(context),
        child: Container(
          constraints: BoxConstraints(minWidth: expand ? 0 : 58),
          height: 50,
          padding: EdgeInsets.symmetric(horizontal: expand ? 1 : 8),
          foregroundDecoration: active && p.isBook
              ? BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: p.headInk, width: 3),
                  ),
                )
              : null,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                height: 22,
                child: Center(
                  // As wide as the sign: in a wrapping bar it took the row.
                  widthFactor: 1,
                  child: sign ?? Icon(icon, size: 20, color: color),
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: p.uiFont,
                    fontSize: expand ? (p.isBook ? 13 : 11.5) : (p.isBook ? 14 : 12.5),
                    fontWeight: active ? FontWeight.bold : FontWeight.w500,
                    color: color,
                    height: 1.1,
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

/// The things that can be put on a map, in a sheet.
Future<void> showCanvasAddSheet(
  BuildContext context, {
  required String title,
  required List<StyledAction> actions,
  String? hint,
}) => showCanvasSheet(
  context,
  builder: (sheet) {
    final p = paletteOf(sheet);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StyledTitle(title, size: 26),
        const SizedBox(height: 8),
        for (final a in actions)
          InkWell(
            onTap: () {
              Navigator.pop(sheet);
              a.onTap?.call();
            },
            child: SizedBox(
              height: 52,
              child: Row(
                children: [
                  Icon(a.icon, size: 21, color: p.tabActiveText),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      a.label,
                      style: TextStyle(
                        fontFamily: p.bodyFont,
                        fontSize: p.isBook ? 18 : 15.5,
                        color: p.tabActiveText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (hint != null) ...[
          const SizedBox(height: 10),
          StyledCaption(hint, maxLines: 3),
        ],
      ],
    );
  },
);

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
