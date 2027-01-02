// Parts shared by every screen of the Rulebook (kitap) and Gallery (vitrin)
// layouts. Colours, radii and fonts come from DmToolColors only.

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/utils/screen_type.dart';
import '../../../domain/value_objects/asset_ref.dart';
import '../../theme/dm_tool_colors.dart';
import '../asset_ref_image.dart';
import '../perf/cover_image.dart';
import 'reading_text.dart';

DmToolColors paletteOf(BuildContext context) =>
    Theme.of(context).extension<DmToolColors>()!;

/// Height the floating top bar covers; screens under it pad by this much.
const double kStyledTopBar = 64;

/// What to draw where a picture belongs: a local or cloud ref, a bundled
/// asset, or a glyph on a tinted ground when there is none.
class ArtSource {
  const ArtSource({
    this.path = '',
    this.asset,
    this.url,
    this.bytes,
    this.icon = Icons.public,
  });
  final String path;
  final String? asset;

  /// A cover that lives on the catalogue server, or came inside a listing.
  final String? url;
  final Uint8List? bytes;
  final IconData? icon;

  bool get isEmpty =>
      path.isEmpty &&
      (asset?.isEmpty ?? true) &&
      (url?.isEmpty ?? true) &&
      bytes == null;
}

class StyledArt extends StatelessWidget {
  const StyledArt(
    this.source, {
    super.key,
    this.iconSize = 28,
    this.alignment = Alignment.center,
    this.extent,
  });
  final ArtSource source;
  final double iconSize;
  final Alignment alignment;

  /// The longest side of its box in logical pixels; the width of the screen
  /// (up to 620) when it is not said. Pictures are decoded to this size.
  final double? extent;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final blank = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              p.featureCardAccent.withValues(alpha: 0.26),
              p.featureCardBg,
            ),
            Color.alphaBlend(
              p.featureCardAccent.withValues(alpha: 0.08),
              p.featureCardBg,
            ),
          ],
        ),
      ),
      child: Center(
        child: Icon(
          source.icon,
          size: iconSize,
          color: p.accentInk.withValues(alpha: 0.75),
        ),
      ),
    );
    final side = extent ?? math.min(MediaQuery.sizeOf(context).width, 620.0);
    if (source.path.isNotEmpty && (source.asset ?? '').isEmpty &&
        source.bytes == null && (source.url ?? '').isEmpty) {
      return AssetRefImage(
        ref: AssetRef(source.path),
        fit: BoxFit.cover,
        alignment: alignment,
        extent: side,
        placeholder: ColoredBox(color: p.featureCardBg),
        errorWidget: blank,
      );
    }
    final ImageProvider? image = switch (source) {
      ArtSource(:final asset?) when asset.isNotEmpty => AssetImage(asset),
      ArtSource(:final bytes?) => MemoryImage(bytes),
      ArtSource(:final url?) when url.isNotEmpty => NetworkImage(url),
      _ => null,
    };
    if (image == null) return blank;
    return Image(
      image: CoverImage.fit(context, image, side),
      fit: BoxFit.cover,
      alignment: alignment,
      filterQuality: FilterQuality.low,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => blank,
      loadingBuilder: (_, child, progress) => progress == null ? child : blank,
    );
  }
}

/// A picture clipped to the corner setting, with a hairline so it keeps its
/// edge on a page of the same tone.
class StyledPlate extends StatelessWidget {
  const StyledPlate(
    this.source, {
    super.key,
    this.width,
    this.height,
    this.radius = 6,
    this.iconSize = 26,
    this.round = false,
    this.alignment = Alignment.center,
  });
  final Alignment alignment;
  final ArtSource source;
  final double? width, height;
  final double radius, iconSize;
  final bool round;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final r = round ? BorderRadius.circular(999) : p.r(radius);
    return Container(
      width: width,
      height: height,
      foregroundDecoration: BoxDecoration(
        borderRadius: r,
        border: Border.all(color: p.sidebarDivider.withValues(alpha: 0.6)),
      ),
      child: ClipRRect(
        borderRadius: r,
        child: StyledArt(
          source,
          iconSize: iconSize,
          alignment: alignment,
          extent: width == null && height == null
              ? null
              : math.max(width ?? 0, height ?? 0),
        ),
      ),
    );
  }
}

