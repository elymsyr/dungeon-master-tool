// Concept D, "Goblin": the brand's own look. Thick ink outlines, hard offset
// shadows, moss and goblin-eye yellow, tiles you can grab.
import 'package:flutter/material.dart';

import 'data.dart';
import 'kit.dart';

const _bg = Color(0xFFC9DDAE), _ink = Color(0xFF131A10), _paper = Color(0xFFFBFDF4);
const _eye = Color(0xFFFFC61A), _red = Color(0xFFF0603C), _leaf = Color(0xFF5B8C3A);
const _violet = Color(0xFFB9A7F5);
const _f = 'Brico';

Widget _box(Widget child,
        {Color c = _paper,
        double r = 14,
        double s = 4,
        EdgeInsets p = const EdgeInsets.all(12),
        double? w,
        double? h}) =>
    Container(
      width: w,
      height: h,
      padding: p,
      decoration: BoxDecoration(
        color: c,
        borderRadius: BorderRadius.circular(r),
        border: Border.all(color: _ink, width: 2.5),
        boxShadow: [BoxShadow(color: _ink, offset: Offset(s, s))],
      ),
      child: child,
    );

Widget _btn(IconData i, String? s, {Color c = _paper, double h = 50, double? w}) => _box(
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(i, color: _ink, size: 22),
        if (s != null) ...[gap8, Text(s, style: ts(_f, 16, _ink, w: FontWeight.w800))],
      ]),
      c: c,
      h: h,
      w: w,
      p: EdgeInsets.zero,
      s: 3,
    );

Widget _art(String img, double w, double h, {double r = 12, Alignment a = Alignment.center}) =>
    Container(
      decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(r), border: Border.all(color: _ink, width: 2.5)),
      child: cover(art(img), w: w, h: h, r: r - 2.5, a: a),
    );

Widget _bar(List<(IconData, String)> items, int sel) => Container(
      decoration: const BoxDecoration(
          color: _paper, border: Border(top: BorderSide(color: _ink, width: 2.5))),
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 16),
      child: Row(children: [
        for (final (i, it) in items.indexed)
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 46,
                height: 32,
                decoration: i == sel
                    ? BoxDecoration(
                        color: _eye,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _ink, width: 2.5),
                        boxShadow: const [BoxShadow(color: _ink, offset: Offset(2, 2))])
                    : null,
                child: Icon(it.$1, color: _ink, size: 21),
              ),
              gap4,
              Text(it.$2, style: ts(_f, 11.5, _ink, w: i == sel ? FontWeight.w800 : FontWeight.w500)),
            ]),
          ),
      ]),
    );

const _hubTabs = [
  (Icons.people, 'Social'),
  (Icons.public, 'Worlds'),
  (Icons.person, 'Heroes'),
  (Icons.description, 'Templates'),
  (Icons.inventory_2, 'Packs'),
];
const _worldTabs = [
  (Icons.auto_stories, 'Codex'),
  (Icons.event_note, 'Session'),
  (Icons.account_tree, 'Mind'),
  (Icons.map, 'Map'),
  (Icons.group, 'Heroes'),
  (Icons.music_note, 'Sound'),
];

