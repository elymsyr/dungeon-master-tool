// The hard part: the same card in edit mode, and three template editor
// screens, in the A and C styles. Style names and icons are the app's own.
import 'package:dungeon_master_tool/domain/entities/schema/field_schema.dart';
import 'package:dungeon_master_tool/presentation/l10n/app_localizations.dart';
import 'package:dungeon_master_tool/presentation/screens/templates/template_styles.dart';
import 'package:flutter/material.dart';

import 'data.dart';
import 'fields.dart';
import 'kit.dart';

/// A has lines to write on, C has filled boxes.
Widget _input(Skin s, String text, {IconData? end, int lines = 1, bool hint = false}) => Container(
      constraints: BoxConstraints(minHeight: lines == 1 ? 40 : 24.0 + lines * 20),
      padding: EdgeInsets.symmetric(horizontal: s.boxed ? 12 : 2, vertical: 8),
      decoration: s.boxed
          ? BoxDecoration(color: s.bg, borderRadius: BorderRadius.circular(s.radius > 12 ? 12 : s.radius))
          : BoxDecoration(border: Border(bottom: BorderSide(color: s.mute))),
      child: Row(crossAxisAlignment: lines == 1 ? CrossAxisAlignment.center : CrossAxisAlignment.start, children: [
        Expanded(child: Text(text, style: ts(s.body, 15, hint ? s.mute : s.ink, h: 1.3))),
        if (end != null) Icon(end, size: 18, color: s.mute),
      ]),
    );

Widget _labelled(Skin s, String name, Widget child) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(name, style: ts(s.label, 13, s.mute, w: FontWeight.w700)),
        const SizedBox(height: 3),
        child,
      ]),
    );

Widget _add(Skin s, String what) => Container(
      height: 44,
      margin: const EdgeInsets.only(top: 2),
      decoration: BoxDecoration(
          border: Border.all(color: s.accent), borderRadius: BorderRadius.circular(s.radius)),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.add, size: 18, color: s.accent),
        gap4,
        Text(what, style: ts(s.label, 14, s.accent, w: FontWeight.w800)),
      ]),
    );

Widget _chips(Skin s, List<String> items) => Wrap(spacing: 6, runSpacing: 6, children: [
      for (final i in [...items, '+'])
        Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
              border: Border.all(color: i == '+' ? s.accent : s.line),
              borderRadius: BorderRadius.circular(s.radius)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(i == '+' ? 'Add' : i, style: ts(s.body, 14, i == '+' ? s.accent : s.ink, w: FontWeight.w700)),
            gap4,
            Icon(i == '+' ? Icons.add : Icons.close, size: 15, color: i == '+' ? s.accent : s.mute),
          ]),
        ),
    ]);

/// Boxes three to a row, each one typed into directly.
Widget _grid(Skin s, Map<String, String> v, {int per = 3}) => LayoutBuilder(
      builder: (_, c) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in v.entries)
          SizedBox(
            width: (c.maxWidth - 8 * (per - 1)) / per,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(e.key, style: ts(s.label, 12, s.mute, w: FontWeight.w800)),
              _input(s, e.value),
            ]),
          ),
      ]),
    );

/// On a phone a table row is edited as a small form, so any number of
/// columns fits without scrolling sideways.
Widget _rows(Skin s, List<String> head, List<List<String>> rows, String add) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, r) in rows.indexed)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
                border: Border.all(color: s.line), borderRadius: BorderRadius.circular(s.radius)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text(r.first, style: ts(s.body, 16, s.ink, w: FontWeight.w800))),
                Icon(i == 0 ? Icons.expand_less : Icons.expand_more, color: s.mute, size: 20),
                gap12,
                Icon(Icons.delete_outline, color: s.mute, size: 20),
              ]),
              if (i == 0) ...[
                gap8,
                _grid(s, {for (var n = 1; n < head.length; n++) head[n]: r[n]}),
              ],
            ]),
          ),
        _add(s, add),
      ],
    );

