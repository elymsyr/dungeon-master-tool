// Stress test: one card holding every FieldType, drawn in the A and C styles.
// The switch is exhaustive over the app's enum, so a type with no drawing
// would not compile.
import 'package:dungeon_master_tool/domain/entities/schema/field_schema.dart';
import 'package:flutter/material.dart';

import 'book.dart';
import 'data.dart';
import 'gallery.dart';
import 'kit.dart';

class Skin {
  Skin.book(BookTheme t)
      : bg = t.paper, panel = t.paper, ink = t.ink, mute = t.faint, line = t.rule,
        accent = t.accent, head = t.head, radius = t.r, boxed = false,
        body = 'Alegreya', label = 'AlegreyaSans';
  Skin.gallery(GalleryTheme t)
      : bg = t.bg, panel = t.sheet, ink = t.text, mute = t.mute, line = t.line,
        accent = t.accent, head = t.text, radius = t.card, boxed = true,
        body = 'Manrope', label = 'Manrope';
  final Color bg, panel, ink, mute, line, accent, head;
  final double radius;
  /// Gallery puts each group on a panel; the book only rules it off.
  final bool boxed;
  final String body, label;
}

Widget _name(Skin s, String t) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(t, style: ts(s.label, 13, s.mute, w: FontWeight.w700)),
    );

Widget _chips(Skin s, List<String> items) => Wrap(spacing: 6, runSpacing: 6, children: [
      for (final i in items)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
              border: Border.all(color: s.line), borderRadius: BorderRadius.circular(s.radius)),
          child: Text(i, style: ts(s.body, 14, s.accent, w: FontWeight.w700)),
        ),
    ]);

/// Any number of stats: they wrap, six to a row.
Widget _stats(Skin s, Map<String, String> v) => LayoutBuilder(
      builder: (_, c) => Wrap(runSpacing: 8, children: [
        for (final e in v.entries)
          SizedBox(
            width: c.maxWidth / (v.length < 6 ? v.length : 6),
            child: Column(children: [
              Text(e.key, style: ts(s.label, 12, s.mute, w: FontWeight.w800)),
              Text(e.value, style: ts(s.body, 20, s.ink, w: FontWeight.w800)),
            ]),
          ),
      ]),
    );

/// A table with the user's own columns: the first one stays, the rest scroll.
Widget _table(Skin s, List<String> head, List<List<String>> rows) {
  Widget cell(String t, {bool strong = false, bool header = false, double w = 74}) => Container(
        width: w,
        height: 32,
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: s.line))),
        child: Text(t,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: header
                ? ts(s.label, 12, s.mute, w: FontWeight.w800)
                : ts(s.body, 14, s.ink, w: strong ? FontWeight.w700 : FontWeight.w400)),
      );
  final scrolls = head.length > 4;
  Widget rest() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [for (final h in head.skip(1)) cell(h, header: true)]),
        for (final r in rows) Row(children: [for (final v in r.skip(1)) cell(v)]),
      ]);
  return Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Column(children: [
        cell(head.first, header: true, w: 112),
        for (final r in rows) cell(r.first, strong: true, w: 112),
      ]),
      Expanded(
          child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: rest())),
    ]),
    if (scrolls) Text('Swipe for more columns', style: ts(s.label, 11, s.mute)),
  ]);
}

Widget _pips(Skin s, String name, int on, int all, [String? note]) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(children: [
        Expanded(child: Text(name, style: ts(s.body, 15, s.ink, w: FontWeight.w700))),
        if (note != null) ...[Text(note, style: ts(s.label, 11, s.mute)), gap8],
        for (var i = 0; i < all; i++)
          Container(
            width: 17,
            height: 17,
            margin: const EdgeInsets.only(left: 4),
            decoration: BoxDecoration(
                color: i < on ? s.accent : null,
                border: Border.all(color: s.accent, width: 1.5),
                borderRadius: BorderRadius.circular(s.radius > 9 ? 9 : s.radius)),
          ),
      ]),
    );

/// Level by level: features, grants and choices all read this way.
Widget _levels(Skin s, List<(String, String, List<String>)> rows) => Column(children: [
      for (final (lvl, text, items) in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 42, child: Text(lvl, style: ts(s.body, 17, s.head, w: FontWeight.w800))),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(text, style: ts(s.body, 15, s.ink, h: 1.3)),
                if (items.isNotEmpty) ...[gap4, _chips(s, items)],
              ]),
            ),
          ]),
        ),
    ]);

Widget _value(Skin s, String name, String v) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 112, child: Text(name, style: ts(s.label, 14, s.mute, w: FontWeight.w700))),
        Expanded(child: Text(v, style: ts(s.body, 15, s.ink, h: 1.3))),
      ]),
    );

