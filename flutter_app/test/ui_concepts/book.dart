// Concept A, "Rulebook": printed-page layout. No boxes, serif type, rules and
// margins do the grouping; tabs are bookmarks, actions read like a stat block.
import 'package:flutter/material.dart';

import 'data.dart';
import 'kit.dart';

const _paper = Color(0xFFE9ECE6), _ink = Color(0xFF17211D), _moss = Color(0xFF2E5E46);
const _blood = Color(0xFF8E1B1B), _rule = Color(0xFFAFBBB1), _faint = Color(0xFF55645C);
const _serif = 'Alegreya', _sans = 'AlegreyaSans';

Widget _hr([Color c = _rule, double h = 1]) => Container(height: h, color: c);

Widget _bookmarks(List<String> names, int selected) => Container(
      color: _ink,
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 18),
      child: Row(children: [
        for (var i = 0; i < names.length; i++)
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 22,
                height: i == selected ? 14 : 0,
                decoration: const BoxDecoration(
                    color: _blood,
                    borderRadius: BorderRadius.vertical(bottom: Radius.circular(3))),
              ),
              SizedBox(height: i == selected ? 8 : 22),
              Text(names[i],
                  style: ts(_serif, 14, i == selected ? _paper : const Color(0xFF93A29A),
                      w: i == selected ? FontWeight.w700 : FontWeight.w400)),
            ]),
          ),
      ]),
    );

Widget _link(String s, {Color c = _moss, double size = 16}) => Text(s,
    style: ts(_sans, size, c, w: FontWeight.w700).copyWith(
        decoration: TextDecoration.underline, decorationColor: c, decorationThickness: 1.5));

Widget _inkButton(IconData icon, String label) => Container(
      height: 52,
      decoration: BoxDecoration(color: _ink, borderRadius: BorderRadius.circular(3)),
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
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Image(image: art('logo.png'), width: 26),
                  gap8,
                  Text('Behind Goblin', style: ts(_serif, 16, _ink, w: FontWeight.w700)),
                  const Spacer(),
                  const Icon(Icons.notifications_none, color: _ink, size: 22),
                  gap16,
                  const Icon(Icons.help_outline, color: _ink, size: 22),
                  gap16,
                  const Icon(Icons.account_circle_outlined, color: _ink, size: 22),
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
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Row(children: [
                      cover(art(w.cover), w: 72, h: 96, r: 2),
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
                              _link('Delete', c: _blood, size: 14),
                            ]),
                          ],
                        ]),
                      ),
                      const Icon(Icons.chevron_right, color: _ink),
                    ]),
                  ),
                  _hr(),
                ],
                const Spacer(),
                _inkButton(Icons.add, 'Write a new world'),
              ]),
            ),
          ),
          _bookmarks(const ['Social', 'Worlds', 'Heroes', 'Templates', 'Packs'], 1),
        ]),
      );
}

class BookMonster extends StatelessWidget {
  const BookMonster({super.key});
  Widget _line(String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Text.rich(TextSpan(children: [
          TextSpan(text: '$k ', style: ts(_serif, 16, _blood, w: FontWeight.w700)),
          TextSpan(text: v, style: ts(_serif, 16, _ink)),
        ])),
      );
  Widget _act(String name, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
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
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.arrow_back, color: _ink),
                    gap8,
                    Text('Codex, Monsters', style: ts(_sans, 15, _faint)),
                    const Spacer(),
                    _link('Edit', size: 15),
                    gap16,
                    const Icon(Icons.push_pin_outlined, color: _ink, size: 20),
                    gap12,
                    const Icon(Icons.public, color: _ink, size: 20),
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
                    cover(art('aboleth.webp'), w: 112, h: 150, r: 2),
                  ]),
                  gap12,
                  _hr(_blood, 2),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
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
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: _ink, width: 2))),
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              _link('Roll dice'),
              _link('Add to battle'),
              _link('History'),
              _link('Contents'),
            ]),
          ),
          _bookmarks(const ['Codex', 'Session', 'Mind', 'Map', 'Heroes', 'Sound'], 0),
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
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('Round 3', style: ts(_serif, 38, _ink, w: FontWeight.w800, h: 1)),
                  const Spacer(),
                  _link('Map'),
                  gap16,
                  _link('Log'),
                  gap16,
                  const Icon(Icons.cast, color: _ink, size: 20),
                  gap12,
                  const Icon(Icons.more_vert, color: _ink, size: 20),
                ]),
                gap12,
                _hr(_ink, 2),
                for (final (i, f) in fighters.indexed) ...[
                  Container(
                    color: i == 1 ? const Color(0xFFDDE3D9) : null,
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                    child: Column(children: [
                      Row(children: [
                        SizedBox(
                          width: 38,
                          child: Text('${f.init}',
                              style: ts(_serif, 26, i == 1 ? _blood : _faint, w: FontWeight.w800)),
                        ),
                        cover(art(f.img), w: 44, h: 44, r: 22),
                        gap12,
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(f.name, style: ts(_serif, 20, _ink, w: FontWeight.w700)),
                            Text('AC ${f.ac}${f.condition == null ? '' : ', ${f.condition}'}',
                                style: ts(_sans, 14, f.condition == null ? _faint : _blood)),
                          ]),
                        ),
                        Text.rich(TextSpan(children: [
                          TextSpan(
                              text: '${f.hp}',
                              style: ts(_serif, 26, f.hp < f.max / 2 ? _blood : _ink,
                                  w: FontWeight.w700)),
                          TextSpan(text: ' / ${f.max}', style: ts(_sans, 14, _faint)),
                        ])),
                      ]),
                      if (i == 1) ...[
                        gap12,
                        Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                          _link('Damage', c: _blood),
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
                for (final line in const [
                  'Aboleth used Tentacle on Halim, 11 damage.',
                  'Halim is knocked prone.',
                  'Alton rolled 7 on a Wisdom save and is charmed.',
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(line, style: ts(_serif, 16, _faint)),
                  ),
                const Spacer(),
                Row(children: [
                  const Icon(Icons.casino_outlined, color: _ink, size: 28),
                  gap16,
                  const Icon(Icons.person_add_alt, color: _ink, size: 28),
                  gap16,
                  Expanded(child: _inkButton(Icons.skip_next, "Next: Merla's turn")),
                ]),
              ]),
            ),
          ),
          _bookmarks(const ['Codex', 'Session', 'Mind', 'Map', 'Heroes', 'Sound'], 1),
        ]),
      );
}
