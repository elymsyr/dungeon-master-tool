import 'package:flutter/material.dart';

import '../../../core/utils/screen_type.dart';
import '../../theme/dm_tool_colors.dart';
import 'kit.dart';

/// Something from the shop, opened: its picture, its words, and one button
/// that stays in reach while the page scrolls.
class StyledDetail extends StatelessWidget {
  const StyledDetail({
    super.key,
    required this.art,
    required this.title,
    required this.children,
    required this.action,
    this.subtitle,
    this.trailing,
  });
  final ArtSource art;
  final String title;
  final Widget? subtitle, trailing;
  final List<Widget> children;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final phone = isPhone(context);
    final size = MediaQuery.sizeOf(context);
    return Dialog(
      insetPadding: phone
          ? const EdgeInsets.fromLTRB(12, 24, 12, 12)
          : const EdgeInsets.all(40),
      alignment: phone ? Alignment.bottomCenter : Alignment.center,
      backgroundColor: p.isBook ? p.canvasBg : p.featureCardBg,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: p.r(16),
        side: p.isBook ? BorderSide(color: p.sidebarDivider) : BorderSide.none,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 560, maxHeight: size.height * 0.9),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Stack(
                      children: [
                        SizedBox(
                          height: art.isEmpty ? 110 : (phone ? 190 : 260),
                          width: double.infinity,
                          child: StyledArt(art, iconSize: 48, cacheWidth: 1100),
                        ),
                        Positioned(
                          right: 10,
                          top: 10,
                          child: GlassButton(
                            icon: Icons.close,
                            tooltip: MaterialLocalizations.of(
                              context,
                            ).closeButtonTooltip,
                            onPressed: () => Navigator.pop(context),
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                      child: DefaultTextStyle.merge(
                        style: TextStyle(color: p.tabActiveText),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: StyledTitle(
                                    title,
                                    size: p.isBook ? 30 : 25,
                                    maxLines: 3,
                                  ),
                                ),
                                ?trailing,
                              ],
                            ),
                            if (subtitle != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: subtitle,
                              ),
                            const SizedBox(height: 14),
                            ...children,
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: p.sidebarDivider)),
              ),
              child: action,
            ),
          ],
        ),
      ),
    );
  }
}

/// Body text of a detail page.
class DetailText extends StatelessWidget {
  const DetailText(this.text, {super.key, this.quiet = false});
  final String text;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return Text(
      text,
      style: TextStyle(
        fontSize: (p.isBook ? 17 : 15) - (quiet ? 1.5 : 0),
        height: 1.45,
        color: quiet ? p.sidebarLabelSecondary : p.tabActiveText,
      ),
    );
  }
}

/// A short fact with its icon, for a wrap of them.
class DetailFact extends StatelessWidget {
  const DetailFact(this.label, {super.key, this.icon, this.color});
  final String label;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final c = color == null ? p.tabActiveText : p.legible(color!);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: p.isBook ? null : p.sidebarFilterBg,
        borderRadius: p.isBook ? p.r(6) : p.buttonRadius,
        border: p.isBook ? Border.all(color: p.sidebarDivider) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: c),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontFamily: p.uiFont,
                fontSize: p.isBook ? 15 : 13,
                color: c,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
