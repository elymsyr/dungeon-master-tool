// A card in read mode in the Rulebook and Gallery layouts. The entity card
// sorts its fields into facts (short values) and blocks (things you read);
// this file only lays them out.
//
// Rulebook: a stat block without boxes, facts as running lines, long parts
// under ruled headings, and a line of words that jumps to them.
// Gallery: the picture leads under the bars, key values sit on its foot and
// the long parts are tabs, remembered from card to card of one kind.
import 'package:flutter/material.dart';

import '../../../core/utils/screen_type.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/dm_tool_colors.dart';
import '../asset_ref_image.dart';
import '../perf/spread_column.dart';
import '../markdown_text_area.dart';
import 'reading_text.dart';
import 'kit.dart';

class CardValue {
  const CardValue(this.text, {this.onTap, this.onLongPress});
  final String text;
  final VoidCallback? onTap, onLongPress;
}

/// A label with one or more short values. Without values it is a mark that
/// simply holds ("Ritual").
class CardFact {
  const CardFact(this.label, this.values, {this.numeric = false});
  final String label;
  final List<CardValue> values;
  final bool numeric;

  String get text => values.map((v) => v.text).join(', ');
}

/// A field that draws itself. [reading] ones get a heading or a tab.
class CardBlock {
  const CardBlock(this.label, this.child, {this.reading = false});
  final String label;
  final Widget child;
  final bool reading;
}

/// One group of the template.
class CardSection {
  const CardSection(this.title, this.facts, this.blocks);
  final String title;
  final List<CardFact> facts;
  final List<CardBlock> blocks;
}

class StyledCardPage extends StatefulWidget {
  const StyledCardPage({
    super.key,
    required this.kind,
    required this.name,
    required this.subtitle,
    required this.icon,
    required this.images,
    required this.onImage,
    required this.highlights,
    required this.description,
    required this.sections,
    required this.notes,
    required this.colophon,
    required this.marks,
    this.onFight,
  });

  /// The category, so the open tab carries over to the next card of its kind.
  final String kind;
  final String name, subtitle, colophon;
  final IconData icon;
  final List<String> images;
  final ValueChanged<int> onImage;
  final List<CardFact> highlights;
  final Widget? description, notes;
  final List<CardSection> sections;
  final List<Widget> marks;
  final VoidCallback? onFight;

  @override
  State<StyledCardPage> createState() => _StyledCardPageState();
}

class _StyledCardPageState extends State<StyledCardPage> {
  static final _lastTab = <String, String>{};

  /// Width of the page itself; on wide screens it may share the window.
  static const _twoColumns = 780.0;

  final _anchors = <String, GlobalKey>{};
  late String? _tab = _lastTab[widget.kind];

