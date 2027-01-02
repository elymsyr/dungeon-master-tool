// The character sheet in the Rulebook and Gallery layouts. What is needed at
// the table comes first: who it is, hit points to tap, armour and speed,
// abilities. The rest lies on pages reached from the navigation instead of one
// long scroll. The editor hands over its fields; this file lays them out.
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/dm_tool_colors.dart';
import '../../widgets/styled/card_page.dart';
import '../../widgets/styled/kit.dart';
import '../../widgets/styled/nav.dart';
import '../../widgets/styled/reading_text.dart';
import '../../widgets/styled/world_frame.dart';

/// A group of fields with its heading.
class SheetSection {
  const SheetSection(this.title, {this.facts = const [], this.body = const []});
  final String title;
  final List<CardFact> facts;
  final List<Widget> body;
  bool get isEmpty => facts.isEmpty && body.isEmpty;
}

class SheetPage {
  const SheetPage(this.icon, this.label, this.sections);
  final IconData icon;
  final String label;
  final List<SheetSection> sections;
}

class StyledSheet extends StatelessWidget {
  const StyledSheet({
    super.key,
    required this.name,
    required this.line,
    required this.art,
    required this.hp,
    required this.maxHp,
    required this.onHp,
    required this.stats,
    required this.actions,
    required this.pages,
    required this.page,
    required this.onPage,
    required this.onBack,
    required this.tools,
    required this.more,
    this.nameField,
    this.world,
    this.onWorld,
    this.onArt,
    this.pending = 0,
    this.onPending,
    this.embedded = false,
  });
  final String name, line;
  final String? world;
  final VoidCallback? onWorld;

  /// Edit mode: the name as an input, and a tap on the portrait.
  final Widget? nameField;
  final VoidCallback? onArt;
  final ArtSource art;
  final int hp, maxHp;
  final VoidCallback? onHp;
  final List<(String, String)> stats;

  /// Level up, short rest, long rest.
  final List<StyledAction> actions;

  /// Choices still open from a level gained.
  final int pending;
  final VoidCallback? onPending;

  final List<SheetPage> pages;
  final int page;
  final ValueChanged<int> onPage;
  final VoidCallback onBack;
  final List<Widget> tools;
  final List<StyledAction> Function() more;