/// Fades a picture into the page so text can sit on its foot.
class ArtFade extends StatelessWidget {
  const ArtFade({super.key, this.from = 0.35, this.top = false});
  final double from;

  /// Also darkens the top edge, under a floating bar.
  final bool top;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final bg = p.canvasBg;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          // A light page needs the longer fade to keep ink on art readable.
          stops: [0, p.isDarkPage ? from : from - 0.12, 0.86, 1],
          colors: [
            bg.withValues(alpha: top ? 0.35 : 0),
            bg.withValues(alpha: 0),
            bg.withValues(alpha: 0.9),
            bg,
          ],
        ),
      ),
    );
  }
}

/// The surface of what floats over pictures (Gallery). Almost solid and not
/// blurred: a blur reads back and filters the whole screen on every frame, and
/// with two or three of these on a page that alone cost a phone its frame rate.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.radius,
  });
  final Widget child;
  final EdgeInsets padding;
  final BorderRadius? radius;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final r = radius ?? p.buttonRadius;
    return Material(
      // Any thinner and the text passing under it can be read.
      color: p.featureCardBg.withValues(alpha: 0.97),
      shape: RoundedRectangleBorder(
        borderRadius: r,
        side: BorderSide(color: p.tabActiveText.withValues(alpha: 0.12)),
      ),
      child: IconButtonTheme(
        data: IconButtonThemeData(
          style: IconButton.styleFrom(
            foregroundColor: p.tabActiveText,
            minimumSize: const Size(42, 42),
            padding: EdgeInsets.zero,
            iconSize: 21,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(borderRadius: r),
          ),
        ),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// A 42 px glass button.
class GlassButton extends StatelessWidget {
  const GlassButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
  });
  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;

  @override
  Widget build(BuildContext context) => Glass(
    child: IconButton(
      icon: Icon(icon),
      onPressed: onPressed,
      tooltip: tooltip,
    ),
  );
}

/// The top row of a screen: no bar behind it. In the Gallery its two ends are
/// glass, so it can lie over a picture; in the Rulebook it is a line of print.
class StyledTopBar extends StatelessWidget {
  const StyledTopBar({
    super.key,
    required this.leading,
    this.center,
    this.actions = const [],
  });
  final Widget leading;
  final Widget? center;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final actionRow = Row(mainAxisSize: MainAxisSize.min, children: actions);
    final head = Align(
      alignment: Alignment.centerLeft,
      child: p.isGallery
          ? Glass(
              child: SizedBox(
                height: 42,
                child: Center(widthFactor: 1, child: leading),
              ),
            )
          : leading,
    );
    final Widget tail = actions.isEmpty
        ? const SizedBox.shrink()
        : p.isGallery
        ? Glass(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: SizedBox(height: 42, child: actionRow),
          )
        : IconButtonTheme(
            data: IconButtonThemeData(
              style: IconButton.styleFrom(
                foregroundColor: p.tabActiveText,
                minimumSize: const Size(40, 40),
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            child: actionRow,
          );
    return SizedBox(
      height: kStyledTopBar,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: p.isGallery ? 14 : 12),
        child: Row(
          children: [
            Expanded(child: head),
            if (center != null) ...[
              center!,
              Expanded(
                child: Align(alignment: Alignment.centerRight, child: tail),
              ),
            ] else ...[
              if (p.isGallery && actions.isNotEmpty) const SizedBox(width: 8),
              tail,
            ],
          ],
        ),
      ),
    );
  }
}