  StyledCardPage get w => widget;
  List<CardBlock> get _reading => [
    for (final s in w.sections) ...s.blocks.where((b) => b.reading),
  ];

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final two = box.maxWidth >= _twoColumns;
        final Widget page = two
            ? _wide(context, p)
            : p.isBook
            ? _bookPhone(context, p)
            : _galleryPhone(context, p);
        return ColoredBox(
          color: p.canvasBg,
          child: SingleChildScrollView(
            child: two
                ? Align(
                    alignment: Alignment.topLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1180),
                      child: page,
                    ),
                  )
                : page,
          ),
        );
      },
    );
  }

  // --- pages ---

  Widget _bookPhone(BuildContext context, DmToolColors p) {
    final pad = MediaQuery.paddingOf(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 6 + pad.top, 20, 32 + pad.bottom),
      child: SpreadColumn(
        page: (w.kind, w.name),
        first: 8,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _title(p, 38)),
              if (w.images.isNotEmpty) ...[
                const SizedBox(width: 16),
                _plate(108, 140),
              ],
            ],
          ),
          const SizedBox(height: 14),
          ..._bookHead(p),
          ..._overview(p),
          if (_reading.length > 1) _jumpLine(p),
          ..._readingSections(p),
          if (w.notes != null) _notes(p),
          _colophon(p),
        ],
      ),
    );
  }

  /// Key values between two rules, then what can be done with the card.
  List<Widget> _bookHead(DmToolColors p) => [
    if (w.highlights.isNotEmpty) ...[
      BookRule(heavy: true, color: p.headInk),
      _highlights(p),
      BookRule(heavy: true, color: p.headInk),
      const SizedBox(height: 4),
    ] else
      BookRule(heavy: true, color: p.headInk),
    _actions(p),
    if (w.description != null) ...[
      const SizedBox(height: 4),
      w.description!,
      const SizedBox(height: 16),
    ],
  ];

  Widget _galleryPhone(BuildContext context, DmToolColors p) {
    final pad = MediaQuery.paddingOf(context);
    final art = w.images.isNotEmpty;
    final height = (MediaQuery.sizeOf(context).height * 0.52).clamp(
      300.0,
      460.0,
    );
    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (w.onFight == null)
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [Expanded(child: _title(p, 34)), ...w.marks],
          )
        else
          _title(p, 34),
        if (w.highlights.isNotEmpty) ...[
          const SizedBox(height: 14),
          _highlights(p),
        ],
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (art)
          Stack(
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: height,
                child: _Pictures(images: w.images, onImage: w.onImage),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: height + 1,
                child: const IgnorePointer(child: ArtFade(from: 0.5, top: true)),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(20, height - 88, 20, 0),
                child: head,
              ),
            ],
          )
        else
          Padding(
            padding: EdgeInsets.fromLTRB(20, pad.top + 12, 20, 0),
            child: head,
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(20, 14, 20, 32 + pad.bottom),
          child: SpreadColumn(
            page: (w.kind, w.name),
            first: 5,
            children: [
              if (w.onFight != null) _actions(p),
              if (w.description != null) ...[
                SizedBox(height: w.onFight == null ? 2 : 16),
                w.description!,
              ],
              const SizedBox(height: 14),
              ..._galleryBody(p, overview: true),
              _colophon(p),
            ],
          ),
        ),
      ],
    );
  }

  Widget _wide(BuildContext context, DmToolColors p) {
    final side = <Widget>[
      if (w.images.isNotEmpty) ...[
        _plate(null, 380),
        const SizedBox(height: 16),
      ],
      if (p.isBook) ...[
        if (w.highlights.isNotEmpty) ...[
          BookRule(heavy: true, color: p.headInk),
          _highlights(p),
          BookRule(heavy: true, color: p.headInk),
          const SizedBox(height: 12),
        ],
      ] else if (w.highlights.isNotEmpty) ...[
        _highlights(p),
        const SizedBox(height: 14),
      ],
      ..._overview(p),
    ];
    final empty = side.isEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(36, 28, 36, 60),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!empty) ...[
            SizedBox(
              width: 300,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: side,
              ),
            ),
            const SizedBox(width: 36),
          ],
          Expanded(
            child: SpreadColumn(
              page: (w.kind, w.name),
              first: 8,
              children: [
                _title(p, p.isBook ? 46 : 40),
                const SizedBox(height: 10),
                if (p.isBook) BookRule(heavy: true, color: p.headInk),
                _actions(p),
                if (w.description != null) ...[
                  const SizedBox(height: 6),
                  w.description!,
                  const SizedBox(height: 18),
                ],
                if (p.isBook) ...[
                  if (_reading.length > 1) _jumpLine(p),
                  ..._readingSections(p),
                  if (w.notes != null) _notes(p),
                ] else
                  ..._galleryBody(p, overview: false),
                _colophon(p),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --- parts ---

  Widget _title(DmToolColors p, double size) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      StyledTitle(
        w.name,
        size: w.name.length > 22 ? size * 0.82 : size,
        color: p.isBook ? p.headInk : null,
        maxLines: 4,
      ),
      if (w.subtitle.isNotEmpty) ...[
        SizedBox(height: p.isBook ? 5 : 3),
        Text(
          w.subtitle,
          style: TextStyle(
            fontFamily: p.headingFont,
            fontSize: p.isBook ? 17 : 14.5,
            height: 1.25,
            fontStyle: p.isBook ? FontStyle.italic : null,
            fontWeight: p.isBook ? null : FontWeight.w600,
            color: p.isBook
                ? p.sidebarLabelSecondary
                : p.tabActiveText.withValues(alpha: 0.78),
          ),
        ),
      ],
    ],
  );

  Widget _plate(double? width, double height) => SizedBox(
    width: width,
    height: height,
    child: ClipRRect(
      borderRadius: paletteOf(context).r(paletteOf(context).isBook ? 6 : 14),
      child: _Pictures(images: w.images, onImage: w.onImage),
    ),
  );

  Widget _highlights(DmToolColors p) {
    final facts = w.highlights;
    final words = facts.any((f) => !f.numeric);
    Widget cell(CardFact f) {
      final v = f.values.isEmpty ? null : f.values.first;
      final text = Text(
        f.values.isEmpty ? '✓' : f.text,
        maxLines: 2,
        textAlign: words ? TextAlign.start : TextAlign.center,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: p.headingFont,
          fontSize: words ? (p.isBook ? 17 : 15) : (p.isBook ? 27 : 23),
          height: 1.1,
          fontWeight: FontWeight.bold,
          color: p.tabActiveText,
        ),
      );
      final label = Text(
        // Over a number the words stand one under the other, whole.
        words || f.label.length < 10
            ? f.label
            : f.label.replaceFirst(' ', '\n'),
        maxLines: 2,
        textAlign: words ? TextAlign.start : TextAlign.center,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          height: 1.15,
          fontFamily: p.uiFont,
          fontSize: p.isBook ? 13.5 : 11.5,
          fontWeight: FontWeight.bold,
          color: p.sidebarLabelSecondary,
        ),
      );
      return InkWell(
        onTap: v?.onTap,
        onLongPress: v?.onLongPress,
        child: Padding(
          padding: EdgeInsets.symmetric(
            vertical: p.isBook ? 9 : 10,
            horizontal: words ? (p.isBook ? 0 : 8) : 3,
          ),
          child: Column(
            crossAxisAlignment: words
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              if (words) ...[label, const SizedBox(height: 2), text] else ...[
                text,
                const SizedBox(height: 3),
                FittedBox(fit: BoxFit.scaleDown, child: label),
              ],
            ],
          ),
        ),
      );
    }

    // Numbers stand in one row; words need room, so they go two by two.
    final perRow = words ? 2 : facts.length;
    Widget row(List<CardFact> part) => TightText(child: IntrinsicHeight(child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < perRow; i++) ...[
          if (i > 0) SizedBox(width: p.isBook ? 12 : 8),
          Expanded(
            child: i >= part.length
                ? const SizedBox.shrink()
                : p.isBook
                ? cell(part[i])
                : Material(
                    color: p.featureCardBg.withValues(alpha: 0.82),
                    borderRadius: p.r(10),
                    clipBehavior: Clip.antiAlias,
                    child: cell(part[i]),
                  ),
          ),
        ],
      ],
    )));
    return Column(
      children: [
        for (var i = 0; i < facts.length; i += perRow) ...[
          if (i > 0 && !p.isBook) const SizedBox(height: 8),
          row(facts.skip(i).take(perRow).toList()),
        ],
      ],
    );
  }

  Widget _actions(DmToolColors p) {
    final l10n = L10n.of(context)!;
    final marks = Row(mainAxisSize: MainAxisSize.min, children: w.marks);
    if (p.isBook) {
      return SizedBox(
        height: 44,
        child: Row(
          children: [
            if (w.onFight != null)
              BookLink(l10n.cardToBattle, onTap: w.onFight, size: 17),
            const Spacer(),
            marks,
          ],
        ),
      );
    }
    return Row(
      children: [
        if (w.onFight != null)
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: isPhone(context) ? double.infinity : 260,
                ),
                child: StyledBigButton(
                  icon: Icons.sports_kabaddi,
                  label: l10n.cardToBattle,
                  onTap: w.onFight,
                  height: 48,
                ),
              ),
            ),
          )
        else
          const Spacer(),
        const SizedBox(width: 10),
        marks,
      ],
    );
  }

  /// Short facts and small tables of every group, without the reading parts.
  List<Widget> _overview(DmToolColors p) => [
    for (final s in w.sections)
      if (s.facts.isNotEmpty || s.blocks.any((b) => !b.reading)) ...[
        for (final b in s.blocks)
          if (!b.reading)
            Padding(padding: const EdgeInsets.only(bottom: 10), child: b.child),
        if (s.facts.isNotEmpty) FactGroup(s.facts, title: s.title),
      ],
    if (p.isBook && w.sections.any((s) => s.facts.isNotEmpty))
      const SizedBox(height: 6),
  ];

  Widget _jumpLine(DmToolColors p) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Wrap(
      spacing: 18,
      children: [
        for (final b in _reading)
          BookLink(
            b.label,
            onTap: () {
              final c = _anchors[b.label]?.currentContext;
              if (c == null) return;
              Scrollable.ensureVisible(
                c,
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOut,
              );
            },
          ),
      ],
    ),
  );

  List<Widget> _readingSections(DmToolColors p) => [
    for (final b in _reading)
      Padding(
        key: _anchors[b.label] ??= GlobalKey(),
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [StyledSection(b.label), b.child],
        ),
      ),
  ];

  List<Widget> _galleryBody(DmToolColors p, {required bool overview}) {
    final l10n = L10n.of(context)!;
    final reading = _reading;
    final facts = overview ? _overview(p) : const <Widget>[];
    final tabs = <(String, String)>[
      if (facts.isNotEmpty) ('', l10n.cardOverview),
      for (final b in reading) (b.label, b.label),
      if (w.notes != null) ('\n', l10n.dmNotesTitle),
    ];
    // A short card needs no tabs: everything fits under one thumb.
    if (tabs.length < 3) {
      return [
        ...facts,
        for (final b in reading)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (b.label.isNotEmpty) StyledSection(b.label),
                b.child,
              ],
            ),
          ),
        if (w.notes != null) _notes(p),
      ];
    }
    final open = tabs.any((t) => t.$1 == _tab) ? _tab! : tabs.first.$1;
    return [
      StyledTabs<String>(
        tabs: tabs,
        current: open,
        onSelect: (t) => setState(() {
          _tab = t;
          _lastTab[w.kind] = t;
        }),
      ),
      const SizedBox(height: 16),
      if (open.isEmpty)
        ...facts
      else if (open == '\n')
        w.notes!
      else
        reading.firstWhere((b) => b.label == open).child,
    ];
  }

  Widget _notes(DmToolColors p) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      StyledSection(
        L10n.of(context)!.dmNotesTitle,
        trailing: Icon(
          Icons.lock_outline,
          size: 17,
          color: p.sidebarLabelSecondary,
        ),
      ),
      w.notes!,
      const SizedBox(height: 12),
    ],
  );

  Widget _colophon(DmToolColors p) => w.colophon.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 18),
          child: StyledCaption(w.colophon, maxLines: 4, size: 13),
        );
}

