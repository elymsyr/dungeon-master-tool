// The hub lists (worlds, characters, templates, packages) in the Rulebook and
// Gallery layouts. Tapping an item opens it; everything else it can do sits
// behind "...", so there is no select-then-press step as in the classic list.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/utils/screen_type.dart';
import '../../theme/dm_tool_colors.dart';
import 'reading_text.dart';
import 'kit.dart';

class LibraryItem {
  const LibraryItem({
    required this.title,
    required this.art,
    required this.onOpen,
    this.subtitle = '',
    this.note,
    this.description = '',
    this.info,
    this.badges = const [],
    this.actions = const [],
  });
  final String title, subtitle, description;

  /// Something worth noticing, in the accent colour ("Online, you are the DM").
  final String? note;
  final ArtSource art;

  /// Extra line of widgets under the text (a character's HP, AC and so on).
  final Widget? info;
  final List<Widget> badges;
  final VoidCallback onOpen;
  final List<StyledAction> actions;
}

class StyledLibrary extends StatelessWidget {
  const StyledLibrary({
    super.key,
    required this.heading,
    required this.intro,
    required this.items,
    required this.create,
    required this.openLabel,
    required this.emptyText,
    required this.emptyIcon,
    this.tools = const [],
    this.feature = false,
    this.posterAspect = 0.9,
    this.loading = false,
    this.headingBadge,
    this.createLabel,
    this.footer,
  });
  final String heading, intro, openLabel, emptyText;
  final IconData emptyIcon;
  final List<LibraryItem> items;

  /// Ways to add a new item; more than one opens a menu.
  final List<StyledAction> create;

  /// Names the button when [create] has more than one way.
  final String? createLabel;

  /// Marketplace, filter, refresh, import.
  final List<StyledAction> tools;

  /// The first item leads the page, with its picture and its open button.
  final bool feature;
  final double posterAspect;
  final bool loading;
  final Widget? headingBadge;
  final Widget? footer;