Widget _block(Skin s, String name, Widget child) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_name(s, name), child]),
    );

Widget field(Skin s, FieldType type) => switch (type) {
      FieldType.text => _value(s, 'Title', 'Warden of the Ford'),
      FieldType.textarea => _value(s, 'Appearance', 'Tall, river-scarred, always wet to the knees.'),
      FieldType.markdown => _block(s, 'Backstory',
          Text('Kept the crossing for forty winters. Lets no one pass who cannot name the river.',
              style: ts(s.body, 15, s.ink, h: 1.35))),
      FieldType.integer => _value(s, 'Renown', '12'),
      FieldType.float_ => _value(s, 'Weight', '82.5 kg'),
      FieldType.boolean_ => _value(s, 'Alive', 'Yes'),
      FieldType.enum_ => _value(s, 'Attitude', 'Wary'),
      FieldType.date => _value(s, 'Last seen', '3rd of Thaw, 1204'),
      FieldType.image => _block(s, 'Portrait', cover(art('Kaptan-Caelynn.webp'), h: 180, r: s.radius, a: Alignment.topCenter)),
      FieldType.imagePerEra => _block(
          s,
          'Map in each era',
          Row(children: [
            for (final (n, img) in [('Before', 'Votumar-Panorama.webp'), ('After', 'Elymsyr-Panorama.webp')])
              Expanded(
                  child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Column(children: [
                  cover(art(img), h: 84, w: double.infinity, r: s.radius),
                  Text(n, style: ts(s.label, 12, s.mute)),
                ]),
              )),
          ])),
      FieldType.file => _value(s, 'Handout', 'ferry-toll.png'),
      FieldType.pdf => _value(s, 'Rules sheet', 'crossing.pdf, page 4'),
      FieldType.relation => _block(s, 'Allies', _chips(s, ['Merla', 'Alton', 'The Ferry Guild'])),
      FieldType.tagList => _block(s, 'Tags', _chips(s, ['river', 'guard', 'oath-bound'])),
      FieldType.statBlock => _stats(s, {for (final e in abilities.entries) e.key: '${e.value}'}),
      FieldType.combatStats => _stats(s, {'HP': '58', 'AC': '15', 'Speed': '30', 'Init': '+2', 'Level': '5'}),
      FieldType.conditionStats => _value(s, 'Condition', 'Lasts 1 minute, save ends'),
      FieldType.dice => _value(s, 'Damage', '2d6+3'),
      FieldType.slot => _pips(s, 'Arrows', 7, 10),
      FieldType.proficiencyTable => _block(s, 'Saving throws',
          _table(s, ['Save', 'Stat', 'Prof.', 'Total'], [['Fortitude', 'CON', 'Yes', '+6'], ['Will', 'WIS', 'No', '+1']])),
      FieldType.levelTable => _block(s, 'Proficiency by level',
          _stats(s, {'1': '+2', '5': '+3', '9': '+4', '13': '+5', '17': '+6'})),
      FieldType.levelTextTable => _block(s, 'At higher levels',
          _levels(s, [('5', 'Strikes twice when it takes the Attack action.', [])])),
      FieldType.classFeatures => _block(s, 'Class features',
          _levels(s, [('1', 'Rage and unarmored defense.', ['Rage']), ('2', 'Reckless attack.', [])])),
      FieldType.spellEffectList => _block(s, 'Effects',
          _table(s, ['Kind', 'Dice', 'Type', 'Save'], [['Damage', '8d6', 'Fire', 'DEX half']])),
      FieldType.rangedSenseList => _block(s, 'Senses', _chips(s, ['Darkvision 60 ft', 'Tremorsense 10 ft'])),
      FieldType.equipmentChoiceGroups => _block(s, 'Starting gear',
          _levels(s, [('A', 'Spear and shield', []), ('B', 'Longbow and 20 arrows', [])])),
      FieldType.resourcePoolGrants => _pips(s, 'Ki', 3, 5, 'short rest'),
      FieldType.playerChoices => _block(s, 'Choose 2 skills', _chips(s, ['Athletics', 'Survival', '+ pick'])),
      FieldType.spellsAtLevel => _block(s, 'Innate spells',
          _levels(s, [('3', 'Once per long rest', ['Faerie Fire']), ('5', '', ['Darkness'])])),
      FieldType.spellSlotGrid => _block(s, 'Spell slots',
          Column(children: [_pips(s, '1st level', 3, 4), _pips(s, '2nd level', 1, 3)])),
      FieldType.spellSlotProgression => _block(s, 'Slots by class level',
          _table(s, ['Level', '1st', '2nd', '3rd', '4th', '5th'], [['3', '4', '2', '0', '0', '0'], ['5', '4', '3', '2', '0', '0']])),
      FieldType.subspeciesOptions => _block(s, 'Lineage',
          _levels(s, [('I', 'River folk: swim speed 30 ft.', []), ('II', 'Hill folk: +1 HP per level.', [])])),
      FieldType.crCalculator => _stats(s, {'Attack': '+6', 'Damage': '24', 'Save DC': '14', 'CR': '4'}),
      FieldType.table => _block(s, 'Inventory (your own columns)',
          _table(s, ['Item', 'Qty', 'Weight', 'Value', 'Equipped', 'Damage'],
              [['Boathook', '1', '8 lb', '2 gp', 'Yes', '1d8'], ['Toll bell', '1', '3 lb', '15 gp', 'No', '-']])),
      FieldType.statTable => _block(s, 'Nine stats of your own', _stats(s, {
          'Might': '+3', 'Grace': '+1', 'Grit': '+2', 'Wit': '0', 'Lore': '+1',
          'Charm': '-1', 'Faith': '+2', 'Luck': '+4', 'Fame': '0',
        })),
      FieldType.skillTable => _block(s, 'Skills',
          _table(s, ['Skill', 'Stat', 'Prof.', 'Total'], [['Swimming', 'Might', 'Expert', '+7'], ['Bargain', 'Charm', 'Yes', '+1']])),
      FieldType.resource => _pips(s, 'Oath charges', 2, 3, 'long rest'),
      FieldType.characterLevel => _value(s, 'Level', '5'),
      FieldType.autoResources => _block(s, 'Pool, from cards held',
          Column(children: [_pips(s, 'Second wind', 1, 1, 'Fighter'), _pips(s, 'Luck', 2, 3, 'Lucky')])),
      FieldType.grantHolder => _block(s, 'Grants to whoever takes it',
          _chips(s, ['Card: Riverstep', 'Resource: Breath 3', 'Bonus: +2 AC'])),
      FieldType.progressionTable => _block(s, 'Level table', _levels(s, [
          ('1', 'The ford answers you.', ['Riverstep']),
          ('3', 'Once a day, raise the water.', ['Flood (1/day)']),
        ])),
    };