/// Short facts of one group: running lines (Rulebook) or a soft panel, two to
/// a row, headed by the group (Gallery).
class FactGroup extends StatelessWidget {
  const FactGroup(this.facts, {super.key, this.title = ''});
  final List<CardFact> facts;
  final String title;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    if (p.isBook) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Wrap(
          spacing: 20,
          runSpacing: 5,
          children: [for (final f in facts) FactLine(f)],
        ),
      );
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
      decoration: BoxDecoration(color: p.featureCardBg, borderRadius: p.r(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title.isNotEmpty) ...[
            StyledCaption(title, strong: true, size: 12.5, color: p.accentInk),
            const SizedBox(height: 9),
          ],
          LayoutBuilder(
            builder: (context, box) {
              final half = (box.maxWidth - 14) / 2;
              return Wrap(
                spacing: 14,
                runSpacing: 11,
                children: [
                  for (final f in facts)
                    SizedBox(
                      width: f.text.length > 22 || f.values.length > 2
                          ? box.maxWidth
                          : half,
                      child: FactLine(f),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// "AC 17" on a line (Rulebook) or a caption over its value (Gallery). Values
/// that lead somewhere are dotted or tinted.
class FactLine extends StatelessWidget {
  const FactLine(this.fact, {super.key});
  final CardFact fact;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final base = TextStyle(
      fontFamily: p.headingFont,
      fontSize: p.isBook ? 17 : 14.5,
      height: 1.3,
      color: p.tabActiveText,
    );
    final label = p.isBook
        ? base.copyWith(fontWeight: FontWeight.bold)
        : base.copyWith(fontSize: 12, color: p.sidebarLabelSecondary);
    if (fact.values.isEmpty) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check, size: 16, color: p.accentInk),
          const SizedBox(width: 5),
          Flexible(child: Text(fact.label, style: base)),
        ],
      );
    }
    final values = <InlineSpan>[
      for (final (i, v) in fact.values.indexed) ...[
        if (i > 0) const TextSpan(text: ', '),
        if (v.onTap == null)
          TextSpan(text: v.text)
        else
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: InkWell(
              onTap: v.onTap,
              onLongPress: v.onLongPress,
              child: Text(
                v.text,
                style: p.isBook
                    ? base.copyWith(
                        decoration: TextDecoration.underline,
                        decorationStyle: TextDecorationStyle.dotted,
                        decorationColor: p.sidebarLabelSecondary,
                      )
                    : base.copyWith(
                        fontWeight: FontWeight.bold,
                        color: p.accentInk,
                      ),
              ),
            ),
          ),
      ],
    ];
    if (p.isBook) {
      return Text.rich(
        TextSpan(
          style: base,
          children: [TextSpan(text: '${fact.label} ', style: label), ...values],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          fact.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: label,
        ),
        Text.rich(
          TextSpan(
            style: base.copyWith(fontWeight: FontWeight.bold),
            children: values,
          ),
        ),
      ],
    );
  }
}

