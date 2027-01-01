// Concept C, "Gallery": the art leads. Full-bleed images, content on a sheet,
// segmented sections instead of one long scroll, glass navigation.
import 'dart:ui';

import 'package:flutter/material.dart';

import 'data.dart';
import 'kit.dart';

class GalleryTheme {
  const GalleryTheme(this.name, {required this.bg, required this.sheet, required this.line,
    required this.text, required this.mute, required this.accent, required this.hp,
    required this.chip, required this.glass, required this.onGlass,
    required this.button, required this.card, required this.top});
  final String name;
  final Color bg, sheet, line, text, mute, accent, hp, chip, glass, onGlass;
  /// Radius of buttons and floating bars, of pictures, and of the sheet.
  final double button, card, top;
}

const galleryThemes = [
  GalleryTheme('Siyah ve turkuaz, yuvarlak', bg: Color(0xFF000000), sheet: Color(0xFF121214),
      line: Color(0xFF27272B), text: Color(0xFFF7F7F8), mute: Color(0xFF9C9CA6),
      accent: Color(0xFF4FD6C4), hp: Color(0xFFFF6B6B), chip: Color(0xFF1E1E22),
      glass: Color(0x80202026), onGlass: Color(0xFFF7F7F8), button: 99, card: 18, top: 30),
  GalleryTheme('Kor, orta köşe', bg: Color(0xFF15100D), sheet: Color(0xFF211A15),
      line: Color(0xFF3D3129), text: Color(0xFFFBF1E8), mute: Color(0xFFB7A595),
      accent: Color(0xFFF2A03D), hp: Color(0xFFFF6F59), chip: Color(0xFF30251E),
      glass: Color(0x8C2A1D15), onGlass: Color(0xFFFBF1E8), button: 10, card: 10, top: 14),
  GalleryTheme('Açık ve mor, keskin köşe', bg: Color(0xFFF6F5FA), sheet: Color(0xFFFFFFFF),
      line: Color(0xFFDEDCE8), text: Color(0xFF17151F), mute: Color(0xFF66627A),
      accent: Color(0xFF5B45D6), hp: Color(0xFFD3303F), chip: Color(0xFFE9E7F2),
      glass: Color(0xB3FFFFFF), onGlass: Color(0xFF17151F), button: 2, card: 2, top: 0),
];
GalleryTheme galleryTheme = galleryThemes.first;

Color get _black => galleryTheme.bg;
Color get _sheet => galleryTheme.sheet;
Color get _line => galleryTheme.line;
Color get _white => galleryTheme.text;
Color get _mute => galleryTheme.mute;
Color get _accent => galleryTheme.accent;
Color get _hp => galleryTheme.hp;
double get _rb => galleryTheme.button;
double get _rc => galleryTheme.card;
const _f = 'Manrope';

Widget _glass(Widget child, {EdgeInsets p = const EdgeInsets.all(10), double? r0}) {
  final r = r0 ?? _rb;
  return ClipRRect(
      borderRadius: BorderRadius.circular(r),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: p,
          decoration: BoxDecoration(
              color: galleryTheme.glass,
              borderRadius: BorderRadius.circular(r),
              border: Border.all(color: const Color(0x33FFFFFF))),
          child: child,
        ),
      ),
    );
}

Widget _fade(double from, Color to) => Positioned.fill(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              // A light page needs a longer fade to keep text on the art readable.
              stops: [to.computeLuminance() > .5 ? from - .2 : from, to.computeLuminance() > .5 ? .93 : 1],
              colors: [to.withValues(alpha: 0), to]),
        ),
      ),
    );

Widget _nav(List<(IconData, String)> items, int sel) => _glass(
      Row(children: [
        for (final (i, it) in items.indexed)
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(it.$1, size: 23, color: i == sel ? _accent : _mute),
              SizedBox(height: 2),
              Text(it.$2, style: ts(_f, 10.5, i == sel ? _white : _mute, w: FontWeight.w700)),
            ]),
          ),
      ]),
      p: EdgeInsets.symmetric(vertical: 10, horizontal: 6),
    );

Widget _segments(List<String> s, int sel) => Row(children: [
      for (final (i, n) in s.indexed)
        Expanded(
          child: Column(children: [
            Text(n, style: ts(_f, 14, i == sel ? _white : _mute, w: FontWeight.w700)),
            gap8,
            Container(height: 2, color: i == sel ? _accent : _line),
          ]),
        ),
    ]);

Widget _pill(String s, IconData i, {bool solid = false}) => Container(
      height: 48,
      padding: EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
          color: solid ? _white : galleryTheme.chip,
          borderRadius: BorderRadius.circular(_rb)),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
        Icon(i, size: 20, color: solid ? _black : _white),
        gap8,
        Text(s, style: ts(_f, 15, solid ? _black : _white, w: FontWeight.w800)),
      ]),
    );

