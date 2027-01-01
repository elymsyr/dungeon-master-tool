// A list of linked cards that is worked with: an inventory with what is worn,
// spells with what is prepared, and any such list while it is edited.
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/dm_tool_colors.dart';
import '../expandable_markdown.dart';
import 'kit.dart';
import 'option_row.dart';

class LinkRow {
  const LinkRow({
    required this.name,
    this.note = '',
    this.text = '',
    this.onTap,
    this.onLongPress,
    this.mark,
    this.marked = false,
    this.markTip = '',
    this.onMark,
    this.onRemove,
  });
  final String name, note, text, markTip;
  final VoidCallback? onTap, onLongPress, onMark, onRemove;

  /// Worn or prepared; null where the list has no such mark.
  final IconData? mark;
  final bool marked;
}

class StyledLinkList extends StatelessWidget {
  const StyledLinkList({
    super.key,
    required this.label,
    required this.entries,
    this.onAdd,
  });
  final String label;
  final List<LinkRow> entries;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final l10n = L10n.of(context)!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (label.isNotEmpty || onAdd != null)
            Row(
              children: [
                Expanded(child: Text(label, style: headStyle(p, 14))),
                if (onAdd != null)
                  IconButton(
                    icon: const Icon(Icons.add, size: 22),
                    color: p.accentInk,
                    tooltip: l10n.btnAdd,
                    onPressed: onAdd,
                  )
                else
                  Text('${entries.length}', style: hintStyle(p, 12)),
              ],
            ),
          const SizedBox(height: 2),
          if (entries.isEmpty)
            Text(l10n.noItemsLinked, style: hintStyle(p, 12))
          else
            Container(
              decoration: p.isBook
                  ? null
                  : BoxDecoration(
                      color: p.featureCardBg,
                      borderRadius: p.r(12),
                    ),
              clipBehavior: p.isBook ? Clip.none : Clip.antiAlias,
              child: Material(
                type: MaterialType.transparency,
                child: Column(
                  children: [
                    for (final (i, e) in entries.indexed)
                      _row(p, e, i == entries.length - 1),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(DmToolColors p, LinkRow e, bool last) => Container(
    decoration: last && p.isGallery
        ? null
        : BoxDecoration(
            border: Border(bottom: BorderSide(color: p.sidebarDivider)),
          ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (e.mark != null)
          IconButton(
            icon: Icon(e.mark, size: 22),
            color: e.marked
                ? p.accentInk
                : p.sidebarLabelSecondary.withValues(alpha: 0.6),
            tooltip: e.markTip,
            onPressed: e.onMark,
            style: IconButton.styleFrom(
              minimumSize: const Size(44, 48),
              padding: EdgeInsets.zero,
              alignment: p.isBook ? Alignment.centerLeft : Alignment.center,
            ),
          ),
        Expanded(
          child: InkWell(
            onTap: e.onTap,
            onLongPress: e.onLongPress,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                e.mark != null || p.isBook ? 0 : 16,
                12,
                p.isBook ? 0 : 12,
                12,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Expanded(
                        child: Text(
                          e.name,
                          style: TextStyle(
                            fontFamily: p.headingFont,
                            fontSize: p.isBook ? 18.5 : 15.5,
                            height: 1.25,
                            fontWeight: FontWeight.bold,
                            color: p.tabActiveText,
                          ),
                        ),
                      ),
                      if (e.note.isNotEmpty) ...[
                        const SizedBox(width: 10),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 150),
                          child: Text(
                            e.note,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: hintStyle(p, 12),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (e.text.trim().isNotEmpty) ...[
                    const SizedBox(height: 3),
                    ExpandableMarkdown(
                      data: e.text,
                      expandedMaxHeight: 320,
                      collapsedTextStyle: TextStyle(
                        fontFamily: p.fontFamily,
                        fontSize: p.isBook ? 16 : 14,
                        height: 1.35,
                        color: p.tabActiveText.withValues(alpha: 0.78),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (e.onRemove != null)
          IconButton(
            icon: const Icon(Icons.close, size: 19),
            color: p.sidebarLabelSecondary,
            onPressed: e.onRemove,
            style: IconButton.styleFrom(minimumSize: const Size(44, 48)),
          ),
      ],
    ),
  );
}
