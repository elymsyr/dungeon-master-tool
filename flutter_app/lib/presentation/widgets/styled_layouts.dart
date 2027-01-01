// Screen layouts of the Rulebook (kitap) and Gallery (vitrin) styles. The
// classic style keeps the screens' own layouts; these only arrange the same
// data and actions differently.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/value_objects/asset_ref.dart';
import '../theme/dm_tool_colors.dart';
import 'asset_ref_image.dart';
import 'styled/reading_text.dart';

Widget styledArt(
  String path,
  DmToolColors palette, {
  IconData icon = Icons.public,
  double iconSize = 28,
}) {
  final fallback = ColoredBox(
    color: Color.alphaBlend(
      palette.featureCardAccent.withValues(alpha: 0.18),
      palette.featureCardBg,
    ),
    child: Center(
      child: Icon(icon, size: iconSize, color: palette.featureCardAccent),
    ),
  );
  if (path.isEmpty) return fallback;
  return AssetRefImage(
    ref: AssetRef(path),
    fit: BoxFit.cover,
    errorWidget: fallback,
  );
}

/// An underlined word that acts as a button (Rulebook).
class BookLink extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final Color? color;
  final double size;
  const BookLink(this.label, {super.key, this.onTap, this.color, this.size = 15});

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final c = color ?? palette.featureCardAccent;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(
          label,
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.bold,
            color: c,
            decoration: TextDecoration.underline,
            decorationColor: c,
          ),
        ),
      ),
    );
  }
}