/// Ability scores. Rulebook: six columns between rules. Gallery: the
/// modifier large over a bar as long as the score.
class StyledAbilities extends StatelessWidget {
  const StyledAbilities(this.scores, {super.key});

  /// (label, score, modifier)
  final List<(String, int, int)> scores;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    String signed(int m) => m < 0 ? '−${-m}' : '+$m';
    Widget column((String, int, int) s) {
      final (label, score, mod) = s;
      final name = Text(
        label,
        maxLines: 1,
        style: TextStyle(
          fontFamily: p.uiFont,
          fontSize: p.isBook ? 13 : 11,
          fontWeight: FontWeight.bold,
          color: p.isBook ? p.headInk : p.sidebarLabelSecondary,
        ),
      );
      if (p.isBook) {
        return Column(
          children: [
            name,
            Text(
              '$score',
              style: TextStyle(
                fontFamily: p.headingFont,
                fontSize: 21,
                height: 1.2,
                fontWeight: FontWeight.bold,
                color: p.tabActiveText,
              ),
            ),
            Text(
              signed(mod),
              style: TextStyle(
                fontFamily: p.headingFont,
                fontSize: 15,
                height: 1.1,
                color: p.sidebarLabelSecondary,
              ),
            ),
          ],
        );
      }
      return Column(
        children: [
          Text(
            signed(mod),
            style: TextStyle(
              fontSize: 19,
              height: 1.2,
              fontWeight: FontWeight.bold,
              color: p.tabActiveText,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 5),
            child: ClipRRect(
              borderRadius: p.r(3),
              child: LinearProgressIndicator(
                value: (score / 30).clamp(0.0, 1.0),
                minHeight: 5,
                color: p.accentInk,
                backgroundColor: p.tabActiveText.withValues(alpha: 0.12),
              ),
            ),
          ),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '$label '),
                TextSpan(
                  text: '$score',
                  style: TextStyle(color: p.tabActiveText),
                ),
              ],
            ),
            maxLines: 1,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: p.sidebarLabelSecondary,
            ),
          ),
        ],
      );
    }

    final row = Row(
      children: [
        for (final s in scores) Expanded(child: TightText(child: column(s))),
      ],
    );
    if (p.isBook) {
      return Column(
        children: [
          BookRule(color: p.headInk),
          Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: row),
          BookRule(color: p.headInk),
        ],
      );
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 13, 8, 12),
      decoration: BoxDecoration(color: p.featureCardBg, borderRadius: p.r(12)),
      child: row,
    );
  }
}