  bool get _lead => feature && items.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final wide = !isPhone(context) && box.maxWidth >= 820;
        return p.isBook
            ? (wide ? _bookSpread(context, p) : _bookPage(context, p))
            : _gallery(context, p, box, wide);
      },
    );
  }

  void _create(BuildContext context) {
    if (create.length == 1) return create.first.onTap?.call();
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final a in create)
                ListTile(
                  leading: Icon(a.icon),
                  title: Text(a.label, style: const TextStyle(fontSize: 16)),
                  onTap: () {
                    Navigator.pop(ctx);
                    a.onTap?.call();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- Rulebook

  Widget _bookHeading(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Flexible(child: StyledTitle(heading)),
      if (headingBadge != null)
        Padding(
          padding: const EdgeInsets.only(left: 10, bottom: 6),
          child: headingBadge,
        ),
    ],
  );

  List<Widget> _bookTools() => [
    for (final t in tools)
      BookLink(
        t.badge > 0 ? '${t.label} (${t.badge})' : t.label,
        onTap: t.onTap,
      ),
  ];

  Widget _bookEmpty() => loading
      ? const Padding(
          padding: EdgeInsets.all(40),
          child: Center(child: CircularProgressIndicator()),
        )
      : StyledEmpty(icon: emptyIcon, text: emptyText);

  Widget _bookPage(BuildContext context, DmToolColors p) => Column(
    children: [
      Expanded(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              sliver: SliverList.list(
                children: [
                  _bookHeading(context),
                  const SizedBox(height: 2),
                  Wrap(spacing: 22, children: _bookTools()),
                  const SizedBox(height: 6),
                  const BookRule(heavy: true),
                  if (items.isEmpty) _bookEmpty(),
                ],
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverList.builder(
                itemCount: items.length,
                itemBuilder: (_, i) =>
                    BookEntry(
                  items[i],
                  lead: i == 0 && feature,
                  banner: posterAspect > 1,
                ),
              ),
            ),
            if (footer != null)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                sliver: SliverToBoxAdapter(child: footer),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 20)),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: StyledBigButton(
          icon: Icons.add,
          label: createLabel ?? create.first.label,
          onTap: () => _create(context),
        ),
      ),
    ],
  );

  /// Two pages side by side: what the chapter is in the margin, its entries
  /// on the page.
  Widget _bookSpread(BuildContext context, DmToolColors p) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(
        width: 300,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(36, 20, 28, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _bookHeading(context),
              const SizedBox(height: 14),
              Text(
                intro,
                style: TextStyle(
                  fontSize: 16,
                  height: 1.4,
                  fontStyle: FontStyle.italic,
                  color: p.sidebarLabelSecondary,
                ),
              ),
              const SizedBox(height: 20),
              StyledBigButton(
                icon: Icons.add,
                label: createLabel ?? create.first.label,
                onTap: () => _create(context),
              ),
              const SizedBox(height: 14),
              ..._bookTools(),
            ],
          ),
        ),
      ),
      Container(
        width: 1,
        margin: const EdgeInsets.symmetric(vertical: 20),
        color: p.sidebarDivider,
      ),
      Expanded(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(40, 20, 40, 32),
              sliver: SliverConstrainedCrossAxis(
                maxExtent: 860,
                sliver: SliverMainAxisGroup(
                  slivers: [
                    const SliverToBoxAdapter(child: BookRule(heavy: true)),
                    if (items.isEmpty) SliverToBoxAdapter(child: _bookEmpty()),
                    SliverList.builder(
                      itemCount: items.length,
                      itemBuilder: (_, i) => BookEntry(
                        items[i],
                        lead: i == 0 && feature,
                        wide: true,
                        banner: posterAspect > 1,
                      ),
                    ),
                    if (footer != null)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 20),
                          child: footer,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );

  // ----------------------------------------------------------------- Gallery

  Widget _gallery(
    BuildContext context,
    DmToolColors p,
    BoxConstraints box,
    bool wide,
  ) {
    final margin = wide ? 40.0 : 20.0;
    final screenH = MediaQuery.sizeOf(context).height;
    final heroH = wide
        ? (screenH * 0.58).clamp(340.0, 600.0)
        : (screenH * 0.54).clamp(300.0, 480.0);
    final rest = _lead ? items.skip(1).toList() : items;
    final top = MediaQuery.paddingOf(context).top;
    return CustomScrollView(
      slivers: [
        if (_lead)
          SliverToBoxAdapter(
            child: SizedBox(
              height: heroH,
              child: _hero(context, p, items.first, wide, margin),
            ),
          )
        else
          SliverToBoxAdapter(child: SizedBox(height: top + 4)),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(margin, _lead ? 18 : 0, margin - 8, 10),
          sliver: SliverToBoxAdapter(child: _galleryHeading(context, p, wide)),
        ),
        if (items.isEmpty)
          SliverToBoxAdapter(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : Padding(
                    padding: EdgeInsets.fromLTRB(margin, 40, margin, 0),
                    child: Column(
                      children: [
                        StyledEmpty(icon: emptyIcon, text: emptyText),
                        StyledBigButton(
                          icon: Icons.add,
                          label: createLabel ?? create.first.label,
                          onTap: () => _create(context),
                          expand: false,
                        ),
                      ],
                    ),
                  ),
          )
        else
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: margin),
          sliver: SliverLayoutBuilder(
            builder: (context, c) {
              const gap = 14.0;
              final cols = wide
                  ? math.max(3, (c.crossAxisExtent / 230).round())
                  : 2;
              final w = (c.crossAxisExtent - gap * (cols - 1)) / cols;
              return SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: gap,
                  mainAxisSpacing: 18,
                  mainAxisExtent: w / posterAspect + 46,
                ),
                itemCount: rest.length + 1,
                itemBuilder: (_, i) => i == rest.length
                    ? _newPoster(context, p)
                    : StyledPoster(rest[i], extent: math.max(w, w / posterAspect)),
              );
            },
          ),
        ),
        if (footer != null)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(margin, 20, margin, 0),
            sliver: SliverToBoxAdapter(child: footer),
          ),
        SliverToBoxAdapter(
          child: SizedBox(height: MediaQuery.paddingOf(context).bottom + 24),
        ),
      ],
    );
  }

  Widget _galleryHeading(BuildContext context, DmToolColors p, bool wide) {
    final buttons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final t in tools)
          wide && t == tools.first
              ? TextButton.icon(
                  onPressed: t.onTap,
                  icon: Icon(t.icon, size: 18),
                  label: Text(t.label),
                  style: TextButton.styleFrom(foregroundColor: p.accentInk),
                )
              : IconButton(
                  tooltip: t.label,
                  onPressed: t.onTap,
                  visualDensity: VisualDensity.compact,
                  icon: Badge(
                    isLabelVisible: t.badge > 0,
                    label: Text('${t.badge}'),
                    backgroundColor: p.featureCardAccent,
                    child: Icon(t.icon, size: 21, color: p.tabActiveText),
                  ),
                ),
      ],
    );
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: StyledTitle(
                  heading,
                  size: _lead ? 20 : 30,
                  maxLines: 1,
                ),
              ),
              if (headingBadge != null) ...[
                const SizedBox(width: 8),
                headingBadge!,
              ],
            ],
          ),
        ),
        buttons,
      ],
    );
  }

  Widget _hero(
    BuildContext context,
    DmToolColors p,
    LibraryItem it,
    bool wide,
    double margin,
  ) {
    final open = StyledBigButton(
      icon: Icons.play_arrow_rounded,
      label: openLabel,
      onTap: it.onOpen,
      expand: !wide,
    );
    final first = it.actions.firstOrNull;
    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          onTap: it.onOpen,
          child: StyledArt(it.art, iconSize: 84),
        ),
        const IgnorePointer(child: ArtFade(top: true)),
        Positioned(
          left: margin,
          right: margin,
          bottom: 0,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (it.badges.isNotEmpty) ...[
                Row(mainAxisSize: MainAxisSize.min, children: it.badges),
                const SizedBox(height: 8),
              ],
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: StyledTitle(it.title, size: wide ? 46 : 33),
              ),
              const SizedBox(height: 5),
              if (it.note != null)
                StyledCaption(
                  it.note!,
                  color: p.accentInk,
                  strong: true,
                  size: 14,
                ),
              StyledCaption(it.subtitle, size: 14, maxLines: 2),
              if (wide && it.description.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: StyledCaption(
                      it.description,
                      maxLines: 2,
                      size: 15,
                      color: p.tabActiveText,
                    ),
                  ),
                ),
              if (it.info != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: it.info,
                ),
              const SizedBox(height: 16),
              Row(
                children: [
                  wide ? open : Expanded(child: open),
                  if (first != null && it.actions.length > 1) ...[
                    const SizedBox(width: 8),
                    StyledSoftButton(
                      icon: first.icon,
                      label: wide ? first.label : null,
                      tooltip: first.label,
                      onTap: first.onTap,
                    ),
                  ],
                  const SizedBox(width: 8),
                  StyledMoreButton(
                    actions: it.actions.length > 1
                        ? it.actions.skip(1).toList()
                        : it.actions,
                    child: const IgnorePointer(
                      child: StyledSoftButton(
                        icon: Icons.more_horiz,
                        onTap: _noop,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  static void _noop() {}

  Widget _newPoster(BuildContext context, DmToolColors p) => Column(
    children: [
      Expanded(
        child: Material(
          color: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: p.r(12),
            side: BorderSide(color: p.sidebarDivider, width: 1.5),
          ),
          child: InkWell(
            borderRadius: p.r(12),
            onTap: () => _create(context),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add, size: 32, color: p.tabActiveText),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: StyledCaption(
                      createLabel ?? create.first.label,
                      strong: true,
                      maxLines: 2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 46),
    ],
  );
}

/// A picture with its name below it (Gallery).
class StyledPoster extends StatelessWidget {
  const StyledPoster(this.item, {super.key, this.extent = 280});
  final LibraryItem item;

  /// The longest side of its picture.
  final double extent;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              ClipRRect(
                borderRadius: p.r(12),
                child: StyledArt(item.art, iconSize: 44, extent: extent),
              ),
              Material(
                type: MaterialType.transparency,
                child: InkWell(borderRadius: p.r(12), onTap: item.onOpen),
              ),
              if (item.badges.isNotEmpty)
                Positioned(
                  left: 8,
                  top: 10,
                  child: Row(children: item.badges),
                ),
              if (item.actions.isNotEmpty)
                Positioned(
                  right: 6,
                  top: 6,
                  child: Glass(
                    child: SizedBox.square(
                      dimension: 34,
                      child: StyledMoreButton(
                        actions: item.actions,
                        child: Icon(
                          Icons.more_horiz,
                          size: 20,
                          color: p.tabActiveText,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(
          height: 46,
          child: TightText(child: InkWell(
            onTap: item.onOpen,
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 7),
              Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14.5,
                  height: 1.2,
                  fontWeight: FontWeight.bold,
                  color: p.tabActiveText,
                ),
              ),
              StyledCaption(
                item.note ?? item.subtitle,
                size: 12,
                color: item.note != null ? p.accentInk : null,
              ),
            ],
          ),
          )),
        ),
      ],
    );
  }
}

/// A ruled entry (Rulebook). [lead] is the page's first entry, set larger.
class BookEntry extends StatelessWidget {
  const BookEntry(
    this.item, {
    super.key,
    this.lead = false,
    this.wide = false,
    this.banner = false,
  });
  final LibraryItem item;
  final bool lead, wide;

  /// The covers of this list are wide banners: show them lying down.
  final bool banner;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final big = lead;
    final plateW = big ? (wide ? 230.0 : 96.0) : (banner ? 96.0 : 60.0);
    final plateH = big ? (wide ? 172.0 : 128.0) : (banner ? 66.0 : 80.0);
    final links = big ? item.actions.take(wide ? 4 : 2).toList() : const [];
    final rest = item.actions.skip(links.length).toList();
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.sidebarDivider)),
      ),
      child: InkWell(
        onTap: item.onOpen,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: big ? 18 : 13),
          child: Row(
            crossAxisAlignment: big
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              StyledPlate(item.art, width: plateW, height: plateH),
              SizedBox(width: wide && big ? 26 : 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: StyledTitle(
                            item.title,
                            size: big ? (wide ? 34 : 26) : 21,
                          ),
                        ),
                        for (final b in item.badges)
                          Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: b,
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    if (item.subtitle.isNotEmpty)
                      StyledCaption(item.subtitle, maxLines: 2),
                    if (item.note != null)
                      StyledCaption(item.note!, color: p.headInk, strong: true),
                    if ((big || wide) && item.description.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          item.description,
                          maxLines: big ? (wide ? 3 : 2) : 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            height: 1.35,
                            color: p.tabActiveText,
                          ),
                        ),
                      ),
                    if (item.info != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: item.info,
                      ),
                    if (links.isNotEmpty)
                      Wrap(
                        spacing: 18,
                        children: [
                          for (final a in links)
                            BookLink(
                              a.label,
                              size: 15,
                              color: a.danger ? p.dangerInk : null,
                              onTap: a.onTap,
                            ),
                        ],
                      ),
                  ],
                ),
              ),
              if (rest.isNotEmpty) StyledMoreButton(actions: rest),
            ],
          ),
        ),
      ),
    );
  }
}
