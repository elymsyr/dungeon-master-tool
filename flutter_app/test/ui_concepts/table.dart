// Concept B, "Game table": built for the thumb while running a session. Big
// chunky buttons that visibly press, one thing in focus, a floating dock.
import 'package:flutter/material.dart';

import 'data.dart';
import 'kit.dart';

const _bg = Color(0xFF171B27), _surface = Color(0xFF242B3D), _edge = Color(0xFF0D1018);
const _amber = Color(0xFFF2B33D), _red = Color(0xFFE5484D), _green = Color(0xFF34B377);
const _text = Color(0xFFEFF2F9), _mute = Color(0xFF98A2BA);
const _f = 'Barlow', _c = 'BarlowC';

/// Button with a solid lower lip, so it looks pressable.
Widget _chunk(Widget child,
        {Color color = _surface, Color lip = _edge, double h = 52, double r = 16, double? w}) =>
    Container(
      width: w,
      height: h + 5,
      padding: const EdgeInsets.only(bottom: 5),
      decoration: BoxDecoration(color: lip, borderRadius: BorderRadius.circular(r)),
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(r)),
        child: child,
      ),
    );

Widget _label(IconData i, String s, {Color c = _text, double size = 19}) =>
    Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
      Icon(i, color: c, size: 22),
      gap8,
      Text(s, style: ts(_c, size, c, w: FontWeight.w700)),
    ]);

Widget _dock(List<(IconData, String)> items, int sel) => Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(28),
        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 18, offset: Offset(0, 6))],
      ),
      child: Row(children: [
        for (final (i, it) in items.indexed)
          Expanded(
            flex: i == sel ? 2 : 1,
            child: Container(
              height: 46,
              decoration: BoxDecoration(
                  color: i == sel ? _amber : null, borderRadius: BorderRadius.circular(22)),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(it.$1, size: 24, color: i == sel ? _edge : _mute),
                if (i == sel) ...[gap4, Text(it.$2, style: ts(_c, 17, _edge, w: FontWeight.w800))],
              ]),
            ),
          ),
      ]),
    );

Widget _hpBar(int hp, int max, {double h = 10}) => ClipRRect(
      borderRadius: BorderRadius.circular(h),
      child: SizedBox(
        height: h,
        child: Stack(children: [
          Container(color: _edge),
          FractionallySizedBox(
              widthFactor: hp / max,
              child: Container(
                  color: hp < max / 2 ? _red : (hp < max ? _amber : _green))),
        ]),
      ),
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
  (Icons.sports_kabaddi, 'Fight'),
  (Icons.account_tree, 'Mind'),
  (Icons.map, 'Map'),
  (Icons.group, 'Heroes'),
  (Icons.music_note, 'Sound'),
];

class TableWorlds extends StatelessWidget {
  const TableWorlds({super.key});
  @override
  Widget build(BuildContext context) {
    final main = worlds.first;
    return Container(
      color: _bg,
      child: Column(children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Image(image: art('logo.png'), width: 32),
                gap8,
                Text('Behind Goblin', style: ts(_c, 22, _text, w: FontWeight.w800)),
                const Spacer(),
                _chunk(const Icon(Icons.notifications_none, color: _text), w: 44, h: 38, r: 14),
                gap8,
                _chunk(const Icon(Icons.person, color: _text), w: 44, h: 38, r: 14),
              ]),
              gap16,
              Text('Tonight', style: ts(_c, 20, _mute, w: FontWeight.w700)),
              gap8,
              Container(
                decoration: BoxDecoration(color: _surface, borderRadius: BorderRadius.circular(24)),
                padding: const EdgeInsets.all(10),
                child: Column(children: [
                  cover(art(main.cover), w: double.infinity, h: 134, r: 16),
                  gap12,
                  Row(children: [
                    gap4,
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(main.name, style: ts(_c, 28, _text, w: FontWeight.w800, h: 1)),
                        Text('Online, 3 players joined', style: ts(_f, 14, _green, w: FontWeight.w500)),
                      ]),
                    ),
                    const Icon(Icons.share, color: _mute),
                    gap16,
                    const Icon(Icons.more_horiz, color: _mute),
                    gap4,
                  ]),
                  gap12,
                  _chunk(_label(Icons.play_arrow, 'Continue session', c: _edge, size: 22),
                      color: _amber, lip: const Color(0xFF9A6C12)),
                ]),
              ),
              gap16,
              Text('Other worlds', style: ts(_c, 20, _mute, w: FontWeight.w700)),
              gap8,
              for (final w in worlds.skip(1)) ...[
                _chunk(
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Row(children: [
                        cover(art(w.cover), w: 52, h: 52, r: 12),
                        gap12,
                        Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(w.name, style: ts(_c, 20, _text, w: FontWeight.w700)),
                                Text(w.info, style: ts(_f, 13, _mute)),
                              ]),
                        ),
                        const Icon(Icons.play_circle_outline, color: _amber, size: 30),
                      ]),
                    ),
                    h: 68),
                gap8,
              ],
              const Spacer(),
              Row(children: [
                Expanded(child: _chunk(_label(Icons.add, 'New world'))),
                gap8,
                Expanded(child: _chunk(_label(Icons.storefront, 'Marketplace'))),
                gap8,
                _chunk(const Icon(Icons.swap_vert, color: _text), w: 52),
              ]),
            ]),
          ),
        ),
        _dock(_hubTabs, 1),
      ]),
    );
  }
}