  /// Inside a world screen, which brings its own frame and dice.
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final l10n = L10n.of(context)!;
    final at = page.clamp(0, pages.length - 1);
    final body = LayoutBuilder(
      builder: (context, box) => box.maxWidth >= 820
          ? _wide(context, p, at)
          : _narrow(context, p, at),
    );
    if (embedded) {
      return Material(
        color: p.canvasBg,
        child: Column(
          children: [
            StyledTopBar(
              leading: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back),
                    tooltip: l10n.btnBack,
                    onPressed: onBack,
                  ),
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: p.headingFont,
                        fontSize: p.isBook ? 18 : 14.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                ],
              ),
              actions: [...tools, StyledMoreButton(builder: more)],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Align(
                alignment: Alignment.centerLeft,
                child: StyledTabs<int>(
                  tabs: [
                    for (final (i, e) in pages.indexed) (i, e.label),
                  ],
                  current: at,
                  onSelect: onPage,
                ),
              ),
            ),
            Expanded(child: body),
          ],
        ),
      );
    }
    return StyledWorldFrame(
      title: at == 0 ? '' : name,
      onBack: onBack,
      backTooltip: l10n.btnBack,
      entries: [for (final e in pages) NavEntry(e.icon, e.label)],
      selected: at,
      onSelect: onPage,
      tools: tools,
      more: more,
      overArt: at == 0,
      body: body,
    );
  }

  // --- pages ---

  Widget _narrow(BuildContext context, DmToolColors p, int at) {
    final pad = MediaQuery.paddingOf(context);
    final first = at == 0;
    final hero = first && p.isGallery && !art.isEmpty && !embedded;
    final height = (MediaQuery.sizeOf(context).height * 0.44).clamp(
      260.0,
      400.0,
    );
    return SingleChildScrollView(
      key: PageStorageKey('sheet-$at'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hero)
            SizedBox(
              height: height,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  InkWell(
                    onTap: onArt,
                    child: StyledArt(art, alignment: Alignment.topCenter),
                  ),
                  const IgnorePointer(child: ArtFade(from: 0.5, top: true)),
                  Positioned(
                    left: 20,
                    right: 20,
                    bottom: 2,
                    child: _identity(p, 36),
                  ),
                ],
              ),
            ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              hero ? 14 : (embedded ? 16 : pad.top + 6),
              20,
              32 + pad.bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (first) ...[
                  if (!hero) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _identity(p, p.isBook ? 38 : 32)),
                        if (!art.isEmpty || onArt != null) ...[
                          const SizedBox(width: 16),
                          _portrait(104, p.isBook ? 134 : 104),
                        ],
                      ],
                    ),
                    const SizedBox(height: 14),
                  ],
                  ..._vitals(context, p),
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: StyledTitle(
                          pages[at].label,
                          size: p.isBook ? 36 : 30,
                          color: p.isBook ? p.headInk : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      _hpChip(p),
                    ],
                  ),
                const SizedBox(height: 18),
                ..._content(p, at),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _wide(BuildContext context, DmToolColors p, int at) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: 348,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(p.isBook ? 36 : 20, 24, 12, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!art.isEmpty || onArt != null) ...[
                _portrait(null, 300),
                const SizedBox(height: 16),
              ],
              _identity(p, p.isBook ? 40 : 34),
              const SizedBox(height: 14),
              ..._vitals(context, p),
            ],
          ),
        ),
      ),
      Expanded(
        child: SingleChildScrollView(
          key: PageStorageKey('sheet-$at'),
          padding: const EdgeInsets.fromLTRB(28, 24, 36, 60),
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _content(p, at),
              ),
            ),
          ),
        ),
      ),
    ],
  );

  List<Widget> _content(DmToolColors p, int at) => [
    for (final s in pages[at].sections)
      if (!s.isEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (s.title.isNotEmpty) StyledSection(s.title),
              if (s.facts.isNotEmpty) FactGroup(s.facts),
              ...s.body,
            ],
          ),
        ),
    if (pages[at].sections.every((s) => s.isEmpty))
      const Padding(
        padding: EdgeInsets.only(top: 40),
        child: _EmptyPage(),
      ),
  ];

  // --- parts ---

  Widget _identity(DmToolColors p, double size) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      nameField ??
          StyledTitle(
            name,
            size: name.length > 20 ? size * 0.82 : size,
            color: p.isBook ? p.headInk : null,
            maxLines: 3,
          ),
      const SizedBox(height: 4),
      Text(
        line,
        style: TextStyle(
          fontFamily: p.headingFont,
          fontSize: p.isBook ? 17.5 : 14.5,
          height: 1.25,
          fontStyle: p.isBook ? FontStyle.italic : null,
          fontWeight: p.isBook ? null : FontWeight.w600,
          color: p.isBook
              ? p.sidebarLabelSecondary
              : p.tabActiveText.withValues(alpha: 0.78),
        ),
      ),
      if (world != null && onWorld != null)
        InkWell(
          onTap: onWorld,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.public, size: 15, color: p.accentInk),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    world!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: p.uiFont,
                      fontSize: p.isBook ? 15 : 13,
                      fontWeight: FontWeight.w600,
                      color: p.accentInk,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
    ],
  );

  Widget _portrait(double? w, double h) => Builder(
    builder: (context) {
      final p = paletteOf(context);
      return InkWell(
        onTap: onArt,
        child: Stack(
          children: [
            StyledPlate(
              art,
              width: w ?? double.infinity,
              height: h,
              radius: p.isBook ? 6 : 14,
              iconSize: 36,
            ),
            if (onArt != null)
              Positioned(
                right: 6,
                bottom: 6,
                child: Glass(
                  child: Padding(
                    padding: const EdgeInsets.all(7),
                    child: Icon(
                      Icons.photo_camera_outlined,
                      size: 17,
                      color: p.tabActiveText,
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );

  double get _share => maxHp <= 0 ? 0 : (hp / maxHp).clamp(0.0, 1.0);
  Color _hpInk(DmToolColors p) => _share <= 0.34 ? p.dangerInk : p.tabActiveText;

  Widget _hpBar(DmToolColors p, double h) => ClipRRect(
    borderRadius: p.r(h),
    child: LinearProgressIndicator(
      value: _share,
      minHeight: h,
      color: _share <= 0.34
          ? p.dangerInk
          : p.isBook
          ? p.headInk
          : p.accentInk,
      backgroundColor: p.tabActiveText.withValues(alpha: 0.13),
    ),
  );

  Widget _hpChip(DmToolColors p) => Semantics(
    button: onHp != null,
    child: InkWell(
      onTap: onHp,
      borderRadius: p.r(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: SizedBox(
          width: 86,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Icon(Icons.favorite, size: 14, color: _hpInk(p)),
                  const SizedBox(width: 5),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '$hp / $maxHp',
                        style: TextStyle(
                          fontFamily: p.headingFont,
                          fontSize: p.isBook ? 18 : 15,
                          fontWeight: FontWeight.bold,
                          color: _hpInk(p),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              _hpBar(p, 4),
            ],
          ),
        ),
      ),
    ),
  );

  List<Widget> _vitals(BuildContext context, DmToolColors p) {
    final l10n = L10n.of(context)!;
    final hpRow = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              '$hp',
              style: TextStyle(
                fontFamily: p.headingFont,
                fontSize: p.isBook ? 42 : 36,
                height: 1,
                fontWeight: FontWeight.bold,
                color: _hpInk(p),
              ),
            ),
            Text(
              ' / $maxHp',
              style: TextStyle(
                fontFamily: p.headingFont,
                fontSize: p.isBook ? 22 : 18,
                color: p.sidebarLabelSecondary,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n.levelUpHitPoints,
                style: TextStyle(
                  fontFamily: p.uiFont,
                  fontSize: p.isBook ? 15.5 : 13,
                  color: p.sidebarLabelSecondary,
                ),
              ),
            ),
            if (onHp != null)
              Icon(
                Icons.exposure,
                size: 20,
                color: p.sidebarLabelSecondary,
              ),
          ],
        ),
        const SizedBox(height: 8),
        _hpBar(p, 6),
      ],
    );
    Widget stat((String, String) s) => Expanded(
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              s.$2,
              maxLines: 1,
              style: TextStyle(
                fontFamily: p.headingFont,
                fontSize: p.isBook ? 25 : 20,
                height: 1.1,
                fontWeight: FontWeight.bold,
                color: p.tabActiveText,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            s.$1,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: p.uiFont,
              fontSize: p.isBook ? 13.5 : 11.5,
              fontWeight: FontWeight.w600,
              color: p.sidebarLabelSecondary,
            ),
          ),
        ],
      ),
    );
    final statRow = TightText(
      child: Row(children: [for (final s in stats) stat(s)]),
    );
    return [
      if (p.isBook) ...[
        BookRule(heavy: true, color: p.headInk),
        InkWell(
          onTap: onHp,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: hpRow,
          ),
        ),
        const BookRule(),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: statRow,
        ),
        BookRule(heavy: true, color: p.headInk),
      ] else ...[
        Material(
          color: p.featureCardBg,
          borderRadius: p.r(14),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              InkWell(
                onTap: onHp,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                  child: hpRow,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 2, 10, 14),
                child: statRow,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
      ],
      if (pending > 0)
        InkWell(
          onTap: onPending,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                Icon(Icons.auto_awesome, size: 19, color: p.accentInk),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    l10n.sheetPending('$pending'),
                    style: TextStyle(
                      fontFamily: p.uiFont,
                      fontSize: p.isBook ? 17 : 14.5,
                      fontWeight: FontWeight.bold,
                      color: p.accentInk,
                    ),
                  ),
                ),
                Icon(Icons.chevron_right, size: 20, color: p.accentInk),
              ],
            ),
          ),
        ),
      if (p.isBook)
        Wrap(
          spacing: 20,
          children: [
            for (final a in actions) BookLink(a.label, onTap: a.onTap),
          ],
        )
      else
        Row(
          children: [
            for (final (i, a) in actions.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(child: TightText(child: _action(p, a))),
            ],
          ],
        ),
    ];
  }

  Widget _action(DmToolColors p, StyledAction a) => Material(
    color: p.featureCardBg,
    borderRadius: p.r(12),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: a.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        child: Column(
          children: [
            Icon(a.icon, size: 20, color: p.accentInk),
            const SizedBox(height: 5),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                a.label,
                maxLines: 1,
                style: TextStyle(
                  fontFamily: p.uiFont,
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: p.tabActiveText,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _EmptyPage extends StatelessWidget {
  const _EmptyPage();
  @override
  Widget build(BuildContext context) => StyledEmpty(
    icon: Icons.edit_outlined,
    text: L10n.of(context)!.sheetEmptyPage,
  );
}