Widget _counter(Skin s, String name, String now, String max) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        Expanded(child: Text(name, style: ts(s.body, 15, s.ink, w: FontWeight.w700))),
        for (final (v, w) in [(now, 'now'), (max, 'max')]) ...[
          Text(w, style: ts(s.label, 11, s.mute)),
          gap4,
          Icon(Icons.remove_circle_outline, size: 22, color: s.accent),
          SizedBox(
              width: 24,
              child: Text(v, textAlign: TextAlign.center, style: ts(s.body, 17, s.ink, w: FontWeight.w800))),
          Icon(Icons.add_circle_outline, size: 22, color: s.accent),
          gap8,
        ],
      ]),
    );

Widget _levels(Skin s, List<(String, String)> rows, String add) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (l, t) in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 48, child: _input(s, l)),
              gap8,
              Expanded(child: _input(s, t, end: Icons.edit_outlined)),
              gap8,
              Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Icon(Icons.delete_outline, color: s.mute, size: 20)),
            ]),
          ),
        _add(s, add),
      ],
    );

Widget _picture(Skin s, String img, {double h = 110}) => Stack(children: [
      cover(art(img), h: h, w: double.infinity, r: s.radius, a: Alignment.topCenter),
      Positioned(
        right: 8,
        bottom: 8,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(color: s.panel, borderRadius: BorderRadius.circular(s.radius)),
          child: Text('Replace', style: ts(s.label, 13, s.ink, w: FontWeight.w800)),
        ),
      ),
    ]);

