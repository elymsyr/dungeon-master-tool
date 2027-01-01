// The turn order in the Rulebook and Gallery layouts: a whole phone page, or
// the panel beside the map on wide screens. Tapping a fighter opens what can
// be done with it in place; tapping its hit points opens the number pad.
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/dm_tool_colors.dart';
import 'kit.dart';

/// A value from the template's own columns (AC, speed, morale).
class BattleStat {
  const BattleStat(this.label, this.value, this.onEdit);
  final String label, value;
  final VoidCallback? onEdit;
}

class BattleFighter {
  const BattleFighter({
    required this.id,
    required this.name,
    required this.art,
    required this.init,
    required this.hp,
    required this.maxHp,
    required this.stats,
    required this.conditionNames,
    required this.conditions,
    required this.actions,
    required this.onHp,
    required this.onInit,
    this.onCondition,
    this.onOpen,
  });
  final String id, name;
  final ArtSource art;

  /// Null in a free template that sorts by nothing.
  final int? init;
  final int hp, maxHp;
  final List<BattleStat> stats;
  final List<String> conditionNames;
  final List<Widget> conditions;
  final List<StyledAction> actions;
  final VoidCallback onHp, onInit;
  final VoidCallback? onCondition, onOpen;

  double get share => maxHp <= 0 ? 0 : (hp / maxHp).clamp(0.0, 1.0);
}

class StyledBattle extends StatefulWidget {
  const StyledBattle({
    super.key,
    required this.round,
    required this.turn,
    required this.fighters,
    required this.encounter,
    required this.encounters,
    required this.add,
    required this.onRoll,
    required this.tools,
    required this.more,
    required this.onNext,
    required this.emptyText,
    this.onReorder,
    this.log,
    this.onLog,
    this.compact = false,
  });
  final int round, turn;
  final List<BattleFighter> fighters;
  final String encounter;

  /// Switch to, add, rename or delete an encounter.
  final List<StyledAction> encounters;
  final List<StyledAction> add, more;
  final VoidCallback? onRoll;
  final List<Widget> tools;
  final VoidCallback? onNext;
  final void Function(int from, int to)? onReorder;
  final String emptyText;

  /// Newest last. Null where the log has a place of its own.
  final List<String>? log;
  final ValueChanged<String>? onLog;

  /// The panel beside the map.
  final bool compact;

  @override
  State<StyledBattle> createState() => _StyledBattleState();
}

class _StyledBattleState extends State<StyledBattle> {
  String? _open;
  bool _allLog = false;
  final _note = TextEditingController();

  StyledBattle get w => widget;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final l10n = L10n.of(context)!;
    final n = w.fighters.length;
    final turn = w.turn >= 0 && w.turn < n ? w.turn : -1;
    final next = n == 0 ? null : w.fighters[(turn + 1) % n];
    final m = w.compact ? 16.0 : 20.0;
    final hero = p.isGallery && n > 0 ? w.fighters[turn < 0 ? 0 : turn] : null;

    // Who comes next is the question at the table, so the Gallery lists the
    // others from the next one on. A free template is ordered by hand there,
    // and then the list stays as it is.
    final order = <int>[
      if (hero != null && w.onReorder == null)
        for (var k = 1; k < n; k++) ((turn < 0 ? 0 : turn) + k) % n
      else
        for (var k = 0; k < n; k++) k,
    ];