/// The one big button at the foot of a screen.
class StyledBigButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  const StyledBigButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final dark = palette.tabActiveText;
    final onDark = Theme.of(context).scaffoldBackgroundColor;
    return Material(
      color: dark,
      borderRadius: palette.buttonRadius,
      child: InkWell(
        borderRadius: palette.buttonRadius,
        onTap: onTap,
        child: SizedBox(
          height: 52,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: onDark),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: onDark,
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

class StyledWorld {
  final String name;
  final String subtitle;
  final String coverPath;
  const StyledWorld(this.name, this.subtitle, this.coverPath);
}

class StyledWorldList extends StatelessWidget {
  final String heading;
  final List<StyledWorld> worlds;
  final int selected;
  final ValueChanged<int> onSelect;
  final ValueChanged<int> onOpen;
  final ValueChanged<int> onCopy;
  final ValueChanged<int> onDelete;
  final ValueChanged<int> onSettings;
  final VoidCallback onNew;

  /// Marketplace, filter, refresh and the like — the screen's own actions.
  final List<(String, VoidCallback)> links;
  final List<Widget> tools;
  final String openLabel, copyLabel, deleteLabel, settingsLabel, newLabel;
  final String emptyText;

  const StyledWorldList({
    super.key,
    required this.heading,
    required this.worlds,
    required this.selected,
    required this.onSelect,
    required this.onOpen,
    required this.onCopy,
    required this.onDelete,
    required this.onSettings,
    required this.onNew,
    required this.links,
    required this.tools,
    required this.openLabel,
    required this.copyLabel,
    required this.deleteLabel,
    required this.settingsLabel,
    required this.newLabel,
    required this.emptyText,
  });

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    return palette.layout == LayoutStyle.kitap
        ? _book(context, palette)
        : _gallery(context, palette);
  }

  int get _current =>
      selected >= 0 && selected < worlds.length ? selected : 0;

  Widget _book(BuildContext context, DmToolColors palette) {
    final faint = palette.sidebarLabelSecondary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          heading,
          style: TextStyle(
            fontSize: 38,
            height: 1.05,
            fontWeight: FontWeight.bold,
            color: palette.tabActiveText,
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 20,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final l in links) BookLink(l.$1, onTap: l.$2),
            ...tools,
          ],
        ),
        const SizedBox(height: 8),
        Container(height: 2, color: palette.tabActiveText),
        if (worlds.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(emptyText, style: TextStyle(color: faint)),
          ),
        for (final (i, w) in worlds.indexed)
          InkWell(
            onTap: () => onOpen(i),
            onLongPress: () => onSelect(i),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: palette.sidebarDivider),
                ),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: palette.r(6),
                    child: SizedBox(
                      width: 72,
                      height: 96,
                      child: styledArt(w.coverPath, palette),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          w.name,
                          style: TextStyle(
                            fontSize: 22,
                            height: 1.1,
                            fontWeight: FontWeight.bold,
                            color: palette.tabActiveText,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          w.subtitle,
                          style: TextStyle(fontSize: 14, color: faint),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 18,
                          children: [
                            BookLink(
                              settingsLabel,
                              size: 14,
                              onTap: () => onSettings(i),
                            ),
                            BookLink(
                              copyLabel,
                              size: 14,
                              onTap: () => onCopy(i),
                            ),
                            BookLink(
                              deleteLabel,
                              size: 14,
                              color: palette.dangerBtnBg,
                              onTap: () => onDelete(i),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: palette.tabActiveText),
                ],
              ),
            ),
          ),
        const SizedBox(height: 24),
        StyledBigButton(icon: Icons.add, label: newLabel, onTap: onNew),
      ],
    );
  }

  Widget _gallery(BuildContext context, DmToolColors palette) {
    final bg = Theme.of(context).scaffoldBackgroundColor;
    final has = worlds.isNotEmpty;
    final w = has ? worlds[_current] : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 420,
          child: Stack(
            fit: StackFit.expand,
            children: [
              styledArt(w?.coverPath ?? '', palette, iconSize: 72),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.35, 1],
                    colors: [bg.withValues(alpha: 0), bg],
                  ),
                ),
              ),
              Positioned(
                left: 20,
                right: 20,
                bottom: 8,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      w?.name ?? heading,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 34,
                        height: 1.1,
                        fontWeight: FontWeight.bold,
                        color: palette.tabActiveText,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      w?.subtitle ?? emptyText,
                      style: TextStyle(color: palette.sidebarLabelSecondary),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: StyledBigButton(
                            icon: has ? Icons.play_arrow : Icons.add,
                            label: has ? openLabel : newLabel,
                            onTap: has ? () => onOpen(_current) : onNew,
                          ),
                        ),
                        if (has) ...[
                          const SizedBox(width: 8),
                          PopupMenuButton<ValueChanged<int>>(
                            onSelected: (f) => f(_current),
                            itemBuilder: (_) => [
                              PopupMenuItem(
                                value: onSettings,
                                child: Text(settingsLabel),
                              ),
                              PopupMenuItem(
                                value: onCopy,
                                child: Text(copyLabel),
                              ),
                              PopupMenuItem(
                                value: onDelete,
                                child: Text(deleteLabel),
                              ),
                            ],
                            child: Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: palette.featureCardBg,
                                borderRadius: palette.buttonRadius,
                              ),
                              child: Icon(
                                Icons.more_horiz,
                                color: palette.tabActiveText,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  heading,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: palette.tabActiveText,
                  ),
                ),
              ),
              for (final l in links)
                TextButton(onPressed: l.$2, child: Text(l.$1)),
              ...tools,
            ],
          ),
        ),
        SizedBox(
          height: 220,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            children: [
              for (final (i, item) in worlds.indexed)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: InkWell(
                    onTap: () => onSelect(i),
                    onDoubleTap: () => onOpen(i),
                    child: SizedBox(
                      width: 132,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            height: 172,
                            clipBehavior: Clip.antiAlias,
                            foregroundDecoration: i == _current
                                ? BoxDecoration(
                                    borderRadius: palette.r(12),
                                    border: Border.all(
                                      color: palette.featureCardAccent,
                                      width: 2,
                                    ),
                                  )
                                : null,
                            decoration: BoxDecoration(
                              borderRadius: palette.r(12),
                            ),
                            child: SizedBox.expand(
                              child: styledArt(item.coverPath, palette),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            item.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: palette.tabActiveText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              InkWell(
                onTap: onNew,
                borderRadius: palette.r(12),
                child: Container(
                  width: 132,
                  margin: const EdgeInsets.only(bottom: 26),
                  decoration: BoxDecoration(
                    borderRadius: palette.r(12),
                    border: Border.all(color: palette.sidebarDivider),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add, color: palette.tabActiveText),
                      const SizedBox(height: 6),
                      Text(
                        newLabel,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: palette.sidebarLabelSecondary,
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
  }
}

class StyledCombatant {
  final String id, name, imagePath, info;
  final int init, hp, maxHp;
  const StyledCombatant({
    required this.id,
    required this.name,
    required this.imagePath,
    required this.info,
    required this.init,
    required this.hp,
    required this.maxHp,
  });
}

/// Asks for a number of hit points; null when cancelled.
Future<int?> askHpAmount(
  BuildContext context, {
  required String title,
  required String cancel,
}) {
  var value = '';
  return showDialog<int>(
    context: context,
    builder: (ctx) {
      void done() => Navigator.pop(ctx, int.tryParse(value));
      return ReadingText(child: AlertDialog(
        title: Text(title),
        content: TextField(
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (v) => value = v,
          onSubmitted: (_) => done(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(cancel),
          ),
          FilledButton(onPressed: done, child: const Text('OK')),
        ],
      ));
    },
  );
}

/// The turn order as its own screen: a ruled list (Rulebook) or the acting
/// creature's picture above the others (Gallery).
class StyledTurnList extends StatelessWidget {
  final List<StyledCombatant> combatants;
  final int turn;
  final String roundLabel, nextLabel, damageLabel, healLabel, conditionLabel;
  final String emptyText;
  final VoidCallback onNext;
  final ValueChanged<int> onDamage, onHeal, onCondition, onRemove;
  final String removeLabel;

  const StyledTurnList({
    super.key,
    required this.combatants,
    required this.turn,
    required this.roundLabel,
    required this.nextLabel,
    required this.damageLabel,
    required this.healLabel,
    required this.conditionLabel,
    required this.removeLabel,
    required this.emptyText,
    required this.onNext,
    required this.onDamage,
    required this.onHeal,
    required this.onCondition,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final book = palette.layout == LayoutStyle.kitap;
    final current = turn >= 0 && turn < combatants.length ? turn : 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              if (book)
                Container(
                  margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  padding: const EdgeInsets.only(bottom: 6),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: palette.tabActiveText,
                        width: 2,
                      ),
                    ),
                  ),
                  child: Text(
                    roundLabel,
                    style: TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.bold,
                      color: palette.tabActiveText,
                    ),
                  ),
                )
              else if (combatants.isNotEmpty)
                _hero(context, palette, current),
              if (combatants.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                    emptyText,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: palette.sidebarLabelSecondary),
                  ),
                ),
              for (final (i, c) in combatants.indexed)
                if (book || i != current) _row(context, palette, i, c, book),
            ],
          ),
        ),
        Padding(
          // Room on the right for the dice button.
          padding: const EdgeInsets.fromLTRB(20, 8, 76, 8),
          child: StyledBigButton(
            icon: Icons.skip_next,
            label: nextLabel,
            onTap: combatants.isEmpty ? null : onNext,
          ),
        ),
      ],
    );
  }

  Widget _menu(DmToolColors palette, int i) => PopupMenuButton<ValueChanged<int>>(
    icon: Icon(Icons.more_vert, size: 18, color: palette.sidebarLabelSecondary),
    onSelected: (f) => f(i),
    itemBuilder: (_) => [
      PopupMenuItem(value: onDamage, child: Text(damageLabel)),
      PopupMenuItem(value: onHeal, child: Text(healLabel)),
      PopupMenuItem(value: onCondition, child: Text(conditionLabel)),
      PopupMenuItem(value: onRemove, child: Text(removeLabel)),
    ],
  );

  Widget _hero(BuildContext context, DmToolColors palette, int i) {
    final c = combatants[i];
    final bg = Theme.of(context).scaffoldBackgroundColor;
    Widget pill(IconData icon, String label, VoidCallback onTap) => Expanded(
      child: Material(
        color: palette.featureCardBg,
        borderRadius: palette.buttonRadius,
        child: InkWell(
          borderRadius: palette.buttonRadius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 16, color: palette.tabActiveText),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: palette.tabActiveText,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Column(
      children: [
        SizedBox(
          height: 300,
          child: Stack(
            fit: StackFit.expand,
            children: [
              styledArt(
                c.imagePath,
                palette,
                icon: Icons.person,
                iconSize: 72,
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.4, 1],
                    colors: [bg.withValues(alpha: 0), bg],
                  ),
                ),
              ),
              Positioned(
                top: 8,
                left: 20,
                child: Chip(label: Text(roundLabel)),
              ),
              Positioned(top: 8, right: 8, child: _menu(palette, i)),
              Positioned(
                left: 20,
                right: 20,
                bottom: 0,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Text(
                            c.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 30,
                              height: 1.1,
                              fontWeight: FontWeight.bold,
                              color: palette.tabActiveText,
                            ),
                          ),
                        ),
                        Text(
                          '${c.hp}',
                          style: TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: palette.tabActiveText,
                          ),
                        ),
                        Text(
                          ' / ${c.maxHp}',
                          style: TextStyle(
                            color: palette.sidebarLabelSecondary,
                          ),
                        ),
                      ],
                    ),
                    if (c.info.isNotEmpty)
                      Text(
                        c.info,
                        style: TextStyle(color: palette.sidebarLabelSecondary),
                      ),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: c.maxHp > 0
                          ? (c.hp / c.maxHp).clamp(0.0, 1.0)
                          : 0,
                      minHeight: 5,
                      color: palette.featureCardAccent,
                      backgroundColor: palette.featureCardBg,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          child: Row(
            children: [
              pill(Icons.remove, damageLabel, () => onDamage(i)),
              const SizedBox(width: 8),
              pill(Icons.add, healLabel, () => onHeal(i)),
              const SizedBox(width: 8),
              pill(Icons.bolt, conditionLabel, () => onCondition(i)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _row(
    BuildContext context,
    DmToolColors palette,
    int i,
    StyledCombatant c,
    bool book,
  ) {
    final active = book && i == turn;
    final low = c.maxHp > 0 && c.hp * 2 <= c.maxHp;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: EdgeInsets.symmetric(vertical: 10, horizontal: book ? 4 : 0),
      decoration: book
          ? BoxDecoration(
              color: active
                  ? palette.featureCardAccent.withValues(alpha: 0.12)
                  : null,
              border: Border(bottom: BorderSide(color: palette.sidebarDivider)),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (book)
                SizedBox(
                  width: 30,
                  child: Text(
                    '${c.init}',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: active
                          ? palette.featureCardAccent
                          : palette.sidebarLabelSecondary,
                    ),
                  ),
                ),
              ClipRRect(
                borderRadius: book ? BorderRadius.circular(99) : palette.r(10),
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: styledArt(
                    c.imagePath,
                    palette,
                    icon: Icons.person,
                    iconSize: 20,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: palette.tabActiveText,
                      ),
                    ),
                    Text(
                      book ? c.info : '${c.init}  ${c.info}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.sidebarLabelSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${c.hp}',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: low ? palette.dangerBtnBg : palette.tabActiveText,
                ),
              ),
              Text(
                ' / ${c.maxHp}',
                style: TextStyle(
                  fontSize: 12,
                  color: palette.sidebarLabelSecondary,
                ),
              ),
              _menu(palette, i),
            ],
          ),
          if (active)
            Padding(
              padding: const EdgeInsets.only(left: 30),
              child: Wrap(
                spacing: 22,
                children: [
                  BookLink(
                    damageLabel,
                    color: palette.dangerBtnBg,
                    onTap: () => onDamage(i),
                  ),
                  BookLink(healLabel, onTap: () => onHeal(i)),
                  BookLink(conditionLabel, onTap: () => onCondition(i)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
