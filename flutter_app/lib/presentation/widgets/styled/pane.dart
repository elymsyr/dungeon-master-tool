import 'package:flutter/material.dart';

import '../../../core/utils/screen_type.dart';
import '../../theme/dm_tool_colors.dart';
import 'kit.dart';

/// The head of a side panel or of a tab that lists something: its name and
/// what can be added to it.
class PaneHeader extends StatelessWidget {
  const PaneHeader(this.title, {super.key, this.trailing, this.margin = 16});
  final String title;
  final Widget? trailing;
  final double margin;

  @override
  Widget build(BuildContext context) {
    // A whole page on a phone, a panel at the side elsewhere.
    final page = isPhone(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(margin, 12, margin - 6, 4),
      child: Row(
        children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: StyledTitle(title, size: page ? 30 : 24),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Someone at the table: a portrait, a name, what they are and what can be
/// done with them. [action] is the one thing worth a button of its own.
class PersonRow extends StatelessWidget {
  const PersonRow({
    super.key,
    required this.name,
    required this.art,
    this.subtitle = '',
    this.info,
    this.action,
    this.trailing,
    this.onTap,
    this.enabled = true,
  });
  final String name, subtitle;
  final ArtSource art;
  final Widget? info, action, trailing;
  final VoidCallback? onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final row = Opacity(
      opacity: enabled ? 1 : 0.65,
      child: Padding(
        padding: EdgeInsets.fromLTRB(p.isBook ? 0 : 10, 10, 0, 10),
        child: Row(
          children: [
            StyledPlate(
              art,
              width: p.isBook ? 56 : 64,
              height: p.isBook ? 72 : 64,
              radius: p.isBook ? 4 : 12,
              iconSize: 28,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StyledTitle(name, size: p.isBook ? 21 : 17),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    StyledCaption(subtitle, maxLines: 2),
                  ],
                  if (info != null) ...[const SizedBox(height: 6), info!],
                  if (action != null) ...[const SizedBox(height: 10), action!],
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
    if (p.isBook) {
      return DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: p.sidebarDivider)),
        ),
        child: InkWell(onTap: onTap, child: row),
      );
    }
    return Material(
      color: p.featureCardBg,
      borderRadius: p.r(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: row),
    );
  }
}

/// One of several things that can be on: music, a sound, a state.
class ChoicePill extends StatelessWidget {
  const ChoicePill(
    this.label, {
    super.key,
    this.icon,
    this.on = false,
    required this.onTap,
    this.tooltip,
  });
  final String label;
  final IconData? icon;
  final bool on;
  final VoidCallback? onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final bg = on
        ? p.tabActiveText
        : (p.isBook ? Colors.transparent : p.sidebarFilterBg);
    final ink = on ? inkOn(bg) : p.tabActiveText;
    final pill = Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: p.buttonRadius,
        side: p.isBook
            ? BorderSide(color: on ? bg : p.sidebarDivider, width: 1.2)
            : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: on ? ink : p.accentInk),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: p.uiFont,
                    fontSize: p.isBook ? 16 : 14,
                    fontWeight: on ? FontWeight.bold : FontWeight.w500,
                    color: ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return tooltip == null ? pill : Tooltip(message: tooltip!, child: pill);
  }
}