Widget editor(Skin s, FieldType type) => switch (type) {
      FieldType.text => _labelled(s, 'Title', _input(s, 'Warden of the Ford')),
      FieldType.textarea => _labelled(s, 'Appearance', _input(s, 'Tall, river-scarred, always wet to the knees.', lines: 2)),
      FieldType.markdown => _labelled(s, 'Backstory', Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            for (final i in [Icons.format_bold, Icons.format_italic, Icons.title, Icons.format_list_bulleted, Icons.alternate_email])
              Padding(padding: const EdgeInsets.only(right: 14, bottom: 4), child: Icon(i, size: 19, color: s.mute)),
          ]),
          _input(s, 'Kept the crossing for forty winters. Lets no one pass who cannot name the river.', lines: 3),
        ])),
      FieldType.integer => _labelled(s, 'Renown', _input(s, '12', end: Icons.unfold_more)),
      FieldType.float_ => _labelled(s, 'Weight', _input(s, '82.5')),
      FieldType.boolean_ => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(children: [
            Expanded(child: Text('Alive', style: ts(s.body, 15, s.ink, w: FontWeight.w700))),
            Icon(Icons.toggle_on, size: 40, color: s.accent),
          ])),
      FieldType.enum_ => _labelled(s, 'Attitude', _input(s, 'Wary', end: Icons.expand_more)),
      FieldType.date => _labelled(s, 'Last seen', _input(s, '3rd of Thaw, 1204', end: Icons.event_outlined)),
      FieldType.image => _labelled(s, 'Portrait', _picture(s, 'Kaptan-Caelynn.webp', h: 150)),
      FieldType.imagePerEra => _labelled(s, 'Map in each era', Row(children: [
          Expanded(child: _picture(s, 'Votumar-Panorama.webp', h: 90)),
          gap8,
          Expanded(child: _picture(s, 'Elymsyr-Panorama.webp', h: 90)),
        ])),
      FieldType.file => _labelled(s, 'Handout', _input(s, 'ferry-toll.png', end: Icons.attach_file)),
      FieldType.pdf => _labelled(s, 'Rules sheet', _input(s, 'crossing.pdf, page 4', end: Icons.picture_as_pdf_outlined)),
      FieldType.relation => _labelled(s, 'Allies', _chips(s, ['Merla', 'Alton', 'The Ferry Guild'])),
      FieldType.tagList => _labelled(s, 'Tags', _chips(s, ['river', 'guard'])),
      FieldType.statBlock => _labelled(s, 'Abilities', _grid(s, {for (final e in abilities.entries) e.key: '${e.value}'})),
      FieldType.combatStats => _labelled(s, 'Combat', _grid(s, {'HP': '58', 'AC': '15', 'Speed': '30', 'Init': '+2', 'Level': '5'})),
      FieldType.conditionStats => _labelled(s, 'Condition', _input(s, 'Lasts 1 minute, save ends')),
      FieldType.dice => _labelled(s, 'Damage', _input(s, '2d6+3', end: Icons.casino_outlined)),
      FieldType.slot => _counter(s, 'Arrows', '7', '10'),
      FieldType.proficiencyTable => _labelled(s, 'Saving throws',
          _rows(s, ['Save', 'Stat', 'Prof.', 'Extra'], [['Fortitude', 'CON', 'Yes', '0'], ['Will', 'WIS', 'No', '0']], 'Add save')),
      FieldType.levelTable => _labelled(s, 'Proficiency by level', _grid(s, {'1': '+2', '5': '+3', '9': '+4', '13': '+5', '17': '+6'})),
      FieldType.levelTextTable => _labelled(s, 'At higher levels', _levels(s, [('5', 'Strikes twice.')], 'Add level')),
      FieldType.classFeatures => _labelled(s, 'Class features', _levels(s, [('1', 'Rage'), ('2', 'Reckless attack')], 'Add feature')),
      FieldType.spellEffectList => _labelled(s, 'Effects',
          _rows(s, ['Kind', 'Dice', 'Type', 'Save'], [['Damage', '8d6', 'Fire', 'DEX half']], 'Add effect')),
      FieldType.rangedSenseList => _labelled(s, 'Senses', _chips(s, ['Darkvision 60 ft', 'Tremorsense 10 ft'])),
      FieldType.equipmentChoiceGroups => _labelled(s, 'Starting gear',
          _levels(s, [('A', 'Spear and shield'), ('B', 'Longbow, 20 arrows')], 'Add option')),
      FieldType.resourcePoolGrants => _counter(s, 'Ki', '3', '5'),
      FieldType.playerChoices => _labelled(s, 'Choose 2 skills', _chips(s, ['Athletics', 'Survival'])),
      FieldType.spellsAtLevel => _labelled(s, 'Innate spells', _levels(s, [('3', 'Faerie Fire'), ('5', 'Darkness')], 'Add spell')),
      FieldType.spellSlotGrid => _labelled(s, 'Spell slots',
          Column(children: [_counter(s, '1st level', '3', '4'), _counter(s, '2nd level', '1', '3')])),
      FieldType.spellSlotProgression => _labelled(s, 'Slots by class level',
          _rows(s, ['Level', '1st', '2nd', '3rd', '4th', '5th', '6th'], [['Level 3', '4', '2', '0', '0', '0', '0'], ['Level 5', '4', '3', '2', '0', '0', '0']], 'Add level')),
      FieldType.subspeciesOptions => _labelled(s, 'Lineage',
          _levels(s, [('I', 'River folk'), ('II', 'Hill folk')], 'Add lineage')),
      FieldType.crCalculator => _labelled(s, 'Challenge inputs', _grid(s, {'Attack': '+6', 'Damage': '24', 'Save DC': '14'})),
      FieldType.table => _labelled(s, 'Inventory (your own columns)',
          _rows(s, ['Item', 'Qty', 'Weight', 'Value', 'Equipped', 'Damage'], [['Boathook', '1', '8 lb', '2 gp', 'Yes', '1d8'], ['Toll bell', '1', '3 lb', '15 gp', 'No', '-']], 'Add row')),
      FieldType.statTable => _labelled(s, 'Nine stats of your own', _grid(s, {
          'Might': '16', 'Grace': '12', 'Grit': '14', 'Wit': '10', 'Lore': '13',
          'Charm': '8', 'Faith': '15', 'Luck': '18', 'Fame': '11',
        })),
      FieldType.skillTable => _labelled(s, 'Skills',
          _rows(s, ['Skill', 'Stat', 'Mark', 'Extra'], [['Swimming', 'Might', 'Expert', '0'], ['Bargain', 'Charm', 'Prof.', '0']], 'Add skill')),
      FieldType.resource => _counter(s, 'Oath charges', '2', '3'),
      FieldType.characterLevel => _labelled(s, 'Level', _input(s, '5', end: Icons.unfold_more)),
      FieldType.autoResources => _labelled(s, 'Pool, from cards held',
          Column(children: [_counter(s, 'Second wind', '1', '1'), _counter(s, 'Luck', '2', '3')])),
      FieldType.grantHolder => _labelled(s, 'Grants', _chips(s, ['Card: Riverstep', 'Breath 3', '+2 AC'])),
      FieldType.progressionTable => _labelled(s, 'Level table',
          _levels(s, [('1', 'The ford answers you.'), ('3', 'Raise the water.')], 'Add level')),
    };

