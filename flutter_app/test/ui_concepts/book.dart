// Concept A, "Rulebook": printed-page layout. No boxes, serif type, rules and
// margins do the grouping; tabs are bookmarks, actions read like a stat block.
import 'package:flutter/material.dart';

import 'data.dart';
import 'kit.dart';

class BookTheme {
  const BookTheme(this.name, {required this.paper, required this.ink, required this.accent,
    required this.head, required this.rule, required this.faint, required this.tint,
    required this.bar, required this.onBar, required this.idle, required this.r,
    this.danger = const Color(0xFF8E1B1B)});
  final String name;
  final Color paper, ink, accent, head, rule, faint, tint, bar, onBar, idle, danger;
  /// Corner radius of buttons, covers, portraits and the active row.
  final double r;
}

const bookThemes = [
  BookTheme('Yosun, az köşe', paper: Color(0xFFE9ECE6), ink: Color(0xFF17211D),
      accent: Color(0xFF2E5E46), head: Color(0xFF8E1B1B), rule: Color(0xFFAFBBB1),
      faint: Color(0xFF55645C), tint: Color(0xFFDDE3D9), bar: Color(0xFF17211D),
      onBar: Color(0xFFE9ECE6), idle: Color(0xFF93A29A), r: 3),
  BookTheme('Gece, keskin köşe', paper: Color(0xFF14171F), ink: Color(0xFFE8E4D8),
      accent: Color(0xFF8FB8E8), head: Color(0xFFE3B261), rule: Color(0xFF39404F),
      faint: Color(0xFFA2A9B8), tint: Color(0xFF1F2430), bar: Color(0xFF0B0D12),
      onBar: Color(0xFFE8E4D8), idle: Color(0xFF7D8596), r: 0, danger: Color(0xFFFF7A6E)),
  BookTheme('Çivit, yumuşak köşe', paper: Color(0xFFEEF1F8), ink: Color(0xFF17213C),
      accent: Color(0xFF2F4FA8), head: Color(0xFF7B2C68), rule: Color(0xFFBAC4DB),
      faint: Color(0xFF55607D), tint: Color(0xFFDFE5F4), bar: Color(0xFF1D2950),
      onBar: Color(0xFFFFFFFF), idle: Color(0xFF9AA7CC), r: 14, danger: Color(0xFFB3261E)),
];
BookTheme bookTheme = bookThemes.first;

Color get _paper => bookTheme.paper;
Color get _ink => bookTheme.ink;
Color get _moss => bookTheme.accent;
Color get _blood => bookTheme.head;
Color get _rule => bookTheme.rule;
Color get _faint => bookTheme.faint;
double get _r => bookTheme.r;
Color get _danger => bookTheme.danger;
const _serif = 'Alegreya', _sans = 'AlegreyaSans';

Widget _hr([Color? c, double h = 1]) => Container(height: h, color: c ?? _rule);

Widget _bookmarks(List<String> names, int selected) => Container(
      color: bookTheme.bar,
      padding: EdgeInsets.fromLTRB(8, 0, 8, 18),
      child: Row(children: [
        for (var i = 0; i < names.length; i++)
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 22,
                height: i == selected ? 14 : 0,
                decoration: BoxDecoration(
                    color: _blood,
                    borderRadius: BorderRadius.vertical(bottom: Radius.circular(_r))),
              ),
              SizedBox(height: i == selected ? 8 : 22),
              Text(names[i],
                  style: ts(_serif, 14, i == selected ? bookTheme.onBar : bookTheme.idle,
                      w: i == selected ? FontWeight.w700 : FontWeight.w400)),
            ]),
          ),
      ]),
    );

Widget _link(String s, {Color? c, double size = 16}) => Text(s,
    style: ts(_sans, size, c ?? _moss, w: FontWeight.w700).copyWith(
        decoration: TextDecoration.underline,
        decorationColor: c ?? _moss,
        decorationThickness: 1.5));

Widget _inkButton(IconData icon, String label) => Container(
      height: 52,
      decoration: BoxDecoration(color: _ink, borderRadius: BorderRadius.circular(_r)),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, color: _paper, size: 20),
        gap8,
        Text(label, style: ts(_serif, 18, _paper, w: FontWeight.w700)),
      ]),
    );