class GoblinWorlds extends StatelessWidget {
  const GoblinWorlds({super.key});
  @override
  Widget build(BuildContext context) => Container(
        color: _bg,
        child: Column(children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  _box(Image(image: art('logo.png'), width: 30), c: _ink, s: 0, p: const EdgeInsets.all(8)),
                  gap12,
                  Expanded(
                      child: Text('Behind\nGoblin', style: ts(_f, 18, _ink, w: FontWeight.w800, h: .95))),
                  _btn(Icons.notifications_none, null, w: 46, h: 44),
                  gap8,
                  _btn(Icons.person, null, w: 46, h: 44, c: _violet),
                ]),
                gap24,
                Text('Where to, DM?', style: ts(_f, 32, _ink, w: FontWeight.w800, ls: -.5)),
                gap12,
                _box(
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _art(worlds.first.cover, double.infinity, 120),
                    gap8,
                    Row(children: [
                      Expanded(
                          child: Text('Aegis: Meridia', style: ts(_f, 23, _ink, w: FontWeight.w800))),
                      _box(Text('Online', style: ts(_f, 12, _paper, w: FontWeight.w800)),
                          c: _leaf, r: 99, s: 0, p: const EdgeInsets.symmetric(horizontal: 10, vertical: 3)),
                    ]),
                    gap12,
                    Row(children: [
                      Expanded(child: _btn(Icons.play_arrow, 'Play', c: _eye, h: 46)),
                      gap12,
                      _btn(Icons.share, null, w: 50, h: 46),
                      gap12,
                      _btn(Icons.more_horiz, null, w: 50, h: 46),
                    ]),
                  ]),
                ),
                gap16,
                Row(children: [
                  for (final (i, w) in worlds.skip(1).indexed) ...[
                    if (i > 0) gap16,
                    Expanded(
                      child: _box(
                        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _art(w.cover, double.infinity, 84),
                          gap8,
                          Text(w.name,
                              maxLines: 2, style: ts(_f, 15, _ink, w: FontWeight.w800, h: 1.05)),
                          gap4,
                          Text(w.info.split(', ').last, style: ts(_f, 12, _ink)),
                        ]),
                        c: i == 0 ? _violet : _paper,
                        p: const EdgeInsets.all(9),
                        h: 188,
                      ),
                    ),
                  ],
                ]),
                const Spacer(),
                Row(children: [
                  Expanded(child: _btn(Icons.add, 'New world', c: _red)),
                  gap12,
                  Expanded(child: _btn(Icons.storefront, 'Market')),
                  gap12,
                  _btn(Icons.swap_vert, null, w: 50),
                ]),
              ]),
            ),
          ),
          _bar(_hubTabs, 1),
        ]),
      );
}

class GoblinMonster extends StatelessWidget {
  const GoblinMonster({super.key});
  Widget _num(String k, String v, Color c) => Expanded(
        child: _box(
          Column(children: [
            Text(v, style: ts(_f, 24, _ink, w: FontWeight.w800, h: 1.1)),
            Text(k, style: ts(_f, 11.5, _ink, w: FontWeight.w700)),
          ]),
          c: c,
          s: 3,
          p: const EdgeInsets.symmetric(vertical: 8),
        ),
      );
  Widget _act(String name, String sub, String dice) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: _box(
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: ts(_f, 18, _ink, w: FontWeight.w800)),
                Text(sub, style: ts(_f, 13, _ink)),
              ]),
            ),
            _box(Text(dice, style: ts(_f, 15, _ink, w: FontWeight.w800)),
                c: _eye, r: 10, s: 2, p: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
          ]),
          s: 3,
          p: const EdgeInsets.fromLTRB(14, 9, 10, 9),
        ),
      );
  @override
  Widget build(BuildContext context) => Container(
        color: _bg,
        child: Column(children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  _btn(Icons.arrow_back, null, w: 46, h: 42),
                  const Spacer(),
                  _btn(Icons.push_pin_outlined, null, w: 46, h: 42),
                  gap12,
                  _btn(Icons.public, null, w: 46, h: 42),
                  gap12,
                  _btn(Icons.edit, 'Edit', w: 88, h: 42),
                ]),
                gap16,
                _box(
                  Row(children: [
                    _art('aboleth.webp', 98, 108, a: const Alignment(0, -.5)),
                    gap12,
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Aboleth', style: ts(_f, 34, _ink, w: FontWeight.w800, ls: -1, h: 1)),
                        gap4,
                        Text('Large aberration, lawful evil', style: ts(_f, 14, _ink, h: 1.2)),
                        gap8,
                        _box(Text('CR 10', style: ts(_f, 14, _paper, w: FontWeight.w800)),
                            c: _ink, s: 0, r: 99, p: const EdgeInsets.symmetric(horizontal: 12, vertical: 4)),
                      ]),
                    ),
                  ]),
                  s: 5,
                ),
                gap16,
                Row(children: [
                  _num('Armor', '17', _paper),
                  gap12,
                  _num('Hit points', '150', _red),
                  gap12,
                  _num('Initiative', '+4', _eye),
                  gap12,
                  _num('Swim ft', '40', _violet),
                ]),
                gap16,
                _box(
                  Row(children: [
                    for (final e in abilities.entries)
                      Expanded(
                        child: Column(children: [
                          Text(e.key, style: ts(_f, 12, _leaf, w: FontWeight.w800)),
                          Text(mod(e.value), style: ts(_f, 21, _ink, w: FontWeight.w800)),
                          Text('${e.value}', style: ts(_f, 12, _ink)),
                        ]),
                      ),
                  ]),
                  s: 3,
                  p: const EdgeInsets.symmetric(vertical: 10),
                ),
                gap16,
                Text('Actions', style: ts(_f, 22, _ink, w: FontWeight.w800)),
                gap8,
                _act('Tentacle', '+9 to hit, reach 15 ft', '2d6+5'),
                _act('Psychic Drain', 'Charmed target, 30 ft', '8d8'),
                _act('Tail Swipe', 'Legendary action', '3d6+5'),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
            child: _btn(Icons.add, 'Add to battle', c: _red),
          ),
          _bar(_worldTabs, 0),
        ]),
      );
}