Widget _bar(Skin s, String title, List<Widget> actions, {IconData lead = Icons.arrow_back}) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Row(children: [
        Icon(lead, color: s.ink),
        gap12,
        Expanded(child: Text(title, maxLines: 1, style: ts(s.body, 22, s.head, w: FontWeight.w800))),
        ...actions,
      ]),
    );

Widget _primary(Skin s, String label, IconData icon) => Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
          color: s.ink, borderRadius: BorderRadius.circular(s.boxed ? 99 : s.radius)),
      child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, size: 20, color: s.bg),
        gap8,
        Text(label, style: ts(s.label, 15, s.bg, w: FontWeight.w800)),
      ]),
    );

/// The whole card in edit mode.
class EditCard extends StatelessWidget {
  const EditCard(this.s, this.title, {super.key});
  final Skin s;
  final String title;
  @override
  Widget build(BuildContext context) => Container(
        color: s.bg,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _bar(s, '$title, editing', [_primary(s, 'Done', Icons.check)], lead: Icons.close),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: s.boxed ? 12 : 22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
                    gap12,
                    for (final t in g.value) editor(s, t),
                  ]),
                ),
            ]),
          ),
        ]),
      );
}

final _l10n = lookupL10n(const Locale('en'));

/// Editor screen 1: a category's groups and fields, dragged to reorder.
class TemplateLayout extends StatelessWidget {
  const TemplateLayout(this.s, {super.key});
  final Skin s;
  Widget _field(String name, FieldType t, [List<String> tags = const []]) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
            color: s.bg,
            border: s.boxed ? null : Border.all(color: s.line),
            borderRadius: BorderRadius.circular(s.radius > 12 ? 12 : s.radius)),
        child: Row(children: [
          Icon(styleIcon(t), size: 19, color: s.accent),
          gap8,
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, maxLines: 1, style: ts(s.body, 15, s.ink, w: FontWeight.w800)),
              Text([styleLabel(_l10n, t), ...tags].join(', '),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(s.label, 12, s.mute)),
            ]),
          ),
          Icon(Icons.drag_indicator, size: 20, color: s.mute),
        ]),
      );
  Widget _group(String name, String cols, List<Widget> children) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
            color: s.boxed ? s.panel : null,
            border: s.boxed ? null : Border(top: BorderSide(color: s.head, width: 2)),
            borderRadius: s.boxed ? BorderRadius.circular(s.radius) : null),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.drag_indicator, size: 20, color: s.mute),
            gap4,
            Expanded(child: Text(name, style: ts(s.body, 18, s.head, w: FontWeight.w800))),
            Text(cols, style: ts(s.label, 12, s.mute, w: FontWeight.w700)),
            gap12,
            Icon(Icons.tune, size: 19, color: s.mute),
          ]),
          ...children,
        ]),
      );
  Widget _two(Widget a, Widget b) => Row(children: [Expanded(child: a), gap8, Expanded(child: b)]);
  @override
  Widget build(BuildContext context) => Container(
        color: s.bg,
        child: Stack(children: [
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _bar(s, 'River Warden', [
              Text('Saved', style: ts(s.label, 13, s.mute)),
              gap12,
              Icon(Icons.visibility_outlined, color: s.ink),
              gap12,
              Icon(Icons.tune, color: s.ink),
            ]),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(children: [
                _group('Identity', '2 columns', [
                  _two(_field('Title', FieldType.text), _field('Level', FieldType.characterLevel)),
                  _two(_field('Attitude', FieldType.enum_), _field('Alive', FieldType.boolean_)),
                  _field('Allies', FieldType.relation, ['several']),
                ]),
                _group('Numbers', '1 column', [
                  _field('Combat', FieldType.combatStats),
                  _field('Nine stats', FieldType.statTable),
                  _field('Skills', FieldType.skillTable, ['uses Nine stats']),
                ]),
                _group('Pockets', '1 column', [
                  _field('Inventory', FieldType.table, ['6 columns']),
                  _field('Secrets', FieldType.markdown, ['DM only']),
                ]),
              ]),
            ),
          ]),
          Positioned(right: 16, bottom: 16, child: _primary(s, 'Add field', Icons.add)),
        ]),
      );
}