/// An underlined word that acts as a button (Rulebook).
class BookLink extends StatelessWidget {
  const BookLink(
    this.label, {
    super.key,
    this.onTap,
    this.color,
    this.size = 16,
  });
  final String label;
  final VoidCallback? onTap;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final on = onTap != null;
    final c = on ? (color ?? p.accentInk) : p.sidebarLabelSecondary;
    return InkWell(
      onTap: onTap,
      borderRadius: p.br,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: p.uiFont,
            fontSize: size,
            fontWeight: FontWeight.bold,
            color: c,
            decoration: on ? TextDecoration.underline : null,
            decorationColor: c.withValues(alpha: 0.55),
            decorationThickness: 1.5,
          ),
        ),
      ),
    );
  }
}

/// Rulebook rules: [heavy] opens a list or a stat block, thin ones divide it.
class BookRule extends StatelessWidget {
  const BookRule({super.key, this.heavy = false, this.color});
  final bool heavy;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return Container(
      height: heavy ? 2 : 1,
      color: color ?? (heavy ? p.tabActiveText : p.sidebarDivider),
    );
  }
}

/// The name of a page, set large.
class StyledTitle extends StatelessWidget {
  const StyledTitle(
    this.text, {
    super.key,
    this.size,
    this.color,
    this.maxLines = 2,
  });
  final String text;
  final double? size;
  final Color? color;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return Text(
      text,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontFamily: p.headingFont,
        fontSize: size ?? (p.isBook ? 40 : 32),
        height: p.isBook ? 1.0 : 1.12,
        letterSpacing: p.isBook ? 0 : -0.022 * (size ?? 32),
        fontWeight: FontWeight.bold,
        color: color ?? p.tabActiveText,
      ),
    );
  }
}

/// A heading inside a page: ruled in the Rulebook, plain in the Gallery.
class StyledSection extends StatelessWidget {
  const StyledSection(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontFamily: p.headingFont,
              fontSize: p.isBook ? 24 : 18,
              height: 1.15,
              fontWeight: FontWeight.bold,
              color: p.isBook ? p.headInk : p.tabActiveText,
            ),
          ),
        ),
        ?trailing,
      ],
    );
    if (!p.isBook) {
      return Padding(padding: const EdgeInsets.only(bottom: 10), child: row);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row,
        const SizedBox(height: 4),
        BookRule(color: p.headInk),
        const SizedBox(height: 10),
      ],
    );
  }
}

/// Small supporting line under a title.
class StyledCaption extends StatelessWidget {
  const StyledCaption(
    this.text, {
    super.key,
    this.color,
    this.strong = false,
    this.size,
    this.maxLines = 1,
  });
  final String text;
  final Color? color;
  final bool strong;
  final double? size;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return Text(
      text,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontFamily: p.uiFont,
        fontSize: size ?? (p.isBook ? 15 : 13),
        height: 1.3,
        fontWeight: strong ? FontWeight.bold : FontWeight.normal,
        color: color ?? p.sidebarLabelSecondary,
      ),
    );
  }
}