class GoblinCombat extends StatelessWidget {
  const GoblinCombat({super.key});
  @override
  Widget build(BuildContext context) => Container(
        color: _bg,
        child: Column(children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text('Round 3', style: ts(_f, 32, _ink, w: FontWeight.w800, ls: -.5))),
                  _btn(Icons.map, null, w: 46, h: 42),
                  gap12,
                  _btn(Icons.cast, null, w: 46, h: 42),
                  gap12,
                  _btn(Icons.more_horiz, null, w: 46, h: 42),
                ]),
                gap16,
                for (final (i, f) in fighters.indexed) ...[
                  _box(
                    Column(children: [
                      Row(children: [
                        _art(f.img, i == 1 ? 66 : 48, i == 1 ? 66 : 48),
                        gap12,
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(f.name, style: ts(_f, i == 1 ? 24 : 19, _ink, w: FontWeight.w800)),
                            Text('Init ${f.init}, AC ${f.ac}', style: ts(_f, 13, _ink)),
                            if (f.condition != null)
                              Text(f.condition!, style: ts(_f, 13, const Color(0xFFB3321A), w: FontWeight.w800)),
                          ]),
                        ),
                        _box(
                          Text('${f.hp}/${f.max}', style: ts(_f, i == 1 ? 20 : 16, _ink, w: FontWeight.w800)),
                          c: f.hp < f.max / 2 ? _red : _paper,
                          r: 99,
                          s: 0,
                          p: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                        ),
                      ]),
                      if (i == 1) ...[
                        gap12,
                        Row(children: [
                          Expanded(child: _btn(Icons.remove, 'Hit', c: _red, h: 44)),
                          gap12,
                          Expanded(child: _btn(Icons.add, 'Heal', h: 44)),
                          gap12,
                          Expanded(child: _btn(Icons.bolt, 'Act', h: 44)),
                        ]),
                      ],
                    ]),
                    c: i == 1 ? _eye : _paper,
                    s: i == 1 ? 6 : 3,
                    p: const EdgeInsets.all(11),
                  ),
                  gap12,
                ],
                const Spacer(),
                Row(children: [
                  _btn(Icons.casino, null, w: 54, h: 54),
                  gap12,
                  _btn(Icons.person_add, null, w: 54, h: 54),
                  gap12,
                  Expanded(child: _btn(Icons.skip_next, 'Next turn', c: _violet, h: 54)),
                ]),
              ]),
            ),
          ),
          _bar(_worldTabs, 1),
        ]),
      );
}