class GalleryWorlds extends StatelessWidget {
  const GalleryWorlds({super.key});
  @override
  Widget build(BuildContext context) => Container(
        color: _black,
        child: Stack(children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 500,
            child: Stack(fit: StackFit.expand, children: [
              cover(art(worlds.first.cover), a: const Alignment(-.1, 0)),
              _fade(.45, _black),
            ]),
          ),
          Positioned(
            top: 20,
            left: 16,
            right: 16,
            child: Row(children: [
              _glass(Image(image: art('logo.png'), width: 24)),
              const Spacer(),
              _glass(Icon(Icons.search, color: galleryTheme.onGlass, size: 22)),
              gap8,
              _glass(Icon(Icons.notifications_none, color: galleryTheme.onGlass, size: 22)),
              gap8,
              _glass(Icon(Icons.person_outline, color: galleryTheme.onGlass, size: 22)),
            ]),
          ),
          Positioned(
            top: 350,
            left: 20,
            right: 20,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Aegis: Meridia', style: ts(_f, 34, _white, w: FontWeight.w800, ls: -1)),
              Text('Online, last played yesterday', style: ts(_f, 14, _mute, w: FontWeight.w500)),
              gap16,
              Row(children: [
                Expanded(child: _pill('Continue', Icons.play_arrow, solid: true)),
                gap8,
                _pill('Share', Icons.ios_share),
                gap8,
                Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                        color: galleryTheme.chip, borderRadius: BorderRadius.circular(_rb)),
                    child: Icon(Icons.more_horiz, color: _white)),
              ]),
              gap24,
              Row(children: [
                Text('Your worlds', style: ts(_f, 18, _white, w: FontWeight.w800)),
                const Spacer(),
                Text('Marketplace', style: ts(_f, 14, _accent, w: FontWeight.w700)),
              ]),
              gap12,
              Row(children: [
                for (final w in worlds.skip(1)) ...[
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      cover(art(w.cover), h: 172, w: double.infinity, r: _rc),
                      gap8,
                      Text(w.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ts(_f, 13.5, _white, w: FontWeight.w700)),
                      Text(w.info.split(', ').last, style: ts(_f, 12, _mute)),
                    ]),
                  ),
                  gap12,
                ],
                Expanded(
                  child: Container(
                    height: 210,
                    decoration: BoxDecoration(
                        border: Border.all(color: _line), borderRadius: BorderRadius.circular(_rc)),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.add, color: _white, size: 30),
                      gap8,
                      Text('New world', style: ts(_f, 13, _mute, w: FontWeight.w700)),
                    ]),
                  ),
                ),
              ]),
            ]),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 14,
            child: _nav([
              (Icons.public, 'Worlds'),
              (Icons.person_outline, 'Heroes'),
              (Icons.description_outlined, 'Templates'),
              (Icons.inventory_2_outlined, 'Packs'),
              (Icons.people_outline, 'Social'),
            ], 0),
          ),
        ]),
      );
}

const _worldNav = [
  (Icons.auto_stories_outlined, 'Codex'),
  (Icons.event_note, 'Session'),
  (Icons.account_tree_outlined, 'Mind'),
  (Icons.map_outlined, 'Map'),
  (Icons.group_outlined, 'Heroes'),
  (Icons.music_note, 'Sound'),
];