/// The card as a user's template might group it.
const groups = <String, List<FieldType>>{
  'Identity': [FieldType.text, FieldType.characterLevel, FieldType.enum_, FieldType.boolean_,
    FieldType.integer, FieldType.float_, FieldType.date, FieldType.textarea, FieldType.tagList,
    FieldType.relation, FieldType.image],
  'Numbers': [FieldType.combatStats, FieldType.statBlock, FieldType.statTable, FieldType.crCalculator,
    FieldType.levelTable, FieldType.dice, FieldType.conditionStats],
  'Resources': [FieldType.resource, FieldType.slot, FieldType.spellSlotGrid, FieldType.resourcePoolGrants,
    FieldType.autoResources],
  'Tables': [FieldType.table, FieldType.skillTable, FieldType.proficiencyTable, FieldType.spellEffectList,
    FieldType.spellSlotProgression],
  'Growth and choices': [FieldType.progressionTable, FieldType.classFeatures, FieldType.levelTextTable,
    FieldType.spellsAtLevel, FieldType.playerChoices, FieldType.equipmentChoiceGroups,
    FieldType.subspeciesOptions, FieldType.grantHolder, FieldType.rangedSenseList],
  'Story and files': [FieldType.markdown, FieldType.imagePerEra, FieldType.file, FieldType.pdf],
};

class StressCard extends StatelessWidget {
  const StressCard(this.s, this.title, {super.key});
  final Skin s;
  final String title;
  @override
  Widget build(BuildContext context) => Container(
        color: s.bg,
        padding: EdgeInsets.all(s.boxed ? 12 : 22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: ts(s.body, 30, s.head, w: FontWeight.w800)),
          Text('A card from your own template', style: ts(s.label, 14, s.mute)),
          gap12,
          for (final g in groups.entries)
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: s.boxed ? const EdgeInsets.all(14) : EdgeInsets.zero,
              decoration: s.boxed
                  ? BoxDecoration(color: s.panel, borderRadius: BorderRadius.circular(s.radius))
                  : null,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(g.key, style: ts(s.body, 21, s.head, w: FontWeight.w800)),
                if (!s.boxed) Container(height: 1, color: s.head),
                gap8,
                for (final t in g.value) field(s, t),
              ]),
            ),
        ]),
      );
}