/// Markdown in the reading size of the layout.
class CardText extends StatefulWidget {
  const CardText(this.text, {super.key, this.size});
  final String text;
  final double? size;

  @override
  State<CardText> createState() => _CardTextState();
}

class _CardTextState extends State<CardText> {
  late final _ctrl = TextEditingController(text: widget.text);

  @override
  void didUpdateWidget(CardText old) {
    super.didUpdateWidget(old);
    if (_ctrl.text != widget.text) _ctrl.text = widget.text;
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return MarkdownTextArea(
      controller: _ctrl,
      readOnly: true,
      textStyle: TextStyle(
        fontSize: widget.size ?? (p.isBook ? 17 : 15),
        height: 1.42,
        color: p.srdInk,
      ),
    );
  }
}

/// Linked cards with their text: run-in names as in a printed stat block
/// (Rulebook), one soft panel each (Gallery).
class StyledRefList extends StatelessWidget {
  const StyledRefList(this.entries, {super.key});

  /// (id, name, side note, text, open, preview)
  final List<
    ({
      String id,
      String name,
      String? note,
      String text,
      VoidCallback? onTap,
      VoidCallback? onLongPress,
    })
  >
  entries;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final title = TextStyle(
      fontFamily: p.headingFont,
      fontSize: p.isBook ? 17 : 15.5,
      height: 1.3,
      fontWeight: FontWeight.bold,
      fontStyle: p.isBook ? FontStyle.italic : null,
      color: p.isBook ? p.headInk : p.tabActiveText,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final e in entries)
          Builder(
            builder: (context) {
              final body = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    onTap: e.onTap,
                    onLongPress: e.onLongPress,
                    child: Text.rich(
                      TextSpan(
                        text: e.name,
                        style: title,
                        children: [
                          if (e.note != null)
                            TextSpan(
                              text: '  ${e.note}',
                              style: title.copyWith(
                                fontSize: 13.5,
                                fontWeight: FontWeight.normal,
                                color: p.sidebarLabelSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (e.text.isNotEmpty) ...[
                    SizedBox(height: p.isBook ? 1 : 4),
                    CardText(e.text, size: p.isBook ? 16 : 14),
                  ],
                ],
              );
              return p.isBook
                  ? Padding(
                      padding: const EdgeInsets.only(bottom: 11),
                      child: body,
                    )
                  : Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
                      decoration: BoxDecoration(
                        color: p.featureCardBg,
                        borderRadius: p.r(12),
                      ),
                      child: body,
                    );
            },
          ),
      ],
    );
  }
}

/// The card's pictures, one at a time; a tap opens the full one.
class _Pictures extends StatefulWidget {
  const _Pictures({required this.images, required this.onImage});
  final List<String> images;
  final ValueChanged<int> onImage;

  @override
  State<_Pictures> createState() => _PicturesState();
}

class _PicturesState extends State<_Pictures> {
  int _i = 0;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final n = widget.images.length;
    Widget one(int i) => GestureDetector(
      onTap: () => showAssetRefFullScreen(context, widget.images[i]),
      child: StyledArt(
        ArtSource(path: widget.images[i]),
        alignment: Alignment.topCenter,
      ),
    );
    if (n == 1) return SizedBox.expand(child: one(0));
    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          itemCount: n,
          onPageChanged: (i) {
            setState(() => _i = i);
            widget.onImage(i);
          },
          itemBuilder: (_, i) => one(i),
        ),
        Positioned(
          right: 10,
          bottom: p.isGallery && isPhone(context) ? null : 10,
          top: p.isGallery && isPhone(context)
              ? MediaQuery.paddingOf(context).top + 8
              : null,
          child: IgnorePointer(
            child: Glass(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              child: Text(
                '${_i + 1}/$n',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: p.tabActiveText,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