class TableMonster extends StatelessWidget {
  const TableMonster({super.key});
  Widget _stat(String k, String v, Color c) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(color: _surface, borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            Text(v, style: ts(_c, 30, c, w: FontWeight.w800, h: 1.1)),
            Text(k, style: ts(_f, 13, _mute)),
          ]),
        ),
      );
  Widget _roll(String name, String sub, String dice, Color c) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
          decoration: BoxDecoration(color: _surface, borderRadius: BorderRadius.circular(20)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: ts(_c, 22, _text, w: FontWeight.w700)),
                Text(sub, style: ts(_f, 14, _mute)),
              ]),
            ),
            _chunk(Text(dice, style: ts(_c, 20, _edge, w: FontWeight.w800)),
                color: c, lip: Color.lerp(c, _edge, .5)!, w: 96, h: 44, r: 14),
          ]),
        ),
      );
  @override
  Widget build(BuildContext context) => Container(
        color: _bg,
        child: Column(children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  _chunk(const Icon(Icons.arrow_back, color: _text), w: 46, h: 40, r: 14),
                  const Spacer(),
                  for (final i in [Icons.push_pin_outlined, Icons.public, Icons.edit]) ...[
                    gap8,
                    _chunk(Icon(i, color: _text, size: 22), w: 46, h: 40, r: 14),
                  ],
                ]),
                gap12,
                Row(children: [
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                        color: _red, borderRadius: BorderRadius.circular(26)),
                    child: cover(art('aboleth.webp'), w: 96, h: 96, r: 23, a: const Alignment(0, -.6)),
                  ),
                  gap16,
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Aboleth', style: ts(_c, 40, _text, w: FontWeight.w800, h: 1)),
                      Text('Large aberration, lawful evil', style: ts(_f, 15, _mute)),
                      gap4,
                      Text('Challenge 10, 5,900 XP', style: ts(_f, 15, _amber, w: FontWeight.w700)),
                    ]),
                  ),
                ]),
                gap12,
                Row(children: [
                  _stat('Armor', '17', _text),
                  gap8,
                  _stat('Hit points', '150', _red),
                  gap8,
                  _stat('Initiative', '+4', _amber),
                  gap8,
                  _stat('Swim ft', '40', _text),
                ]),
                gap12,
                Text('Tap an ability to roll it', style: ts(_f, 14, _mute)),
                gap8,
                for (final row in [abilities.entries.take(3), abilities.entries.skip(3)]) ...[
                  Row(children: [
                    for (final (i, e) in row.indexed) ...[
                      if (i > 0) gap8,
                      Expanded(
                        child: _chunk(
                            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                              Text(e.key, style: ts(_c, 16, _mute, w: FontWeight.w700)),
                              gap8,
                              Text(mod(e.value), style: ts(_c, 24, _text, w: FontWeight.w800)),
                            ]),
                            h: 44,
                            r: 14),
                      ),
                    ],
                  ]),
                  gap8,
                ],
                gap8,
                _roll('Tentacle', 'Melee, reach 15 ft, +9 to hit', '2d6+5', _amber),
                _roll('Psychic Drain', 'One charmed creature, 30 ft', '8d8', _amber),
                _roll('Tail Swipe', 'Legendary, 3 per round', '3d6+5', _amber),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            child: _chunk(_label(Icons.add, 'Add to battle', c: _edge, size: 22),
                color: _amber, lip: const Color(0xFF9A6C12)),
          ),
          _dock(_worldTabs, 0),
        ]),
      );
}