class BookWorlds extends StatelessWidget {
  const BookWorlds({super.key});
  @override
  Widget build(BuildContext context) => Container(
        color: _paper,
        child: Column(children: [
          Expanded(
            child: Padding(
              padding: EdgeInsets.fromLTRB(22, 22, 22, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Image(image: art('logo.png'), width: 26),
                  gap8,
                  Text('Behind Goblin', style: ts(_serif, 16, _ink, w: FontWeight.w700)),
                  const Spacer(),
                  Icon(Icons.notifications_none, color: _ink, size: 22),
                  gap16,
                  Icon(Icons.help_outline, color: _ink, size: 22),
                  gap16,
                  Icon(Icons.account_circle_outlined, color: _ink, size: 22),
                ]),
                gap24,
                Text('Your worlds', style: ts(_serif, 40, _ink, w: FontWeight.w800, h: 1)),
                gap8,
                Row(children: [
                  _link('Marketplace'),
                  gap24,
                  _link('Filter'),
                  gap24,
                  _link('Refresh'),
                  gap24,
                  _link('Import'),
                ]),
                gap16,
                _hr(_ink, 2),
                for (final (i, w) in worlds.indexed) ...[
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Row(children: [
                      cover(art(w.cover), w: 72, h: 96, r: _r),
                      gap16,
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(w.name, style: ts(_serif, 22, _ink, w: FontWeight.w700, h: 1.1)),
                          gap4,
                          Text(w.info, style: ts(_sans, 15, _faint)),
                          if (w.online) ...[
                            gap8,
                            Text('Online, you are the DM',
                                style: ts(_sans, 14, _blood, w: FontWeight.w700)),
                          ],
                          if (i == 0) ...[
                            gap8,
                            Row(children: [
                              _link('Share', size: 14),
                              gap16,
                              _link('Copy', size: 14),
                              gap16,
                              _link('Delete', c: _danger, size: 14),
                            ]),
                          ],
                        ]),
                      ),
                      Icon(Icons.chevron_right, color: _ink),
                    ]),
                  ),
                  _hr(),
                ],
                const Spacer(),
                _inkButton(Icons.add, 'Write a new world'),
              ]),
            ),
          ),
          _bookmarks(['Social', 'Worlds', 'Heroes', 'Templates', 'Packs'], 1),
        ]),
      );
}

class BookMonster extends StatelessWidget {
  const BookMonster({super.key});
  Widget _line(String k, String v) => Padding(
        padding: EdgeInsets.only(bottom: 3),
        child: Text.rich(TextSpan(children: [
          TextSpan(text: '$k ', style: ts(_serif, 16, _blood, w: FontWeight.w700)),
          TextSpan(text: v, style: ts(_serif, 16, _ink)),
        ])),
      );
  Widget _act(String name, String text) => Padding(
        padding: EdgeInsets.only(bottom: 8),
        child: Text.rich(TextSpan(children: [
          TextSpan(
              text: '$name. ',
              style: ts(_serif, 16, _ink, w: FontWeight.w800)
                  .copyWith(fontStyle: FontStyle.italic)),
          TextSpan(text: text, style: ts(_serif, 16, _ink, h: 1.3)),
        ])),
      );
  @override
  Widget build(BuildContext context) => Container(
        color: _paper,
        child: Column(children: [
          Expanded(
            child: ClipRect(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(22, 18, 22, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(Icons.arrow_back, color: _ink),
                    gap8,
                    Text('Codex, Monsters', style: ts(_sans, 15, _faint)),
                    const Spacer(),
                    _link('Edit', size: 15),
                    gap16,
                    Icon(Icons.push_pin_outlined, color: _ink, size: 20),
                    gap12,
                    Icon(Icons.public, color: _ink, size: 20),
                  ]),
                  gap16,
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Aboleth', style: ts(_serif, 42, _blood, w: FontWeight.w800, h: 1)),
                        Text('Large aberration, lawful evil',
                            style: ts(_serif, 16, _faint).copyWith(fontStyle: FontStyle.italic)),
                        gap12,
                        _line('Armor Class', '${bossFields['ac']}'),
                        _line('Hit Points', '${bossFields['hp_average']} (${bossFields['hp_dice']})'),
                        _line('Speed', '10 ft, swim 40 ft'),
                        _line('Initiative', '+4 (14)'),
                      ]),
                    ),
                    gap12,
                    cover(art('aboleth.webp'), w: 112, h: 150, r: _r),
                  ]),
                  gap12,
                  _hr(_blood, 2),
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Row(children: [
                      for (final e in abilities.entries)
                        Expanded(
                          child: Column(children: [
                            Text(e.key, style: ts(_sans, 13, _blood, w: FontWeight.w800)),
                            Text('${e.value}', style: ts(_serif, 20, _ink, w: FontWeight.w700)),
                            Text(mod(e.value), style: ts(_sans, 14, _faint)),
                          ]),
                        ),
                    ]),
                  ),
                  _hr(_blood, 2),
                  gap12,
                  _line('Skills', 'History +12, Perception +10'),
                  _line('Senses', 'darkvision 120 ft, passive 16'),
                  _line('Challenge', '${bossFields['cr']} (5,900 XP)'),
                  gap12,
                  Text('Actions', style: ts(_serif, 24, _blood, w: FontWeight.w700)),
                  _hr(_blood),
                  gap8,
                  _act('Tentacle', actionText('Tentacle (Aboleth)')),
                  _act('Psychic Drain', actionText('Psychic Drain')),
                ]),
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: _ink, width: 2))),
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              _link('Roll dice'),
              _link('Add to battle'),
              _link('History'),
              _link('Contents'),
            ]),
          ),
          _bookmarks(['Codex', 'Session', 'Mind', 'Map', 'Heroes', 'Sound'], 0),
        ]),
      );
}