class GalleryMonster extends StatelessWidget {
  const GalleryMonster({super.key});
  Widget _num(String k, String v) => Expanded(
        child: Column(children: [
          Text(v, style: ts(_f, 24, _white, w: FontWeight.w800)),
          Text(k, style: ts(_f, 12, _mute, w: FontWeight.w500)),
        ]),
      );
  @override
  Widget build(BuildContext context) => Container(
        color: _black,
        child: Stack(children: [
          Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 380,
              child: Stack(fit: StackFit.expand, children: [
                cover(art('aboleth.webp'), a: const Alignment(0, -.5)),
                _fade(.55, _black),
              ])),
          Positioned(
            top: 20,
            left: 16,
            right: 16,
            child: Row(children: [
              _glass(Icon(Icons.arrow_back, color: galleryTheme.onGlass, size: 22)),
              const Spacer(),
              for (final i in [Icons.push_pin_outlined, Icons.public, Icons.edit_outlined, Icons.more_horiz]) ...[
                gap8,
                _glass(Icon(i, color: galleryTheme.onGlass, size: 22)),
              ],
            ]),
          ),
          Positioned(
            top: 250,
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              decoration: BoxDecoration(
                  color: _sheet, borderRadius: BorderRadius.vertical(top: Radius.circular(galleryTheme.top))),
              padding: EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Center(
                    child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(color: _line, borderRadius: BorderRadius.circular(2)))),
                gap12,
                Text('Aboleth', style: ts(_f, 32, _white, w: FontWeight.w800, ls: -1)),
                Text('Large aberration, lawful evil, challenge 10',
                    style: ts(_f, 14, _mute, w: FontWeight.w500)),
                gap16,
                Row(children: [
                  _num('Armor', '17'),
                  _num('Hit points', '150'),
                  _num('Initiative', '+4'),
                  _num('Swim', '40 ft'),
                ]),
                gap16,
                _segments(['Stats', 'Actions', 'Traits', 'Lore'], 0),
                gap16,
                for (final e in abilities.entries)
                  Padding(
                    padding: EdgeInsets.only(bottom: 6),
                    child: Row(children: [
                      SizedBox(width: 44, child: Text(e.key, style: ts(_f, 13, _mute, w: FontWeight.w700))),
                      SizedBox(width: 30, child: Text('${e.value}', style: ts(_f, 14, _white, w: FontWeight.w800))),
                      gap12,
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                              value: e.value / 24, minHeight: 6, color: _accent, backgroundColor: _line),
                        ),
                      ),
                      SizedBox(
                          width: 40,
                          child: Text(mod(e.value),
                              textAlign: TextAlign.right, style: ts(_f, 14, _white, w: FontWeight.w800))),
                    ]),
                  ),
                gap8,
                Text('Darkvision 120 ft, passive Perception 16. History +12, Perception +10.',
                    style: ts(_f, 13.5, _mute, h: 1.5)),
                gap16,
                Row(children: [
                  Expanded(child: _pill('Add to battle', Icons.add, solid: true)),
                  gap8,
                  _pill('Roll', Icons.casino_outlined),
                ]),
              ]),
            ),
          ),
          Positioned(left: 12, right: 12, bottom: 14, child: _nav(_worldNav, 0)),
        ]),
      );
}

class GalleryCombat extends StatelessWidget {
  const GalleryCombat({super.key});
  @override
  Widget build(BuildContext context) {
    final now = fighters[1];
    return Container(
      color: _black,
      child: Stack(children: [
        Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 470,
            child: Stack(fit: StackFit.expand, children: [
              cover(art(now.img), a: const Alignment(0, -.4)),
              _fade(.5, _black),
            ])),
        Positioned(
          top: 20,
          left: 16,
          right: 16,
          child: Row(children: [
            _glass(Text('Round 3', style: ts(_f, 14, galleryTheme.onGlass, w: FontWeight.w800)),
                p: EdgeInsets.symmetric(horizontal: 16, vertical: 11)),
            const Spacer(),
            for (final i in [Icons.map_outlined, Icons.cast, Icons.more_horiz]) ...[
              gap8,
              _glass(Icon(i, color: galleryTheme.onGlass, size: 22)),
            ],
          ]),
        ),
        Positioned(
          top: 320,
          left: 20,
          right: 20,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Now playing', style: ts(_f, 14, _accent, w: FontWeight.w800)),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(now.name, style: ts(_f, 38, _white, w: FontWeight.w800, ls: -1)),
              const Spacer(),
              Text('${now.hp}', style: ts(_f, 38, _hp, w: FontWeight.w800)),
              Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(' / ${now.max}', style: ts(_f, 15, _mute, w: FontWeight.w700)),
              ),
            ]),
            gap4,
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                  value: now.hp / now.max, minHeight: 5, color: _hp, backgroundColor: _line),
            ),
            gap16,
            Row(children: [
              Expanded(child: _pill('Damage', Icons.remove)),
              gap8,
              Expanded(child: _pill('Heal', Icons.add)),
              gap8,
              Expanded(child: _pill('Action', Icons.bolt)),
            ]),
            gap16,
            for (final f in [fighters[2], fighters[3], fighters[0]])
              Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Row(children: [
                  cover(art(f.img), w: 48, h: 48, r: _rc),
                  gap12,
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(f.name, style: ts(_f, 16, _white, w: FontWeight.w800)),
                      Text('Initiative ${f.init}${f.condition == null ? '' : ', ${f.condition}'}',
                          style: ts(_f, 12.5, _mute)),
                    ]),
                  ),
                  Text('${f.hp}/${f.max}',
                      style: ts(_f, 15, f.hp < f.max / 2 ? _hp : _white, w: FontWeight.w800)),
                ]),
              ),
            gap4,
            Row(children: [
              _pill('', Icons.casino_outlined),
              gap8,
              _pill('', Icons.person_add_alt),
              gap8,
              Expanded(child: _pill('Next turn', Icons.skip_next, solid: true)),
            ]),
          ]),
        ),
        Positioned(left: 12, right: 12, bottom: 14, child: _nav(_worldNav, 1)),
      ]),
    );
  }
}