class TableCombat extends StatelessWidget {
  const TableCombat({super.key});
  @override
  Widget build(BuildContext context) {
    final now = fighters[1];
    return Container(
      color: _bg,
      child: Column(children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text('Round 3', style: ts(_c, 30, _text, w: FontWeight.w800)),
                const Spacer(),
                for (final i in [Icons.map, Icons.notes, Icons.cast, Icons.more_horiz]) ...[
                  gap8,
                  _chunk(Icon(i, color: _text, size: 22), w: 46, h: 38, r: 14),
                ],
              ]),
              gap12,
              Row(children: [
                for (final (i, f) in fighters.indexed)
                  Expanded(
                    child: Column(children: [
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: i == 1 ? _amber : (f.enemy ? _red : _surface)),
                        child: cover(art(f.img), w: i == 1 ? 62 : 52, h: i == 1 ? 62 : 52, r: 40),
                      ),
                      gap4,
                      Text(f.name, style: ts(_c, 16, i == 1 ? _amber : _mute, w: FontWeight.w700)),
                    ]),
                  ),
              ]),
              gap12,
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                    color: _surface,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: _amber, width: 2)),
                child: Column(children: [
                  Row(children: [
                    Text("Aboleth's turn", style: ts(_c, 24, _text, w: FontWeight.w800)),
                    const Spacer(),
                    const Icon(Icons.shield, color: _mute, size: 18),
                    gap4,
                    Text('17', style: ts(_c, 22, _text, w: FontWeight.w700)),
                  ]),
                  Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text('${now.hp}', style: ts(_c, 96, _text, w: FontWeight.w800, h: 1.05)),
                        Text(' / ${now.max} HP', style: ts(_c, 24, _mute, w: FontWeight.w700)),
                      ]),
                  gap4,
                  _hpBar(now.hp, now.max, h: 14),
                  gap16,
                  Row(children: [
                    Expanded(
                        child: _chunk(_label(Icons.remove, 'Damage', size: 22),
                            color: _red, lip: const Color(0xFF8C2428))),
                    gap8,
                    Expanded(
                        child: _chunk(_label(Icons.add, 'Heal', c: _edge, size: 22),
                            color: _green, lip: const Color(0xFF1D6B47))),
                    gap8,
                    _chunk(const Icon(Icons.bolt, color: _text), w: 52, color: _bg),
                  ]),
                ]),
              ),
              gap12,
              Text('Up next', style: ts(_c, 18, _mute, w: FontWeight.w700)),
              gap8,
              for (final f in [fighters[2], fighters[3]]) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(color: _surface, borderRadius: BorderRadius.circular(18)),
                  child: Row(children: [
                    SizedBox(width: 64, child: Text(f.name, style: ts(_c, 20, _text, w: FontWeight.w700))),
                    Expanded(child: _hpBar(f.hp, f.max)),
                    gap12,
                    SizedBox(
                        width: 52,
                        child: Text('${f.hp}/${f.max}',
                            textAlign: TextAlign.right, style: ts(_c, 18, _mute, w: FontWeight.w700))),
                  ]),
                ),
                gap8,
              ],
              const Spacer(),
              Row(children: [
                _chunk(const Icon(Icons.casino, color: _text), w: 56),
                gap8,
                _chunk(const Icon(Icons.person_add, color: _text), w: 56),
                gap8,
                Expanded(
                    child: _chunk(_label(Icons.skip_next, 'Next turn', c: _edge, size: 22),
                        color: _amber, lip: const Color(0xFF9A6C12))),
              ]),
            ]),
          ),
        ),
        _dock(_worldTabs, 1),
      ]),
    );
  }
}