class BookCombat extends StatelessWidget {
  const BookCombat({super.key});
  @override
  Widget build(BuildContext context) => Container(
        color: _paper,
        child: Column(children: [
          Expanded(
            child: Padding(
              padding: EdgeInsets.fromLTRB(22, 20, 22, 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('Round 3', style: ts(_serif, 38, _ink, w: FontWeight.w800, h: 1)),
                  const Spacer(),
                  _link('Map'),
                  gap16,
                  _link('Log'),
                  gap16,
                  Icon(Icons.cast, color: _ink, size: 20),
                  gap12,
                  Icon(Icons.more_vert, color: _ink, size: 20),
                ]),
                gap12,
                _hr(_ink, 2),
                for (final (i, f) in fighters.indexed) ...[
                  Container(
                    decoration: BoxDecoration(
                        color: i == 1 ? bookTheme.tint : null,
                        borderRadius: BorderRadius.circular(_r)),
                    padding: EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                    child: Column(children: [
                      Row(children: [
                        SizedBox(
                          width: 38,
                          child: Text('${f.init}',
                              style: ts(_serif, 26, i == 1 ? _danger : _faint, w: FontWeight.w800)),
                        ),
                        cover(art(f.img), w: 44, h: 44, r: _r >= 14 ? 22 : _r * 2),
                        gap12,
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(f.name, style: ts(_serif, 20, _ink, w: FontWeight.w700)),
                            Text('AC ${f.ac}${f.condition == null ? '' : ', ${f.condition}'}',
                                style: ts(_sans, 14, f.condition == null ? _faint : _danger)),
                          ]),
                        ),
                        Text.rich(TextSpan(children: [
                          TextSpan(
                              text: '${f.hp}',
                              style: ts(_serif, 26, f.hp < f.max / 2 ? _danger : _ink,
                                  w: FontWeight.w700)),
                          TextSpan(text: ' / ${f.max}', style: ts(_sans, 14, _faint)),
                        ])),
                      ]),
                      if (i == 1) ...[
                        gap12,
                        Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                          _link('Damage', c: _danger),
                          _link('Heal'),
                          _link('Condition'),
                          _link('Open page'),
                        ]),
                      ],
                    ]),
                  ),
                  _hr(),
                ],
                gap16,
                Text('What happened', style: ts(_serif, 20, _ink, w: FontWeight.w700)),
                gap8,
                for (final line in [
                  'Aboleth used Tentacle on Halim, 11 damage.',
                  'Halim is knocked prone.',
                  'Alton rolled 7 on a Wisdom save and is charmed.',
                ])
                  Padding(
                    padding: EdgeInsets.only(bottom: 4),
                    child: Text(line, style: ts(_serif, 16, _faint)),
                  ),
                const Spacer(),
                Row(children: [
                  Icon(Icons.casino_outlined, color: _ink, size: 28),
                  gap16,
                  Icon(Icons.person_add_alt, color: _ink, size: 28),
                  gap16,
                  Expanded(child: _inkButton(Icons.skip_next, "Next: Merla's turn")),
                ]),
              ]),
            ),
          ),
          _bookmarks(['Codex', 'Session', 'Mind', 'Map', 'Heroes', 'Sound'], 1),
        ]),
      );
}