/// Editor screen 2: picking a style for a new field.
class TemplatePicker extends StatelessWidget {
  const TemplatePicker(this.s, {super.key});
  final Skin s;
  @override
  Widget build(BuildContext context) {
    final styles = [for (final t in FieldType.values) if (styleIcon(t) != Icons.extension_outlined) t];
    return Container(
      color: s.bg,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _bar(s, 'Add field', [], lead: Icons.close),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: _input(s, 'Search styles', end: Icons.search, hint: true),
        ),
        gap12,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: LayoutBuilder(
            builder: (_, c) => Wrap(spacing: 8, runSpacing: 8, children: [
              for (final t in styles)
                Container(
                  width: (c.maxWidth - 16) / 3,
                  height: 74,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                      color: s.boxed ? s.panel : null,
                      border: s.boxed ? null : Border.all(color: s.line),
                      borderRadius: BorderRadius.circular(s.radius)),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(styleIcon(t), size: 22, color: s.accent),
                    gap4,
                    Text(styleLabel(_l10n, t),
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        style: ts(s.label, 12, s.ink, w: FontWeight.w700, h: 1.1)),
                  ]),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Editor screen 3: the settings of the hardest style, a user's own table.
class TemplateTableSettings extends StatelessWidget {
  const TemplateTableSettings(this.s, {super.key});
  final Skin s;
  Widget _column(String name, String type, IconData icon) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Icon(Icons.drag_indicator, size: 20, color: s.mute),
          gap4,
          Expanded(flex: 5, child: _input(s, name)),
          gap8,
          Expanded(flex: 5, child: _input(s, type, end: Icons.expand_more)),
          gap8,
          Icon(icon, size: 20, color: s.mute),
        ]),
      );
  Widget _switch(String name, bool on) => Row(children: [
        Expanded(child: Text(name, style: ts(s.body, 15, s.ink, w: FontWeight.w700))),
        Icon(on ? Icons.toggle_on : Icons.toggle_off, size: 40, color: on ? s.accent : s.mute),
      ]);
  @override
  Widget build(BuildContext context) => Container(
        color: s.bg,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _bar(s, 'Inventory', [_primary(s, 'Done', Icons.check)], lead: Icons.close),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _labelled(s, 'Name', _input(s, 'Inventory')),
              _labelled(s, 'Style', _input(s, styleLabel(_l10n, FieldType.table), end: Icons.expand_more)),
              _labelled(s, _l10n.tplVisibility, Row(children: [
                for (final (i, v) in [_l10n.tplVisShared, _l10n.tplVisDm, _l10n.tplVisPrivate].indexed)
                  Expanded(
                    child: Container(
                      height: 38,
                      margin: EdgeInsets.only(right: i < 2 ? 6 : 0),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                          color: i == 0 ? s.ink : null,
                          border: Border.all(color: i == 0 ? s.ink : s.line),
                          borderRadius: BorderRadius.circular(s.radius)),
                      child: Text(v, style: ts(s.label, 13, i == 0 ? s.bg : s.ink, w: FontWeight.w800)),
                    ),
                  ),
              ])),
              _switch(_l10n.tplRequired, false),
              _switch('Rows are fixed by the template', false),
              gap8,
              Text('Columns', style: ts(s.body, 19, s.head, w: FontWeight.w800)),
              gap8,
              _column('Item', 'Text', Icons.delete_outline),
              _column('Qty', 'Number', Icons.delete_outline),
              _column('Weight', 'Text', Icons.delete_outline),
              _column('Equipped', 'Check', Icons.delete_outline),
              _column('Damage', 'Dice', Icons.delete_outline),
              _add(s, 'Add column'),
            ]),
          ),
        ]),
      );
}