    Widget row(int i) {
      final f = w.fighters[i];
      final active = i == turn;
      // A new round starts where the order wraps.
      final wraps =
          hero != null && w.onReorder == null && i == 0 && order.first != 0;
      final body = Padding(
        // The band of the acting one reaches into the margin, so the columns
        // stay in line.
        padding: EdgeInsets.symmetric(
          horizontal: p.isBook && !active ? m : m - 10,
        ),
        child: _row(p, f, active: active),
      );
      return Column(
        key: ValueKey(f.id),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (wraps)
            Padding(
              padding: EdgeInsets.fromLTRB(m, 12, m, 4),
              child: StyledCaption(
                l10n.sessionRound(w.round + 1),
                strong: true,
              ),
            ),
          body,
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: _header(p, l10n, m)),
              if (n == 0)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: m),
                    child: Column(
                      children: [
                        StyledEmpty(
                          icon: Icons.sports_kabaddi,
                          text: w.emptyText,
                        ),
                        for (final a in w.add)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: SizedBox(
                              width: double.infinity,
                              child: StyledSoftButton(
                                icon: a.icon,
                                label: a.label,
                                onTap: a.onTap,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              if (hero != null)
                SliverToBoxAdapter(child: _hero(p, l10n, hero, m)),
              if (w.onReorder == null)
                SliverList.builder(
                  itemCount: order.length,
                  itemBuilder: (_, k) => row(order[k]),
                )
              else
                SliverReorderableList(
                  itemCount: n,
                  onReorderItem: w.onReorder!,
                  itemBuilder: (_, i) => ReorderableDelayedDragStartListener(
                    key: ValueKey(w.fighters[i].id),
                    index: i,
                    child: Material(color: p.canvasBg, child: row(i)),
                  ),
                ),
              if (w.log != null)
                SliverToBoxAdapter(child: _log(p, l10n, m)),
              const SliverToBoxAdapter(child: SizedBox(height: 16)),
            ],
          ),
        ),
        if (n > 0)
          Padding(
            padding: EdgeInsets.fromLTRB(m, 8, m, 10),
            child: StyledBigButton(
              icon: Icons.skip_next,
              label: turn < 0
                  ? l10n.battleStart
                  : l10n.battleNext(next!.name),
              onTap: w.onNext,
            ),
          ),
      ],
    );
  }

  Widget _header(DmToolColors p, L10n l10n, double m) {
    final tools = IconButtonTheme(
      data: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: p.tabActiveText,
          iconSize: 21,
          minimumSize: const Size(40, 40),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [...w.tools, StyledMoreButton(actions: w.more)],
      ),
    );
    Widget word(String text, {IconData? icon, VoidCallback? onTap}) {
      if (p.isBook) {
        return onTap == null
            ? IgnorePointer(child: BookLink(text, onTap: () {}))
            : BookLink(text, onTap: onTap);
      }
      return Material(
        color: p.sidebarFilterBg,
        borderRadius: p.buttonRadius,
        child: InkWell(
          onTap: onTap,
          borderRadius: p.buttonRadius,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: p.tabActiveText),
                  const SizedBox(width: 6),
                ],
                Text(
                  text,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: p.tabActiveText,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(m, w.compact ? 12 : 2, m - 8, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: StyledTitle(
                  l10n.sessionRound(w.round),
                  size: p.isBook
                      ? (w.compact ? 32 : 42)
                      : (w.compact ? 24 : 30),
                  color: p.isBook ? p.headInk : null,
                  maxLines: 1,
                ),
              ),
              tools,
            ],
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.only(top: p.isBook ? 0 : 8, bottom: 6),
            child: Row(
              children: [
                StyledMoreButton(
                  actions: w.encounters,
                  child: Row(
                    children: [
                      word(w.encounter, icon: Icons.unfold_more),
                      if (p.isBook)
                        Icon(
                          Icons.arrow_drop_down,
                          size: 20,
                          color: p.accentInk,
                        ),
                    ],
                  ),
                ),
                SizedBox(width: p.isBook ? 14 : 8),
                if (w.onRoll != null) ...[
                  word(
                    l10n.battleRoll,
                    icon: Icons.casino_outlined,
                    onTap: w.onRoll,
                  ),
                  SizedBox(width: p.isBook ? 18 : 8),
                ],
                if (w.add.isNotEmpty)
                  StyledMoreButton(
                    actions: w.add,
                    child: word(l10n.sessionAdd, icon: Icons.person_add_alt),
                  ),
              ],
            ),
          ),
          if (p.isBook)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: BookRule(heavy: true, color: p.tabActiveText),
            ),
        ],
      ),
    );
  }

  // --- the acting creature (Gallery) ---

  Widget _hero(DmToolColors p, L10n l10n, BattleFighter f, double m) {
    final low = f.share <= 0.5;
    return Padding(
      padding: EdgeInsets.fromLTRB(m, 4, m, 12),
      child: Container(
        decoration: BoxDecoration(
          color: p.featureCardBg,
          borderRadius: p.r(16),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: w.compact ? 200 : 248,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Ends short of the fade, or its last line shows through.
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: GestureDetector(
                      onTap: f.onOpen,
                      child: StyledArt(
                        f.art,
                        iconSize: 72,
                        alignment: Alignment.topCenter,
                      ),
                    ),
                  ),
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const [0.35, 0.86, 0.96],
                          colors: [
                            p.featureCardBg.withValues(alpha: 0),
                            p.featureCardBg.withValues(alpha: 0.96),
                            p.featureCardBg,
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 12,
                    left: 12,
                    child: IgnorePointer(
                      child: Glass(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 6,
                        ),
                        child: Text(
                          w.turn < 0 ? l10n.battleFirst : l10n.battleNow,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: p.tabActiveText,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 18,
                    right: 18,
                    bottom: 4,
                    child: IgnorePointer(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          StyledTitle(f.name, size: 27),
                          if (_caption(l10n, f).isNotEmpty)
                            StyledCaption(
                              _caption(l10n, f),
                              color: p.tabActiveText.withValues(alpha: 0.8),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            InkWell(
              onTap: f.onHp,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: p.r(4),
                        child: LinearProgressIndicator(
                          value: f.share,
                          minHeight: 8,
                          color: low ? p.dangerInk : p.accentInk,
                          backgroundColor: p.tabActiveText.withValues(
                            alpha: 0.12,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    _hp(p, f, 24),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 12, 14),
              child: _controls(p, l10n, f),
            ),
          ],
        ),
      ),
    );
  }

  String _caption(L10n l10n, BattleFighter f) => [
    for (final s in f.stats)
      if (s.value.isNotEmpty) '${s.label} ${s.value}',
    ...f.conditionNames,
  ].join(' · ');

  Widget _hp(DmToolColors p, BattleFighter f, double size) {
    final low = f.share <= 0.5;
    return Text.rich(
      TextSpan(
        text: '${f.hp}',
        style: TextStyle(
          fontFamily: p.headingFont,
          fontSize: size,
          height: 1.1,
          fontWeight: FontWeight.bold,
          color: low ? p.dangerInk : p.tabActiveText,
        ),
        children: [
          TextSpan(
            text: ' / ${f.maxHp}',
            style: TextStyle(
              fontSize: size * 0.6,
              fontWeight: FontWeight.normal,
              color: p.sidebarLabelSecondary,
            ),
          ),
        ],
      ),
    );
  }

  /// What can be done with one fighter.
  Widget _controls(DmToolColors p, L10n l10n, BattleFighter f) {
    final acts = <(IconData, String, VoidCallback?)>[
      (Icons.favorite_border, l10n.battleHp, f.onHp),
      if (f.onCondition != null)
        (Icons.bolt, l10n.combatCondition, f.onCondition),
      if (f.onOpen != null)
        (Icons.menu_book_outlined, l10n.battleOpenCard, f.onOpen),
    ];
    final menu = StyledMoreButton(
      actions: [
        for (final s in f.stats)
          if (s.onEdit != null)
            StyledAction(
              Icons.edit_outlined,
              '${s.label} ${s.value.isEmpty ? '—' : s.value}',
              s.onEdit,
            ),
        if (f.init != null)
          StyledAction(
            Icons.casino_outlined,
            '${l10n.battleInitiative} ${f.init}',
            f.onInit,
          ),
        ...f.actions,
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (f.conditions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(spacing: 8, runSpacing: 6, children: f.conditions),
          ),
        Row(
          children: [
            if (p.isBook)
              Expanded(
                child: Wrap(
                  spacing: 20,
                  children: [
                    for (final (i, a) in acts.indexed)
                      BookLink(
                        a.$2,
                        onTap: a.$3,
                        color: i == 0 ? p.dangerInk : null,
                      ),
                  ],
                ),
              )
            else
              for (final a in acts) ...[
                Expanded(
                  child: Material(
                    color: p.sidebarFilterBg,
                    borderRadius: p.buttonRadius,
                    child: InkWell(
                      borderRadius: p.buttonRadius,
                      onTap: a.$3,
                      child: SizedBox(
                        height: 42,
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              child: Row(
                                children: [
                                  Icon(a.$1, size: 16, color: p.tabActiveText),
                                  const SizedBox(width: 6),
                                  Text(
                                    a.$2,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: p.tabActiveText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
            menu,
          ],
        ),
      ],
    );
  }

  // --- a fighter in the list ---

  Widget _row(DmToolColors p, BattleFighter f, {required bool active}) {
    final l10n = L10n.of(context)!;
    final book = p.isBook;
    // In the Rulebook the one whose turn it is stands open.
    final open = _open == f.id || (book && active);
    final down = f.hp <= 0 && f.maxHp > 0;
    final caption = _caption(l10n, f);
    final line = InkWell(
      onTap: () => setState(() => _open = _open == f.id ? null : f.id),
      onLongPress: w.onReorder == null ? f.onOpen : null,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: book ? 10 : 8),
        child: Row(
          children: [
            if (f.init != null)
              SizedBox(
                width: book ? 36 : 32,
                child: Text(
                  '${f.init}',
                  style: TextStyle(
                    fontFamily: p.headingFont,
                    fontSize: book ? 24 : 17,
                    height: 1,
                    fontWeight: FontWeight.bold,
                    color: active ? p.headInk : p.sidebarLabelSecondary,
                  ),
                ),
              ),
            StyledPlate(
              f.art,
              width: 46,
              height: 46,
              radius: 10,
              iconSize: 20,
              round: book,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    f.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: p.headingFont,
                      fontSize: book ? 19 : 15.5,
                      height: 1.2,
                      fontWeight: FontWeight.bold,
                      decoration: down ? TextDecoration.lineThrough : null,
                      color: p.tabActiveText.withValues(alpha: down ? 0.5 : 1),
                    ),
                  ),
                  if (caption.isNotEmpty)
                    StyledCaption(caption, size: book ? 14.5 : 12.5),
                ],
              ),
            ),
            InkWell(
              onTap: f.onHp,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 4, 0, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _hp(p, f, book ? 22 : 18),
                    const SizedBox(height: 4),
                    SizedBox(
                      width: 62,
                      child: ClipRRect(
                        borderRadius: p.r(2),
                        child: LinearProgressIndicator(
                          value: f.share,
                          minHeight: 3,
                          color: f.share <= 0.5 ? p.dangerInk : p.accentInk,
                          backgroundColor: p.tabActiveText.withValues(
                            alpha: 0.12,
                          ),
                        ),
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
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: EdgeInsets.fromLTRB(
        book && active ? 6 : (book ? 0 : 10),
        0,
        book && !active ? 0 : 10,
        0,
      ),
      margin: EdgeInsets.symmetric(vertical: book ? 0 : 2),
      decoration: book
          ? BoxDecoration(
              color: active ? p.headInk.withValues(alpha: 0.09) : null,
              border: Border(
                left: active
                    ? BorderSide(color: p.headInk, width: 4)
                    : BorderSide.none,
                bottom: BorderSide(color: p.sidebarDivider),
              ),
            )
          : BoxDecoration(
              color: open || active ? p.featureCardBg : null,
              borderRadius: p.r(14),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          line,
          if (open)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _controls(p, l10n, f),
            ),
        ],
      ),
    );
  }

  // --- what happened ---

  Widget _log(DmToolColors p, L10n l10n, double m) {
    final all = w.log!;
    final shown = (_allLog ? all : all.reversed.take(5).toList().reversed)
        .toList()
        .reversed;
    return Padding(
      padding: EdgeInsets.fromLTRB(m, 26, m, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StyledSection(
            l10n.battleLog,
            trailing: all.length > 5
                ? InkWell(
                    onTap: () => setState(() => _allLog = !_allLog),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: _allLog
                          ? Icon(
                              Icons.expand_less,
                              size: 20,
                              color: p.accentInk,
                            )
                          : Text(
                              l10n.cardShowAll,
                              style: TextStyle(
                                fontFamily: p.uiFont,
                                fontWeight: FontWeight.bold,
                                color: p.accentInk,
                              ),
                            ),
                    ),
                  )
                : null,
          ),
          if (w.onLog != null)
            TextField(
              controller: _note,
              textInputAction: TextInputAction.send,
              decoration: InputDecoration(hintText: l10n.battleLogHint),
              onSubmitted: (t) {
                if (t.trim().isEmpty) return;
                w.onLog!(t.trim());
                _note.clear();
              },
            ),
          const SizedBox(height: 10),
          for (final line in shown)
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Text(
                line,
                style: TextStyle(
                  fontFamily: p.headingFont,
                  fontSize: p.isBook ? 16 : 13.5,
                  height: 1.3,
                  color: p.srdInk,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Number pad for hit points: type the amount, then say what it is. Returns
/// the change, negative for damage.
Future<int?> showHpPad(
  BuildContext context, {
  required BattleFighter fighter,
  VoidCallback? onEdit,
}) => showModalBottomSheet<int>(
  context: context,
  isScrollControlled: true,
  constraints: const BoxConstraints(maxWidth: 420),
  builder: (ctx) => _HpPad(fighter: fighter, onEdit: onEdit),
);

class _HpPad extends StatefulWidget {
  const _HpPad({required this.fighter, this.onEdit});
  final BattleFighter fighter;
  final VoidCallback? onEdit;

  @override
  State<_HpPad> createState() => _HpPadState();
}

class _HpPadState extends State<_HpPad> {
  String _n = '';
  int get _value => int.tryParse(_n) ?? 0;

  void _type(String d) => setState(() {
    if (_n.length < 4) _n = _n == '0' ? d : _n + d;
  });

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final l10n = L10n.of(context)!;
    final f = widget.fighter;
    Widget key(Widget child, VoidCallback onTap) => Expanded(
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Material(
          color: p.isBook ? Colors.transparent : p.sidebarFilterBg,
          shape: RoundedRectangleBorder(
            borderRadius: p.r(10),
            side: p.isBook
                ? BorderSide(color: p.sidebarDivider)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(height: 52, child: Center(child: child)),
          ),
        ),
      ),
    );
    Widget digit(String d) => key(
      Text(
        d,
        style: TextStyle(
          fontFamily: p.headingFont,
          fontSize: 24,
          fontWeight: FontWeight.bold,
          color: p.tabActiveText,
        ),
      ),
      () => _type(d),
    );
    Widget act(String label, IconData icon, Color bg, int sign) => Expanded(
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Material(
          color: _value == 0 ? bg.withValues(alpha: 0.35) : bg,
          borderRadius: p.buttonRadius,
          child: InkWell(
            borderRadius: p.buttonRadius,
            onTap: _value == 0
                ? null
                : () => Navigator.pop(context, sign * _value),
            child: SizedBox(
              height: 52,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 20,
                    color: bg.computeLuminance() < 0.4
                        ? Colors.white
                        : Colors.black,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: TextStyle(
                      fontFamily: p.headingFont,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: bg.computeLuminance() < 0.4
                          ? Colors.white
                          : Colors.black,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        StyledTitle(f.name, size: 22, maxLines: 1),
                        const SizedBox(height: 2),
                        InkWell(
                          onTap: widget.onEdit == null
                              ? null
                              : () {
                                  Navigator.pop(context);
                                  widget.onEdit!();
                                },
                          child: StyledCaption(
                            '${f.hp} / ${f.maxHp}  ${l10n.battleEditHp}',
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    _n.isEmpty ? '0' : _n,
                    style: TextStyle(
                      fontFamily: p.headingFont,
                      fontSize: 44,
                      height: 1,
                      fontWeight: FontWeight.bold,
                      color: _n.isEmpty
                          ? p.sidebarLabelSecondary
                          : p.tabActiveText,
                    ),
                  ),
                ],
              ),
            ),
            for (final r in const ['123', '456', '789'])
              Row(children: [for (final d in r.split('')) digit(d)]),
            Row(
              children: [
                key(
                  Text(
                    'C',
                    style: TextStyle(
                      fontFamily: p.headingFont,
                      fontSize: 20,
                      color: p.sidebarLabelSecondary,
                    ),
                  ),
                  () => setState(() => _n = ''),
                ),
                digit('0'),
                key(
                  Icon(
                    Icons.backspace_outlined,
                    size: 20,
                    color: p.tabActiveText,
                  ),
                  () => setState(() {
                    if (_n.isNotEmpty) _n = _n.substring(0, _n.length - 1);
                  }),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                act(
                  l10n.combatDamage,
                  Icons.remove,
                  p.hpBtnDecreaseBg,
                  -1,
                ),
                act(l10n.combatHeal, Icons.add, p.hpBtnIncreaseBg, 1),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