/// The main action of a screen: an ink block in the Rulebook, a light pill in
/// the Gallery. There is one per screen.
class StyledBigButton extends StatelessWidget {
  const StyledBigButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.height = 50,
    this.expand = true,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final double height;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final on = onTap != null;
    final bg = on ? p.tabActiveText : p.tabActiveText.withValues(alpha: 0.3);
    return Material(
      color: bg,
      borderRadius: p.buttonRadius,
      child: InkWell(
        borderRadius: p.buttonRadius,
        onTap: onTap,
        child: Container(
          height: height,
          width: label.isEmpty ? height : null,
          padding: EdgeInsets.symmetric(horizontal: label.isEmpty ? 0 : 20),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: p.canvasBg),
              if (label.isNotEmpty) const SizedBox(width: 8),
              if (label.isNotEmpty) Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: p.headingFont,
                    fontSize: p.isBook ? 18 : 15,
                    fontWeight: FontWeight.bold,
                    color: p.canvasBg,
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

/// A secondary action: a soft pill (Gallery) or an outlined block (Rulebook).
/// Without a [label] it is square.
class StyledSoftButton extends StatelessWidget {
  const StyledSoftButton({
    super.key,
    required this.icon,
    this.label,
    required this.onTap,
    this.tooltip,
    this.height = 50,
    this.color,
    this.stacked = false,
  });

  /// Icon over the label, for three buttons side by side on a phone.
  final bool stacked;
  final IconData icon;
  final String? label;
  final VoidCallback? onTap;
  final String? tooltip;
  final double height;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final c = (color ?? p.tabActiveText).withValues(
      alpha: onTap == null ? 0.4 : 1,
    );
    final button = Material(
      color: p.isBook ? Colors.transparent : p.sidebarFilterBg,
      shape: RoundedRectangleBorder(
        borderRadius: p.buttonRadius,
        side: p.isBook
            ? BorderSide(color: p.tabActiveText, width: 1.5)
            : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: p.buttonRadius,
        onTap: onTap,
        child: Container(
          height: height,
          width: label == null ? height : null,
          padding: EdgeInsets.symmetric(horizontal: label == null ? 0 : stacked ? 6 : 14),
          child: Flex(
            direction: stacked ? Axis.vertical : Axis.horizontal,
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: c),
              if (label != null) ...[
                SizedBox.square(dimension: stacked ? 2 : 7),
                Flexible(
                  child: Text(
                    label!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: p.uiFont,
                      fontSize: (p.isBook ? 16 : 14) - (stacked ? 1.5 : 0),
                      fontWeight: FontWeight.bold,
                      color: c,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    final tip = tooltip ?? (label == null ? null : '');
    return tip == null || tip.isEmpty
        ? button
        : Tooltip(message: tip, child: button);
  }
}

/// One thing that can be done to an item or a page.
class StyledAction {
  const StyledAction(
    this.icon,
    this.label,
    this.onTap, {
    this.danger = false,
    this.badge = 0,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool danger;
  final int badge;
}

/// "..." with the rest of an item's actions.
class StyledMoreButton extends StatelessWidget {
  const StyledMoreButton({
    super.key,
    this.actions = const [],
    this.builder,
    this.child,
  });
  final List<StyledAction> actions;

  /// For a list that depends on the moment the menu opens.
  final List<StyledAction> Function()? builder;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return PopupMenuButton<VoidCallback>(
      icon: child == null
          ? Icon(Icons.more_horiz, color: p.tabActiveText)
          : null,
      onSelected: (f) => f(),
      itemBuilder: (_) => [
        for (final a in builder?.call() ?? actions)
          PopupMenuItem(
            value: a.onTap,
            enabled: a.onTap != null,
            child: Row(
              children: [
                Icon(
                  a.icon,
                  size: 18,
                  color: a.danger ? p.dangerInk : p.uiPopupText,
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    a.label,
                    style: TextStyle(color: a.danger ? p.dangerInk : null),
                  ),
                ),
              ],
            ),
          ),
      ],
      child: child,
    );
  }
}

/// Nothing here yet: what the page is for and its first action.
class StyledEmpty extends StatelessWidget {
  const StyledEmpty({super.key, required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 12),
      child: Column(
        children: [
          Icon(icon, size: 44, color: p.accentInk.withValues(alpha: 0.7)),
          const SizedBox(height: 12),
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: p.headingFont,
              fontSize: p.isBook ? 17 : 14,
              height: 1.4,
              fontStyle: p.isBook ? FontStyle.italic : null,
              color: p.sidebarLabelSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Words that switch what a page shows: underlined in both layouts, across
/// the width when they fit and scrolling when they do not.
class StyledTabs<T> extends StatefulWidget {
  const StyledTabs({
    super.key,
    required this.tabs,
    required this.current,
    required this.onSelect,
    this.badges = const {},
  });
  final List<(T, String)> tabs;
  final T current;
  final ValueChanged<T> onSelect;
  final Set<T> badges;

  @override
  State<StyledTabs<T>> createState() => _StyledTabsState<T>();
}

class _StyledTabsState<T> extends State<StyledTabs<T>> {
  final _current = GlobalKey();

  @override
  void initState() {
    super.initState();
    _reveal(Duration.zero);
  }

  @override
  void didUpdateWidget(StyledTabs<T> old) {
    super.didUpdateWidget(old);
    if (old.current != widget.current) {
      _reveal(const Duration(milliseconds: 200));
    }
  }

  /// Brings the chosen word into view when the row is wider than the page.
  void _reveal(Duration duration) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _current.currentContext;
        final row = ctx == null ? null : Scrollable.maybeOf(ctx);
        final box = ctx?.findRenderObject();
        if (row == null || box == null) return;
        // Only this row: ensureVisible would also scroll the page around it.
        row.position.ensureVisible(box, alignment: 0.3, duration: duration);
      });

  @override
  Widget build(BuildContext context) {
    final StyledTabs(:tabs, :current, :onSelect, :badges) = widget;
    final p = paletteOf(context);
    final line = p.isBook ? p.tabActiveText : p.sidebarDivider;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: line, width: p.isBook ? 2 : 1),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final (id, label) in tabs)
              InkWell(
                key: id == current ? _current : null,
                onTap: () => onSelect(id),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  margin: EdgeInsets.only(right: p.isBook ? 22 : 24),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        width: p.isBook ? 5 : 2.5,
                        color: id == current
                            ? (p.isBook ? p.headInk : p.accentInk)
                            : Colors.transparent,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontFamily: p.headingFont,
                          fontSize: p.isBook ? 18 : 14.5,
                          fontWeight: id == current || !p.isBook
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: id == current
                              ? p.tabActiveText
                              : p.sidebarLabelSecondary,
                        ),
                      ),
                      if (badges.contains(id))
                        Container(
                          width: 7,
                          height: 7,
                          margin: const EdgeInsets.only(left: 5),
                          decoration: BoxDecoration(
                            color: p.dangerInk,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Two or three views of one page side by side, each with its name. Filled in
/// the Gallery, ruled boxes in the Rulebook.
class StyledSwitch<T> extends StatelessWidget {
  const StyledSwitch({
    super.key,
    required this.options,
    required this.current,
    required this.onSelect,
  });
  final List<(T, IconData, String)> options;
  final T current;
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final row = Row(
      children: [
        for (final (id, icon, label) in options)
          Expanded(
            child: Semantics(
              button: true,
              selected: id == current,
              child: Material(
                color: id == current ? p.tabActiveText : Colors.transparent,
                borderRadius: p.buttonRadius,
                child: InkWell(
                  borderRadius: p.buttonRadius,
                  onTap: () => onSelect(id),
                  child: SizedBox(
                    height: 40,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          icon,
                          size: 18,
                          color: id == current
                              ? p.canvasBg
                              : p.sidebarLabelSecondary,
                        ),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: p.uiFont,
                              fontSize: p.isBook ? 16 : 14,
                              fontWeight: FontWeight.bold,
                              color: id == current
                                  ? p.canvasBg
                                  : p.tabActiveText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    return Material(
      color: p.isBook ? Colors.transparent : p.sidebarFilterBg,
      shape: RoundedRectangleBorder(
        borderRadius: p.buttonRadius,
        side: p.isBook
            ? BorderSide(color: p.tabActiveText, width: 1.5)
            : BorderSide.none,
      ),
      child: Padding(
        padding: EdgeInsets.all(p.isBook ? 1.5 : 3),
        child: TightText(child: row),
      ),
    );
  }
}

/// Side margin of a page for the current width.
double pageMargin(BuildContext context) => isPhone(context) ? 20 : 40;
