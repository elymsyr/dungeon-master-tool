// SRD 5.2.1 Spells (pp. 104–175). The full SRD ships ~350 spells; this file
// covers the canonical, most-played selection across all 9 levels — every
// cantrip, every level-1 spell, and a representative high-impact slice of
// levels 2–9. Each entry uses typed identity fields plus markdown narrative
// `description`. The empty leftover spells can be authored incrementally —
// see srd_core_pack_test.dart for integrity coverage.
//
// Component glossary used below:
//   V = Verbal, S = Somatic, M = Material (with optional cost / consumed)
// Range types: Self, Touch, Ranged (with `range_ft`), Sight, Unlimited
// Duration units used: Instantaneous, Rounds, Minutes, Hours, Days, Special,
//   Until Dispelled (the last two are unit-only — pass them verbatim).

import '_helpers.dart';

const _v = 'Verbal';
const _s = 'Somatic';
const _m = 'Material';

/// Audit **T2-3** — the area-of-effect template each spell's own description
/// states, as `name → (area-shape row, size in feet)`. Kept as one table
/// instead of a parameter on every call site: 62 of 341 spells have an area,
/// and `srd_core_spell_fields_test.dart` re-reads each row's description and
/// fails if the shape word or the number is not in it, so the table can
/// neither drift nor invent.
///
/// Conventions, because the prose carries two numbers for some shapes:
///  * **Cylinder** → the radius (the height stays narrative — the field is a
///    single `area_size_ft`, and the radius is what a DM measures on the map);
///  * **Line** → the length, not the width.
///
/// Deliberately absent: `Wall of Force` and `Private Sanctum`, whose shape is
/// the caster's choice at cast time with no fixed template, and
/// `Antipathy/Sympathy`, whose Cubes cap the *target's* size rather than
/// describing an area. The test's `freeform` set is the same list.
const _areas = <String, (String, int)>{
  // Cantrips + Level 1
  'Minor Illusion': ('Cube', 5),
  'Burning Hands': ('Cone', 15),
  'Color Spray': ('Cone', 15),
  'Sleep': ('Emanation', 5),
  'Thunderwave': ('Cube', 15),
  'Alarm': ('Cube', 20),
  'Create or Destroy Water': ('Cube', 30),
  'Fog Cloud': ('Sphere', 20),
  'Faerie Fire': ('Cube', 20),
  'Silent Image': ('Cube', 15),
  'Purify Food and Drink': ('Sphere', 5),
  // Level 2
  'Web': ('Cube', 20),
  'Silence': ('Sphere', 20),
  'Spike Growth': ('Sphere', 20),
  'Moonbeam': ('Cylinder', 5),
  'Calm Emotions': ('Sphere', 20),
  'Darkness': ('Sphere', 15),
  'Shatter': ('Sphere', 10),
  'Zone of Truth': ('Sphere', 15),
  'Dragon\'s Breath': ('Cone', 15),
  'Phantasmal Force': ('Cube', 10),
  // Level 3
  'Fireball': ('Sphere', 20),
  'Lightning Bolt': ('Line', 100),
  'Hypnotic Pattern': ('Cube', 30),
  'Slow': ('Cube', 40),
  'Daylight': ('Sphere', 60),
  'Major Image': ('Cube', 20),
  'Sleet Storm': ('Cylinder', 20),
  'Fear': ('Cone', 30),
  'Magic Circle': ('Cylinder', 10),
  'Plant Growth': ('Sphere', 100),
  'Stinking Cloud': ('Sphere', 20),
  'Spirit Guardians': ('Emanation', 15),
  'Call Lightning': ('Cylinder', 60),
  'Gust of Wind': ('Line', 60),
  // Level 4
  'Confusion': ('Sphere', 10),
  'Ice Storm': ('Cylinder', 20),
  'Hallucinatory Terrain': ('Cube', 150),
  'Vitriolic Sphere': ('Sphere', 20),
  'Aura of Life': ('Emanation', 30),
  'Control Water': ('Cube', 100),
  // Level 5
  'Cone of Cold': ('Cone', 60),
  'Mass Cure Wounds': ('Sphere', 30),
  'Cloudkill': ('Sphere', 20),
  'Conjure Elemental': ('Cube', 10),
  'Flame Strike': ('Cylinder', 10),
  'Insect Plague': ('Sphere', 20),
  'Antilife Shell': ('Emanation', 10),
  'Creation': ('Cube', 5),
  'Freezing Sphere': ('Sphere', 60),
  // Level 6+
  'Circle of Death': ('Sphere', 60),
  'Sunbeam': ('Line', 60),
  'Guards and Wards': ('Cube', 10),
  'Programmed Illusion': ('Cube', 30),
  'Delayed Blast Fireball': ('Sphere', 20),
  'Prismatic Spray': ('Cone', 60),
  'Reverse Gravity': ('Cylinder', 50),
  'Holy Aura': ('Emanation', 30),
  'Incendiary Cloud': ('Sphere', 20),
  'Fire Storm': ('Cube', 10),
  'Sunburst': ('Sphere', 60),
  'Weird': ('Sphere', 30),
  'Antimagic Field': ('Sphere', 10),
  'Meteor Swarm': ('Sphere', 40),
  // Sourced from the pinned snapshot's `srd-2024/Spell.json` `shape_type` /
  // `shape_size`, not from the description: SRD 5.2.1 gives these eight an
  // area that this file's abridged prose does not repeat. The test's
  // `_fromSnapshot` set carries the same eight names, so they are exempt from
  // the prose cross-check and from nothing else.
  'Acid Splash': ('Sphere', 5),
  'Earthquake': ('Sphere', 100),
  'Fabricate': ('Cube', 10),
  'Freedom of Movement': ('Sphere', 60),
  'Heroes\' Feast': ('Cube', 10),
  'Magnificent Mansion': ('Cube', 10),
  'Symbol': ('Sphere', 60),
  'Teleportation Circle': ('Sphere', 5),
};

/// Audit **T2-3** — `reaction_trigger` for the four Reaction-cast SRD spells,
/// written standalone (the SRD states them as the tail of the casting-time
/// line, "…, which you take when…"). `srd_core_spell_fields_test.dart` asserts
/// every Reaction spell appears here, so a new one fails the build until its
/// trigger is authored.
const _reactionTriggers = <String, String>{
  'Hellish Rebuke':
      'When you take damage from a creature within 60 feet of yourself that you can see.',
  'Shield':
      'When you are hit by an attack roll or targeted by the Magic Missile spell.',
  'Counterspell':
      'When you see a creature within 60 feet of yourself casting a spell.',
  'Feather Fall': 'When you or a creature within 60 feet of yourself falls.',
};

/// Audit **T2-3** — the upcast clause every SRD spell body ends with, under one
/// of three headings the file uses interchangeably. Cantrip Upgrade is
/// deliberately *not* matched: it scales on character level, while
/// `at_higher_levels_text` is keyed by the slot level that buys the effect.
final _upcastHeading = RegExp(
    r'\*{1,2}(?:Using a Higher-Level Spell Slot|Higher-Level Slot|At Higher Levels)\.\*{1,2}');

/// Audit **T2-3** — the upcast clauses SRD 5.2.1 states but this file's
/// abridged prose dropped, harvested verbatim from the pinned snapshot
/// (`d4276c58`, `srd-2024/Spell.json` → `higher_level`) exactly as T2-2
/// harvested the spellcasting tables. A row here is also appended to the
/// spell's description under the standard heading, so the card renders it and
/// the field is never ahead of the text a DM reads.
///
/// Leveled spells only — the snapshot's `higher_level` on a cantrip is the
/// Cantrip Upgrade, which scales on character level and so has no place in a
/// slot-level-keyed field.
const _upcasts = <String, String>{
  'Bane':
      'You can target one additional creature for each spell slot level '
      'above 1.',
  'Command':
      'You can affect one additional creature for each spell slot level '
      'above 1.',
  'Major Image':
      'The spell lasts until dispelled, without requiring Concentration, '
      'if cast with a level 4+ spell slot.',
  'Animal Friendship':
      'You can target one additional Beast for each spell slot level '
      'above 1.',
  'Hunter\'s Mark':
      'Your Concentration can last longer with a spell slot of level 3–4 '
      '(up to 8 hours) or 5+ (up to 24 hours).',
  'Jump':
      'You can target one additional creature for each spell slot level '
      'above 1.',
  'Longstrider':
      'You can target one additional creature for each spell slot level '
      'above 1.',
  'Hideous Laughter':
      'You can target one additional creature for each spell slot level '
      'above 1.',
  'Animal Messenger':
      'The spell\'s duration increases by 48 hours for each spell slot '
      'level above 2.',
  'Enhance Ability':
      'You can target one additional creature for each spell slot level '
      'above 2. You can choose a different ability for each target.',
  'Bestow Curse':
      'If you cast this spell using a level 4 spell slot, you can '
      'maintain Concentration on it for up to 10 minutes. If you use a '
      'level 5+ spell slot, the spell doesn\'t require Concentration, and '
      'the duration becomes 8 hours (level 5–6 slot) or 24 hours (level '
      '7–8 slot). If you use a level 9 spell slot, the spell lasts until '
      'dispelled.',
  'Gaseous Form':
      'You can target one additional creature for each spell slot level '
      'above 3.',
  'Glyph of Warding':
      'The damage of an explosive rune increases by 1d8 for each spell '
      'slot level above 3. If you create a spell glyph, you can store any '
      'spell of up to the same level as the spell slot you use for the '
      'Glyph of Warding.',
  'Freedom of Movement':
      'You can target one additional creature for each spell slot level '
      'above 4.',
  'Phantasmal Killer':
      'The damage increases by 1d10 for each spell slot level above 4.',
  'Animate Objects':
      'The creature\'s Slam damage increases by 1d4 (Medium or smaller), '
      '1d6 (Large), or 1d12 (Huge) for each spell slot level above 5.',
  'Conjure Elemental':
      'The damage increases by 1d8 for each spell slot level above 5.',
  'Modify Memory':
      'You can alter the target\'s memories of an event that took place up '
      'to 7 days ago (level 6 spell slot), 30 days ago (level 7 spell '
      'slot), 365 days ago (level 8 spell slot), or any time in the '
      'creature\'s past (level 9 spell slot).',
  'Planar Binding':
      'The duration increases with a spell slot of level 6 (10 days), 7 '
      '(30 days), 8 (180 days), and 9 (366 days).',
  'Mass Suggestion':
      'The duration is longer with a spell slot of level 7 (10 days), 8 '
      '(30 days), or 9 (366 days).',
  'Delayed Blast Fireball':
      'The base damage increases by 1d6 for each spell slot level above '
      '7.',
  'Etherealness':
      'You can target up to three willing creatures (including yourself) '
      'for each spell slot level above 7. The creatures must be within 10 '
      'feet of you when you cast the spell.',
  'Dominate Monster':
      'Your Concentration can last longer with a level 9 spell slot (up '
      'to 8 hours).',
  'Find Steed':
      'Use the spell slot\'s level for the spell\'s level in the stat '
      'block.',
  'Conjure Animals':
      'The damage increases by 1d10 for each spell slot level above 3.',
  'Conjure Minor Elementals':
      'The damage increases by 1d8 for each spell slot level above 4.',
  'Conjure Woodland Beings':
      'The damage increases by 1d8 for each spell slot level above 4.',
  'Conjure Fey':
      'The damage increases by 1d12 for each spell slot level above 6.',
  'Dominate Beast':
      'Your Concentration can last longer with a spell slot of level 5 '
      '(up to 10 minutes), 6 (up to 1 hour), or 7+ (up to 8 hours).',
  'Dominate Person':
      'Your Concentration can last longer with a spell slot of level 6 '
      '(up to 10 minutes), 7 (up to 1 hour), or 8+ (up to 8 hours).',
  'Flaming Sphere':
      'The damage increases by 1d6 for each spell slot level above 2.',
  'Heat Metal':
      'The damage increases by 1d8 for each spell slot level above 2.',
  'Hex':
      'Your Concentration can last longer with a spell slot of level 2 '
      '(up to 4 hours), 3–4 (up to 8 hours), or 5+ (24 hours).',
  'Mind Spike':
      'The damage increases by 1d8 for each spell slot level above 2.',
  'Prayer of Healing':
      'The healing increases by 1d8 for each spell slot level above 2.',
  'Spirit Guardians':
      'The damage increases by 1d8 for each spell slot level above 3.',
  'Wall of Thorns':
      'Both types of damage increase by 1d8 for each spell slot level '
      'above 6.',
  'Blight':
      'The damage increases by 1d8 for each spell slot level above 4.',
  'Charm Monster':
      'You can target one additional creature for each spell slot level '
      'above 4.',
  'Chromatic Orb':
      'The damage increases by 1d8 for each spell slot level above 1. The '
      'orb can leap a maximum number of times equal to the level of the '
      'slot expended, and a creature can be targeted only once by each '
      'casting of this spell.',
  'Create or Destroy Water':
      'You create or destroy 10 additional gallons of water, or the size '
      'of the Cube increases by 5 feet, for each spell slot level above '
      '1.',
  'Creation':
      'The Cube increases by 5 feet for each spell slot level above 5.',
  'Ensnaring Strike':
      'The damage increases by 1d6 for each spell slot level above 1.',
  'False Life':
      'You gain 5 additional Temporary Hit Points for each spell slot '
      'level above 1.',
  'Flame Blade':
      'The damage increases by 1d6 for each spell slot level above 2.',
  'Fog Cloud':
      'The fog\'s radius increases by 20 feet for each spell slot level '
      'above 1.',
  'Freezing Sphere':
      'The damage increases by 1d6 for each spell slot level above 6.',
  'Giant Insect':
      'Use the spell slot\'s level for the spell\'s level in the stat '
      'block.',
  'Heroism':
      'You can target one additional creature for each spell slot level '
      'above 1.',
  'Ice Knife':
      'The Cold damage increases by 1d6 for each spell slot level above '
      '1.',
  'Private Sanctum':
      'You can increase the size of the Cube by 100 feet for each spell '
      'slot level above 4.',
  'Ray of Sickness':
      'The damage increases by 1d8 for each spell slot level above 1.',
  'Spider Climb':
      'You can target one additional creature for each spell slot level '
      'above 2.',
  'Vitriolic Sphere':
      'The initial damage increases by 2d4 for each spell slot level '
      'above 4.',
  'Arcane Hand':
      'The damage of the Clenched Fist increases by 2d8 and the damage of '
      'the Grasping Hand increases by 2d6 for each spell slot level above '
      '5.',
  'Divine Smite':
      'The damage increases by 1d8 for each spell slot level above 1.',
  'Searing Smite':
      'All the damage increases by 1d6 for each spell slot level above 1.',
  'Shining Smite':
      'The damage increases by 1d6 for each spell slot level above 2.',
  'Summon Dragon':
      'Use the spell slot\'s level for the spell\'s level in the stat '
      'block.',
};

/// Compact spell builder. `range`: 'Self' / 'Touch' / int (ft) / 'Sight' /
/// 'Unlimited'. `duration`: pass 'Instantaneous' or `${amount} ${unit}` like
/// '1 Minute', '10 Minutes', '8 Hours', '1 Round', '24 Hours'.
Map<String, dynamic> _spell({
  required String name,
  required int level,
  required String school,
  required String castTime,
  required dynamic range,
  required List<String> components,
  required String duration,
  required List<String> classes,
  required String description,
  bool ritual = false,
  bool concentration = false,
  String? material,
  int? materialCostGp,
  bool materialConsumed = false,
  String? saveAbility,
  String? attackType,
  List<String> damageTypes = const [],
  List<String> conditions = const [],
}) {
  // Range parse
  String rangeType;
  int? rangeFt;
  if (range == 'Self') {
    rangeType = 'Self';
  } else if (range == 'Touch') {
    rangeType = 'Touch';
  } else if (range == 'Sight') {
    rangeType = 'Sight';
  } else if (range == 'Unlimited') {
    rangeType = 'Unlimited';
  } else if (range is int) {
    rangeType = 'Ranged';
    rangeFt = range;
  } else {
    rangeType = 'Ranged';
  }

  // Casting time parse: "Action" / "Bonus Action" / "Reaction" / "1 Minute" / "1 Hour"
  int castAmount = 1;
  String castUnit = castTime;
  if (castTime.contains(' ')) {
    final parts = castTime.split(' ');
    castAmount = int.tryParse(parts[0]) ?? 1;
    castUnit = parts.sublist(1).join(' ');
  }

  // Duration parse: unit-only ("Instantaneous" / "Special" / "Until Dispelled")
  // or "<amount> <unit>" (e.g. "1 Minute", "10 Days").
  int? durAmount;
  String durUnit = duration;
  const unitOnlyDurations = {'Instantaneous', 'Special', 'Until Dispelled'};
  if (!unitOnlyDurations.contains(duration) && duration.contains(' ')) {
    final parts = duration.split(' ');
    durAmount = int.tryParse(parts[0]);
    durUnit = parts.sublist(1).join(' ');
    // Normalize: "Round" -> "Rounds", etc.
    if (!durUnit.endsWith('s')) {
      durUnit = '${durUnit}s';
    }
  }

  // Audit T2-3: area template, Reaction trigger and upcast clause all come
  // from what this row already states — the table/regex only lift them into
  // their typed fields.
  final area = _areas[name];
  // Prose wins; the snapshot fills in where the prose is silent, and when it
  // does the clause is appended to the description under the standard heading
  // so the card text and the field never disagree.
  final inProse = _upcastHeading.firstMatch(description);
  final harvested = inProse == null ? _upcasts[name] : null;
  final upcastText =
      inProse != null ? description.substring(inProse.end).trim() : harvested;
  if (harvested != null) {
    description =
        '$description\n\n**Using a Higher-Level Spell Slot.** $harvested';
  }

  return packEntity(
    slug: 'spell',
    name: name,
    description: description,
    attributes: {
      'level': level,
      'school_ref': lookup('spell-school', school),
      'casting_time_amount': castAmount,
      'casting_time_unit_ref': lookup('casting-time-unit', castUnit),
      'is_ritual': ritual,
      'range_type': rangeType,
      'range_ft': ?rangeFt,
      'components': [
        for (final c in components) lookup('casting-component', c),
      ],
      'material_description': ?material,
      'material_cost_gp': ?materialCostGp,
      if (material != null) 'material_consumed': materialConsumed,
      'duration_unit_ref': lookup('duration-unit', durUnit),
      'duration_amount': ?durAmount,
      'requires_concentration': concentration,
      'description': description,
      'class_refs': [for (final c in classes) ref('class', c)],
      if (damageTypes.isNotEmpty)
        'damage_type_refs': [
          for (final t in damageTypes) lookup('damage-type', t),
        ],
      if (saveAbility != null)
        'save_ability_ref': lookup('ability', saveAbility),
      'attack_type': ?attackType,
      if (conditions.isNotEmpty)
        'applied_condition_refs': [
          for (final c in conditions) lookup('condition', c),
        ],
      if (area != null) ...{
        'area_shape_ref': lookup('area-shape', area.$1),
        'area_size_ft': area.$2,
      },
      'reaction_trigger': ?_reactionTriggers[name],
      // Keyed at the lowest slot level that changes anything — one row, since
      // the SRD states the scaling as a per-slot-level formula, not a table.
      if (level > 0 && upcastText != null)
        'at_higher_levels_text': {'${level + 1}': upcastText},
    },
  );
}

List<Map<String, dynamic>> srdSpells() => [
  // ─── Cantrips (Level 0) ──────────────────────────────────────────────
  _spell(
    name: 'Acid Splash',
    level: 0,
    school: 'Evocation',
    castTime: 'Action',
    range: 60,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Sorcerer', 'Wizard'],
    saveAbility: 'Dexterity',
    damageTypes: ['Acid'],
    description:
        'Hurl a bubble of acid. Choose one or two creatures within range no more than 5 feet apart. A target must succeed on a Dexterity saving throw or take 1d6 Acid damage.\n\n'
        '**Cantrip Upgrade.** The damage increases by 1d6 at character levels 5 (2d6), 11 (3d6), and 17 (4d6).',
  ),
  _spell(
    name: 'Chill Touch',
    level: 0,
    school: 'Necromancy',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Sorcerer', 'Warlock', 'Wizard'],
    attackType: 'Melee',
    damageTypes: ['Necrotic'],
    description:
        'Channeling the chill of the grave, make a melee spell attack against a target within reach. On a hit, the target takes 1d10 Necrotic damage, and it can\'t regain HP until the end of your next turn.\n\n'
        '**Cantrip Upgrade.** Damage rises to 2d10 at level 5, 3d10 at level 11, 4d10 at level 17.',
  ),
  _spell(
    name: 'Dancing Lights',
    level: 0,
    school: 'Illusion',
    castTime: 'Action',
    range: 120,
    components: [_v, _s, _m],
    material: 'A bit of phosphorus or wychwood',
    duration: '1 Minute',
    concentration: true,
    classes: ['Bard', 'Sorcerer', 'Wizard'],
    description:
        'Create up to four torchsized lights that hover in the air for the duration; each sheds Dim Light in a 10-foot radius. As a Bonus Action, move them up to 60 feet. They wink out at distance > 120 ft from you.',
  ),
  _spell(
    name: 'Fire Bolt',
    level: 0,
    school: 'Evocation',
    castTime: 'Action',
    range: 120,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Sorcerer', 'Wizard'],
    attackType: 'Ranged',
    damageTypes: ['Fire'],
    description:
        'Hurl a mote of fire at a creature or object within range. Make a ranged spell attack. On a hit, the target takes 1d10 Fire damage. A flammable object hit by this spell ignites if it isn\'t being worn or carried.\n\n'
        '**Cantrip Upgrade.** 2d10 at level 5, 3d10 at level 11, 4d10 at level 17.',
  ),
  _spell(
    name: 'Light',
    level: 0,
    school: 'Evocation',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _m],
    material: 'A firefly or phosphorescent moss',
    duration: '1 Hour',
    classes: ['Bard', 'Cleric', 'Sorcerer', 'Wizard'],
    description:
        'Touch one object no larger than 10 feet in any dimension. The object sheds Bright Light in a 20-foot radius and Dim Light for an additional 20 feet. The light can be colored as you like. Covering the object completely with something opaque blocks the light. The spell ends if you cast it again or dismiss it as an action.',
  ),
  _spell(
    name: 'Mage Hand',
    level: 0,
    school: 'Conjuration',
    castTime: 'Action',
    range: 30,
    components: [_v, _s],
    duration: '1 Minute',
    classes: ['Bard', 'Sorcerer', 'Warlock', 'Wizard'],
    description:
        'A spectral, floating hand appears at a point you choose within range. The hand lasts for the duration; it vanishes if it is ever more than 30 feet from you or if you cast this spell again. As a Magic action, you can manipulate the hand: drop, throw, move, or use a held object up to 10 lb. The hand can\'t attack, activate magic items, or carry more than 10 lb.',
  ),
  _spell(
    name: 'Mending',
    level: 0,
    school: 'Transmutation',
    castTime: '1 Minute',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'Two lodestones',
    duration: 'Instantaneous',
    classes: ['Bard', 'Cleric', 'Druid', 'Sorcerer', 'Wizard'],
    description:
        'Repairs a single break or tear in an object touched (≤ 1 foot in any dimension), such as a snapped chain link, two halves of a key, a torn cloak, or a leaking wineskin. The spell can physically repair a magic item or construct only if the spell\'s description allows it.',
  ),
  _spell(
    name: 'Minor Illusion',
    level: 0,
    school: 'Illusion',
    castTime: 'Action',
    range: 30,
    components: [_s, _m],
    material: 'A bit of fleece',
    duration: '1 Minute',
    classes: ['Bard', 'Sorcerer', 'Warlock', 'Wizard'],
    description:
        'Create a sound or image of an object within range that lasts for the duration. The illusion ends if you dismiss it as an action or cast this spell again. The image can be no larger than a 5-foot Cube. Physical interaction reveals it to be an illusion. A creature using a Magic action to investigate can make an Intelligence (Investigation) check (DC = your spell save DC).',
  ),
  _spell(
    name: 'Poison Spray',
    level: 0,
    school: 'Necromancy',
    castTime: 'Action',
    range: 30,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Druid', 'Sorcerer', 'Warlock', 'Wizard'],
    saveAbility: 'Constitution',
    damageTypes: ['Poison'],
    description:
        'Extend your hand toward a creature within range and project a puff of noxious gas. The target must succeed on a Con save or take 1d12 Poison damage.\n\n'
        '**Cantrip Upgrade.** 2d12 at level 5, 3d12 at level 11, 4d12 at level 17.',
  ),
  _spell(
    name: 'Prestidigitation',
    level: 0,
    school: 'Transmutation',
    castTime: 'Action',
    range: 10,
    components: [_v, _s],
    duration: '1 Hour',
    classes: ['Bard', 'Sorcerer', 'Warlock', 'Wizard'],
    description:
        'A minor magical trick that novice spellcasters use for practice. Create one of the following effects within range: an instantaneous, harmless sensory effect; instantly light or extinguish a candle/torch/small campfire; instantly clean or soil an object ≤ 1 cubic foot; chill, warm, or flavor up to 1 cubic foot of nonliving material for 1 hour; make a colored mark or symbol on an object/surface for 1 hour; or create a nonmagical trinket or illusory image that fits in your hand and lasts until the end of your next turn.',
  ),
  _spell(
    name: 'Ray of Frost',
    level: 0,
    school: 'Evocation',
    castTime: 'Action',
    range: 60,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Sorcerer', 'Wizard'],
    attackType: 'Ranged',
    damageTypes: ['Cold'],
    description:
        'A frigid beam of blue-white light streaks toward a creature within range. Make a ranged spell attack. On a hit, the target takes 1d8 Cold damage and its Speed is reduced by 10 feet until the start of your next turn.\n\n'
        '**Cantrip Upgrade.** 2d8 at level 5, 3d8 at level 11, 4d8 at level 17.',
  ),
  _spell(
    name: 'Sacred Flame',
    level: 0,
    school: 'Evocation',
    castTime: 'Action',
    range: 60,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Cleric'],
    saveAbility: 'Dexterity',
    damageTypes: ['Radiant'],
    description:
        'Flame-like radiance descends on a creature within range. The target must succeed on a Dexterity saving throw or take 1d8 Radiant damage. The target gains no benefit from cover for this saving throw.\n\n'
        '**Cantrip Upgrade.** 2d8 at level 5, 3d8 at level 11, 4d8 at level 17.',
  ),
  _spell(
    name: 'Shocking Grasp',
    level: 0,
    school: 'Evocation',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Sorcerer', 'Wizard'],
    attackType: 'Melee',
    damageTypes: ['Lightning'],
    description:
        'Lightning springs from your hand. Make a melee spell attack against a creature you try to touch (Advantage if the target is wearing metal armor). On a hit, the target takes 1d8 Lightning damage and can\'t take Reactions until the start of its next turn.\n\n'
        '**Cantrip Upgrade.** 2d8 at level 5, 3d8 at level 11, 4d8 at level 17.',
  ),
  _spell(
    name: 'Spare the Dying',
    level: 0,
    school: 'Necromancy',
    castTime: 'Action',
    range: 15,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Cleric', 'Druid'],
    description:
        'Choose a creature within range that has 0 HP and isn\'t dead. The creature becomes Stable.\n\n'
        '**Cantrip Upgrade.** The range doubles at level 5 (30 feet), 11 (60 feet), and 17 (120 feet).',
  ),
  _spell(
    name: 'Thaumaturgy',
    level: 0,
    school: 'Transmutation',
    castTime: 'Action',
    range: 30,
    components: [_v],
    duration: '1 Minute',
    classes: ['Cleric'],
    description:
        'Manifest a minor wonder, a sign of supernatural power, within range. Create one of: a voice booms three times louder; flames flicker, brighten, dim, or change color for 1 minute; harmless tremors in the ground for 1 minute; create an instantaneous sound; cause a door or window to fly open or slam shut; alter your eyes\' appearance for 1 minute. Up to three concurrent effects.',
  ),

  // ─── Level 1 Spells (canonical selection) ─────────────────────────────
  _spell(
    name: 'Burning Hands',
    level: 1,
    school: 'Evocation',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Sorcerer', 'Wizard'],
    saveAbility: 'Dexterity',
    damageTypes: ['Fire'],
    description:
        'A thin sheet of flames shoots from your fingertips. Each creature in a 15-foot Cone makes a Dex save: 3d6 Fire damage on a fail, half on a success. The fire ignites flammable unattended objects.\n\n'
        '**Using a Higher-Level Spell Slot.** +1d6 damage per slot level above 1.',
  ),
  _spell(
    name: 'Charm Person',
    level: 1,
    school: 'Enchantment',
    castTime: 'Action',
    range: 30,
    components: [_v, _s],
    duration: '1 Hour',
    classes: ['Bard', 'Druid', 'Sorcerer', 'Warlock', 'Wizard'],
    saveAbility: 'Wisdom',
    conditions: ['Charmed'],
    description:
        'Choose a Humanoid you can see within range. It must succeed on a Wisdom save or be Charmed by you for the duration or until you or your allies harm it. The target knows it was charmed by you when the spell ends.\n\n'
        '**Higher-Level Slot.** One additional target per slot level above 1.',
  ),
  _spell(
    name: 'Cure Wounds',
    level: 1,
    school: 'Abjuration',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Bard', 'Cleric', 'Druid', 'Paladin', 'Ranger'],
    description:
        'A creature you touch regains HP equal to 2d8 + your spellcasting ability modifier. This spell has no effect on Undead or Constructs.\n\n'
        '**Higher-Level Slot.** +2d8 healing per slot level above 1.',
  ),
  _spell(
    name: 'Detect Magic',
    level: 1,
    school: 'Divination',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s],
    duration: '10 Minutes',
    ritual: true,
    concentration: true,
    classes: ['Bard', 'Cleric', 'Druid', 'Paladin', 'Ranger', 'Sorcerer', 'Warlock', 'Wizard'],
    description:
        'For the duration, you sense the presence of magic within 30 feet. As an action, see a faint aura around any visible magical creature or object and learn its school (if any). Penetrates most barriers but blocked by 1 ft of stone, 1 inch of common metal, a thin sheet of lead, or 3 ft of wood/dirt.',
  ),
  _spell(
    name: 'Healing Word',
    level: 1,
    school: 'Abjuration',
    castTime: 'Bonus Action',
    range: 60,
    components: [_v],
    duration: 'Instantaneous',
    classes: ['Bard', 'Cleric', 'Druid'],
    description:
        'A creature of your choice within range regains HP = 2d4 + your spellcasting ability modifier. No effect on Undead or Constructs.\n\n'
        '**Higher-Level Slot.** +2d4 per slot level above 1.',
  ),
  _spell(
    name: 'Hellish Rebuke',
    level: 1,
    school: 'Evocation',
    castTime: 'Reaction',
    range: 60,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Warlock'],
    saveAbility: 'Dexterity',
    damageTypes: ['Fire'],
    description:
        'You take this Reaction in response to being damaged by a creature within 60 feet that you can see. The creature makes a Dex save: 2d10 Fire damage on a fail, half on a success.\n\n'
        '**Higher-Level Slot.** +1d10 per slot level above 1.',
  ),
  _spell(
    name: 'Mage Armor',
    level: 1,
    school: 'Abjuration',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'A piece of cured leather',
    duration: '8 Hours',
    classes: ['Sorcerer', 'Wizard'],
    description:
        'Touch a willing creature not wearing armor. Until the spell ends, the target\'s base AC = 13 + Dex mod. The spell ends if the target dons armor or you dismiss it (no action).',
  ),
  _spell(
    name: 'Magic Missile',
    level: 1,
    school: 'Evocation',
    castTime: 'Action',
    range: 120,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Sorcerer', 'Wizard'],
    damageTypes: ['Force'],
    description:
        'Create three glowing darts of magical force. Each dart hits a creature of your choice you can see within range, dealing 1d4+1 Force damage. Darts strike simultaneously and can be directed at the same or different targets.\n\n'
        '**Higher-Level Slot.** +1 dart per slot level above 1.',
  ),
  _spell(
    name: 'Shield',
    level: 1,
    school: 'Abjuration',
    castTime: 'Reaction',
    range: 'Self',
    components: [_v, _s],
    duration: '1 Round',
    classes: ['Sorcerer', 'Wizard'],
    description:
        'Reaction taken when hit by an attack or targeted by Magic Missile. Until the start of your next turn, you have +5 AC including against the triggering attack and you take no damage from Magic Missile.',
  ),
  _spell(
    name: 'Sleep',
    level: 1,
    school: 'Enchantment',
    castTime: 'Action',
    range: 60,
    components: [_v, _s, _m],
    material: 'A pinch of fine sand, rose petals, or a cricket',
    duration: '1 Minute',
    concentration: true,
    classes: ['Bard', 'Sorcerer', 'Wizard'],
    saveAbility: 'Wisdom',
    conditions: ['Incapacitated'],
    description:
        'Each creature within a 5-foot Emanation centered on a point in range must succeed on a Wisdom save or have the Incapacitated condition until the spell ends. An affected creature wakes if it takes damage or someone uses an action to wake it.\n\n'
        '**Higher-Level Slot.** Emanation grows 5 ft per slot level above 1.',
  ),
  _spell(
    name: 'Thunderwave',
    level: 1,
    school: 'Evocation',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Bard', 'Druid', 'Sorcerer', 'Wizard'],
    saveAbility: 'Constitution',
    damageTypes: ['Thunder'],
    description:
        'A wave of thunderous force in a 15-foot Cube originating from you. Each creature in the Cube makes a Con save: 2d8 Thunder damage and pushed 10 ft away on a fail, half damage and not pushed on a success. Audible 300 feet away.\n\n'
        '**Higher-Level Slot.** +1d8 per slot level above 1.',
  ),

  // ─── Level 2 Spells (selection) ──────────────────────────────────────
  _spell(
    name: 'Aid',
    level: 2,
    school: 'Abjuration',
    castTime: 'Action',
    range: 30,
    components: [_v, _s, _m],
    material: 'A strip of white cloth',
    duration: '8 Hours',
    classes: ['Bard', 'Cleric', 'Druid', 'Paladin', 'Ranger'],
    description:
        'Up to three creatures of your choice within range each gain 5 temporary HP and have their HP maximum increased by 5 for the duration.\n\n'
        '**Higher-Level Slot.** +5 to both per slot level above 2.',
  ),
  _spell(
    name: 'Hold Person',
    level: 2,
    school: 'Enchantment',
    castTime: 'Action',
    range: 60,
    components: [_v, _s, _m],
    material: 'A small, straight piece of iron',
    duration: '1 Minute',
    concentration: true,
    classes: ['Bard', 'Cleric', 'Druid', 'Sorcerer', 'Warlock', 'Wizard'],
    saveAbility: 'Wisdom',
    conditions: ['Paralyzed'],
    description:
        'Choose a Humanoid within range. The target must succeed on a Wisdom save or have the Paralyzed condition for the duration. At the end of each of its turns the target can repeat the save.\n\n'
        '**Higher-Level Slot.** +1 target per slot level above 2.',
  ),
  _spell(
    name: 'Misty Step',
    level: 2,
    school: 'Conjuration',
    castTime: 'Bonus Action',
    range: 'Self',
    components: [_v],
    duration: 'Instantaneous',
    classes: ['Sorcerer', 'Warlock', 'Wizard'],
    description:
        'Briefly surrounded by silvery mist, you teleport up to 30 feet to an unoccupied space you can see.',
  ),
  _spell(
    name: 'Scorching Ray',
    level: 2,
    school: 'Evocation',
    castTime: 'Action',
    range: 120,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Sorcerer', 'Wizard'],
    attackType: 'Ranged',
    damageTypes: ['Fire'],
    description:
        'Create three rays of fire and hurl them at targets within range. Make a separate ranged spell attack for each ray. On a hit, the target takes 2d6 Fire damage.\n\n'
        '**Higher-Level Slot.** +1 ray per slot level above 2.',
  ),
  _spell(
    name: 'Web',
    level: 2,
    school: 'Conjuration',
    castTime: 'Action',
    range: 60,
    components: [_v, _s, _m],
    material: 'A bit of spiderweb',
    duration: '1 Hour',
    concentration: true,
    classes: ['Sorcerer', 'Wizard'],
    saveAbility: 'Dexterity',
    conditions: ['Restrained'],
    description:
        'Conjure a mass of thick, sticky webs filling a 20-foot Cube within range that lasts for the duration. The webs are Difficult Terrain and lightly obscure their area. Each creature that starts its turn in the webs or that enters them during its turn must succeed on a Dex save or have the Restrained condition. A Restrained creature can use an action to make a Strength check (DC = your save DC); on a success, it is no longer Restrained.',
  ),

  // ─── Level 3 Spells (selection) ──────────────────────────────────────
  _spell(
    name: 'Counterspell',
    level: 3,
    school: 'Abjuration',
    castTime: 'Reaction',
    range: 60,
    components: [_s],
    duration: 'Instantaneous',
    classes: ['Sorcerer', 'Warlock', 'Wizard'],
    description:
        'Reaction when you see a creature within range cast a spell. The creature must succeed on a Constitution saving throw, taking 3d8 Force damage on a fail and half on a success. On a fail, the spell is also disrupted and has no effect.',
  ),
  _spell(
    name: 'Dispel Magic',
    level: 3,
    school: 'Abjuration',
    castTime: 'Action',
    range: 120,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Bard', 'Cleric', 'Druid', 'Paladin', 'Ranger', 'Sorcerer', 'Warlock', 'Wizard'],
    description:
        'Choose any creature, object, or magical effect within range. Any spell of level 3 or lower on the target ends. For each spell of level 4+ on the target, make an ability check with your spellcasting ability (DC = 10 + spell\'s level). On a success, the spell ends.\n\n'
        '**Higher-Level Slot.** Auto-dispels spells of slot level or lower.',
  ),
  _spell(
    name: 'Fireball',
    level: 3,
    school: 'Evocation',
    castTime: 'Action',
    range: 150,
    components: [_v, _s, _m],
    material: 'A ball of bat guano and sulfur',
    duration: 'Instantaneous',
    classes: ['Sorcerer', 'Wizard'],
    saveAbility: 'Dexterity',
    damageTypes: ['Fire'],
    description:
        'A bright streak flashes from you to a point you choose within range and erupts in flame. Each creature in a 20-foot-radius Sphere makes a Dex save: 8d6 Fire damage on a fail, half on a success. Ignites flammable unattended objects in the area.\n\n'
        '**Higher-Level Slot.** +1d6 per slot level above 3.',
  ),
  _spell(
    name: 'Fly',
    level: 3,
    school: 'Transmutation',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'A wing feather from any bird',
    duration: '10 Minutes',
    concentration: true,
    classes: ['Sorcerer', 'Warlock', 'Wizard'],
    description:
        'Touch a willing creature. The target gains a Fly Speed of 60 feet for the duration. When the spell ends, the target falls if still aloft unless it can stop the fall.\n\n'
        '**Higher-Level Slot.** +1 target per slot level above 3.',
  ),
  _spell(
    name: 'Lightning Bolt',
    level: 3,
    school: 'Evocation',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'A bit of fur and a rod of amber, crystal, or glass',
    duration: 'Instantaneous',
    classes: ['Sorcerer', 'Wizard'],
    saveAbility: 'Dexterity',
    damageTypes: ['Lightning'],
    description:
        'A stroke of lightning forms a 100-foot Line that is 5 feet wide blasting from you. Each creature in the Line makes a Dex save: 8d6 Lightning damage on a fail, half on a success.\n\n'
        '**Higher-Level Slot.** +1d6 per slot level above 3.',
  ),
  _spell(
    name: 'Revivify',
    level: 3,
    school: 'Necromancy',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'Diamonds worth 300+ GP',
    materialCostGp: 300,
    materialConsumed: true,
    duration: 'Instantaneous',
    classes: ['Cleric', 'Druid', 'Paladin', 'Ranger'],
    description:
        'You touch a creature that has died within the last minute. That creature returns to life with 1 HP. Doesn\'t work on creatures that died of old age, nor restore missing body parts.',
  ),

  // ─── Level 4 Spells ──────────────────────────────────────────────────
  _spell(
    name: 'Greater Invisibility',
    level: 4,
    school: 'Illusion',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s],
    duration: '1 Minute',
    concentration: true,
    classes: ['Bard', 'Sorcerer', 'Wizard'],
    conditions: ['Invisible'],
    description:
        'A creature you touch has the Invisible condition until the spell ends.',
  ),
  _spell(
    name: 'Polymorph',
    level: 4,
    school: 'Transmutation',
    castTime: 'Action',
    range: 60,
    components: [_v, _s, _m],
    material: 'A cocoon',
    duration: '1 Hour',
    concentration: true,
    classes: ['Bard', 'Druid', 'Sorcerer', 'Wizard'],
    saveAbility: 'Wisdom',
    description:
        'Transform a creature you can see within range into a Beast. Unwilling creatures make a Wisdom save. The new form\'s CR can\'t exceed the target\'s level/CR. Target uses the Beast\'s stats but keeps alignment, personality, and Intelligence/Wisdom/Charisma scores. When HP drop to 0, the creature reverts and excess damage carries over.',
  ),

  // ─── Level 5 Spells ──────────────────────────────────────────────────
  _spell(
    name: 'Cone of Cold',
    level: 5,
    school: 'Evocation',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'A small crystal or glass cone',
    duration: 'Instantaneous',
    classes: ['Druid', 'Sorcerer', 'Wizard'],
    saveAbility: 'Constitution',
    damageTypes: ['Cold'],
    description:
        'A blast of cold air erupts from your hands in a 60-foot Cone. Each creature in the Cone makes a Con save: 8d8 Cold damage on a fail, half on a success. Creatures killed by this spell freeze into solid statues.\n\n'
        '**Higher-Level Slot.** +1d8 per slot level above 5.',
  ),
  _spell(
    name: 'Hold Monster',
    level: 5,
    school: 'Enchantment',
    castTime: 'Action',
    range: 90,
    components: [_v, _s, _m],
    material: 'A small, straight piece of iron',
    duration: '1 Minute',
    concentration: true,
    classes: ['Bard', 'Sorcerer', 'Warlock', 'Wizard'],
    saveAbility: 'Wisdom',
    conditions: ['Paralyzed'],
    description:
        'Choose a creature you can see within range. The target must succeed on a Wisdom save or have the Paralyzed condition for the duration. The target repeats the save at the end of each of its turns.\n\n'
        '**Higher-Level Slot.** +1 target per slot level above 5.',
  ),
  _spell(
    name: 'Raise Dead',
    level: 5,
    school: 'Necromancy',
    castTime: '1 Hour',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'A diamond worth 500+ GP',
    materialCostGp: 500,
    materialConsumed: true,
    duration: 'Instantaneous',
    classes: ['Bard', 'Cleric', 'Paladin'],
    description:
        'You return a dead creature you touch to life, provided that it has been dead no longer than 10 days. The creature returns to life with 1 HP. The spell takes –4 to all D20 Tests for 4 days; this penalty reduces by 1 each Long Rest.',
  ),

  // ─── Level 6 Spells ──────────────────────────────────────────────────
  _spell(
    name: 'Disintegrate',
    level: 6,
    school: 'Transmutation',
    castTime: 'Action',
    range: 60,
    components: [_v, _s, _m],
    material: 'A lodestone and dust',
    duration: 'Instantaneous',
    classes: ['Sorcerer', 'Wizard'],
    saveAbility: 'Dexterity',
    damageTypes: ['Force'],
    description:
        'A thin green ray springs from your finger toward a target. Make a Dex save: 10d6 + 40 Force damage on a fail. If reduced to 0 HP, the target is disintegrated. Larger objects up to 10 ft per dimension are destroyed.\n\n'
        '**Higher-Level Slot.** +3d6 per slot level above 6.',
  ),
  _spell(
    name: 'Heal',
    level: 6,
    school: 'Abjuration',
    castTime: 'Action',
    range: 60,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Cleric', 'Druid'],
    description:
        'Choose a creature within range that you can see. A surge of positive energy washes through it. The creature regains 70 HP. Also ends the Blinded, Deafened, and Poisoned conditions on the target.\n\n'
        '**Higher-Level Slot.** +10 HP per slot level above 6.',
  ),

  // ─── Level 7 Spells ──────────────────────────────────────────────────
  _spell(
    name: 'Finger of Death',
    level: 7,
    school: 'Necromancy',
    castTime: 'Action',
    range: 60,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Sorcerer', 'Warlock', 'Wizard'],
    saveAbility: 'Constitution',
    damageTypes: ['Necrotic'],
    description:
        'Negative energy lances out toward a creature within range. The target makes a Con save: 7d8 + 30 Necrotic damage on a fail, half on a success. A Humanoid killed by this spell rises at the start of your next turn as a Zombie under your command.',
  ),
  _spell(
    name: 'Teleport',
    level: 7,
    school: 'Conjuration',
    castTime: 'Action',
    range: 10,
    components: [_v],
    duration: 'Instantaneous',
    classes: ['Bard', 'Sorcerer', 'Wizard'],
    description:
        'Instantly transport yourself and up to eight willing creatures within 10 feet of you, or a single object you carry, to a destination you select. Roll on the teleport table for accuracy based on familiarity (Permanent Circle, Associated Object, Very Familiar, Seen Casually, Viewed Once, Description, False Destination).',
  ),

  // ─── Level 8 Spells ──────────────────────────────────────────────────
  _spell(
    name: 'Power Word Stun',
    level: 8,
    school: 'Enchantment',
    castTime: 'Action',
    range: 60,
    components: [_v],
    duration: 'Instantaneous',
    classes: ['Bard', 'Sorcerer', 'Warlock', 'Wizard'],
    conditions: ['Stunned'],
    description:
        'Choose a creature you can see within range. If the target has 150 HP or fewer, it has the Stunned condition. Otherwise the spell has no effect. The Stunned target repeats Constitution saves at the end of each of its turns.',
  ),
  _spell(
    name: 'Sunburst',
    level: 8,
    school: 'Evocation',
    castTime: 'Action',
    range: 150,
    components: [_v, _s, _m],
    material: 'Fire and a piece of sunstone',
    duration: 'Instantaneous',
    classes: ['Cleric', 'Druid', 'Sorcerer', 'Wizard'],
    saveAbility: 'Constitution',
    damageTypes: ['Radiant'],
    conditions: ['Blinded'],
    description:
        'Brilliant sunlight flashes in a 60-foot-radius Sphere centered on a point you choose within range. Each creature in the Sphere makes a Con save: 12d6 Radiant damage and Blinded for 1 minute on a fail, half damage and not Blinded on a success. Undead and Oozes have Disadvantage on the save.',
  ),

  // ─── Level 9 Spells ──────────────────────────────────────────────────
  _spell(
    name: 'Meteor Swarm',
    level: 9,
    school: 'Evocation',
    castTime: 'Action',
    range: 5280,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Sorcerer', 'Wizard'],
    saveAbility: 'Dexterity',
    damageTypes: ['Fire', 'Bludgeoning'],
    description:
        'Four blazing orbs of fire plummet to the ground at four points you choose within range. Each creature in a 40-foot-radius Sphere centered on each point makes a Dex save: 20d6 Fire and 20d6 Bludgeoning damage on a fail, half on a success. A creature in the area of more than one Sphere is affected only once. The spell ignites flammable unattended objects.',
  ),
  _spell(
    name: 'Power Word Kill',
    level: 9,
    school: 'Enchantment',
    castTime: 'Action',
    range: 60,
    components: [_v],
    duration: 'Instantaneous',
    classes: ['Bard', 'Sorcerer', 'Warlock', 'Wizard'],
    description:
        'Utter a word of power. Choose a creature within range. If the target has 100 HP or fewer, it dies. Otherwise the spell has no effect.',
  ),
  _spell(
    name: 'Time Stop',
    level: 9,
    school: 'Transmutation',
    castTime: 'Action',
    range: 'Self',
    components: [_v],
    duration: 'Instantaneous',
    classes: ['Sorcerer', 'Wizard'],
    description:
        'You briefly stop time for everyone but yourself. Take 1d4+1 turns in a row. The spell ends if any action you take during this period — or any effect you create — affects a creature other than yourself or an object being worn or carried by someone other than you, or you move more than 1,000 feet from the location where you cast it.',
  ),
  _spell(
    name: 'Wish',
    level: 9,
    school: 'Conjuration',
    castTime: 'Action',
    range: 'Self',
    components: [_v],
    duration: 'Instantaneous',
    classes: ['Sorcerer', 'Wizard'],
    description:
        'The mightiest spell. By stating aloud what you wish for, you can alter the very foundations of reality. The basic use is to duplicate any other spell of level 8 or lower (without needing to meet that spell\'s requirements). Alternatively choose from one of these effects: heal up to 20 creatures of all HP, conditions, exhaustion, etc.; grant up to 10 creatures Resistance to a damage type for 8 hours; grant 10 creatures Immunity to a single spell or magical effect for 8 hours; undo a single recent event by forcing a reroll. Other wishes have unpredictable consequences and may require Constitution rolls; once cast for a non-spell-duplication wish, you can\'t cast Wish again for 1d4 days and you take 1d10 Necrotic damage per spell level for each spell you cast for the next 8 hours.',
  ),

  // ─── Additional L1 Spells ────────────────────────────────────────────
  _spell(
    name: 'Bless',
    level: 1,
    school: 'Enchantment',
    castTime: 'Action',
    range: 30,
    components: [_v, _s, _m],
    material: 'A sprinkling of holy water',
    duration: '1 Minute',
    classes: ['Cleric', 'Paladin'],
    concentration: true,
    description:
        'You bless up to three creatures within range. Whenever a target makes an attack roll or a saving throw before the spell ends, the target rolls a d4 and adds the number to the attack roll or save.\n\n*Using a Higher-Level Spell Slot.* You can target one additional creature for each spell slot level above 1.',
  ),
  _spell(
    name: 'Bane',
    level: 1,
    school: 'Enchantment',
    castTime: 'Action',
    range: 30,
    components: [_v, _s, _m],
    material: 'A drop of blood',
    duration: '1 Minute',
    classes: ['Bard', 'Cleric', 'Warlock'],
    concentration: true,
    saveAbility: 'Charisma',
    description:
        'Up to three creatures of your choice that you can see within range must each make a Charisma save. Whenever a target that fails this save makes an attack roll or a saving throw before the spell ends, the target must roll a d4 and subtract the number rolled from the attack roll or save.',
  ),
  _spell(
    name: 'Command',
    level: 1,
    school: 'Enchantment',
    castTime: 'Action',
    range: 60,
    components: [_v],
    duration: 'Instantaneous',
    classes: ['Bard', 'Cleric', 'Paladin'],
    saveAbility: 'Wisdom',
    description:
        'Speak a one-word command to a creature you can see within range. The target must succeed on a Wisdom save or follow the command on its next turn. Sample commands: Approach, Drop, Flee, Grovel, Halt. The spell ends if the target can\'t understand your language or if your command is directly harmful to it.',
  ),
  _spell(
    name: 'Faerie Fire',
    level: 1,
    school: 'Evocation',
    castTime: 'Action',
    range: 60,
    components: [_v],
    duration: '1 Minute',
    classes: ['Bard', 'Druid'],
    concentration: true,
    saveAbility: 'Dexterity',
    description:
        'Each object in a 20-foot Cube within range is outlined in blue, green, or violet light. Any creature in the area when the spell is cast is also outlined if it fails a Dex save. Affected objects and creatures shed Dim Light in a 10-foot radius. Attack rolls against an affected creature or object have Advantage if the attacker can see it, and the affected creature or object can\'t benefit from the Invisible condition.',
  ),
  _spell(
    name: 'Guiding Bolt',
    level: 1,
    school: 'Evocation',
    castTime: 'Action',
    range: 120,
    components: [_v, _s],
    duration: '1 Round',
    classes: ['Cleric'],
    attackType: 'Ranged',
    damageTypes: ['Radiant'],
    description:
        'A flash of light streaks toward a creature within range. Make a ranged spell attack against the target. *Hit:* 4d6 Radiant damage, and the next attack roll made against this target before the end of your next turn has Advantage.\n\n*Using a Higher-Level Spell Slot.* The damage increases by 1d6 for each spell slot level above 1.',
  ),
  _spell(
    name: 'Identify',
    level: 1,
    school: 'Divination',
    castTime: '1 Minute',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'A pearl worth 100+ GP',
    materialCostGp: 100,
    duration: 'Instantaneous',
    classes: ['Bard', 'Wizard'],
    ritual: true,
    description:
        'You touch an object. If it is a magic item or some other magic-imbued object, you learn its properties and how to use them, whether it requires Attunement, and how many charges it has, if any. You learn whether any ongoing spells are affecting the item and what they are.\n\nIf you instead touch a creature throughout the casting, you learn what spells, if any, are currently affecting it.',
  ),
  _spell(
    name: 'Protection from Evil and Good',
    level: 1,
    school: 'Abjuration',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material:
        'Holy water or powdered silver and iron worth 10+ GP, which the spell consumes',
    materialCostGp: 10,
    materialConsumed: true,
    duration: '10 Minutes',
    classes: ['Cleric', 'Druid', 'Paladin', 'Warlock', 'Wizard'],
    concentration: true,
    description:
        'Until the spell ends, one willing creature you touch is protected against creatures that are Aberrations, Celestials, Elementals, Fey, Fiends, or Undead. The protection grants several benefits: such creatures have Disadvantage on attack rolls against the target, the target can\'t be Charmed, Frightened, or Possessed by them, and if the target is already Charmed/Frightened/Possessed by such a creature, the target has Advantage on any new save against the relevant effect.',
  ),
  _spell(
    name: 'Sanctuary',
    level: 1,
    school: 'Abjuration',
    castTime: 'Bonus Action',
    range: 30,
    components: [_v, _s, _m],
    material: 'A small silver mirror',
    duration: '1 Minute',
    classes: ['Cleric'],
    saveAbility: 'Wisdom',
    description:
        'You ward a creature within range against attack. Until the spell ends, any creature who targets the warded creature with an attack or harmful spell must first make a Wisdom save. On a failure, the creature must choose a new target or lose the attack/spell. The spell doesn\'t protect the warded creature from area effects. If the warded creature makes an attack, casts a spell that affects an enemy, or deals damage to another creature, this spell ends.',
  ),
  _spell(
    name: 'Detect Evil and Good',
    level: 1,
    school: 'Divination',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s],
    duration: '10 Minutes',
    classes: ['Cleric', 'Paladin'],
    concentration: true,
    description:
        'For the duration, you know if there is an Aberration, Celestial, Elemental, Fey, Fiend, or Undead within 30 feet of you, as well as where the creature is located. Similarly, you know if there is a place or object within 30 feet of you that has been magically consecrated or desecrated.',
  ),
  _spell(
    name: 'Detect Poison and Disease',
    level: 1,
    school: 'Divination',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'A yew leaf',
    duration: '10 Minutes',
    classes: ['Cleric', 'Druid', 'Paladin', 'Ranger'],
    concentration: true,
    ritual: true,
    description:
        'For the duration, you can sense the presence and location of poisons, poisonous creatures, and diseases within 30 feet of you. You also identify the kind of poison, poisonous creature, or disease in each case.',
  ),
  _spell(
    name: 'Disguise Self',
    level: 1,
    school: 'Illusion',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s],
    duration: '1 Hour',
    classes: ['Bard', 'Sorcerer', 'Wizard'],
    description:
        'You make yourself — including your clothing, armor, weapons, and other belongings on your person — look different until the spell ends or until you take a Magic action to dismiss it. You can seem 1 foot shorter or taller and can appear thin, fat, or in between. You can\'t change your basic shape. The changes wrought by this spell fail to hold up to physical inspection — a creature can take a Study action to discern the disguise (DC = your spell save DC).',
  ),
  _spell(
    name: 'Speak with Animals',
    level: 1,
    school: 'Divination',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s],
    duration: '10 Minutes',
    classes: ['Bard', 'Druid', 'Ranger', 'Warlock'],
    ritual: true,
    description:
        'For the duration, you can comprehend and verbally communicate with Beasts. The knowledge and awareness of many Beasts is limited by their intelligence, but at minimum they can give information about nearby locations and monsters, including whatever they have perceived in the past day.',
  ),

  // ─── Additional L2 Spells ────────────────────────────────────────────
  _spell(
    name: 'Spiritual Weapon',
    level: 2,
    school: 'Evocation',
    castTime: 'Bonus Action',
    range: 60,
    components: [_v, _s],
    duration: '1 Minute',
    concentration: true,
    classes: ['Cleric'],
    attackType: 'Melee',
    damageTypes: ['Force'],
    description:
        'You create a floating, spectral weapon within range that lasts for the duration or until you cast this spell again. When you cast the spell, you can make a melee spell attack against a creature within 5 feet of the weapon. *Hit:* 1d8 + your spellcasting ability modifier Force damage. As a Bonus Action on your turn, you can move the weapon up to 20 feet and repeat the attack against a creature within 5 feet of it.\n\n*Using a Higher-Level Spell Slot.* The damage increases by 1d8 for every two spell slot levels above 2.',
  ),
  _spell(
    name: 'Silence',
    level: 2,
    school: 'Illusion',
    castTime: 'Action',
    range: 120,
    components: [_v, _s],
    duration: '10 Minutes',
    classes: ['Bard', 'Cleric', 'Ranger'],
    ritual: true,
    concentration: true,
    description:
        'For the duration, no sound can be created within or pass through a 20-foot-radius Sphere centered on a point you choose within range. Any creature or object entirely inside the Sphere has Immunity to Thunder damage, and creatures have the Deafened condition while entirely inside it. Casting a spell that includes a Verbal component is impossible there.',
  ),
  _spell(
    name: 'Mirror Image',
    level: 2,
    school: 'Illusion',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s],
    duration: '1 Minute',
    classes: ['Bard', 'Sorcerer', 'Warlock', 'Wizard'],
    description:
        'Three illusory duplicates of yourself appear in your space. Until the spell ends, the duplicates move with you and mimic your actions. Each time a creature targets you with an attack roll during the spell\'s duration, roll a d6 to determine whether the attack instead targets one of your duplicates: 1–2 = duplicate (it is destroyed if the attack hits), 3–4 with two duplicates, 5 with one duplicate, 6 = you. A duplicate\'s AC equals 10 + your Dex modifier. The spell ends when all three duplicates are destroyed.',
  ),
  _spell(
    name: 'Invisibility',
    level: 2,
    school: 'Illusion',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'An eyelash encased in gum arabic',
    duration: '1 Hour',
    classes: ['Bard', 'Sorcerer', 'Warlock', 'Wizard'],
    concentration: true,
    description:
        'A creature you touch has the Invisible condition until the spell ends. The spell ends early immediately after the target makes an attack roll, deals damage, or casts a spell.\n\n*Using a Higher-Level Spell Slot.* You can target one additional creature for each spell slot level above 2.',
  ),
  _spell(
    name: 'See Invisibility',
    level: 2,
    school: 'Divination',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'A pinch of talc and a small sprinkling of powdered silver',
    duration: '1 Hour',
    classes: ['Bard', 'Sorcerer', 'Wizard'],
    description:
        'For the duration, you see creatures and objects that have the Invisible condition as if they were visible, and you can see into the Ethereal Plane. Ethereal creatures and objects appear ghostly and translucent.',
  ),
  _spell(
    name: 'Suggestion',
    level: 2,
    school: 'Enchantment',
    castTime: 'Action',
    range: 30,
    components: [_v, _m],
    material: 'A drop of honey',
    duration: '8 Hours',
    classes: ['Bard', 'Sorcerer', 'Warlock', 'Wizard'],
    concentration: true,
    saveAbility: 'Wisdom',
    description:
        'You suggest a course of activity (limited to a sentence or two) and magically influence a creature you can see within range that can hear and understand you. The target must succeed on a Wisdom save or pursue the course of action you described to the best of its ability. The suggested course of action can continue for the duration. If the suggested activity can be completed in a shorter time, the spell ends when the subject finishes what it was asked to do.',
  ),
  _spell(
    name: 'Levitate',
    level: 2,
    school: 'Transmutation',
    castTime: 'Action',
    range: 60,
    components: [_v, _s, _m],
    material:
        'Either a small leather loop or a bit of golden wire bent into a cup shape with a long shank on one end',
    duration: '10 Minutes',
    classes: ['Sorcerer', 'Wizard'],
    concentration: true,
    saveAbility: 'Constitution',
    description:
        'One creature or loose object of your choice that you can see within range rises vertically up to 20 feet and remains suspended for the duration. The spell can levitate a target that weighs up to 500 pounds. An unwilling creature that succeeds on a Con save is unaffected. The target can move only by pushing or pulling against a fixed object or surface within reach.',
  ),
  _spell(
    name: 'Spike Growth',
    level: 2,
    school: 'Transmutation',
    castTime: 'Action',
    range: 150,
    components: [_v, _s, _m],
    material:
        'Seven sharp thorns or seven small twigs, each sharpened to a point',
    duration: '10 Minutes',
    classes: ['Druid', 'Ranger'],
    concentration: true,
    damageTypes: ['Piercing'],
    description:
        'The ground in a 20-foot-radius Sphere centered on a point within range sprouts hard spikes and thorns. The area becomes Difficult Terrain for the duration. When a creature moves into or within the area, it takes 2d4 Piercing damage for every 5 feet it travels. The transformation of the ground is camouflaged to look natural — a creature that can\'t see the area when the spell is cast must succeed on a Wisdom (Perception) check (DC = your spell save DC) to recognize the terrain as hazardous before it enters.',
  ),
  _spell(
    name: 'Pass Without Trace',
    level: 2,
    school: 'Abjuration',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'Ashes from a burned leaf of mistletoe and a sprig of spruce',
    duration: '1 Hour',
    classes: ['Druid', 'Ranger'],
    concentration: true,
    description:
        'A veil of shadows and silence radiates from you, masking you and your companions from detection. For the duration, each creature you choose within 30 feet (including you) has a +10 bonus to Dexterity (Stealth) checks and can\'t be tracked except by magical means. A creature that receives this bonus leaves behind no tracks or other traces of its passage.',
  ),
  _spell(
    name: 'Lesser Restoration',
    level: 2,
    school: 'Abjuration',
    castTime: 'Bonus Action',
    range: 'Touch',
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Bard', 'Cleric', 'Druid', 'Paladin', 'Ranger'],
    description:
        'You touch a creature and end one disease or one of the following conditions on it: Blinded, Deafened, Paralyzed, or Poisoned.',
  ),
  _spell(
    name: 'Moonbeam',
    level: 2,
    school: 'Evocation',
    castTime: 'Action',
    range: 120,
    components: [_v, _s, _m],
    material:
        'Several seeds of any moonseed plant and a piece of opalescent feldspar',
    duration: '1 Minute',
    classes: ['Druid'],
    concentration: true,
    saveAbility: 'Constitution',
    damageTypes: ['Radiant'],
    description:
        'A silvery beam of pale light shines down in a 5-foot-radius, 40-foot-high Cylinder centered on a point within range. Until the spell ends, Dim Light fills the Cylinder. When a creature enters the Cylinder for the first time on a turn or starts its turn there, it is engulfed in ghostly flames that cause searing pain. It must make a Con save, taking 2d10 Radiant damage on a failed save, or half on a successful one. A Shapechanger has Disadvantage on the save.\n\n*Using a Higher-Level Spell Slot.* The damage increases by 1d10 for each spell slot level above 2.',
  ),
  _spell(
    name: 'Acid Arrow',
    level: 2,
    school: 'Evocation',
    castTime: 'Action',
    range: 90,
    components: [_v, _s, _m],
    material: 'Powdered rhubarb leaf',
    duration: 'Instantaneous',
    classes: ['Wizard'],
    attackType: 'Ranged',
    damageTypes: ['Acid'],
    description:
        'A shimmering green arrow streaks toward a target within range and bursts in a spray of acid. Make a ranged spell attack against the target. *Hit:* 4d4 Acid damage and 2d4 Acid damage at the end of its next turn. *Miss:* The arrow splashes the target with acid for half as much of the initial damage only.\n\n*Using a Higher-Level Spell Slot.* Both the initial and later damage increase by 1d4 for each spell slot level above 2.',
  ),

  // ─── Additional L3 Spells ────────────────────────────────────────────
  _spell(
    name: 'Hypnotic Pattern',
    level: 3,
    school: 'Illusion',
    castTime: 'Action',
    range: 120,
    components: [_s, _m],
    material:
        'A glowing stick of incense or a crystal vial filled with phosphorescent material',
    duration: '1 Minute',
    classes: ['Bard', 'Sorcerer', 'Warlock', 'Wizard'],
    concentration: true,
    saveAbility: 'Wisdom',
    conditions: ['Charmed', 'Incapacitated'],
    description:
        'You create a twisting pattern of colors that weaves through the air inside a 30-foot Cube within range. The pattern appears for a moment and vanishes. Each creature in the area who sees the pattern must make a Wisdom save. On a failed save, the creature has the Charmed and Incapacitated conditions and a Speed of 0 for the duration. The spell ends for an affected creature if it takes damage or someone uses an action to shake the creature out of its stupor.',
  ),
  _spell(
    name: 'Slow',
    level: 3,
    school: 'Transmutation',
    castTime: 'Action',
    range: 120,
    components: [_v, _s, _m],
    material: 'A drop of molasses',
    duration: '1 Minute',
    classes: ['Bard', 'Sorcerer', 'Wizard'],
    concentration: true,
    saveAbility: 'Wisdom',
    description:
        'You alter time around up to six creatures of your choice in a 40-foot Cube within range. Each target must succeed on a Wisdom save or be affected. An affected target\'s Speed is halved, it takes a −2 penalty to AC and Dex saves, and it can\'t use Reactions. On its turn, it can take only one Action or one Bonus Action. If it casts a spell with Action or Bonus Action casting time, roll a d20; on an 11 or lower, the spell doesn\'t take effect until the target\'s next turn. A target makes a new save at the end of each of its turns to end the spell on itself.',
  ),
  _spell(
    name: 'Haste',
    level: 3,
    school: 'Transmutation',
    castTime: 'Action',
    range: 30,
    components: [_v, _s, _m],
    material: 'A shaving of licorice root',
    duration: '1 Minute',
    classes: ['Sorcerer', 'Wizard'],
    concentration: true,
    description:
        'Choose a willing creature you can see within range. Until the spell ends, the target\'s Speed is doubled, it gains a +2 bonus to AC, it has Advantage on Dex saves, and it gains an additional Action on each of its turns. That action can be used only to take the Attack (one weapon attack only), Dash, Disengage, Hide, or Utilize action. When the spell ends, the target can\'t move or take Actions until after its next turn, as a wave of lethargy sweeps over it.',
  ),
  _spell(
    name: 'Animate Dead',
    level: 3,
    school: 'Necromancy',
    castTime: '1 Minute',
    range: 10,
    components: [_v, _s, _m],
    material: 'A drop of blood, a piece of flesh, and a pinch of bone dust',
    duration: 'Instantaneous',
    classes: ['Cleric', 'Wizard'],
    description:
        'Choose a pile of bones or a corpse of a Medium or Small Humanoid within range. The target becomes an Undead creature: a Skeleton if you chose bones or a Zombie if you chose a corpse. On each of your turns, you can take a Bonus Action to mentally command any creature you made with this spell within 60 feet. The creature is under your control for 24 hours, after which it stops obeying any command. To maintain control, recast the spell within the 24-hour period.\n\n*Using a Higher-Level Spell Slot.* You animate or reassert control over two additional Undead for each spell slot level above 3.',
  ),
  _spell(
    name: 'Daylight',
    level: 3,
    school: 'Evocation',
    castTime: 'Action',
    range: 60,
    components: [_v, _s],
    duration: '1 Hour',
    classes: ['Cleric', 'Druid', 'Paladin', 'Ranger', 'Sorcerer'],
    description:
        'A 60-foot-radius Sphere of light spreads out from a point you choose within range. The Sphere is Bright Light and sheds Dim Light for an additional 60 feet. If you chose a point on an object you are holding or one that isn\'t being worn or carried, the light shines from the object and moves with it. Completely covering the affected object blocks the light. If any of this spell\'s area overlaps with an area of Darkness created by a spell of level 3 or lower, that spell is dispelled.',
  ),
  _spell(
    name: 'Major Image',
    level: 3,
    school: 'Illusion',
    castTime: 'Action',
    range: 120,
    components: [_v, _s, _m],
    material: 'A bit of fleece',
    duration: '10 Minutes',
    classes: ['Bard', 'Sorcerer', 'Warlock', 'Wizard'],
    concentration: true,
    description:
        'You create the image of an object, a creature, or some other visible phenomenon that is no larger than a 20-foot Cube. The image appears at a spot you can see within range and lasts for the duration. It seems real, including sounds, smells, and temperature appropriate to the thing depicted. You can\'t create sufficient heat or cold to cause damage, a sound loud enough to deal Thunder damage or to deafen, or a smell that might sicken. Physical interaction with the image reveals it to be an illusion. A creature that takes a Study action can determine that it is an illusion (DC = your spell save DC). If a creature discerns the illusion for what it is, the creature can see through the image.',
  ),
  _spell(
    name: 'Sleet Storm',
    level: 3,
    school: 'Conjuration',
    castTime: 'Action',
    range: 150,
    components: [_v, _s, _m],
    material: 'A pinch of dust and a few drops of water',
    duration: '1 Minute',
    classes: ['Druid', 'Sorcerer', 'Wizard'],
    concentration: true,
    saveAbility: 'Dexterity',
    description:
        'Until the spell ends, freezing rain and sleet fall in a 40-foot-tall, 20-foot-radius Cylinder centered on a point within range. The area is Heavily Obscured, and exposed flames in the area are doused. Ground in the area is covered with slick ice, making it Difficult Terrain. When a creature enters the area for the first time on a turn or starts its turn there, it must make a Dex save or fall Prone. If a creature is concentrating in the spell\'s area, it must succeed on a Con save (DC 10 + spell\'s save DC) or its Concentration is broken.',
  ),

  // ─── Additional L4 Spells ────────────────────────────────────────────
  _spell(
    name: 'Banishment',
    level: 4,
    school: 'Abjuration',
    castTime: 'Action',
    range: 30,
    components: [_v, _s, _m],
    material: 'An item distasteful to the target',
    duration: '1 Minute',
    classes: ['Cleric', 'Paladin', 'Sorcerer', 'Warlock', 'Wizard'],
    concentration: true,
    saveAbility: 'Charisma',
    description:
        'You attempt to send one creature that you can see within range to another plane of existence. The target must succeed on a Charisma save or be banished. If the target is native to the plane you\'re on, you banish it to a harmless demiplane where it is incapacitated; it returns at the end of the duration. If the target is native to a different plane, the target is banished there with no return for the duration; if the spell ends before 1 minute has passed, the target reappears in the space it left. Otherwise, the target doesn\'t return.\n\n*Using a Higher-Level Spell Slot.* You can target one additional creature for each spell slot level above 4.',
  ),
  _spell(
    name: 'Wall of Fire',
    level: 4,
    school: 'Evocation',
    castTime: 'Action',
    range: 120,
    components: [_v, _s, _m],
    material: 'A small piece of phosphorus',
    duration: '1 Minute',
    classes: ['Druid', 'Sorcerer', 'Wizard'],
    concentration: true,
    saveAbility: 'Dexterity',
    damageTypes: ['Fire'],
    description:
        'You create a wall of fire on a solid surface within range. You can make the wall up to 60 feet long, 20 feet high, and 1 foot thick, or a ringed wall up to 20 feet in diameter, 20 feet high, and 1 foot thick. The wall is opaque and lasts for the duration. When the wall appears, each creature in its area must make a Dex save: 5d8 Fire damage on a fail, half on a success. One side of the wall, selected by you, deals 5d8 Fire damage to each creature that ends its turn within 10 feet of that side or inside the wall. A creature takes the same damage when it enters the wall for the first time on a turn or ends its turn there. The other side deals no damage.\n\n*Using a Higher-Level Spell Slot.* The damage increases by 1d8 for each spell slot level above 4.',
  ),
  _spell(
    name: 'Confusion',
    level: 4,
    school: 'Enchantment',
    castTime: 'Action',
    range: 90,
    components: [_v, _s, _m],
    material: 'Three nut shells',
    duration: '1 Minute',
    classes: ['Bard', 'Druid', 'Sorcerer', 'Wizard'],
    concentration: true,
    saveAbility: 'Wisdom',
    description:
        'This spell assails and twists creatures\' minds, spawning delusions and provoking uncontrolled action. Each creature in a 10-foot-radius Sphere centered on a point within range must succeed on a Wisdom save when you cast the spell, or it can\'t take Reactions and rolls 1d10 at the start of each of its turns to determine its behavior for the turn (1: move at random, 2-6: do nothing, 7-8: attack random creature in reach, 9-10: act normally). At the end of each of its turns, an affected target makes a new Wisdom save to end the effect on itself.\n\n*Using a Higher-Level Spell Slot.* The radius increases by 5 feet for each spell slot level above 4.',
  ),
  _spell(
    name: 'Stoneskin',
    level: 4,
    school: 'Transmutation',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'Diamond dust worth 100+ GP, which the spell consumes',
    materialCostGp: 100,
    materialConsumed: true,
    duration: '1 Hour',
    classes: ['Druid', 'Ranger', 'Sorcerer', 'Wizard'],
    concentration: true,
    description:
        'Until the spell ends, one willing creature you touch has Resistance to Bludgeoning, Piercing, and Slashing damage from nonmagical attacks.',
  ),

  // ─── Additional L5 Spells ────────────────────────────────────────────
  _spell(
    name: 'Wall of Force',
    level: 5,
    school: 'Evocation',
    castTime: 'Action',
    range: 120,
    components: [_v, _s, _m],
    material: 'A pinch of powder made by crushing a clear gemstone',
    duration: '10 Minutes',
    classes: ['Wizard'],
    concentration: true,
    description:
        'An invisible wall of force springs into existence at a point you choose within range. The wall appears in any orientation: as a horizontal or vertical barrier or at an angle. It can be free-floating or resting on a solid surface. You can form the wall into a hemispherical dome or a Sphere with a radius of up to 10 feet, or you can shape a flat surface made up of ten 10-foot-square panels (must be contiguous). Each panel must be contiguous with another panel. In any form, the wall is 1/4 inch thick and lasts for the duration. If the wall cuts through a creature\'s space when it appears, the creature is pushed to one side of the wall. Nothing can physically pass through the wall. It is immune to all damage and can\'t be dispelled by Dispel Magic. A Disintegrate spell destroys the wall instantly.',
  ),
  _spell(
    name: 'Greater Restoration',
    level: 5,
    school: 'Abjuration',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'Diamond dust worth 100+ GP, which the spell consumes',
    materialCostGp: 100,
    materialConsumed: true,
    duration: 'Instantaneous',
    classes: ['Bard', 'Cleric', 'Druid', 'Paladin', 'Ranger'],
    description:
        'You imbue a creature you touch with positive energy to undo a debilitating effect. You can reduce the target\'s Exhaustion level by one or end one of the following effects on the target: one effect that has Charmed or Petrified the target; one curse, including the target\'s attunement to a cursed magic item; any reduction to one of the target\'s ability scores; or one effect reducing the target\'s HP maximum.',
  ),
  _spell(
    name: 'Mass Cure Wounds',
    level: 5,
    school: 'Abjuration',
    castTime: 'Action',
    range: 60,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Bard', 'Cleric', 'Druid'],
    description:
        'A wave of healing energy washes out from a point of your choice within range. Choose up to six creatures in a 30-foot-radius Sphere centered on that point. Each target regains HP equal to 3d8 + your spellcasting ability modifier. This spell has no effect on Undead or Constructs.\n\n*Using a Higher-Level Spell Slot.* The healing increases by 1d8 for each spell slot level above 5.',
  ),
  _spell(
    name: 'Scrying',
    level: 5,
    school: 'Divination',
    castTime: '10 Minute',
    range: 'Self',
    components: [_v, _s, _m],
    material:
        'A focus worth 1,000+ GP, such as a crystal ball, a silver mirror, or a font filled with holy water',
    materialCostGp: 1000,
    duration: '10 Minutes',
    classes: ['Bard', 'Cleric', 'Druid', 'Warlock', 'Wizard'],
    concentration: true,
    saveAbility: 'Wisdom',
    description:
        'You can see and hear a particular creature you choose that is on the same plane of existence as you. The target must make a Wisdom save, modified by how well you know the target and the sort of physical connection you have to it. On a successful save, the target isn\'t affected and you can\'t use this spell against it again for 24 hours. On a failure, the spell creates an invisible sensor within 10 feet of the target. You can see and hear through the sensor as if you were there. The sensor moves with the target.',
  ),
  _spell(
    name: 'Telekinesis',
    level: 5,
    school: 'Transmutation',
    castTime: 'Action',
    range: 60,
    components: [_v, _s],
    duration: '10 Minutes',
    classes: ['Sorcerer', 'Wizard'],
    concentration: true,
    description:
        'You gain the ability to move or manipulate creatures or objects by thought. When you cast the spell, and as a Magic action while it lasts, you can exert your will on one creature or object that you can see within range, causing the appropriate effect below. You can affect the same target round after round, or choose a new one at any time. If you change targets, the prior target is no longer affected by the spell.\n\n*Creature.* You can try to move a Huge or smaller creature. Make an ability check with your spellcasting ability contested by the creature\'s Strength check. If you win the contest, you move the creature up to 30 feet in any direction. Until the end of your next turn, the creature is Restrained.\n\n*Object.* You can try to move an object weighing up to 1,000 pounds. If the object isn\'t being worn or carried, you automatically move it up to 30 feet in any direction. If the object is worn or carried, make an ability check contested by the wearer/wielder\'s Strength check.',
  ),
  _spell(
    name: 'Cloudkill',
    level: 5,
    school: 'Conjuration',
    castTime: 'Action',
    range: 120,
    components: [_v, _s],
    duration: '10 Minutes',
    classes: ['Sorcerer', 'Wizard'],
    concentration: true,
    saveAbility: 'Constitution',
    damageTypes: ['Poison'],
    description:
        'You create a 20-foot-radius Sphere of poisonous, yellow-green fog centered on a point you choose within range. The fog spreads around corners. It lasts for the duration or until strong wind disperses the fog. The area is Heavily Obscured. When a creature enters the spell\'s area for the first time on a turn or starts its turn there, it must make a Con save: 5d8 Poison damage on a fail, half on a success. The fog moves 10 feet away from you at the start of each of your turns.\n\n*Using a Higher-Level Spell Slot.* The damage increases by 1d8 for each spell slot level above 5.',
  ),

  // ─── More Cantrips ───────────────────────────────────────────────────
  _spell(
    name: 'Druidcraft',
    level: 0,
    school: 'Transmutation',
    castTime: 'Action',
    range: 30,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Druid'],
    description:
        'Whispering to the spirits of nature, you create one of the following effects within range: a tiny, harmless sensory effect that predicts the weather; instantly making a flower bloom, a seed pod open, or a leaf bud bloom; create an instantaneous, harmless sensory effect (falling leaves, a puff of wind, sound of a small animal); or instantly light or snuff out a candle, a torch, or a small campfire.',
  ),
  _spell(
    name: 'Eldritch Blast',
    level: 0,
    school: 'Evocation',
    castTime: 'Action',
    range: 120,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Warlock'],
    attackType: 'Ranged',
    damageTypes: ['Force'],
    description:
        'A beam of crackling energy streaks toward a creature within range. Make a ranged spell attack. *Hit:* 1d10 Force damage.\n\n*Cantrip Upgrade.* The spell creates more than one beam when you reach higher levels: two beams at level 5, three at level 11, and four at level 17. You can direct the beams at the same target or at different ones. Make a separate attack roll for each beam.',
  ),
  _spell(
    name: 'Guidance',
    level: 0,
    school: 'Divination',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s],
    duration: '1 Minute',
    classes: ['Cleric', 'Druid'],
    concentration: true,
    description:
        'You touch one willing creature. Once before the spell ends, the target can roll a d4 and add the number rolled to one ability check of its choice. It can roll the die before or after making the ability check. The spell then ends.',
  ),
  _spell(
    name: 'Message',
    level: 0,
    school: 'Transmutation',
    castTime: 'Action',
    range: 120,
    components: [_s, _m],
    material: 'A short piece of copper wire',
    duration: '1 Round',
    classes: ['Bard', 'Druid', 'Sorcerer', 'Wizard'],
    description:
        'You point your finger toward a creature within range and whisper a message. The target (and only the target) hears the message and can reply in a whisper that only you can hear. You can cast this spell through solid objects if you are familiar with the target and know it is beyond the barrier. Magical silence, 1 foot of stone, 1 inch of common metal, a thin sheet of lead, or 3 feet of wood blocks the spell. The spell doesn\'t have to follow a straight line and can travel freely around corners or through openings.',
  ),
  _spell(
    name: 'Produce Flame',
    level: 0,
    school: 'Conjuration',
    castTime: 'Bonus Action',
    range: 'Self',
    components: [_v, _s],
    duration: '10 Minutes',
    classes: ['Druid'],
    attackType: 'Ranged',
    damageTypes: ['Fire'],
    description:
        'A flickering flame appears in your hand. The flame remains there for the duration and harms neither you nor your equipment. The flame sheds Bright Light in a 10-foot radius and Dim Light for an additional 10 feet. The spell ends if you dismiss it (no action required) or if you cast it again. You can also attack with the flame, although doing so ends the spell. Make a ranged spell attack against a target within 60 feet. *Hit:* 1d8 Fire damage.\n\n*Cantrip Upgrade.* Damage increases by 1d8 at levels 5 (2d8), 11 (3d8), and 17 (4d8).',
  ),
  _spell(
    name: 'Resistance',
    level: 0,
    school: 'Abjuration',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s],
    duration: '1 Minute',
    classes: ['Cleric', 'Druid'],
    concentration: true,
    description:
        'You touch one willing creature. Once before the spell ends, the target can roll a d4 and add the number rolled to one saving throw of its choice. It can roll the die before or after making the save. The spell then ends.',
  ),
  _spell(
    name: 'Shillelagh',
    level: 0,
    school: 'Transmutation',
    castTime: 'Bonus Action',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'Mistletoe, a shamrock leaf, and a club or quarterstaff',
    duration: '1 Minute',
    classes: ['Druid'],
    damageTypes: ['Force'],
    description:
        'A club or quarterstaff you are holding is imbued with nature\'s power. For the duration, you can use your spellcasting ability instead of Strength for the attack and damage rolls of melee attacks using that weapon, and the weapon\'s damage die becomes a d8 dealing Force damage. The weapon also becomes magical, if it isn\'t already. The spell ends if you cast it again or if you let go of the weapon.',
  ),
  _spell(
    name: 'True Strike',
    level: 0,
    school: 'Divination',
    castTime: 'Action',
    range: 'Self',
    components: [_s, _m],
    material: 'A weapon worth at least 1 SP',
    duration: 'Instantaneous',
    classes: ['Bard', 'Sorcerer', 'Warlock', 'Wizard'],
    attackType: 'Melee',
    description:
        'You make one attack with the weapon used as the spell\'s Material component, and you can use your spellcasting ability for the attack and damage rolls instead of Strength or Dexterity. If the attack deals damage, it can be Radiant damage instead of the weapon\'s normal type. In addition, if you roll the highest possible number on the weapon\'s damage die, the damage die is rolled an extra time and added to the damage.\n\n*Cantrip Upgrade.* When you reach character level 5, the extra die is added at levels 5 (1 die), 11 (2 dice), and 17 (3 dice).',
  ),
  _spell(
    name: 'Vicious Mockery',
    level: 0,
    school: 'Enchantment',
    castTime: 'Action',
    range: 60,
    components: [_v],
    duration: 'Instantaneous',
    classes: ['Bard'],
    saveAbility: 'Wisdom',
    damageTypes: ['Psychic'],
    description:
        'You unleash a string of insults laced with subtle enchantments at a creature you can see within range. If the target can hear you, it must succeed on a Wisdom save or take 1d6 Psychic damage and have Disadvantage on the next attack roll it makes before the end of its next turn.\n\n*Cantrip Upgrade.* The damage increases by 1d6 at levels 5 (2d6), 11 (3d6), and 17 (4d6).',
  ),
  // ─── More L1 Spells ──────────────────────────────────────────────────
  _spell(
    name: 'Animal Friendship',
    level: 1,
    school: 'Enchantment',
    castTime: 'Action',
    range: 30,
    components: [_v, _s, _m],
    material: 'A morsel of food',
    duration: '24 Hours',
    classes: ['Bard', 'Druid', 'Ranger'],
    saveAbility: 'Wisdom',
    conditions: ['Charmed'],
    description:
        'Target a Beast that you can see within range. The target must succeed on a Wisdom save or have the Charmed condition for the duration. If you or one of your allies deals damage to the target, the spell ends.',
  ),
  _spell(
    name: 'Color Spray',
    level: 1,
    school: 'Illusion',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'A pinch of powder of each color of the rainbow',
    duration: 'Instantaneous',
    classes: ['Bard', 'Sorcerer', 'Wizard'],
    conditions: ['Blinded'],
    description:
        'A dazzling array of flashing, colored light springs from your hand. Roll 6d10; the total is how many HP of creatures this spell can affect. Creatures in a 15-foot Cone originating from you are affected in ascending order of their current HP (ignoring Unconscious creatures and creatures that can\'t see). Each creature affected has the Blinded condition until the end of your next turn. Subtract each creature\'s HP from the total before moving on to the creature with the next-lowest HP. A creature\'s HP must be equal to or less than the remaining total for that creature to be affected.',
  ),
  _spell(
    name: 'Divine Favor',
    level: 1,
    school: 'Transmutation',
    castTime: 'Bonus Action',
    range: 'Self',
    components: [_v, _s],
    duration: '1 Minute',
    classes: ['Paladin'],
    damageTypes: ['Radiant'],
    description:
        'Your prayer empowers you with divine radiance. Until the spell ends, your weapon attacks deal an extra 1d4 Radiant damage on a hit.',
  ),
  _spell(
    name: 'Goodberry',
    level: 1,
    school: 'Conjuration',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'A sprig of mistletoe',
    duration: '24 Hours',
    classes: ['Druid', 'Ranger'],
    description:
        'Up to ten berries appear in your hand. A creature can take a Bonus Action to eat one berry. Eating a berry restores 1 HP, and the berry provides enough nourishment to sustain a creature for 1 day. The berries lose their potency if they have not been consumed within 24 hours of the casting of this spell.',
  ),
  _spell(
    name: 'Grease',
    level: 1,
    school: 'Conjuration',
    castTime: 'Action',
    range: 60,
    components: [_v, _s, _m],
    material: 'A bit of pork rind or butter',
    duration: '1 Minute',
    classes: ['Sorcerer', 'Wizard'],
    saveAbility: 'Dexterity',
    conditions: ['Prone'],
    description:
        'Slick grease covers the ground in a 10-foot square centered on a point within range and turns it into Difficult Terrain for the duration. When the grease appears, each creature standing in the area must succeed on a Dex save or have the Prone condition. A creature that enters the area or ends its turn there must also succeed on a Dex save or have the Prone condition.',
  ),
  _spell(
    name: 'Hunter\'s Mark',
    level: 1,
    school: 'Divination',
    castTime: 'Bonus Action',
    range: 90,
    components: [_v],
    duration: '1 Hour',
    classes: ['Ranger'],
    concentration: true,
    description:
        'You choose a creature you can see within range and mystically mark it as your quarry. Until the spell ends, you deal an extra 1d6 damage to the target whenever you hit it with a weapon attack. If the target drops to 0 HP before the spell ends, you can take a Bonus Action to mark a new creature.',
  ),
  _spell(
    name: 'Jump',
    level: 1,
    school: 'Transmutation',
    castTime: 'Bonus Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'A grasshopper\'s hind leg',
    duration: '1 Minute',
    classes: ['Druid', 'Ranger', 'Sorcerer', 'Wizard'],
    description:
        'You touch a willing creature. The target\'s jump distance is tripled until the spell ends.',
  ),
  _spell(
    name: 'Longstrider',
    level: 1,
    school: 'Transmutation',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'A pinch of dirt',
    duration: '1 Hour',
    classes: ['Bard', 'Druid', 'Ranger', 'Wizard'],
    description:
        'You touch a creature. The target\'s Speed increases by 10 feet until the spell ends.',
  ),
  _spell(
    name: 'Purify Food and Drink',
    level: 1,
    school: 'Transmutation',
    castTime: 'Action',
    range: 10,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Cleric', 'Druid', 'Paladin'],
    ritual: true,
    description:
        'All nonmagical food and drink within a 5-foot Sphere centered on a point within range is purified and rendered free of poison and disease.',
  ),
  _spell(
    name: 'Silent Image',
    level: 1,
    school: 'Illusion',
    castTime: 'Action',
    range: 60,
    components: [_v, _s, _m],
    material: 'A bit of fleece',
    duration: '10 Minutes',
    classes: ['Bard', 'Sorcerer', 'Wizard'],
    concentration: true,
    description:
        'You create the image of an object, a creature, or some other visible phenomenon that is no larger than a 15-foot Cube. The image appears at a spot within range and lasts for the duration. The image is purely visual; it isn\'t accompanied by sound, smell, or other sensory effects. You can take a Magic action to cause the image to move to any spot within range. As the image changes location, you can alter its appearance so that its movements appear natural for the image. Physical interaction with the image reveals it to be an illusion. A creature that takes a Study action can determine that it is an illusion (DC = your spell save DC).',
  ),
  _spell(
    name: 'Hideous Laughter',
    level: 1,
    school: 'Enchantment',
    castTime: 'Action',
    range: 30,
    components: [_v, _s, _m],
    material: 'Tiny tarts and a feather waved in the air',
    duration: '1 Minute',
    classes: ['Bard', 'Warlock', 'Wizard'],
    concentration: true,
    saveAbility: 'Wisdom',
    conditions: ['Prone', 'Incapacitated'],
    description:
        'A creature of your choice that you can see within range perceives everything as hilariously funny. The target must succeed on a Wisdom save or have the Prone condition and the Incapacitated condition for the duration. At the end of each of its turns, and each time it takes damage, the target makes another save with Advantage if triggered by damage. The spell has no effect on creatures with an Intelligence of 4 or lower.',
  ),

  // ─── More L2 Spells ──────────────────────────────────────────────────
  _spell(
    name: 'Alter Self',
    level: 2,
    school: 'Transmutation',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s],
    duration: '1 Hour',
    classes: ['Sorcerer', 'Wizard'],
    concentration: true,
    description:
        'You alter your physical form. Choose one of the following options. Its effects last for the duration, during which you can take a Magic action to replace the option with a different one. Aquatic Adaptation: you sprout gills and grow webs between your fingers, gaining a Swim Speed equal to your Speed. Change Appearance: you alter your appearance. Natural Weapons: you grow claws, fangs, horns, or hooves dealing 1d6 damage of the appropriate type.',
  ),
  _spell(
    name: 'Animal Messenger',
    level: 2,
    school: 'Enchantment',
    castTime: 'Action',
    range: 30,
    components: [_v, _s, _m],
    material: 'A morsel of food',
    duration: '24 Hours',
    classes: ['Bard', 'Druid', 'Ranger'],
    ritual: true,
    description:
        'A Tiny Beast of your choice within range must succeed on a Charisma save or carry a message you specify to a recipient you describe within 24 hours. If the Beast doesn\'t reach its destination before the spell ends, the message is lost.',
  ),
  _spell(
    name: 'Arcane Lock',
    level: 2,
    school: 'Abjuration',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'Gold dust worth 25+ GP, which the spell consumes',
    materialCostGp: 25,
    materialConsumed: true,
    duration: 'Until Dispelled',
    classes: ['Wizard'],
    description:
        'You touch a closed door, window, gate, chest, or other entryway. The target becomes locked. Until the spell is dispelled, it is impassable. You and the creatures you designate when you cast this spell can open the object normally. You can also set a password that, when spoken within 5 feet of the object, suppresses this spell for 1 minute. Otherwise it is impassable until broken or dispelled.',
  ),
  _spell(
    name: 'Augury',
    level: 2,
    school: 'Divination',
    castTime: '1 Minute',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'Specially marked sticks or similar tokens worth 25+ GP',
    materialCostGp: 25,
    duration: 'Instantaneous',
    classes: ['Cleric', 'Druid', 'Wizard'],
    ritual: true,
    description:
        'You receive an omen from an otherworldly entity about the results of a specific course of action that you plan to take within the next 30 minutes. The GM chooses from: Weal (good results), Woe (bad results), Weal and Woe (both), Nothing (results aren\'t especially good or bad). The spell doesn\'t take into account possible circumstances that could change the outcome. If you cast Augury two or more times before completing your next Long Rest, there is a 25% cumulative chance for each casting after the first that you get a random reading.',
  ),
  _spell(
    name: 'Blindness/Deafness',
    level: 2,
    school: 'Transmutation',
    castTime: 'Action',
    range: 120,
    components: [_v],
    duration: '1 Minute',
    classes: ['Bard', 'Cleric', 'Sorcerer', 'Wizard'],
    saveAbility: 'Constitution',
    conditions: ['Blinded', 'Deafened'],
    description:
        'You can blind or deafen a creature. Choose a creature within range to make a Con save. If it fails, the target has the Blinded or Deafened condition (your choice) for the duration. The target makes another Con save at the end of each of its turns to end the effect.\n\n*Using a Higher-Level Spell Slot.* You can target one additional creature for each spell slot level above 2.',
  ),
  _spell(
    name: 'Calm Emotions',
    level: 2,
    school: 'Enchantment',
    castTime: 'Action',
    range: 60,
    components: [_v, _s],
    duration: '1 Minute',
    classes: ['Bard', 'Cleric'],
    concentration: true,
    saveAbility: 'Charisma',
    description:
        'You attempt to suppress strong emotions in a group of people. Each Humanoid in a 20-foot-radius Sphere centered on a point within range must succeed on a Charisma save or be affected. You can suppress any effect causing a target to have the Charmed or Frightened condition. When this spell ends, those effects resume. Alternatively, you can render the targets indifferent about creatures of your choice that they are hostile toward (this indifference ends if the target is attacked).',
  ),
  _spell(
    name: 'Continual Flame',
    level: 2,
    school: 'Evocation',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'Ruby dust worth 50+ GP, which the spell consumes',
    materialCostGp: 50,
    materialConsumed: true,
    duration: 'Until Dispelled',
    classes: ['Cleric', 'Druid', 'Wizard'],
    description:
        'A flame, equivalent in brightness to a torch, springs forth from an object that you touch. The effect looks like a regular flame, but it creates no heat and doesn\'t use oxygen. A continual flame can be covered or hidden but not smothered or quenched.',
  ),
  _spell(
    name: 'Darkness',
    level: 2,
    school: 'Evocation',
    castTime: 'Action',
    range: 60,
    components: [_v, _m],
    material: 'Bat fur and a drop of pitch or piece of coal',
    duration: '10 Minutes',
    classes: ['Sorcerer', 'Warlock', 'Wizard'],
    concentration: true,
    description:
        'Magical Darkness spreads from a point you choose within range to fill a 15-foot-radius Sphere for the duration. The Darkness spreads around corners. A creature with Darkvision can\'t see through this Darkness. Nonmagical light, as well as light created by spells of level 2 or lower, can\'t illuminate the area. If the point you choose is on an object you are holding or one that isn\'t being worn or carried, the Darkness emanates from the object and moves with it.',
  ),
  _spell(
    name: 'Detect Thoughts',
    level: 2,
    school: 'Divination',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'A copper coin',
    duration: '1 Minute',
    classes: ['Bard', 'Sorcerer', 'Wizard'],
    concentration: true,
    saveAbility: 'Wisdom',
    description:
        'For the duration, you can read the thoughts of certain creatures. When you cast the spell and as a Magic action while it lasts, you can focus your mind on any one creature you can see within 30 feet. If the chosen creature has an Intelligence of 3 or lower or doesn\'t speak any language, the creature is unaffected. You initially learn the surface thoughts of the creature. As a Magic action, you can probe deeper, forcing a Wisdom save. On a failure, you gain insight into its reasoning, emotional state, and something that looms large in its mind.',
  ),
  _spell(
    name: 'Enhance Ability',
    level: 2,
    school: 'Transmutation',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'Fur or a feather from a beast',
    duration: '1 Hour',
    classes: ['Bard', 'Cleric', 'Druid', 'Ranger', 'Sorcerer', 'Wizard'],
    concentration: true,
    description:
        'You touch a creature and bestow upon it a magical enhancement. Choose one effect: Bear\'s Endurance (Advantage on Con checks, gain 2d6 Temp HP), Bull\'s Strength (Advantage on Str checks, doubles carrying capacity), Cat\'s Grace (Advantage on Dex checks, no damage from a fall of 20 feet or less if not Incapacitated), Eagle\'s Splendor (Advantage on Cha checks), Fox\'s Cunning (Advantage on Int checks), Owl\'s Wisdom (Advantage on Wis checks).',
  ),
  _spell(
    name: 'Find Traps',
    level: 2,
    school: 'Divination',
    castTime: 'Action',
    range: 120,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Cleric', 'Druid', 'Ranger'],
    description:
        'You sense the presence of any trap within range that is within line of sight. A trap is anything that would inflict a sudden or unexpected effect you consider harmful or undesirable. The spell senses any such trap, but it doesn\'t reveal the trap\'s location. You learn that a trap exists, you learn the general nature of the danger posed by a trap you sense, but you don\'t learn its trigger or how to disable it.',
  ),
  _spell(
    name: 'Gust of Wind',
    level: 2,
    school: 'Evocation',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'A legume seed',
    duration: '1 Minute',
    classes: ['Druid', 'Ranger', 'Sorcerer', 'Wizard'],
    concentration: true,
    saveAbility: 'Strength',
    description:
        'A Line of strong wind 60 feet long and 10 feet wide blasts from you in a direction you choose for the spell\'s duration. Each creature that starts its turn in the Line must succeed on a Str save or be pushed 15 feet away from you in a direction following the Line. Any creature in the Line must spend 2 feet of movement for every 1 foot it moves when moving closer to you. The gust disperses gas or vapor and extinguishes candles, torches, and similar unprotected flames.',
  ),
  _spell(
    name: 'Knock',
    level: 2,
    school: 'Transmutation',
    castTime: 'Action',
    range: 60,
    components: [_v],
    duration: 'Instantaneous',
    classes: ['Bard', 'Sorcerer', 'Wizard'],
    description:
        'Choose an object that you can see within range. The object can be a door, a box, a chest, a set of manacles, a padlock, or another object that contains a mundane or magical means that prevents access. A target that is held shut by a mundane lock or that is stuck or barred becomes unlocked, unstuck, or unbarred. If the object has multiple locks, only one is unlocked. If you choose a target held shut with Arcane Lock, that spell is suppressed for 10 minutes. When you cast the spell, a loud knock, audible from as far away as 300 feet, emanates from the target.',
  ),
  _spell(
    name: 'Locate Object',
    level: 2,
    school: 'Divination',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'A forked twig',
    duration: '10 Minutes',
    classes: ['Bard', 'Cleric', 'Druid', 'Paladin', 'Ranger', 'Wizard'],
    concentration: true,
    description:
        'Describe or name an object that is familiar to you. You sense the direction to the object\'s location, as long as that object is within 1,000 feet of you. If the object is in motion, you know the direction of its movement. The spell can locate a specific object known to you, as long as you have seen it up close — within 30 feet — at least once. Alternatively, the spell can locate the nearest object of a particular kind. The spell is blocked by at least 2 feet of solid lead.',
  ),
  _spell(
    name: 'Magic Weapon',
    level: 2,
    school: 'Transmutation',
    castTime: 'Bonus Action',
    range: 'Touch',
    components: [_v, _s],
    duration: '1 Hour',
    classes: ['Paladin', 'Ranger', 'Sorcerer', 'Wizard'],
    description:
        'You touch a nonmagical weapon. Until the spell ends, that weapon becomes a magic weapon with a +1 bonus to attack rolls and damage rolls.\n\n*Using a Higher-Level Spell Slot.* The bonus increases to +2 with a level 4 spell slot, and to +3 with a level 6 spell slot.',
  ),
  _spell(
    name: 'Protection from Poison',
    level: 2,
    school: 'Abjuration',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s],
    duration: '1 Hour',
    classes: ['Cleric', 'Druid', 'Paladin', 'Ranger'],
    description:
        'You touch a creature. If it is poisoned, you neutralize the poison. If more than one poison afflicts the target, you neutralize one poison that you know is present, or you neutralize one at random. For the duration, the target has Advantage on saves against being poisoned, and it has Resistance to Poison damage.',
  ),
  _spell(
    name: 'Ray of Enfeeblement',
    level: 2,
    school: 'Necromancy',
    castTime: 'Action',
    range: 60,
    components: [_v, _s],
    duration: '1 Minute',
    classes: ['Warlock', 'Wizard'],
    concentration: true,
    attackType: 'Ranged',
    damageTypes: ['Necrotic'],
    description:
        'A black beam of enervating energy springs from your finger toward a creature within range. Make a ranged spell attack. *Hit:* The target deals only half damage with weapon attacks that use Strength until the spell ends. At the end of each of the target\'s turns, it can make a Constitution save against the spell. On a success, the spell ends.',
  ),
  _spell(
    name: 'Rope Trick',
    level: 2,
    school: 'Transmutation',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'Powdered corn extract and a twisted loop of parchment',
    duration: '1 Hour',
    classes: ['Wizard'],
    description:
        'You touch a length of rope that is up to 60 feet long. One end of the rope then rises into the air until the whole rope hangs perpendicular to the ground. At the upper end of the rope, an invisible entrance opens to an extradimensional space that lasts until the spell ends. The extradimensional space can be reached by climbing to the top of the rope. The space can hold as many as eight Medium or smaller creatures. The rope can be pulled into the space, making the rope disappear from view outside the space.',
  ),
  _spell(
    name: 'Shatter',
    level: 2,
    school: 'Evocation',
    castTime: 'Action',
    range: 60,
    components: [_v, _s, _m],
    material: 'A chip of mica',
    duration: 'Instantaneous',
    classes: ['Bard', 'Sorcerer', 'Wizard'],
    saveAbility: 'Constitution',
    damageTypes: ['Thunder'],
    description:
        'A loud ringing noise erupts from a point you choose within range. Each creature in a 10-foot-radius Sphere centered on that point must make a Con save: 3d8 Thunder damage on a fail, half on a success. A Construct has Disadvantage on the save. A nonmagical object that isn\'t worn or carried also takes the damage if it\'s in the spell\'s area.\n\n*Using a Higher-Level Spell Slot.* The damage increases by 1d8 for each spell slot level above 2.',
  ),

  // ─── More L3 Spells ──────────────────────────────────────────────────
  _spell(
    name: 'Bestow Curse',
    level: 3,
    school: 'Necromancy',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s],
    duration: '1 Minute',
    classes: ['Bard', 'Cleric', 'Wizard'],
    concentration: true,
    saveAbility: 'Wisdom',
    damageTypes: ['Necrotic'],
    description:
        'You touch a creature, which must succeed on a Wisdom save or become cursed for the duration. Choose one: target has Disadvantage on ability checks and saves with one chosen ability; target has Disadvantage on attack rolls against you; target must succeed on a Wisdom save at start of each turn or waste turn doing nothing; or your attacks and spells deal an extra 1d8 Necrotic damage to the target.',
  ),
  _spell(
    name: 'Clairvoyance',
    level: 3,
    school: 'Divination',
    castTime: '10 Minute',
    range: 5280,
    components: [_v, _s, _m],
    material:
        'A focus worth 100+ GP, either a jeweled horn for hearing or a glass eye for seeing',
    materialCostGp: 100,
    duration: '10 Minutes',
    classes: ['Bard', 'Cleric', 'Sorcerer', 'Wizard'],
    concentration: true,
    description:
        'You create an invisible sensor within 1 mile of you in a location familiar to you (a place you have visited or seen) or in an obvious location that is unfamiliar to you. The sensor remains in place for the duration, and it can\'t be attacked. When you cast the spell, choose seeing or hearing. You can use the chosen sense through the sensor as if you were in its space. You can take a Magic action to switch between seeing and hearing.',
  ),
  _spell(
    name: 'Create Food and Water',
    level: 3,
    school: 'Conjuration',
    castTime: 'Action',
    range: 30,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Cleric', 'Paladin'],
    description:
        'You create 45 pounds of food and 30 gallons of water on the ground or in containers within range, enough to sustain up to 15 Humanoids or five steeds for 24 hours. The food is bland but nourishing and spoils if uneaten after 24 hours. The water is clean and doesn\'t go bad.',
  ),
  _spell(
    name: 'Fear',
    level: 3,
    school: 'Illusion',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'A white feather or the heart of a hen',
    duration: '1 Minute',
    classes: ['Bard', 'Sorcerer', 'Warlock', 'Wizard'],
    concentration: true,
    saveAbility: 'Wisdom',
    conditions: ['Frightened'],
    description:
        'You project a phantasmal image of a creature\'s worst fears. Each creature in a 30-foot Cone must succeed on a Wisdom save or drop whatever it\'s holding and have the Frightened condition for the duration. While Frightened by this spell, a creature must take the Dash action and move away from you by the safest available route. If the creature ends its turn in a location where it doesn\'t have line of sight to you, the creature can make a Wisdom save. On a successful save, the spell ends for that creature.',
  ),
  _spell(
    name: 'Gaseous Form',
    level: 3,
    school: 'Transmutation',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'A bit of gauze and a wisp of smoke',
    duration: '1 Hour',
    classes: ['Sorcerer', 'Warlock', 'Wizard'],
    concentration: true,
    description:
        'You transform a willing creature you touch, along with everything it\'s wearing and carrying, into a misty cloud for the duration. The spell ends if the creature drops to 0 HP. An incorporeal creature isn\'t affected. While in this form, the target\'s only method of movement is a Fly Speed of 10 feet. The target can enter and occupy the space of another creature. The target has Resistance to nonmagical damage, and it has Advantage on Strength, Dex, and Con saves. The target can pass through small holes, narrow openings, and even mere cracks, though it treats liquids as solid surfaces. The target can\'t fall and remains hovering in the air even when stunned or otherwise incapacitated. While in the form of a misty cloud, the target can\'t talk or manipulate objects, and any objects it was carrying or holding can\'t be dropped, used, or otherwise interacted with.',
  ),
  _spell(
    name: 'Glyph of Warding',
    level: 3,
    school: 'Abjuration',
    castTime: '1 Hour',
    range: 'Touch',
    components: [_v, _s, _m],
    material:
        'Incense and powdered diamond worth 200+ GP, which the spell consumes',
    materialCostGp: 200,
    materialConsumed: true,
    duration: 'Until Dispelled',
    classes: ['Bard', 'Cleric', 'Wizard'],
    description:
        'When you cast this spell, you inscribe a glyph that harms other creatures, either upon a surface or within an object. The glyph triggers when a creature performs the action you specified. Choose Explosive Runes (3d8 damage of acid, cold, fire, lightning, or thunder, Dex save for half) or Spell Glyph (store a prepared spell of level 3 or lower; expended slot needed). The glyph is nearly invisible: an Investigation check (DC = your spell save DC) reveals it.',
  ),
  _spell(
    name: 'Magic Circle',
    level: 3,
    school: 'Abjuration',
    castTime: '1 Minute',
    range: 10,
    components: [_v, _s, _m],
    material:
        'Holy water or powdered silver and iron worth 100+ GP, which the spell consumes',
    materialCostGp: 100,
    materialConsumed: true,
    duration: '1 Hour',
    classes: ['Cleric', 'Paladin', 'Warlock', 'Wizard'],
    description:
        'You create a 10-foot-radius, 20-foot-tall Cylinder of magical energy centered on a point on the ground that you can see within range. Choose one or more of the following types of creatures: Celestials, Elementals, Fey, Fiends, or Undead. The circle affects creatures of those types in the following ways: they can\'t willingly enter the Cylinder by nonmagical means; they have Disadvantage on attack rolls against targets within the Cylinder; targets within the Cylinder can\'t be Charmed, Frightened, or possessed by them.\n\n*Using a Higher-Level Spell Slot.* The duration increases by 1 hour for each spell slot level above 3.',
  ),
  _spell(
    name: 'Mass Healing Word',
    level: 3,
    school: 'Abjuration',
    castTime: 'Bonus Action',
    range: 60,
    components: [_v],
    duration: 'Instantaneous',
    classes: ['Bard', 'Cleric'],
    description:
        'As you call out words of restoration, up to six creatures of your choice that you can see within range regain HP equal to 1d4 + your spellcasting ability modifier. This spell has no effect on Undead or Constructs.\n\n*Using a Higher-Level Spell Slot.* The healing increases by 1d4 for each spell slot level above 3.',
  ),
  _spell(
    name: 'Phantom Steed',
    level: 3,
    school: 'Illusion',
    castTime: '1 Minute',
    range: 30,
    components: [_v, _s],
    duration: '1 Hour',
    classes: ['Wizard'],
    ritual: true,
    description:
        'A Large quasi-real, horselike creature appears on the ground in an unoccupied space within range. You decide its appearance, but it is equipped with a saddle, bit, and bridle. Any of the equipment created by the spell vanishes in a puff of smoke if it is carried more than 10 feet away from the steed. For the duration, you or a creature you choose can ride the steed. The creature uses the statistics for a Riding Horse, except it has a Speed of 100 feet and can travel 13 miles per hour, or 10 miles per hour at a fast pace. When the spell ends, the steed gradually fades, giving the rider 1 minute to dismount.',
  ),
  _spell(
    name: 'Plant Growth',
    level: 3,
    school: 'Transmutation',
    castTime: 'Action',
    range: 150,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Bard', 'Druid', 'Ranger'],
    description:
        'This spell channels vitality into plants in a specific area. There are two possible uses: Overgrowth (causes a 100-foot-radius Sphere of plant growth, area becomes Difficult Terrain for 1 day; or 8 hours of casting time enriches an area for 1 year) or Enrichment (an area for 1 year, increasing harvest yield).',
  ),
  _spell(
    name: 'Protection from Energy',
    level: 3,
    school: 'Abjuration',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s],
    duration: '1 Hour',
    classes: ['Cleric', 'Druid', 'Ranger', 'Sorcerer', 'Wizard'],
    concentration: true,
    description:
        'For the duration, the willing creature you touch has Resistance to one damage type of your choice: Acid, Cold, Fire, Lightning, or Thunder.',
  ),
  _spell(
    name: 'Remove Curse',
    level: 3,
    school: 'Abjuration',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Cleric', 'Paladin', 'Warlock', 'Wizard'],
    description:
        'At your touch, all curses affecting one creature or object end. If the object is a cursed magic item, its curse remains, but the spell breaks its owner\'s attunement to the object so it can be removed or discarded.',
  ),
  _spell(
    name: 'Sending',
    level: 3,
    school: 'Divination',
    castTime: 'Action',
    range: 'Unlimited',
    components: [_v, _s, _m],
    material: 'A short piece of fine copper wire',
    duration: 'Instantaneous',
    classes: ['Bard', 'Cleric', 'Wizard'],
    description:
        'You send a short message of twenty-five words or less to a creature with which you are familiar. The creature hears the message in its mind, recognizes you as the sender if it knows you, and can answer in a like manner immediately. The spell enables creatures with Intelligence scores of at least 1 to understand the meaning of your message. You can send the message across any distance, even to other planes of existence, but if the target is on a different plane, there is a 5% chance that the message doesn\'t arrive.',
  ),
  _spell(
    name: 'Speak with Dead',
    level: 3,
    school: 'Necromancy',
    castTime: 'Action',
    range: 10,
    components: [_v, _s, _m],
    material: 'Burning incense',
    duration: '10 Minutes',
    classes: ['Bard', 'Cleric', 'Wizard'],
    description:
        'You grant the semblance of life and intelligence to a corpse of your choice within range, allowing it to answer the questions you pose. The corpse must still have a mouth, and it can\'t be Undead. The spell fails if the corpse was the target of this spell within the last 10 days. Until the spell ends, you can ask the corpse up to five questions. The corpse knows only what it knew in life, including the languages it knew. Answers are usually brief, cryptic, or repetitive, and the corpse is under no compulsion to offer a truthful answer if you are hostile to it or it recognizes you as an enemy.',
  ),
  _spell(
    name: 'Stinking Cloud',
    level: 3,
    school: 'Conjuration',
    castTime: 'Action',
    range: 90,
    components: [_v, _s, _m],
    material: 'A rotten egg or several skunk cabbage leaves',
    duration: '1 Minute',
    classes: ['Bard', 'Sorcerer', 'Wizard'],
    concentration: true,
    saveAbility: 'Constitution',
    description:
        'You create a 20-foot-radius Sphere of yellow, nauseating gas centered on a point within range. The cloud spreads around corners, and its area is Heavily Obscured. The cloud lingers in the air for the duration. Each creature that is completely within the cloud at the start of its turn must succeed on a Con save against being Poisoned. While Poisoned in this way, the creature is also Incapacitated. Creatures that don\'t need to breathe or are immune to Poison automatically succeed.',
  ),
  _spell(
    name: 'Tongues',
    level: 3,
    school: 'Divination',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _m],
    material: 'A small clay model of a ziggurat',
    duration: '1 Hour',
    classes: ['Bard', 'Cleric', 'Sorcerer', 'Warlock', 'Wizard'],
    description:
        'This spell grants the willing creature you touch the ability to understand any spoken language it hears. Moreover, when the target speaks, any creature that knows at least one language and can hear the target understands what it says.',
  ),
  _spell(
    name: 'Water Breathing',
    level: 3,
    school: 'Transmutation',
    castTime: 'Action',
    range: 30,
    components: [_v, _s, _m],
    material: 'A short reed or piece of straw',
    duration: '24 Hours',
    classes: ['Druid', 'Ranger', 'Sorcerer', 'Wizard'],
    ritual: true,
    description:
        'This spell grants up to ten willing creatures you can see within range the ability to breathe underwater until the spell ends. Affected creatures also retain their normal mode of respiration.',
  ),
  _spell(
    name: 'Wind Wall',
    level: 3,
    school: 'Evocation',
    castTime: 'Action',
    range: 120,
    components: [_v, _s, _m],
    material: 'A tiny fan and a feather of exotic origin',
    duration: '1 Minute',
    classes: ['Druid', 'Ranger'],
    concentration: true,
    saveAbility: 'Strength',
    damageTypes: ['Bludgeoning'],
    description:
        'A wall of strong wind rises from the ground at a point you choose within range. The wall is up to 50 feet long, 15 feet high, and 1 foot thick. The wall lasts for the duration. When the wall appears, each creature in its area must make a Str save: 3d8 Bludgeoning damage on a fail, half on a success. The strong wind keeps fog, smoke, and other gases at bay. Small or smaller flying creatures or objects can\'t pass through the wall. Loose, lightweight materials in the wall (paper, cloth, leaves) are blown upward. Arrows, bolts, and other ordinary projectiles launched at targets behind the wall are deflected upward and automatically miss.',
  ),

  // ─── More L4 Spells ──────────────────────────────────────────────────
  _spell(
    name: 'Arcane Eye',
    level: 4,
    school: 'Divination',
    castTime: 'Action',
    range: 30,
    components: [_v, _s, _m],
    material: 'A bit of bat fur',
    duration: '1 Hour',
    classes: ['Wizard'],
    concentration: true,
    description:
        'You create an invisible, magical eye within range that hovers in the air for the duration. You mentally receive visual information from the eye, which has Darkvision out to 30 feet. The eye can look in every direction. As a Magic action, you can move the eye up to 30 feet in any direction. There is no limit to how far away from you the eye can move, but it can\'t enter another plane. A solid barrier blocks the eye\'s movement, but the eye can pass through an opening as small as 1 inch in diameter.',
  ),
  _spell(
    name: 'Black Tentacles',
    level: 4,
    school: 'Conjuration',
    castTime: 'Action',
    range: 90,
    components: [_v, _s, _m],
    material: 'A piece of tentacle from a giant octopus or giant squid',
    duration: '1 Minute',
    classes: ['Wizard'],
    concentration: true,
    saveAbility: 'Dexterity',
    damageTypes: ['Bludgeoning'],
    conditions: ['Restrained'],
    description:
        'Squirming, ebony tentacles fill a 20-foot square on ground that you can see within range. For the duration, these tentacles turn the ground in the area into Difficult Terrain. When a creature enters the affected area for the first time on a turn or starts its turn there, the creature must succeed on a Dex save or take 3d6 Bludgeoning damage and have the Restrained condition. A creature that starts its turn in the area and is already Restrained takes 3d6 Bludgeoning damage. A Restrained creature can use its action to make a Strength or Dex check against your spell save DC, escaping on a success.',
  ),
  _spell(
    name: 'Death Ward',
    level: 4,
    school: 'Abjuration',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s],
    duration: '8 Hours',
    classes: ['Cleric', 'Paladin'],
    description:
        'You touch a creature and grant it a measure of protection from death. The first time the target would drop to 0 HP as a result of taking damage, the target instead drops to 1 HP, and the spell ends. If the spell is still in effect when the target is subjected to an effect that would kill it instantaneously without dealing damage, that effect is instead negated against the target, and the spell ends.',
  ),
  _spell(
    name: 'Dimension Door',
    level: 4,
    school: 'Conjuration',
    castTime: 'Action',
    range: 500,
    components: [_v],
    duration: 'Instantaneous',
    classes: ['Bard', 'Sorcerer', 'Warlock', 'Wizard'],
    description:
        'You teleport yourself from your current location to any other spot within range. You arrive at exactly the spot desired. It can be a place you can see, one you can visualize, or one you can describe by stating distance and direction. You can bring along objects as long as their weight doesn\'t exceed what you can carry. You can also bring one willing creature of your size or smaller who is carrying gear up to its carrying capacity. The creature must be within 5 feet of you when you cast this spell. If you would arrive in a place already occupied by an object or a creature, you and any creature traveling with you each take 4d6 Force damage, and the spell fails to teleport you.',
  ),
  _spell(
    name: 'Divination',
    level: 4,
    school: 'Divination',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s, _m],
    material:
        'Incense and a sacrificial offering appropriate to your religion, together worth 25+ GP',
    materialCostGp: 25,
    materialConsumed: true,
    duration: 'Instantaneous',
    classes: ['Cleric', 'Druid', 'Wizard'],
    ritual: true,
    description:
        'Your magic and an offering put you in contact with a god or god\'s servants. You ask one question concerning a specific goal, event, or activity to occur within 7 days. The GM offers a truthful reply, which might take the form of a short phrase, a cryptic rhyme, or an omen. If you cast the spell two or more times before finishing a Long Rest, there is a cumulative 25% chance for each casting after the first that you get no answer.',
  ),
  _spell(
    name: 'Faithful Hound',
    level: 4,
    school: 'Conjuration',
    castTime: 'Action',
    range: 30,
    components: [_v, _s, _m],
    material: 'A tiny silver whistle, a piece of bone, and a thread',
    duration: '8 Hours',
    classes: ['Wizard'],
    description:
        'You conjure a phantom watchdog in an unoccupied space that you can see within range, where it remains for the duration, until you dismiss it (no action required), or until you move more than 100 feet away from it. The hound is invisible to all creatures except you. While the hound is within 30 feet of the location where it was cast, it has the ability to detect Hidden creatures within that radius and barks an alarm. As a Magic action, you can mentally command the hound to make a melee attack with a +5 bonus to hit; *Hit:* 4d8 Piercing damage.',
  ),
  _spell(
    name: 'Fire Shield',
    level: 4,
    school: 'Evocation',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'A bit of phosphorus or a firefly',
    duration: '10 Minutes',
    classes: ['Druid', 'Sorcerer', 'Wizard'],
    damageTypes: ['Fire', 'Cold'],
    description:
        'Thin and wispy flames wreathe your body for the duration, shedding Bright Light in a 10-foot radius and Dim Light for an additional 10 feet. You can dismiss the flames as an action. Choose Warm Shield (Resistance to Cold damage) or Chill Shield (Resistance to Fire damage). When a creature within 5 feet of you hits you with a melee attack, the shield erupts: the attacker takes 2d8 damage of the chosen type (Fire for Warm Shield, Cold for Chill Shield).',
  ),
  _spell(
    name: 'Freedom of Movement',
    level: 4,
    school: 'Abjuration',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'A leather strap, bound around the arm or a similar appendage',
    duration: '1 Hour',
    classes: ['Bard', 'Cleric', 'Druid', 'Ranger'],
    description:
        'You touch a willing creature. For the duration, the target\'s movement is unaffected by Difficult Terrain, and spells and other magical effects can neither reduce the target\'s Speed nor cause the target to have the Paralyzed or Restrained condition. The target can also spend 5 feet of movement to automatically escape from nonmagical restraints, such as manacles or a creature that has it grappled. Finally, being underwater imposes no penalties on the target\'s movement or attacks.',
  ),
  _spell(
    name: 'Guardian of Faith',
    level: 4,
    school: 'Conjuration',
    castTime: 'Action',
    range: 30,
    components: [_v],
    duration: '8 Hours',
    classes: ['Cleric'],
    damageTypes: ['Radiant'],
    description:
        'A Large spectral guardian appears and hovers for the duration in an unoccupied space within range. The guardian occupies that space and is indistinct except for a gleaming sword and shield emblazoned with the symbol of your deity. Any creature hostile to you that moves to a space within 10 feet of the guardian for the first time on a turn must succeed on a Dex save: 20 Radiant damage on a fail, half on a success. The guardian vanishes when it has dealt a total of 60 damage.',
  ),
  _spell(
    name: 'Ice Storm',
    level: 4,
    school: 'Evocation',
    castTime: 'Action',
    range: 300,
    components: [_v, _s, _m],
    material: 'A pinch of dust and a few drops of water',
    duration: 'Instantaneous',
    classes: ['Druid', 'Sorcerer', 'Wizard'],
    saveAbility: 'Dexterity',
    damageTypes: ['Bludgeoning', 'Cold'],
    description:
        'A hail of rock-hard ice pounds to the ground in a 20-foot-radius, 40-foot-tall Cylinder centered on a point within range. Each creature in the Cylinder must make a Dex save: 2d8 Bludgeoning + 4d6 Cold damage on a fail, half on a success. Hailstones turn the storm\'s area of effect into Difficult Terrain until the end of your next turn.\n\n*Using a Higher-Level Spell Slot.* The Bludgeoning damage increases by 1d8 for each spell slot level above 4.',
  ),
  _spell(
    name: 'Locate Creature',
    level: 4,
    school: 'Divination',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'A bit of fur from a bloodhound',
    duration: '1 Hour',
    classes: ['Bard', 'Cleric', 'Druid', 'Paladin', 'Ranger', 'Wizard'],
    concentration: true,
    description:
        'Describe or name a creature familiar to you. You sense the direction to the creature\'s location, as long as that creature is within 1,000 feet of you. If the creature is moving, you know the direction of its movement. The spell can locate a specific creature known to you or the nearest creature of a specific kind, provided you have seen such a creature up close — within 30 feet — at least once. If the creature is in a different form, the spell doesn\'t locate it. Running water at least 10 feet wide blocks the spell.',
  ),
  _spell(
    name: 'Phantasmal Killer',
    level: 4,
    school: 'Illusion',
    castTime: 'Action',
    range: 120,
    components: [_v, _s],
    duration: '1 Minute',
    classes: ['Bard', 'Wizard'],
    concentration: true,
    saveAbility: 'Wisdom',
    damageTypes: ['Psychic'],
    conditions: ['Frightened'],
    description:
        'You tap into the nightmares of a creature you can see within range and create an illusory manifestation of its deepest fears. The target must make a Wisdom save: on a fail, it has the Frightened condition for the duration. At the end of each of its turns, the target must succeed on another Wisdom save or take 4d10 Psychic damage. On a successful save, the spell ends.',
  ),
  _spell(
    name: 'Resilient Sphere',
    level: 4,
    school: 'Abjuration',
    castTime: 'Action',
    range: 30,
    components: [_v, _s, _m],
    material:
        'A hemispherical piece of clear crystal and a matching piece of gum arabic',
    duration: '1 Minute',
    classes: ['Wizard'],
    concentration: true,
    saveAbility: 'Dexterity',
    description:
        'A sphere of shimmering force encloses a creature or object of Large size or smaller within range. An unwilling creature must make a Dex save. On a failed save, the creature is enclosed for the duration. Nothing — not physical objects, energy, or other spell effects — can pass through the barrier, in or out, though a creature in the sphere can breathe there. The sphere is immune to all damage, and a creature or object inside can\'t be damaged by attacks or effects originating from outside, nor can a creature inside the sphere damage anything outside it. The sphere is weightless and just large enough to contain the creature or object inside. An enclosed creature can use its action to push against the sphere\'s walls and thus roll the sphere up to half the creature\'s Speed.',
  ),

  // ─── More L5 Spells ──────────────────────────────────────────────────
  _spell(
    name: 'Animate Objects',
    level: 5,
    school: 'Transmutation',
    castTime: 'Action',
    range: 120,
    components: [_v, _s],
    duration: '1 Minute',
    classes: ['Bard', 'Sorcerer', 'Wizard'],
    concentration: true,
    description:
        'Objects come to life at your command. Choose up to ten nonmagical objects within range that aren\'t being worn or carried, aren\'t fixed to a surface, and aren\'t Gargantuan. Tiny: AC 18, HP 20, attack +8 / 1d4+4. Small: AC 16, HP 25, attack +6 / 1d8+2. Medium: AC 13, HP 40, attack +5 / 2d6+1. Large: AC 10, HP 50, attack +6 / 2d10+2. Huge: AC 10, HP 80, attack +8 / 2d12+4. Each object becomes a creature under your control, and you can use a Bonus Action to mentally command any creature you made.',
  ),
  _spell(
    name: 'Commune',
    level: 5,
    school: 'Divination',
    castTime: '1 Minute',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'Incense',
    duration: '1 Minute',
    classes: ['Cleric'],
    ritual: true,
    description:
        'You contact your deity or a divine proxy and ask up to three questions that can be answered with a yes or no. You must ask your questions before the spell ends. You receive a correct answer for each question. Divine beings aren\'t necessarily omniscient, so you might receive "unclear" as an answer if a question pertains to information that lies beyond the deity\'s knowledge. If you cast the spell two or more times before finishing a Long Rest, there is a cumulative 25% chance for each casting after the first that you get no answer.',
  ),
  _spell(
    name: 'Conjure Elemental',
    level: 5,
    school: 'Conjuration',
    castTime: 'Action',
    range: 60,
    components: [_v, _s],
    duration: '10 Minutes',
    classes: ['Druid', 'Wizard'],
    concentration: true,
    description:
        'You call forth an elemental servant. Choose an area of air, earth, fire, or water within range that fills a 10-foot Cube and is empty of creatures and objects. An elemental of CR 5 or lower appropriate to the area you chose appears in an unoccupied space within 10 feet of it. The elemental disappears when it drops to 0 HP or when the spell ends.',
  ),
  _spell(
    name: 'Contact Other Plane',
    level: 5,
    school: 'Divination',
    castTime: '1 Minute',
    range: 'Self',
    components: [_v],
    duration: '1 Minute',
    classes: ['Warlock', 'Wizard'],
    ritual: true,
    saveAbility: 'Intelligence',
    description:
        'You mentally contact a demigod, the spirit of a long-dead sage, or some other mysterious entity from another plane. Contacting this extraplanar intelligence can strain or even break your mind. When you cast this spell, make an Intelligence save (DC 15). On a failure, you take 6d6 Psychic damage and have the Insanity condition until you finish a Long Rest. On a successful save, you can ask the entity up to five questions before the spell ends. You must ask your questions verbally, and the GM answers each one with one word: yes, no, maybe, never, irrelevant, or unclear.',
  ),
  _spell(
    name: 'Dispel Evil and Good',
    level: 5,
    school: 'Abjuration',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'Holy water or powdered silver and iron',
    duration: '1 Minute',
    classes: ['Cleric', 'Paladin'],
    concentration: true,
    description:
        'Shimmering energy surrounds and protects you from Aberrations, Celestials, Elementals, Fey, Fiends, and Undead. For the duration, those creatures have Disadvantage on attack rolls against you. You can end the spell early by using either of the following special functions: Break Enchantment (touch a creature you can see that is Charmed, Frightened, or Possessed by such a creature; the target is no longer affected) or Dismissal (target a single such creature within 5 feet that you can see; the target makes a Charisma save or is sent back to its native plane).',
  ),
  _spell(
    name: 'Flame Strike',
    level: 5,
    school: 'Evocation',
    castTime: 'Action',
    range: 60,
    components: [_v, _s, _m],
    material: 'Pinch of sulfur',
    duration: 'Instantaneous',
    classes: ['Cleric'],
    saveAbility: 'Dexterity',
    damageTypes: ['Fire', 'Radiant'],
    description:
        'A vertical column of divine fire roars down from the heavens in a location you specify within range. Each creature in a 10-foot-radius, 40-foot-high Cylinder centered on a point within range must make a Dex save: 4d6 Fire damage and 4d6 Radiant damage on a fail, half on a success.\n\n*Using a Higher-Level Spell Slot.* The Fire damage or the Radiant damage (your choice) increases by 1d6 for each spell slot level above 5.',
  ),
  _spell(
    name: 'Geas',
    level: 5,
    school: 'Enchantment',
    castTime: '1 Minute',
    range: 60,
    components: [_v],
    duration: '30 Days',
    classes: ['Bard', 'Cleric', 'Druid', 'Paladin', 'Wizard'],
    saveAbility: 'Wisdom',
    damageTypes: ['Psychic'],
    description:
        'You place a magical command on a creature that you can see within range, forcing it to carry out some service or refrain from some action or course of activity as you decide. If the creature can understand you, it must succeed on a Wisdom save or be Charmed by you for the duration. While Charmed, the creature takes 5d10 Psychic damage each time it acts in a manner directly counter to your instructions, but no more than once each day.\n\n*Using a Higher-Level Spell Slot.* The duration increases: 1 year (level 7), permanent until dispelled (level 9).',
  ),
  _spell(
    name: 'Insect Plague',
    level: 5,
    school: 'Conjuration',
    castTime: 'Action',
    range: 300,
    components: [_v, _s, _m],
    material:
        'A few grains of sugar, some kernels of grain, and a smear of fat',
    duration: '10 Minutes',
    classes: ['Cleric', 'Druid', 'Sorcerer'],
    concentration: true,
    saveAbility: 'Constitution',
    damageTypes: ['Piercing'],
    description:
        'Swarming, biting locusts fill a 20-foot-radius Sphere centered on a point within range. The Sphere spreads around corners. The Sphere remains for the duration, and its area is Lightly Obscured. The Sphere\'s area is Difficult Terrain. When the area appears, each creature in it must make a Con save: 4d10 Piercing damage on a fail, half on a success. A creature must also make this save when it enters the spell\'s area for the first time on a turn or ends its turn there.\n\n*Using a Higher-Level Spell Slot.* The damage increases by 1d10 for each spell slot level above 5.',
  ),
  _spell(
    name: 'Legend Lore',
    level: 5,
    school: 'Divination',
    castTime: '10 Minute',
    range: 'Self',
    components: [_v, _s, _m],
    material:
        'Incense worth 250+ GP, which the spell consumes, and four ivory strips worth 50+ GP each',
    materialCostGp: 250,
    materialConsumed: true,
    duration: 'Instantaneous',
    classes: ['Bard', 'Cleric', 'Wizard'],
    description:
        'Name or describe a person, place, or object. The spell brings to your mind a brief summary of the significant lore about the thing you named. The lore might consist of current tales, forgotten stories, or even secret lore that has never been widely known. If the thing you named isn\'t of legendary importance, you gain no information.',
  ),
  _spell(
    name: 'Modify Memory',
    level: 5,
    school: 'Enchantment',
    castTime: 'Action',
    range: 30,
    components: [_v, _s],
    duration: '1 Minute',
    classes: ['Bard', 'Wizard'],
    concentration: true,
    saveAbility: 'Wisdom',
    description:
        'You attempt to reshape another creature\'s memories. One creature that you can see must make a Wisdom save. If you are fighting the creature, it has Advantage on the save. On a failed save, the target has the Charmed condition for the duration. While Charmed in this way, the target is Incapacitated and unaware of its surroundings. While the target is Charmed, you can affect its memory of an event that it experienced within the last 24 hours and that lasted no more than 10 minutes.',
  ),
  _spell(
    name: 'Passwall',
    level: 5,
    school: 'Transmutation',
    castTime: 'Action',
    range: 30,
    components: [_v, _s, _m],
    material: 'A pinch of sesame seeds',
    duration: '1 Hour',
    classes: ['Wizard'],
    description:
        'A passage appears at a point of your choice that you can see on a wooden, plaster, or stone surface within range. The passage is 5 feet wide, 8 feet tall, and 20 feet deep. The passage creates no instability in a structure surrounding it. When the opening disappears, any creatures or objects still in the passage created by the spell are safely ejected to an unoccupied space nearest to the surface.',
  ),
  _spell(
    name: 'Planar Binding',
    level: 5,
    school: 'Abjuration',
    castTime: '1 Hour',
    range: 60,
    components: [_v, _s, _m],
    material: 'A jewel worth 1,000+ GP, which the spell consumes',
    materialCostGp: 1000,
    materialConsumed: true,
    duration: '24 Hours',
    classes: ['Bard', 'Cleric', 'Druid', 'Warlock', 'Wizard'],
    saveAbility: 'Charisma',
    description:
        'With this spell, you attempt to bind a Celestial, an Elemental, a Fey, or a Fiend to your service. The creature must be within range for the entire casting. At the end of the casting, the target must succeed on a Charisma save or be bound to serve you for the duration. If the creature was summoned or created by another spell, that spell\'s duration is extended to match this one. A bound creature must follow your instructions to the best of its ability.',
  ),
  _spell(
    name: 'Seeming',
    level: 5,
    school: 'Illusion',
    castTime: 'Action',
    range: 30,
    components: [_v, _s],
    duration: '8 Hours',
    classes: ['Bard', 'Sorcerer', 'Wizard'],
    saveAbility: 'Charisma',
    description:
        'This spell allows you to change the appearance of any number of creatures that you can see within range. You give each target you choose a new, illusory appearance. An unwilling target can make a Charisma save and, if it succeeds, is unaffected by this spell. The illusion lasts for the duration. The spell doesn\'t change perceived sound, smell, or other sensory effects. A creature can use a Study action to physically inspect a target and discern that it is disguised; on a successful Investigation check (DC = your spell save DC), the creature is no longer fooled.',
  ),
  _spell(
    name: 'Tree Stride',
    level: 5,
    school: 'Conjuration',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s],
    duration: '1 Minute',
    classes: ['Druid', 'Ranger'],
    concentration: true,
    description:
        'You gain the ability to enter a tree and move from inside it to inside another tree of the same kind within 500 feet. Both trees must be living and at least the same size as you. You must use 5 feet of movement to enter a tree. You instantly know the location of all other trees of the same kind within 500 feet and can step from one tree to another by spending 5 feet of movement. You appear in a spot of your choice within 5 feet of the destination tree. You can use this transportation ability once per round for the duration.',
  ),
  _spell(
    name: 'Wall of Stone',
    level: 5,
    school: 'Evocation',
    castTime: 'Action',
    range: 120,
    components: [_v, _s, _m],
    material: 'A small block of granite',
    duration: '10 Minutes',
    classes: ['Druid', 'Sorcerer', 'Wizard'],
    concentration: true,
    description:
        'A nonmagical wall of solid stone springs into existence at a point you choose within range. The wall is 6 inches thick and is composed of ten 10-foot-by-10-foot panels. Each panel must be contiguous with at least one other panel. The wall lasts for the duration. If the wall cuts through a creature\'s space when it appears, the creature is pushed to one side of the wall (the creature\'s choice). If the spell\'s duration expires while you maintain Concentration, the wall becomes permanent and can\'t be dispelled. Otherwise, the wall disappears when the spell ends. The wall can be damaged and breached normally (AC 15, 30 HP per 10-foot section, immune to Poison and Psychic damage).',
  ),

  // ─── L6 Spells ──────────────────────────────────────────────────────
  _spell(
    name: 'Chain Lightning',
    level: 6,
    school: 'Evocation',
    castTime: 'Action',
    range: 150,
    components: [_v, _s, _m],
    material:
        'A bit of fur, three silver pins, and a rod of amber, crystal, or glass',
    duration: 'Instantaneous',
    classes: ['Sorcerer', 'Wizard'],
    saveAbility: 'Dexterity',
    damageTypes: ['Lightning'],
    description:
        'You unleash a stroke of lightning that arcs toward a target of your choice within range. Three bolts then leap from that target to as many as three other targets, each of which must be within 30 feet of the first. A target can be a creature or object and can be targeted by only one of the bolts. Each target must make a Dex save: 10d8 Lightning damage on a fail, half on a success.\n\n*Using a Higher-Level Spell Slot.* One additional bolt leaps from the first target to another target for each spell slot level above 6.',
  ),
  _spell(
    name: 'Circle of Death',
    level: 6,
    school: 'Necromancy',
    castTime: 'Action',
    range: 150,
    components: [_v, _s, _m],
    material: 'The powder of a crushed black pearl worth 500+ GP',
    materialCostGp: 500,
    duration: 'Instantaneous',
    classes: ['Sorcerer', 'Warlock', 'Wizard'],
    saveAbility: 'Constitution',
    damageTypes: ['Necrotic'],
    description:
        'A sphere of negative energy ripples out in a 60-foot-radius Sphere from a point within range. Each creature in the area must make a Con save: 8d6 Necrotic damage on a fail, half on a success.\n\n*Using a Higher-Level Spell Slot.* The damage increases by 2d6 for each spell slot level above 6.',
  ),
  _spell(
    name: 'Eyebite',
    level: 6,
    school: 'Necromancy',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s],
    duration: '1 Minute',
    classes: ['Bard', 'Sorcerer', 'Warlock', 'Wizard'],
    concentration: true,
    saveAbility: 'Wisdom',
    conditions: ['Frightened', 'Unconscious'],
    description:
        'For the duration, your eyes become an inky void. One creature of your choice within 60 feet that you can see must succeed on a Wisdom save or be afflicted with one of the following effects: Asleep (target falls Unconscious; wakes if it takes damage or someone uses an action to shake it awake), Panicked (target is Frightened of you for the duration; must take Dash and move at least 30 feet away each turn), Sickened (target has Disadvantage on attack rolls and ability checks).',
  ),
  _spell(
    name: 'Globe of Invulnerability',
    level: 6,
    school: 'Abjuration',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'A glass or crystal bead that shatters when the spell ends',
    duration: '1 Minute',
    classes: ['Sorcerer', 'Wizard'],
    concentration: true,
    description:
        'An immobile, faintly shimmering barrier springs into existence in a 10-foot radius around you and remains for the duration. Any spell of level 5 or lower cast from outside the barrier can\'t affect creatures or objects within it, even if the spell is cast using a higher-level spell slot. Such a spell can target creatures and objects within the barrier, but the spell has no effect on them. Similarly, the area within the barrier is excluded from the areas affected by such spells.\n\n*Using a Higher-Level Spell Slot.* The barrier blocks spells of one level higher for each spell slot level above 6.',
  ),
  _spell(
    name: 'Harm',
    level: 6,
    school: 'Necromancy',
    castTime: 'Action',
    range: 60,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Cleric'],
    saveAbility: 'Constitution',
    damageTypes: ['Necrotic'],
    description:
        'You unleash a virulent disease on a creature you can see within range. The target must make a Con save: 14d6 Necrotic damage on a fail, half on a success. The damage can\'t reduce the target\'s HP below 1. If the target fails the save, its HP maximum is reduced by an amount equal to the Necrotic damage taken. This reduction lasts until the target finishes a Long Rest. The target dies if its HP maximum is reduced to 0.',
  ),
  _spell(
    name: 'Heroes\' Feast',
    level: 6,
    school: 'Conjuration',
    castTime: '10 Minute',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'A gem-encrusted bowl worth 1,000+ GP, which the spell consumes',
    materialCostGp: 1000,
    materialConsumed: true,
    duration: 'Instantaneous',
    classes: ['Bard', 'Cleric', 'Druid'],
    description:
        'You bring forth a great feast, including magnificent food and drink. The feast takes 1 hour to consume and disappears at the end of that time, and the beneficial effects don\'t set in until this hour is over. Up to twelve creatures can partake of the feast. A creature that partakes of the feast gains several benefits: it is cured of all diseases and Poisoned conditions, becomes immune to Poison damage and being Frightened, and makes all Wisdom saves with Advantage. Its HP maximum also increases by 2d10, and it gains the same number of HP. These benefits last for 24 hours.',
  ),
  _spell(
    name: 'Magic Jar',
    level: 6,
    school: 'Necromancy',
    castTime: '1 Minute',
    range: 'Self',
    components: [_v, _s, _m],
    material:
        'A gem, crystal, reliquary, or some other ornamental container worth 500+ GP',
    materialCostGp: 500,
    duration: 'Until Dispelled',
    classes: ['Wizard'],
    saveAbility: 'Charisma',
    description:
        'Your body falls into a catatonic state as your soul leaves it and enters the container you used as the spell\'s Material component. While your soul resides in the container, you can take a Magic action to attempt to possess any Humanoid within 100 feet that you can see. The target must succeed on a Charisma save or be possessed; you can\'t be possessed by a target that has died, and you are aware of any creature in the area that has been possessed by another spell. The target\'s soul is transported to the container; while there, it can\'t be reawakened to its body, and it has the Incapacitated condition.',
  ),
  _spell(
    name: 'Mass Suggestion',
    level: 6,
    school: 'Enchantment',
    castTime: 'Action',
    range: 60,
    components: [_v, _m],
    material:
        'A snake\'s tongue and a piece of honeycomb or a drop of sweet oil',
    duration: '24 Hours',
    classes: ['Bard', 'Sorcerer', 'Wizard'],
    saveAbility: 'Wisdom',
    description:
        'You suggest a course of activity (limited to a sentence or two) and magically influence up to twelve creatures of your choice that you can see within range, and that can hear and understand you. Creatures that can\'t be Charmed are immune to this effect. The suggestion must be worded in such a manner as to make the course of action sound reasonable. Asking the creature to stab itself or impale itself on a spear, throw itself onto a campfire, or otherwise harm itself ends the spell.',
  ),
  _spell(
    name: 'Move Earth',
    level: 6,
    school: 'Transmutation',
    castTime: 'Action',
    range: 120,
    components: [_v, _s, _m],
    material:
        'An iron blade and a small bag containing a mixture of soils — clay, loam, and sand',
    duration: '2 Hours',
    classes: ['Druid', 'Sorcerer', 'Wizard'],
    concentration: true,
    description:
        'Choose an area of terrain no larger than 40 feet on a side within range. You can reshape dirt, sand, or clay in the area in any manner you choose for the duration. You can raise or lower the area\'s elevation, create or fill in a trench, erect or flatten a wall, or form a pillar. The extent of any such changes can\'t exceed half the area\'s largest dimension. Because the terrain\'s transformation occurs slowly, creatures in the area can\'t usually be trapped or injured by the ground\'s movement.',
  ),
  _spell(
    name: 'Sunbeam',
    level: 6,
    school: 'Evocation',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'A magnifying glass',
    duration: '1 Minute',
    classes: ['Cleric', 'Druid', 'Sorcerer', 'Wizard'],
    concentration: true,
    saveAbility: 'Constitution',
    damageTypes: ['Radiant'],
    conditions: ['Blinded'],
    description:
        'A beam of brilliant light flashes out from your hand in a 5-foot-wide, 60-foot Line. Each creature in the Line must make a Con save: 6d8 Radiant damage and Blinded until your next turn on a fail, half damage on a success. Until the spell ends, you can take a Magic action on each of your turns to create a new Line of radiance. For the duration, a mote of brilliant radiance shines in your hand. It sheds Bright Light in a 30-foot radius and Dim Light for an additional 30 feet.',
  ),
  _spell(
    name: 'True Seeing',
    level: 6,
    school: 'Divination',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material:
        'An ointment for the eyes that costs 25+ GP, is made from mushroom powder, saffron, and fat, and is consumed by the spell',
    materialCostGp: 25,
    materialConsumed: true,
    duration: '1 Hour',
    classes: ['Bard', 'Cleric', 'Sorcerer', 'Warlock', 'Wizard'],
    description:
        'This spell gives the willing creature you touch the ability to see things as they actually are. For the duration, the creature has Truesight, notices secret doors hidden by magic, and can see into the Ethereal Plane, all out to a range of 120 feet.',
  ),
  _spell(
    name: 'Wall of Ice',
    level: 6,
    school: 'Evocation',
    castTime: 'Action',
    range: 120,
    components: [_v, _s, _m],
    material: 'A small piece of quartz',
    duration: '10 Minutes',
    classes: ['Wizard'],
    concentration: true,
    saveAbility: 'Dexterity',
    damageTypes: ['Cold'],
    description:
        'You create a wall of ice on a solid surface within range. You can form it into a hemispherical dome or a flat surface. As a flat surface, the wall is up to 10 feet thick and consists of ten 10-foot-square panels (must be contiguous). The wall lasts for the duration and is opaque. When the wall appears, each creature in its area must make a Dex save: 10d6 Cold damage on a fail, half on a success. The wall is an object; each 10-foot section has AC 12 and 30 HP. Reducing a 10-foot section to 0 HP destroys it and leaves behind a 5-foot-thick sheet of frigid air in the space the wall occupied. A creature moving through the sheet must succeed on a Con save (DC = your spell save DC) or take 5d6 Cold damage.\n\n*Using a Higher-Level Spell Slot.* The damage increases by 2d6 for each spell slot level above 6.',
  ),

  // ─── L7 Spells ──────────────────────────────────────────────────────
  _spell(
    name: 'Conjure Celestial',
    level: 7,
    school: 'Conjuration',
    castTime: 'Action',
    range: 90,
    components: [_v, _s],
    duration: '10 Minutes',
    classes: ['Cleric'],
    concentration: true,
    description:
        'You summon a Celestial of CR 4 or lower, which appears in an unoccupied space that you can see within range. The Celestial disappears when it drops to 0 HP or when the spell ends.\n\n*Using a Higher-Level Spell Slot.* The CR increases by 1 for each spell slot level above 7.',
  ),
  _spell(
    name: 'Delayed Blast Fireball',
    level: 7,
    school: 'Evocation',
    castTime: 'Action',
    range: 150,
    components: [_v, _s, _m],
    material: 'A tiny ball of bat guano and sulfur',
    duration: '1 Minute',
    classes: ['Sorcerer', 'Wizard'],
    concentration: true,
    saveAbility: 'Dexterity',
    damageTypes: ['Fire'],
    description:
        'A beam of yellow light flashes from your pointing finger, then condenses to linger at a chosen point within range as a glowing bead for the duration. When the spell ends, either because your Concentration is broken or because you decide to end it, the bead blossoms with a low roar into an explosion of flame that spreads around corners. Each creature in a 20-foot-radius Sphere centered on that point must make a Dex save: 12d6 Fire damage on a fail, half on a success. If the glowing bead is touched before the spell ends, the creature touching it must make a Dex save. The damage increases by 1d6 for each round the bead has lingered.',
  ),
  _spell(
    name: 'Etherealness',
    level: 7,
    school: 'Conjuration',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s],
    duration: '8 Hours',
    classes: ['Bard', 'Cleric', 'Sorcerer', 'Warlock', 'Wizard'],
    description:
        'You step into the border regions of the Ethereal Plane, in the area where it overlaps with your current plane. You remain in the Border Ethereal for the duration or until you use your action to dismiss the spell. During this time, you can move in any direction. If you move up or down, every foot of movement costs an extra foot. You can see and hear the plane you originated from, but everything there looks gray, and you can\'t see anything more than 60 feet away. While on the Ethereal Plane, you can affect and be affected only by other creatures on that plane. Creatures that aren\'t on the Ethereal Plane can\'t perceive you and can\'t interact with you, unless a special ability or magic has given them the ability to do so.',
  ),
  _spell(
    name: 'Forcecage',
    level: 7,
    school: 'Evocation',
    castTime: 'Action',
    range: 100,
    components: [_v, _s, _m],
    material: 'Ruby dust worth 1,500+ GP, which the spell consumes',
    materialCostGp: 1500,
    materialConsumed: true,
    duration: '1 Hour',
    concentration: true,
    classes: ['Bard', 'Warlock', 'Wizard'],
    saveAbility: 'Charisma',
    description:
        'An immobile, invisible, cube-shaped prison composed of magical force springs into existence around an area you choose within range. The prison can be a Cage or a Solid Box. As a Cage, the prison can be up to 20 feet on a side and is made from 1/2-inch-diameter bars spaced 1/2 inch apart. As a Solid Box, the prison can be up to 10 feet on a side and creates a solid barrier. A creature inside the cage can\'t leave it by nonmagical means. If the creature tries to use teleportation or interplanar travel, it must make a Charisma save. On a failure, the creature can\'t use that magic to leave the cage. The cage doesn\'t prevent line of sight (in cage form), but a Solid Box does. Spells and other magical effects can\'t extend through the cage or be cast through it.',
  ),
  _spell(
    name: 'Plane Shift',
    level: 7,
    school: 'Conjuration',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material:
        'A forked, metal rod worth 250+ GP, attuned to a particular plane of existence',
    materialCostGp: 250,
    duration: 'Instantaneous',
    classes: ['Cleric', 'Druid', 'Sorcerer', 'Warlock', 'Wizard'],
    saveAbility: 'Charisma',
    description:
        'You and up to eight willing creatures who link hands in a circle are transported to a different plane of existence. You can specify a target destination in general terms, and you appear in or near that destination. Alternatively, if you know the sigil sequence of a teleportation circle on another plane of existence, this spell can take you to that circle. You can also use this spell to banish an unwilling creature to another plane. Choose a creature within reach and make a melee spell attack against it. *Hit:* The creature must succeed on a Charisma save or be transported to a random location on the plane of existence you specify.',
  ),
  _spell(
    name: 'Prismatic Spray',
    level: 7,
    school: 'Evocation',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Bard', 'Sorcerer', 'Wizard'],
    saveAbility: 'Dexterity',
    description:
        'Eight multicolored rays of light flash from your hand. Each ray is a different color and has a different power and purpose. Each creature in a 60-foot Cone must make a Dex save. For each target, roll a d8 to determine the ray color: 1 Red (10d6 Fire), 2 Orange (10d6 Acid), 3 Yellow (10d6 Lightning), 4 Green (10d6 Poison), 5 Blue (10d6 Cold), 6 Indigo (Restrained, save ends), 7 Violet (Blinded; turn back at start of next turn or be transported to another plane), 8 Special (target struck by two rays — roll twice more, ignoring 8s).',
  ),
  _spell(
    name: 'Regenerate',
    level: 7,
    school: 'Transmutation',
    castTime: '1 Minute',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'A prayer wheel and holy water',
    duration: '1 Hour',
    classes: ['Bard', 'Cleric', 'Druid'],
    description:
        'You touch a creature and stimulate its natural healing ability. The target regains 4d8 + 15 HP. For the duration, the target regains 1 HP at the start of each of its turns (10 HP per minute). The target\'s severed body members (fingers, legs, tails, and so on), if any, are restored after 2 minutes. If you have the severed part and hold it to the stump, the spell instantaneously causes the limb to knit to the stump.',
  ),
  _spell(
    name: 'Resurrection',
    level: 7,
    school: 'Necromancy',
    castTime: '1 Hour',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'A diamond worth 1,000+ GP, which the spell consumes',
    materialCostGp: 1000,
    materialConsumed: true,
    duration: 'Instantaneous',
    classes: ['Bard', 'Cleric'],
    description:
        'You touch a dead creature that has been dead for no more than a century, that didn\'t die of old age, and that isn\'t Undead. If its soul is free and willing, the target returns to life with all its HP. This spell neutralizes any poisons and cures normal diseases afflicting the creature when it died. It doesn\'t, however, remove magical diseases, curses, and the like; if these aren\'t removed prior to casting the spell, they take effect when the creature returns to life.',
  ),
  _spell(
    name: 'Reverse Gravity',
    level: 7,
    school: 'Transmutation',
    castTime: 'Action',
    range: 100,
    components: [_v, _s, _m],
    material: 'A lodestone and iron filings',
    duration: '1 Minute',
    classes: ['Druid', 'Sorcerer', 'Wizard'],
    concentration: true,
    saveAbility: 'Dexterity',
    description:
        'This spell reverses gravity in a 50-foot-radius, 100-foot-high Cylinder centered on a point within range. All creatures and objects that aren\'t somehow anchored to the ground in the area fall upward and reach the top of the area when you cast this spell. A creature can make a Dex save to grab onto a fixed object it can reach, thus avoiding the fall. If some solid object (such as a ceiling) is encountered in this fall, falling objects and creatures strike it just as they would during a normal downward fall. When the spell ends, affected objects and creatures fall back down.',
  ),
  _spell(
    name: 'Symbol',
    level: 7,
    school: 'Abjuration',
    castTime: '1 Minute',
    range: 'Touch',
    components: [_v, _s, _m],
    material:
        'Mercury, phosphorus, and powdered diamond and opal worth 1,000+ GP, which the spell consumes',
    materialCostGp: 1000,
    materialConsumed: true,
    duration: 'Until Dispelled',
    classes: ['Bard', 'Cleric', 'Druid', 'Wizard'],
    description:
        'When you cast this spell, you inscribe a harmful glyph either on a surface or within an object that can be closed. You decide what triggers the glyph when you cast the spell. Choose: Death (10d10 Necrotic), Discord (creatures bicker for 1 minute), Fear (Frightened for 1 minute), Hopelessness (target overwhelmed with despair), Insanity (target confused), Pain (Incapacitated by waves of pain), Sleep (Unconscious 10 minutes), Stunning (Stunned for 1 minute). Each effect resolves with appropriate save DC.',
  ),

  // ─── L8 Spells ──────────────────────────────────────────────────────
  _spell(
    name: 'Antimagic Field',
    level: 8,
    school: 'Abjuration',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'A pinch of powdered iron or iron filings',
    duration: '1 Hour',
    classes: ['Cleric', 'Wizard'],
    concentration: true,
    description:
        'A 10-foot-radius invisible Sphere of antimagic surrounds you. This area is divorced from the magical energy that suffuses the multiverse. Within the sphere, spells can\'t be cast, summoned creatures disappear, and even magic items become mundane. Until the spell ends, the sphere moves with you, centered on you. Spells and other magical effects, except those created by an artifact or a deity, are suppressed in the sphere and can\'t protrude into it. A slot expended to cast a suppressed spell is consumed. Targeted effects don\'t affect targets in the sphere.',
  ),
  _spell(
    name: 'Animal Shapes',
    level: 8,
    school: 'Transmutation',
    castTime: 'Action',
    range: 30,
    components: [_v, _s],
    duration: '24 Hours',
    classes: ['Druid'],
    description:
        'Your magic turns others into beasts. Choose any number of willing creatures that you can see within range. Each target shape-shifts into a Large or smaller Beast of your choice that has a CR of 4 or lower. You can choose a different form for each target. On later turns, you can take a Magic action to transform the targets again. The transformation lasts for the duration or until the target ends it as a Bonus Action.',
  ),
  _spell(
    name: 'Control Weather',
    level: 8,
    school: 'Transmutation',
    castTime: '10 Minute',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'Burning incense and bits of earth and wood mixed in water',
    duration: '8 Hours',
    classes: ['Cleric', 'Druid', 'Wizard'],
    concentration: true,
    description:
        'You take control of the weather within 5 miles of you for the duration. You must be outdoors to cast this spell. When you cast the spell, the existing weather conditions are determined by the GM. After that, you can change the weather in any of three ways at the start of each turn (Precipitation, Temperature, Wind). It takes 1d4 × 10 minutes for the new conditions to take effect.',
  ),
  _spell(
    name: 'Demiplane',
    level: 8,
    school: 'Conjuration',
    castTime: 'Action',
    range: 60,
    components: [_s],
    duration: '1 Hour',
    classes: ['Sorcerer', 'Warlock', 'Wizard'],
    description:
        'You create a shadowy door on a flat solid surface that you can see within range. The door is large enough to allow Medium creatures to pass through unhindered. When opened, the door leads to a demiplane that appears to be an empty room 30 feet in each dimension, made of wood or stone. When the spell ends, the door disappears, and any creatures or objects inside the demiplane remain trapped there.',
  ),
  _spell(
    name: 'Dominate Monster',
    level: 8,
    school: 'Enchantment',
    castTime: 'Action',
    range: 60,
    components: [_v, _s],
    duration: '1 Hour',
    classes: ['Bard', 'Sorcerer', 'Warlock', 'Wizard'],
    concentration: true,
    saveAbility: 'Wisdom',
    conditions: ['Charmed'],
    description:
        'You attempt to beguile a creature that you can see within range. It must succeed on a Wisdom save or be Charmed by you for the duration. While the target is Charmed, you have a telepathic link with it as long as the two of you are on the same plane of existence. You can use this telepathic link to issue commands to the creature while you are conscious. Each time the target takes damage, it makes a new Wisdom save. On a successful save, the spell ends.',
  ),
  _spell(
    name: 'Earthquake',
    level: 8,
    school: 'Transmutation',
    castTime: 'Action',
    range: 500,
    components: [_v, _s, _m],
    material: 'A pinch of dirt, a piece of rock, and a lump of clay',
    duration: '1 Minute',
    classes: ['Cleric', 'Druid', 'Sorcerer'],
    concentration: true,
    saveAbility: 'Dexterity',
    damageTypes: ['Bludgeoning'],
    conditions: ['Prone'],
    description:
        'You create a seismic disturbance at a point on the ground that you can see within range. For the duration, an intense tremor rips through the ground in a 100-foot-radius circle centered on that point and shakes creatures and structures in contact with the ground there. The ground in the area becomes Difficult Terrain. Each creature on the ground that is concentrating must make a Con save (DC 10 + spell\'s save DC) or its Concentration is broken. When you cast the spell and at the end of each turn, each creature on the ground in the area must make a Dex save or be knocked Prone.',
  ),
  _spell(
    name: 'Holy Aura',
    level: 8,
    school: 'Abjuration',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'A tiny reliquary worth 1,000+ GP',
    materialCostGp: 1000,
    duration: '1 Minute',
    classes: ['Cleric'],
    concentration: true,
    saveAbility: 'Constitution',
    conditions: ['Blinded'],
    description:
        'Divine light washes out from you and coalesces in a soft radiance in a 30-foot Emanation centered on you. Creatures of your choice in the Emanation when you cast this spell shed Dim Light in a 5-foot radius, have Advantage on all saves, and other creatures have Disadvantage on attack rolls against them. In addition, when a Fiend or an Undead hits an affected creature with a melee attack, the attacker takes 10 Radiant damage and must make a Con save or have the Blinded condition until the spell ends.',
  ),
  _spell(
    name: 'Incendiary Cloud',
    level: 8,
    school: 'Conjuration',
    castTime: 'Action',
    range: 150,
    components: [_v, _s],
    duration: '1 Minute',
    classes: ['Druid', 'Sorcerer', 'Wizard'],
    concentration: true,
    saveAbility: 'Dexterity',
    damageTypes: ['Fire'],
    description:
        'A swirling cloud of smoke shot through with white-hot embers appears in a 20-foot-radius Sphere centered on a point within range. The cloud spreads around corners and is Heavily Obscured. It lasts for the duration or until a wind disperses it. When the cloud appears, each creature in it must make a Dex save: 10d8 Fire damage on a fail, half on a success. A creature must also make this save when it enters the spell\'s area for the first time on a turn or ends its turn there. The cloud moves 10 feet directly away from you in a direction that you choose at the start of each of your turns.',
  ),
  _spell(
    name: 'Maze',
    level: 8,
    school: 'Conjuration',
    castTime: 'Action',
    range: 60,
    components: [_v, _s],
    duration: '10 Minutes',
    classes: ['Wizard'],
    concentration: true,
    description:
        'You banish a creature that you can see within range into a labyrinthine demiplane. The target remains there for the duration or until it escapes the maze. The target can use its action to attempt to escape. When it does so, it makes a DC 20 Intelligence check. If it succeeds, it escapes, and the spell ends (a Minotaur or goristro demon automatically succeeds). When the spell ends, the target reappears in the space it left.',
  ),
  _spell(
    name: 'Mind Blank',
    level: 8,
    school: 'Abjuration',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s],
    duration: '24 Hours',
    classes: ['Bard', 'Wizard'],
    description:
        'Until the spell ends, one willing creature you touch is immune to Psychic damage, any effect that would sense its emotions or read its thoughts, divination spells, and the Charmed condition. The spell even foils Wish spells and spells or effects of similar power used to affect the target\'s mind or to gain information about the target.',
  ),
  _spell(
    name: 'Telepathy',
    level: 8,
    school: 'Evocation',
    castTime: 'Action',
    range: 'Unlimited',
    components: [_v, _s, _m],
    material: 'A pair of linked silver rings',
    duration: '24 Hours',
    classes: ['Wizard'],
    description:
        'You create a telepathic link between yourself and a willing creature with which you are familiar. The creature can be anywhere on the same plane of existence. The spell ends if you or the target are no longer on the same plane. Until the spell ends, you and the target can instantaneously share words, images, sounds, and other sensory messages with one another through the link, and the target recognizes you as the creature it is communicating with.',
  ),

  // ─── L9 Spells ──────────────────────────────────────────────────────
  _spell(
    name: 'Astral Projection',
    level: 9,
    school: 'Necromancy',
    castTime: '1 Hour',
    range: 10,
    components: [_v, _s, _m],
    material:
        'For each creature you affect, a jacinth worth 1,000+ GP and a silver bar worth 100+ GP, all of which the spell consumes',
    materialCostGp: 1000,
    materialConsumed: true,
    duration: 'Until Dispelled',
    classes: ['Cleric', 'Warlock', 'Wizard'],
    description:
        'You and up to eight willing creatures within range project your astral bodies into the Astral Plane. Each creature\'s astral body resembles its mortal form. The material body is left behind in a state of suspended animation; the body doesn\'t need food or air and doesn\'t age. The astral body can travel through the Astral Plane and can use its action to attack and cast spells as normal. The spell ends for you and your companions when you use your action to dismiss it.',
  ),
  _spell(
    name: 'Foresight',
    level: 9,
    school: 'Divination',
    castTime: '1 Minute',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'A hummingbird feather',
    duration: '8 Hours',
    classes: ['Bard', 'Druid', 'Warlock', 'Wizard'],
    description:
        'You touch a willing creature and bestow a limited ability to see into the immediate future. For the duration, the target can\'t be Surprised and has Advantage on attack rolls, ability checks, and saving throws. Other creatures have Disadvantage on attack rolls against the target.',
  ),
  _spell(
    name: 'Gate',
    level: 9,
    school: 'Conjuration',
    castTime: 'Action',
    range: 60,
    components: [_v, _s, _m],
    material: 'A diamond worth 5,000+ GP',
    materialCostGp: 5000,
    duration: '1 Minute',
    classes: ['Cleric', 'Sorcerer', 'Warlock', 'Wizard'],
    concentration: true,
    description:
        'You conjure a portal linking an unoccupied space you can see within range to a precise location on a different plane of existence. The portal is a circular opening, which you can make 5 to 20 feet in diameter. You can orient the portal in any direction you choose. When you cast this spell, you can speak the name of a specific creature (a pseudonym, title, or nickname doesn\'t work). If that creature is on a plane other than the one you\'re on, the portal opens in the named creature\'s immediate vicinity and draws the creature through it.',
  ),
  _spell(
    name: 'Imprisonment',
    level: 9,
    school: 'Abjuration',
    castTime: '1 Minute',
    range: 30,
    components: [_v, _s, _m],
    material:
        'A vellum depiction or carved statuette of the target, and a special component that varies by version (each costing 500+ GP)',
    materialCostGp: 500,
    materialConsumed: true,
    duration: 'Until Dispelled',
    classes: ['Warlock', 'Wizard'],
    saveAbility: 'Wisdom',
    description:
        'You create a magical restraint to hold a creature that you can see within range. The target must succeed on a Wisdom save or be bound by the spell; if it succeeds on the save, it is immune to this spell if you cast it again. While affected by this spell, the creature doesn\'t need to breathe, eat, or drink, and it doesn\'t age. Choose Burial, Chaining, Hedged Prison, Minimus Containment, or Slumber.',
  ),
  _spell(
    name: 'Mass Heal',
    level: 9,
    school: 'Abjuration',
    castTime: 'Action',
    range: 60,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Cleric'],
    description:
        'A flood of healing energy flows from you into injured creatures around you. You restore up to 700 HP, divided as you choose among any number of creatures that you can see within range. Creatures healed by this spell are also cured of all diseases and any effect making them Blinded or Deafened. This spell has no effect on Undead or Constructs.',
  ),
  _spell(
    name: 'Prismatic Wall',
    level: 9,
    school: 'Abjuration',
    castTime: 'Action',
    range: 60,
    components: [_v, _s],
    duration: '10 Minutes',
    classes: ['Bard', 'Wizard'],
    description:
        'A shimmering, multicolored plane of light forms a vertical opaque wall — up to 90 feet long, 30 feet high, and 1 inch thick — centered on a point you can see within range. The wall sheds Bright Light in a 100-foot radius and Dim Light for an additional 100 feet. You and creatures you designate when casting the spell can pass through and be near the wall without harm. Other creatures within 20 feet that can see the wall must succeed on a Con save or have the Blinded condition for 1 minute. The wall has seven layers, each color of the spectrum (Red, Orange, Yellow, Green, Blue, Indigo, Violet); each has a separate effect when a creature attempts to pass through.',
  ),
  _spell(
    name: 'Shapechange',
    level: 9,
    school: 'Transmutation',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s, _m],
    material:
        'A jade circlet worth 1,500+ GP, which you must place on your head before you cast the spell',
    materialCostGp: 1500,
    duration: '1 Hour',
    classes: ['Druid', 'Wizard'],
    concentration: true,
    description:
        'You assume the form of a different creature for the duration. The new form can be any creature with a CR equal to your level or lower. The creature can\'t be a Construct or an Undead, and you must have seen the kind of creature before. You transform into an average specimen of that creature, one that doesn\'t have any class levels or the Spellcasting trait. Your game statistics are replaced by the new form\'s, but you retain your alignment and personality.',
  ),
  _spell(
    name: 'Storm of Vengeance',
    level: 9,
    school: 'Conjuration',
    castTime: 'Action',
    range: 5280,
    components: [_v, _s],
    duration: '1 Minute',
    classes: ['Druid'],
    concentration: true,
    saveAbility: 'Constitution',
    damageTypes: ['Thunder', 'Acid', 'Lightning', 'Bludgeoning', 'Cold'],
    description:
        'A churning storm cloud forms, centered on a point you can see and spreading to a radius of 360 feet. Lightning flashes in the area, thunder booms, and strong winds roar. Each creature under the cloud must succeed on a Con save or be Deafened for 5 minutes. Each round you maintain Concentration, the storm produces escalating effects: round 2 acidic rain (1d6 Acid each turn), round 3 lightning (six bolts striking creatures or objects of your choice), round 4 hailstones (2d6 Bludgeoning, possibly Cold also), rounds 5-10 driving rain (Heavy Obscure, Difficult Terrain, etc.).',
  ),
  _spell(
    name: 'True Polymorph',
    level: 9,
    school: 'Transmutation',
    castTime: 'Action',
    range: 30,
    components: [_v, _s, _m],
    material: 'A drop of mercury, a dollop of gum arabic, and a wisp of smoke',
    duration: '1 Hour',
    classes: ['Bard', 'Warlock', 'Wizard'],
    concentration: true,
    saveAbility: 'Wisdom',
    description:
        'Choose one creature or nonmagical object that you can see within range. You transform the creature into a different creature, the creature into a magical object, or the object into a creature (the object must not be worn or carried by another creature). The transformation lasts for the duration, or until the target drops to 0 HP or dies. If you concentrate on this spell for the full duration, the transformation becomes permanent. An unwilling creature can make a Wisdom save, ending the spell on a success.',
  ),
  _spell(
    name: 'True Resurrection',
    level: 9,
    school: 'Necromancy',
    castTime: '1 Hour',
    range: 'Touch',
    components: [_v, _s, _m],
    material:
        'A sprinkle of holy water and diamonds worth 25,000+ GP, which the spell consumes',
    materialCostGp: 25000,
    materialConsumed: true,
    duration: 'Instantaneous',
    classes: ['Cleric', 'Druid'],
    description:
        'You touch a creature that has been dead for no longer than 200 years and that died for any reason except old age. If the creature\'s soul is free and willing, the creature is restored to life with all its HP. This spell closes all wounds, neutralizes any poison, cures all diseases, and lifts any curses affecting the creature when it died. The spell replaces damaged or missing organs and limbs. If the creature was Undead, it is restored to its non-Undead form. The spell can even provide a new body if the original no longer exists.',
  ),
  _spell(
    name: 'Weird',
    level: 9,
    school: 'Illusion',
    castTime: 'Action',
    range: 120,
    components: [_v, _s],
    duration: '1 Minute',
    classes: ['Warlock', 'Wizard'],
    concentration: true,
    saveAbility: 'Wisdom',
    damageTypes: ['Psychic'],
    conditions: ['Frightened'],
    description:
        'Drawing on the deepest fears of a group of creatures, you create illusory creatures in their minds, visible only to them. Each creature in a 30-foot-radius Sphere centered on a point within range must make a Wisdom save: on a fail, the creature has the Frightened condition for the duration. The illusion calls on the creature\'s deepest fears. At the end of each of its turns, an affected target must succeed on a Wisdom save or take 4d10 Psychic damage. On a successful save, the spell ends for that creature.',
  ),

  _spell(
    name: 'Find Familiar',
    level: 1,
    school: 'Conjuration',
    castTime: '1 Hour',
    range: 10,
    components: [_v, _s, _m],
    material:
        'charcoal, incense, and herbs that must be consumed by fire in a brass brazier',
    materialCostGp: 10,
    materialConsumed: true,
    ritual: true,
    duration: 'Instantaneous',
    classes: ['Wizard'],
    description:
        'You gain the service of a familiar, a spirit that takes a Beast form. Appearing in an unoccupied space within range, the familiar has the statistics of the chosen form (e.g. owl, cat, frog), though it is a Celestial, Fey, or Fiend (your choice). You and your familiar can communicate telepathically while within 100 feet of each other.',
  ),
  _spell(
    name: 'Find Steed',
    level: 2,
    school: 'Conjuration',
    castTime: 'Action',
    range: 30,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Paladin'],
    description:
        'You summon a spirit that assumes the form of a loyal, majestic mount. Appearing in an unoccupied space within range, the steed takes the form of a Warhorse, a Pony, a Camel, an Elk, or a Mastiff. The steed has the statistics of the chosen form, though it is a Celestial, Fey, or Fiend (your choice).',
  ),
  _spell(
    name: 'Find the Path',
    level: 6,
    school: 'Divination',
    castTime: '1 Minute',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'a divinatory tool worth 100+ GP',
    duration: '1 Day',
    classes: ['Bard', 'Cleric', 'Druid'],
    concentration: true,
    description:
        'This spell allows you to find the shortest, most direct physical route to a specific fixed location that you are familiar with. As long as you are on the same plane of existence as the destination, you know how far it is and in what direction.',
  ),
  _spell(
    name: 'Antilife Shell',
    level: 5,
    school: 'Abjuration',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s],
    duration: '1 Hour',
    classes: ['Druid'],
    concentration: true,
    description:
        'A shimmering barrier extends out from you in a 10-foot Emanation and moves with you. The barrier prevents creatures other than Undead and Constructs from passing or reaching through it. The spell ends if you move so that one of these creatures is forced to pass through the barrier.',
  ),
  _spell(
    name: 'Antipathy/Sympathy',
    level: 8,
    school: 'Enchantment',
    castTime: '1 Hour',
    range: 60,
    components: [_v, _s, _m],
    material:
        'either a lump of alum soaked in vinegar (antipathy) or a drop of honey (sympathy)',
    duration: '10 Days',
    classes: ['Bard', 'Druid', 'Wizard'],
    saveAbility: 'Wisdom',
    conditions: ['Frightened', 'Charmed'],
    description:
        'This spell attracts or repels creatures of your choice. You target something within range, an object weighing as much as 64 pounds or no larger than a 10-foot Cube, or you can target an area that is no larger than a 200-foot Cube. Then specify a kind of intelligent creature, such as red dragons, goblins, or vampires. You invest the target with an aura that either attracts or repels the chosen creatures for the duration.',
  ),
  _spell(
    name: 'Conjure Animals',
    level: 3,
    school: 'Conjuration',
    castTime: 'Action',
    range: 60,
    components: [_v, _s],
    duration: '10 Minutes',
    classes: ['Druid', 'Ranger'],
    concentration: true,
    description:
        'You summon Beast spirits that take the forms of Beasts you choose: each spirit has the statistics of a Beast of your choice, the same statistics for each spirit. You can summon them in groups based on the spell slot used.',
  ),
  _spell(
    name: 'Conjure Minor Elementals',
    level: 4,
    school: 'Conjuration',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s],
    duration: '10 Minutes',
    classes: ['Druid', 'Wizard'],
    concentration: true,
    damageTypes: ['Acid', 'Cold', 'Fire', 'Lightning'],
    description:
        'You conjure elemental spirits in unoccupied spaces within range. Each creature within 10 feet of any conjured elemental spirit takes 2d8 Acid, Cold, Fire, or Lightning damage (your choice when you cast the spell).',
  ),
  _spell(
    name: 'Conjure Woodland Beings',
    level: 4,
    school: 'Conjuration',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s],
    duration: '10 Minutes',
    classes: ['Druid', 'Ranger'],
    concentration: true,
    description:
        'You summon fey creatures that appear in unoccupied spaces that you can see within range. The fey count as your allies and obey your commands. The conjured fey resemble Pixies, Sprites, or other woodland beings.',
  ),
  _spell(
    name: 'Conjure Fey',
    level: 6,
    school: 'Conjuration',
    castTime: 'Action',
    range: 60,
    components: [_v, _s],
    duration: '10 Minutes',
    classes: ['Druid'],
    concentration: true,
    description:
        'You summon a Fey creature of CR 6 or lower. The summoned creature appears in an unoccupied space that you can see within range. The Fey is friendly to you and your companions for the duration.',
  ),
  _spell(
    name: 'Divine Word',
    level: 7,
    school: 'Evocation',
    castTime: 'Bonus Action',
    range: 30,
    components: [_v],
    duration: 'Instantaneous',
    classes: ['Cleric'],
    saveAbility: 'Charisma',
    conditions: ['Deafened', 'Blinded', 'Stunned'],
    description:
        'You utter a divine word imbued with the power that shaped the world at the dawn of creation. Choose any number of creatures you can see within range. Each must succeed on a Charisma save: depending on its current HP, the creature is Deafened (1 minute), Blinded (10 minutes), Stunned (1 hour), or killed instantly (if it has 20 HP or fewer). Regardless of HP, Celestials, Elementals, Fey, and Fiends are forced back to their home plane on a failed save.',
  ),
  _spell(
    name: 'Dominate Beast',
    level: 4,
    school: 'Enchantment',
    castTime: 'Action',
    range: 60,
    components: [_v, _s],
    duration: '1 Minute',
    classes: ['Druid', 'Ranger', 'Sorcerer'],
    concentration: true,
    saveAbility: 'Wisdom',
    conditions: ['Charmed'],
    description:
        'You attempt to beguile a Beast that you can see within range. It must succeed on a Wisdom save or be Charmed by you for the duration. If you or creatures friendly to you are fighting it, it has Advantage on the save. While Charmed, you have a telepathic link with it as long as the two of you are on the same plane of existence.',
  ),
  _spell(
    name: 'Dominate Person',
    level: 5,
    school: 'Enchantment',
    castTime: 'Action',
    range: 60,
    components: [_v, _s],
    duration: '1 Minute',
    classes: ['Bard', 'Sorcerer', 'Wizard'],
    concentration: true,
    saveAbility: 'Wisdom',
    conditions: ['Charmed'],
    description:
        'You attempt to beguile a Humanoid that you can see within range. It must succeed on a Wisdom save or be Charmed by you for the duration. While Charmed, you have a telepathic link as long as you are on the same plane.',
  ),
  _spell(
    name: 'Fire Storm',
    level: 7,
    school: 'Evocation',
    castTime: 'Action',
    range: 150,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Cleric', 'Druid', 'Sorcerer'],
    saveAbility: 'Dexterity',
    damageTypes: ['Fire'],
    description:
        'A storm of fire appears in an area you choose within range. The area consists of up to ten 10-foot Cubes that you arrange. Each Cube must have at least one face adjacent to another Cube\'s face. Each creature in the area must make a Dex save, taking 7d10 Fire damage on a fail or half on a save.',
  ),
  _spell(
    name: 'Flaming Sphere',
    level: 2,
    school: 'Conjuration',
    castTime: 'Action',
    range: 60,
    components: [_v, _s, _m],
    material:
        'a bit of tallow, a pinch of brimstone, and a dusting of powdered iron',
    duration: '1 Minute',
    classes: ['Druid', 'Sorcerer', 'Wizard'],
    concentration: true,
    saveAbility: 'Dexterity',
    damageTypes: ['Fire'],
    description:
        'A 5-foot-diameter sphere of fire appears in an unoccupied space of your choice within range. Any creature that ends its turn within 5 feet of the sphere must make a Dex save: 2d6 Fire damage on a fail or half on a save. As a Bonus Action, you can move the sphere up to 30 feet.',
  ),
  _spell(
    name: 'Flesh to Stone',
    level: 6,
    school: 'Transmutation',
    castTime: 'Action',
    range: 60,
    components: [_v, _s, _m],
    material: 'a pinch of lime, water, and earth',
    duration: '1 Minute',
    classes: ['Druid', 'Sorcerer', 'Wizard'],
    concentration: true,
    saveAbility: 'Constitution',
    conditions: ['Restrained', 'Petrified'],
    description:
        'You attempt to turn one creature you can see within range into stone. If the target\'s body is made of flesh, it must make a Constitution save: on a fail, it has the Restrained condition. It must repeat the save at the end of its next two turns; on three failures, it is Petrified for the duration.',
  ),
  _spell(
    name: 'Forbiddance',
    level: 6,
    school: 'Abjuration',
    castTime: '10 Minute',
    range: 'Touch',
    components: [_v, _s, _m],
    material:
        'a sprinkling of holy water, rare incense, and powdered ruby worth 1,000+ GP',
    materialCostGp: 1000,
    materialConsumed: true,
    ritual: true,
    duration: '1 Day',
    classes: ['Cleric'],
    damageTypes: ['Radiant'],
    description:
        'You create a ward against magical travel that protects up to 40,000 square feet of floor space to a height of 30 feet above the floor. For the duration, creatures can\'t teleport into the area or use planar travel to enter the area. Creatures of a chosen creature type take 5d10 Radiant or Necrotic damage when they enter the area or end their turn there.',
  ),
  _spell(
    name: 'Guards and Wards',
    level: 6,
    school: 'Abjuration',
    castTime: '1 Hour',
    range: 'Touch',
    components: [_v, _s, _m],
    material:
        'burning incense, a small measure of brimstone and oil, a knotted string, a small amount of umber hulk\'s blood, and a small silver rod worth 10+ GP',
    materialCostGp: 10,
    duration: '24 Hours',
    classes: ['Bard', 'Wizard'],
    description:
        'You create a ward that protects up to 2,500 square feet of floor space, encompassing corridors, rooms, doors, and similar spaces. The warded area features the following effects: corridors are filled with fog; doors are arcane locked; stairs are filled with webs; one 10-foot Cube can be filled with a known illusion; magic mouths can shout warnings; gust of wind, suggestion, or a chosen 1st- or 2nd-level spell can be cast in the area.',
  ),
  _spell(
    name: 'Hallow',
    level: 5,
    school: 'Abjuration',
    castTime: '24 Hour',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'incense and consecrated oils worth 1,000+ GP',
    materialCostGp: 1000,
    materialConsumed: true,
    duration: 'Until Dispelled',
    classes: ['Cleric'],
    description:
        'You touch a point and infuse an area around it with holy (or unholy) power. The area can have a radius up to 60 feet. Once cast, until the spell is dispelled, the affected area can\'t be the target of magic, can\'t be entered by Celestials, Elementals, Fey, Fiends, or Undead unless they\'re welcome, and emits a constant aura that grants resistance or other chosen benefits.',
  ),
  _spell(
    name: 'Heat Metal',
    level: 2,
    school: 'Transmutation',
    castTime: 'Action',
    range: 60,
    components: [_v, _s, _m],
    material: 'a piece of iron and a flame',
    duration: '1 Minute',
    classes: ['Bard', 'Druid'],
    concentration: true,
    saveAbility: 'Constitution',
    damageTypes: ['Fire'],
    description:
        'Choose a manufactured metal object, such as a metal weapon or a suit of heavy or medium metal armor, that you can see within range. You cause the object to glow red-hot. Any creature in physical contact with the object takes 2d8 Fire damage when you cast the spell. Until the spell ends, you can use a Bonus Action on each subsequent turn to cause this damage again.',
  ),
  _spell(
    name: 'Hex',
    level: 1,
    school: 'Enchantment',
    castTime: 'Bonus Action',
    range: 90,
    components: [_v, _s, _m],
    material: 'the petrified eye of a newt',
    duration: '1 Hour',
    classes: ['Warlock'],
    concentration: true,
    damageTypes: ['Necrotic'],
    description:
        'You place a curse on a creature that you can see within range. Until the spell ends, you deal an extra 1d6 Necrotic damage to the target whenever you hit it with an attack. You also choose one ability when you cast the spell. The target has Disadvantage on ability checks made with that ability.',
  ),
  _spell(
    name: 'Magic Mouth',
    level: 2,
    school: 'Illusion',
    castTime: '1 Minute',
    range: 30,
    components: [_v, _s, _m],
    material: 'a small bit of honeycomb and jade dust worth 10+ GP',
    materialCostGp: 10,
    ritual: true,
    duration: 'Until Dispelled',
    classes: ['Bard', 'Wizard'],
    description:
        'You implant a message within an object in range, a message that is uttered when a trigger condition is met. Choose an object that you can see and that isn\'t being worn or carried by another creature. Then speak the message, which must be 25 words or fewer.',
  ),
  _spell(
    name: 'Mind Spike',
    level: 2,
    school: 'Divination',
    castTime: 'Action',
    range: 120,
    components: [_s],
    duration: '1 Hour',
    classes: ['Sorcerer', 'Warlock', 'Wizard'],
    concentration: true,
    saveAbility: 'Wisdom',
    damageTypes: ['Psychic'],
    description:
        'You drive a spike of psychic energy into the mind of one creature you can see within range. The target must succeed on a Wisdom save or take 3d8 Psychic damage and you always know the target\'s location until the spell ends.',
  ),
  _spell(
    name: 'Arcane Sword',
    level: 7,
    school: 'Evocation',
    castTime: 'Action',
    range: 90,
    components: [_v, _s, _m],
    material: 'a miniature platinum sword worth 250+ GP',
    materialCostGp: 250,
    duration: '1 Minute',
    classes: ['Bard', 'Wizard'],
    concentration: true,
    attackType: 'Melee',
    damageTypes: ['Force'],
    description:
        'You create a sword-shaped plane of force that hovers within range. It lasts for the duration. When the sword appears, you make a melee spell attack against a target of your choice within 5 feet of the sword. On a hit, the target takes 3d10 Force damage. Until the spell ends, you can use a Bonus Action to move the sword up to 20 feet to a spot you can see and repeat this attack against the same target or a different one.',
  ),
  _spell(
    name: 'Pass without Trace',
    level: 2,
    school: 'Abjuration',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'ashes from a burned leaf of mistletoe and a sprig of spruce',
    duration: '1 Hour',
    classes: ['Druid', 'Ranger'],
    concentration: true,
    description:
        'A veil of shadows and silence radiates from you, masking you and your companions from detection. For the duration, each creature you choose within 30 feet of you (including yourself) has a +10 bonus to Dex (Stealth) checks and can\'t be tracked except by magical means.',
  ),
  _spell(
    name: 'Planar Ally',
    level: 6,
    school: 'Conjuration',
    castTime: '10 Minute',
    range: 60,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Cleric'],
    description:
        'You beseech an otherworldly entity for aid. The being must be known to you: a god, a primordial, a demon prince, or some other being of cosmic power. That entity sends a Celestial, an Elemental, or a Fiend loyal to it to aid you, manifesting in an unoccupied space within range. The creature is under no compulsion to behave in any particular way and you must negotiate for its services.',
  ),
  _spell(
    name: 'Power Word Heal',
    level: 9,
    school: 'Enchantment',
    castTime: 'Action',
    range: 60,
    components: [_v],
    duration: 'Instantaneous',
    classes: ['Bard', 'Cleric'],
    description:
        'A wave of healing energy washes over one creature you can see within range. The target regains all its HP. If the creature has the Charmed, Frightened, Paralyzed, Poisoned, or Stunned condition, the condition ends. If the creature has the Prone condition, it can use its Reaction to stand up.',
  ),
  _spell(
    name: 'Prayer of Healing',
    level: 2,
    school: 'Abjuration',
    castTime: '10 Minute',
    range: 30,
    components: [_v],
    duration: 'Instantaneous',
    classes: ['Cleric', 'Paladin'],
    description:
        'Up to five creatures of your choice that you can see within range each regain HP equal to 2d8 + your spellcasting ability modifier. This spell has no effect on Undead or Constructs.',
  ),
  _spell(
    name: 'Programmed Illusion',
    level: 6,
    school: 'Illusion',
    castTime: 'Action',
    range: 120,
    components: [_v, _s, _m],
    material: 'a bit of fleece and jade dust worth 25+ GP',
    materialCostGp: 25,
    duration: 'Until Dispelled',
    classes: ['Bard', 'Wizard'],
    description:
        'You create an illusion of an object, a creature, or some other visible phenomenon within range that activates when a specific condition occurs. The illusion is imperceptible until activated. It must be no larger than a 30-foot Cube, and you decide when you cast the spell how the illusion behaves and what sounds it makes.',
  ),
  _spell(
    name: 'Project Image',
    level: 7,
    school: 'Illusion',
    castTime: 'Action',
    range: 2640000,
    components: [_v, _s, _m],
    material: 'a small replica of you made from materials worth 5+ GP',
    materialCostGp: 5,
    duration: '1 Day',
    classes: ['Bard', 'Wizard'],
    concentration: true,
    description:
        'You create an illusory copy of yourself that lasts for the duration. The copy can appear at any location within range that you have seen before. The illusion looks and sounds like you but is intangible. You can use your Reaction to dismiss the illusion early.',
  ),
  _spell(
    name: 'Reincarnate',
    level: 5,
    school: 'Necromancy',
    castTime: '1 Hour',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'rare oils and unguents worth 1,000+ GP',
    materialCostGp: 1000,
    materialConsumed: true,
    duration: 'Instantaneous',
    classes: ['Druid'],
    description:
        'You touch a dead Humanoid or a piece of one. Provided that the creature has been dead no longer than 10 days, the spell forms a new adult body for it and then calls the soul to enter that body. Roll on the Reincarnation table to determine the creature\'s new race.',
  ),
  _spell(
    name: 'Spirit Guardians',
    level: 3,
    school: 'Conjuration',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'a holy symbol',
    duration: '10 Minute',
    classes: ['Cleric'],
    concentration: true,
    saveAbility: 'Wisdom',
    damageTypes: ['Radiant', 'Necrotic'],
    description:
        'You call forth spirits to protect you. They flit around you in a 15-foot Emanation for the duration. When you cast the spell, you can designate any number of creatures you can see to be unaffected by it. An affected creature\'s Speed is halved in the area, and when the creature enters the area for the first time on a turn or starts its turn there, it must make a Wisdom save: 3d8 damage on a fail or half on a save.',
  ),
  _spell(
    name: 'Wall of Thorns',
    level: 6,
    school: 'Conjuration',
    castTime: 'Action',
    range: 120,
    components: [_v, _s, _m],
    material: 'a handful of thorns',
    duration: '10 Minute',
    classes: ['Druid'],
    concentration: true,
    saveAbility: 'Dexterity',
    damageTypes: ['Slashing', 'Piercing'],
    description:
        'You create a wall of tough, pliable, tangled brushwood covered with needle-sharp thorns. The wall appears within range on a solid surface and lasts for the duration. You choose to make the wall up to 60 feet long, 10 feet high, and 5 feet thick or a circle that has a 20-foot diameter and is 10 feet high and 5 feet thick.',
  ),
  _spell(
    name: 'Water Walk',
    level: 3,
    school: 'Transmutation',
    castTime: 'Action',
    range: 30,
    components: [_v, _s, _m],
    material: 'a piece of cork',
    ritual: true,
    duration: '1 Hour',
    classes: ['Cleric', 'Druid', 'Ranger', 'Sorcerer'],
    description:
        'This spell grants the ability to move across any liquid surface — water, acid, mud, snow, quicksand, or lava — as if it were harmless solid ground. Up to 10 willing creatures you can see within range gain this ability for the duration.',
  ),
  _spell(
    name: 'Word of Recall',
    level: 6,
    school: 'Conjuration',
    castTime: 'Action',
    range: 5,
    components: [_v],
    duration: 'Instantaneous',
    classes: ['Cleric'],
    description:
        'You and up to five willing creatures within 5 feet of you instantly teleport to a previously designated sanctuary. You and any creatures that teleport with you appear in the nearest unoccupied space to the spot you designated. You must designate a sanctuary by casting this spell within a location, such as a temple, dedicated to or strongly linked to your deity.',
  ),
  _spell(
    name: 'Zone of Truth',
    level: 2,
    school: 'Enchantment',
    castTime: 'Action',
    range: 60,
    components: [_v, _s],
    duration: '10 Minute',
    classes: ['Bard', 'Cleric', 'Paladin'],
    saveAbility: 'Charisma',
    description:
        'You create a magical zone that guards against deception in a 15-foot-radius Sphere centered on a point of your choice within range. Until the spell ends, a creature that enters the zone for the first time on a turn or starts its turn there must make a Charisma save: on a fail, it can\'t speak a deliberate lie while in the zone.',
  ),

  // ─── Missing canonical spells — batch 1 ────────────────────────────────
  _spell(
    name: 'Alarm',
    level: 1,
    school: 'Abjuration',
    castTime: '1 Minute',
    range: 30,
    components: [_v, _s, _m],
    material: 'a tiny bell and a piece of fine silver wire',
    ritual: true,
    duration: '8 Hour',
    classes: ['Ranger', 'Wizard'],
    description:
        'You set an alarm against intrusion. Choose a door, a window, or an area within range no larger than a 20-foot Cube. Until the spell ends, an alarm alerts you whenever a Tiny or larger creature touches or enters the warded area. When you cast the spell, you can designate creatures that won\'t set off the alarm. You can choose audible or mental alarm.',
  ),
  _spell(
    name: 'Barkskin',
    level: 2,
    school: 'Transmutation',
    castTime: 'Bonus Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'a handful of oak bark',
    duration: '1 Hour',
    classes: ['Druid', 'Ranger'],
    description:
        'You touch a willing creature. Until the spell ends, the target\'s skin has a rough, bark-like appearance, and the target\'s AC can\'t be less than 17, regardless of what kind of armor it is wearing.',
  ),
  _spell(
    name: 'Beacon of Hope',
    level: 3,
    school: 'Abjuration',
    castTime: 'Action',
    range: 30,
    components: [_v, _s],
    duration: '1 Minute',
    classes: ['Cleric'],
    concentration: true,
    description:
        'This spell bestows hope and vitality. Choose any number of creatures within range. For the duration, each target has Advantage on Wisdom saves and Death Saving Throws and regains the maximum number of HP possible from any healing.',
  ),
  _spell(
    name: 'Befuddlement',
    level: 8,
    school: 'Enchantment',
    castTime: 'Action',
    range: 150,
    components: [_v, _s, _m],
    material: 'a handful of clay, crystal, glass, or mineral spheres',
    duration: 'Instantaneous',
    classes: ['Bard', 'Druid', 'Warlock', 'Wizard'],
    saveAbility: 'Intelligence',
    damageTypes: ['Psychic'],
    description:
        'You blast the mind of a creature within range. The target must make an Intelligence save, taking 10d12 Psychic damage on a fail. On a fail, the target also can\'t cast spells, activate magic items, understand language, or communicate intelligibly. The target can repeat the save at the end of every 30 days, ending the effect on a success.',
  ),
  _spell(
    name: 'Blight',
    level: 4,
    school: 'Necromancy',
    castTime: 'Action',
    range: 30,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Druid', 'Sorcerer', 'Warlock', 'Wizard'],
    saveAbility: 'Constitution',
    damageTypes: ['Necrotic'],
    description:
        'Necromantic energy washes over a creature of your choice within range, draining moisture and vitality from it. The target must make a Constitution save: 8d8 Necrotic damage on a fail or half on a save. The spell has no effect on Undead or Constructs. A plant creature or magical plant has Disadvantage on the save and takes maximum damage.',
  ),
  _spell(
    name: 'Blink',
    level: 3,
    school: 'Transmutation',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s],
    duration: '1 Minute',
    classes: ['Sorcerer', 'Wizard'],
    description:
        'Roll 1d6 at the end of each of your turns for the duration. On a 4–5, you vanish from the current plane, reappearing on the Ethereal Plane. At the start of your next turn, you return to an unoccupied space within 10 feet of the space you vanished from.',
  ),
  _spell(
    name: 'Blur',
    level: 2,
    school: 'Illusion',
    castTime: 'Action',
    range: 'Self',
    components: [_v],
    duration: '1 Minute',
    classes: ['Sorcerer', 'Wizard'],
    concentration: true,
    description:
        'Your body becomes blurred, shifting and wavering to all who can see you. For the duration, any creature has Disadvantage on attack rolls against you. An attacker is immune to this effect if it doesn\'t rely on sight or can see through illusions.',
  ),
  _spell(
    name: 'Charm Monster',
    level: 4,
    school: 'Enchantment',
    castTime: 'Action',
    range: 30,
    components: [_v, _s],
    duration: '1 Hour',
    classes: ['Bard', 'Druid', 'Sorcerer', 'Warlock', 'Wizard'],
    saveAbility: 'Wisdom',
    conditions: ['Charmed'],
    description:
        'Choose a creature you can see within range. It must succeed on a Wisdom save or be Charmed by you. The creature has Advantage on the save if you or your allies are fighting it. While Charmed, it regards you as a friendly acquaintance. The spell ends if you or your allies harm the creature.',
  ),
  _spell(
    name: 'Chromatic Orb',
    level: 1,
    school: 'Evocation',
    castTime: 'Action',
    range: 90,
    components: [_v, _s, _m],
    material: 'a diamond worth 50+ GP',
    materialCostGp: 50,
    duration: 'Instantaneous',
    classes: ['Sorcerer', 'Wizard'],
    attackType: 'Ranged',
    damageTypes: ['Acid', 'Cold', 'Fire', 'Lightning', 'Poison', 'Thunder'],
    description:
        'You hurl a 4-inch-diameter sphere of energy at a creature in range. Choose Acid, Cold, Fire, Lightning, Poison, or Thunder for the damage type. Make a ranged spell attack. On a hit, 3d8 damage of the chosen type. If you roll the same numbers on two of the d8s, the orb leaps to a different creature within 30 feet, dealing the damage to it.',
  ),
  _spell(
    name: 'Clone',
    level: 8,
    school: 'Necromancy',
    castTime: '1 Hour',
    range: 'Touch',
    components: [_v, _s, _m],
    material:
        'a diamond worth 1,000+ GP, plus 1 cubic inch of flesh of the creature being cloned, all consumed; a vessel worth 2,000+ GP that has a sealable lid and is large enough for the clone to fit inside; and a sapphire worth 500+ GP',
    materialCostGp: 3500,
    materialConsumed: true,
    duration: 'Instantaneous',
    classes: ['Wizard'],
    description:
        'This spell grows an inert duplicate of a living, Medium creature as a safeguard against death. The clone forms inside the vessel and grows to full size in 120 days. When the original creature dies, its soul transfers to the clone, provided the soul is free and willing.',
  ),
  _spell(
    name: 'Commune with Nature',
    level: 5,
    school: 'Divination',
    castTime: '1 Minute',
    range: 'Self',
    components: [_v, _s],
    ritual: true,
    duration: 'Instantaneous',
    classes: ['Druid', 'Ranger'],
    description:
        'You briefly become one with nature and gain knowledge of the surrounding territory. In the outdoors, the spell gives you knowledge of the land within 3 miles of you. In caves and other natural underground settings, the radius is limited to 300 feet. The spell doesn\'t function where nature has been replaced by construction. You instantly gain knowledge of three facts about the area.',
  ),
  _spell(
    name: 'Comprehend Languages',
    level: 1,
    school: 'Divination',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'a pinch of soot and salt',
    ritual: true,
    duration: '1 Hour',
    classes: ['Bard', 'Sorcerer', 'Warlock', 'Wizard'],
    description:
        'For the duration, you understand the literal meaning of any spoken language that you hear. You also understand any written language that you see, but you must be touching the surface on which the words are written. It takes about 1 minute to read one page of text.',
  ),
  _spell(
    name: 'Compulsion',
    level: 4,
    school: 'Enchantment',
    castTime: 'Action',
    range: 30,
    components: [_v, _s],
    duration: '1 Minute',
    classes: ['Bard'],
    concentration: true,
    saveAbility: 'Wisdom',
    conditions: ['Charmed'],
    description:
        'Creatures of your choice that you can see within range and that can hear you must make a Wisdom save. A target automatically succeeds if it can\'t be Charmed. On a fail, the target is affected by this spell. Until the spell ends, you can use a Bonus Action on each of your turns to designate a direction that is horizontal to you, and each affected target must use as much of its movement as possible to move in that direction on its next turn.',
  ),
  _spell(
    name: 'Contagion',
    level: 5,
    school: 'Necromancy',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s],
    duration: '7 Days',
    classes: ['Cleric', 'Druid'],
    saveAbility: 'Constitution',
    conditions: ['Poisoned'],
    description:
        'Your touch inflicts a disease. Make a melee spell attack against a creature within your reach. On a hit, the target has the Poisoned condition and must make three Constitution saves at the end of each of its turns. On three failed saves, the target is affected by a chosen disease (Blinding Sickness, Filth Fever, Flesh Rot, Mindfire, Seizure, or Slimy Doom).',
  ),
  _spell(
    name: 'Control Water',
    level: 4,
    school: 'Transmutation',
    castTime: 'Action',
    range: 300,
    components: [_v, _s, _m],
    material: 'a drop of water and a pinch of dust',
    duration: '10 Minute',
    classes: ['Cleric', 'Druid', 'Wizard'],
    concentration: true,
    description:
        'Until the spell ends, you control any freestanding water inside a 100-foot Cube within range. You choose one of the following effects when you cast the spell: Flood, Part Water, Redirect Flow, or Whirlpool. As a Magic action on your later turns, you can repeat the same effect or choose a different one.',
  ),
  _spell(
    name: 'Create or Destroy Water',
    level: 1,
    school: 'Transmutation',
    castTime: 'Action',
    range: 30,
    components: [_v, _s, _m],
    material:
        'a drop of water if creating water or a few grains of sand if destroying it',
    duration: 'Instantaneous',
    classes: ['Cleric', 'Druid'],
    description:
        'You either create or destroy water. Create Water: up to 10 gallons appears in an open container, or a Cube of falling rain. Destroy Water: up to 10 gallons of water in an open container is destroyed, or fog in a 30-foot Cube vanishes.',
  ),
  _spell(
    name: 'Creation',
    level: 5,
    school: 'Illusion',
    castTime: '1 Minute',
    range: 30,
    components: [_v, _s, _m],
    material:
        'a tiny piece of matter of the same type of the item you plan to create',
    duration: 'Special',
    classes: ['Sorcerer', 'Wizard'],
    description:
        'You pull wisps of shadow material from the Shadowfell to create a nonliving object of vegetable matter within range. Up to a 5-foot Cube. The duration depends on the material: gem 10 minutes; cloth 1 hour; wood 8 hours; stone or crystal 24 hours; precious metal 1 hour; vegetable matter 1 day. Living and magical objects can\'t be created.',
  ),
  _spell(
    name: 'Darkvision',
    level: 2,
    school: 'Transmutation',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'pinch of dried carrot or an agate',
    duration: '8 Hour',
    classes: ['Druid', 'Ranger', 'Sorcerer', 'Wizard'],
    description:
        'You touch a willing creature to grant it the ability to see in the dark. For the duration, that creature has Darkvision with a range of 60 feet.',
  ),
  _spell(
    name: 'Dream',
    level: 5,
    school: 'Illusion',
    castTime: '1 Minute',
    range: 'Special',
    components: [_v, _s, _m],
    material:
        'a handful of sand, a dab of ink, and a writing quill plucked from a sleeping bird',
    duration: '8 Hour',
    classes: ['Bard', 'Warlock', 'Wizard'],
    description:
        'This spell shapes a creature\'s dreams. Choose a creature known to you as the target. The target must be on the same plane of existence as you. You enter a trance state, acting as a messenger. While in the trance, you are aware of your surroundings, but you can\'t take actions or move. If the target is asleep, the messenger appears in the target\'s dreams.',
  ),
  _spell(
    name: 'Elementalism',
    level: 0,
    school: 'Transmutation',
    castTime: 'Action',
    range: 30,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Druid', 'Sorcerer', 'Wizard'],
    description:
        'You exert a measure of control over nearby air, earth, fire, or water. You create one of the following minor effects: a Tiny gust of wind, a small Tremor in earth, a flicker of flame from your fingertips, or a small jet of water. The effect lasts until the start of your next turn.',
  ),
  _spell(
    name: 'Enlarge/Reduce',
    level: 2,
    school: 'Transmutation',
    castTime: 'Action',
    range: 30,
    components: [_v, _s, _m],
    material: 'a pinch of powdered iron',
    duration: '1 Minute',
    classes: ['Bard', 'Druid', 'Sorcerer', 'Wizard'],
    concentration: true,
    saveAbility: 'Constitution',
    description:
        'You cause a creature or object you can see to grow larger or smaller for the duration. A target must make a Constitution save (Enlarge: target\'s size doubles, +1d4 damage on weapon attacks; Reduce: size halves, -1d4 damage and Disadvantage on Strength checks/saves).',
  ),
  _spell(
    name: 'Ensnaring Strike',
    level: 1,
    school: 'Conjuration',
    castTime: 'Bonus Action',
    range: 'Self',
    components: [_v],
    duration: '1 Minute',
    classes: ['Ranger'],
    concentration: true,
    saveAbility: 'Strength',
    damageTypes: ['Piercing'],
    conditions: ['Restrained'],
    description:
        'The next time you hit a creature with a weapon attack before the spell ends, vines spring forth from the target. It must succeed on a Strength save or have the Restrained condition. While Restrained, the target takes 1d6 Piercing damage at the start of each of its turns. The target or a creature within reach can use an action to make a Strength check (DC = your spell save DC) to free the Restrained target.',
  ),
  _spell(
    name: 'Entangle',
    level: 1,
    school: 'Conjuration',
    castTime: 'Action',
    range: 90,
    components: [_v, _s],
    duration: '1 Minute',
    classes: ['Druid', 'Ranger'],
    concentration: true,
    saveAbility: 'Strength',
    conditions: ['Restrained'],
    description:
        'Grasping plants sprout from the ground in a 20-foot square within range. For the duration, these plants turn the area into Difficult Terrain. A creature in the area when you cast the spell must succeed on a Strength save or be Restrained by the entangling plants. A creature can use its action to make a Strength check against your spell save DC to free itself.',
  ),
  _spell(
    name: 'Enthrall',
    level: 2,
    school: 'Enchantment',
    castTime: 'Action',
    range: 60,
    components: [_v, _s],
    duration: '1 Minute',
    concentration: true,
    classes: ['Bard', 'Warlock'],
    saveAbility: 'Wisdom',
    description:
        'You weave a distracting string of words. Creatures of your choice within range that can hear you must succeed on a Wisdom save or have Disadvantage on Perception checks made to perceive any creature other than you until the spell ends or until you stop concentrating.',
  ),
  _spell(
    name: 'Expeditious Retreat',
    level: 1,
    school: 'Transmutation',
    castTime: 'Bonus Action',
    range: 'Self',
    components: [_v, _s],
    duration: '10 Minute',
    classes: ['Sorcerer', 'Warlock', 'Wizard'],
    concentration: true,
    description:
        'This spell allows you to move at an incredible pace. When you cast this spell, and as a Bonus Action on each of your turns until the spell ends, you can take the Dash action.',
  ),
  _spell(
    name: 'Fabricate',
    level: 4,
    school: 'Transmutation',
    castTime: '10 Minute',
    range: 120,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Wizard'],
    description:
        'You convert raw materials into products of the same material. For example, you can fabricate a wooden bridge from a clump of trees, a rope from a patch of hemp, and clothes from flax or wool. The volume of the original raw material must be enough to construct the object.',
  ),
  _spell(
    name: 'False Life',
    level: 1,
    school: 'Necromancy',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'a small amount of alcohol or distilled spirits',
    duration: 'Instantaneous',
    classes: ['Sorcerer', 'Wizard'],
    description:
        'You bolster yourself with a necromantic facsimile of life. You gain 2d4 + 4 Temporary HP.',
  ),
  _spell(
    name: 'Feather Fall',
    level: 1,
    school: 'Transmutation',
    castTime: 'Reaction',
    range: 60,
    components: [_v, _m],
    material: 'a small feather or piece of down',
    duration: '1 Minute',
    classes: ['Bard', 'Sorcerer', 'Wizard'],
    description:
        'Choose up to five falling creatures within range. A falling creature\'s rate of descent slows to 60 feet per round until the spell ends. If a creature lands before the spell ends, it takes no falling damage and can land on its feet.',
  ),
  _spell(
    name: 'Flame Blade',
    level: 2,
    school: 'Evocation',
    castTime: 'Bonus Action',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'leaf of sumac',
    duration: '10 Minute',
    classes: ['Druid', 'Sorcerer'],
    concentration: true,
    attackType: 'Melee',
    damageTypes: ['Fire'],
    description:
        'You evoke a fiery blade in your free hand. As a Magic action, make a melee spell attack: Hit 3d6 Fire damage. The blade sheds Bright Light in a 10-foot radius and Dim Light for an additional 10 feet.',
  ),
  _spell(
    name: 'Fog Cloud',
    level: 1,
    school: 'Conjuration',
    castTime: 'Action',
    range: 120,
    components: [_v, _s],
    duration: '1 Hour',
    classes: ['Druid', 'Ranger', 'Sorcerer', 'Wizard'],
    concentration: true,
    description:
        'You create a 20-foot-radius Sphere of fog centered on a point within range. The Sphere\'s area is Heavily Obscured. The fog spreads around corners and lasts for the duration or until a wind disperses it.',
  ),
  _spell(
    name: 'Freezing Sphere',
    level: 6,
    school: 'Evocation',
    castTime: 'Action',
    range: 300,
    components: [_v, _s, _m],
    material: 'a small crystal sphere',
    duration: 'Instantaneous',
    classes: ['Sorcerer', 'Wizard'],
    saveAbility: 'Constitution',
    damageTypes: ['Cold'],
    description:
        'A frigid globe of cold energy streaks from your fingertips to a point of your choice within range, where it explodes in a 60-foot-radius Sphere. Each creature in the area must make a Constitution save: 10d6 Cold damage on a fail or half on a save. If thrown into water, the surface freezes for 1 minute.',
  ),
  _spell(
    name: 'Gentle Repose',
    level: 2,
    school: 'Necromancy',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material:
        'a pinch of salt and one copper piece placed on each of the corpse\'s eyes, which must remain there for the duration',
    ritual: true,
    duration: '10 Days',
    classes: ['Cleric', 'Paladin', 'Wizard'],
    description:
        'You touch a corpse or other remains. For the duration, the target is protected from decay and can\'t become Undead. The spell also extends the time limit on raising the target from the dead.',
  ),
  _spell(
    name: 'Giant Insect',
    level: 4,
    school: 'Conjuration',
    castTime: 'Action',
    range: 60,
    components: [_v, _s],
    duration: '10 Minute',
    classes: ['Druid'],
    concentration: true,
    description:
        'You transform up to ten centipedes, three spiders, five wasps, or one scorpion within range into giant versions of their natural forms for the duration. The transformed creatures are friendly to you and your allies and obey your commands.',
  ),
  _spell(
    name: 'Glibness',
    level: 8,
    school: 'Enchantment',
    castTime: 'Action',
    range: 'Self',
    components: [_v],
    duration: '1 Hour',
    classes: ['Bard', 'Warlock'],
    description:
        'Until the spell ends, when you make a Charisma check, you can replace the number you roll with a 15. Additionally, no matter what you say, magic that would determine if you are telling the truth indicates that you are.',
  ),
  _spell(
    name: 'Hallucinatory Terrain',
    level: 4,
    school: 'Illusion',
    castTime: '10 Minute',
    range: 300,
    components: [_v, _s, _m],
    material: 'a stone, a twig, and a bit of green plant',
    duration: '24 Hours',
    classes: ['Bard', 'Druid', 'Warlock', 'Wizard'],
    description:
        'You make natural terrain in a 150-foot Cube within range look, sound, and smell like another sort of natural terrain. The illusion includes audible, visual, tactile, and olfactory elements.',
  ),
  _spell(
    name: 'Heroism',
    level: 1,
    school: 'Enchantment',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s],
    duration: '1 Minute',
    classes: ['Bard', 'Paladin'],
    concentration: true,
    description:
        'A willing creature you touch is imbued with bravery. Until the spell ends, the creature is immune to the Frightened condition and gains Temporary HP equal to your spellcasting ability modifier at the start of each of its turns.',
  ),
  _spell(
    name: 'Ice Knife',
    level: 1,
    school: 'Conjuration',
    castTime: 'Action',
    range: 60,
    components: [_s, _m],
    material: 'a drop of water or piece of ice',
    duration: 'Instantaneous',
    classes: ['Druid', 'Sorcerer', 'Wizard'],
    attackType: 'Ranged',
    saveAbility: 'Dexterity',
    damageTypes: ['Piercing', 'Cold'],
    description:
        'You create a shard of ice and fling it at one creature within range. Make a ranged spell attack: Hit 1d10 Piercing damage. Hit or miss, the shard then explodes. The target and each creature within 5 feet of it must succeed on a Dex save or take 2d6 Cold damage.',
  ),
  _spell(
    name: 'Illusory Script',
    level: 1,
    school: 'Illusion',
    castTime: '1 Minute',
    range: 'Touch',
    components: [_s, _m],
    material: 'a lead-based ink worth 10+ GP',
    materialCostGp: 10,
    materialConsumed: true,
    ritual: true,
    duration: '10 Days',
    classes: ['Bard', 'Warlock', 'Wizard'],
    description:
        'You write on parchment, paper, or some other suitable writing material and imbue it with a potent illusion that lasts for the duration. To you and any creature you designate when you cast the spell, the writing appears normal. To all others, the writing appears as if it were in an unknown or magical script.',
  ),
  _spell(
    name: 'Locate Animals or Plants',
    level: 2,
    school: 'Divination',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'a bit of fur from a bloodhound',
    ritual: true,
    duration: 'Instantaneous',
    classes: ['Bard', 'Druid', 'Ranger'],
    description:
        'Describe or name a specific kind of beast or plant. Concentrating on the voice of nature in your surroundings, you learn the direction and distance to the closest creature or plant of that kind within 5 miles, if any are present.',
  ),
  _spell(
    name: 'Meld into Stone',
    level: 3,
    school: 'Transmutation',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s],
    ritual: true,
    duration: '8 Hour',
    classes: ['Cleric', 'Druid', 'Ranger'],
    description:
        'You step into a stone object or surface large enough to fully contain your body, melding yourself and all the equipment you carry with the stone for the duration. While merged with the stone, you can\'t see what occurs outside it. Minor physical damage to the stone doesn\'t harm you.',
  ),
  _spell(
    name: 'Mirage Arcane',
    level: 7,
    school: 'Illusion',
    castTime: '10 Minute',
    range: 'Sight',
    components: [_v, _s],
    duration: '10 Days',
    classes: ['Bard', 'Druid', 'Wizard'],
    description:
        'You make terrain in an area up to 1 mile square look, sound, smell, and even feel like some other sort of terrain. Creatures with Truesight can see through the illusion to the terrain\'s true form, though other elements remain.',
  ),
  _spell(
    name: 'Mislead',
    level: 5,
    school: 'Illusion',
    castTime: 'Action',
    range: 'Self',
    components: [_s],
    duration: '1 Hour',
    classes: ['Bard', 'Warlock', 'Wizard'],
    concentration: true,
    conditions: ['Invisible'],
    description:
        'You become Invisible at the same time that an illusory double of you appears where you are standing. The double lasts for the duration, but the Invisibility ends if you attack or cast a spell. You can use a Bonus Action to move your illusory double up to twice your Speed and make it gesture, speak, and behave in whatever way you choose.',
  ),
  _spell(
    name: 'Nondetection',
    level: 3,
    school: 'Abjuration',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'a pinch of diamond dust worth 25+ GP',
    materialCostGp: 25,
    materialConsumed: true,
    duration: '8 Hour',
    classes: ['Bard', 'Ranger', 'Wizard'],
    description:
        'For the duration, you hide a target that you touch from divination magic. The target can be a willing creature or a place or object no larger than 10 feet in any dimension. The target can\'t be targeted by any divination magic or perceived through magical scrying sensors.',
  ),
  _spell(
    name: 'Private Sanctum',
    level: 4,
    school: 'Abjuration',
    castTime: '10 Minute',
    range: 120,
    components: [_v, _s, _m],
    material:
        'a thin sheet of lead, a piece of opaque glass, a wad of cotton or cloth, and powdered chrysolite',
    duration: '24 Hours',
    classes: ['Wizard'],
    description:
        'You make an area within range magically secure. The area is a Cube that can be as small as 5 feet to as large as 100 feet on each side. Until the spell ends, you can choose protection effects: sound can\'t pass through the barrier; the area can\'t be viewed through divination; planar travel is blocked; teleportation is blocked.',
  ),
  _spell(
    name: 'Ray of Sickness',
    level: 1,
    school: 'Necromancy',
    castTime: 'Action',
    range: 60,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Sorcerer', 'Wizard'],
    attackType: 'Ranged',
    saveAbility: 'Constitution',
    damageTypes: ['Poison'],
    conditions: ['Poisoned'],
    description:
        'A ray of sickening greenish energy lashes out toward a creature within range. Make a ranged spell attack. On a hit, the target takes 2d8 Poison damage and must make a Constitution save or have the Poisoned condition until the end of your next turn.',
  ),
  _spell(
    name: 'Secret Chest',
    level: 4,
    school: 'Conjuration',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material:
        'an exquisite chest worth 5,000+ GP and a Tiny replica made from the same materials worth 50+ GP',
    materialCostGp: 5050,
    duration: 'Until Dispelled',
    classes: ['Wizard'],
    description:
        'You hide a chest, and all its contents, on the Ethereal Plane. You must touch the chest and the miniature replica that serves as a material component. While the chest remains on the Ethereal Plane, you can use a Magic action and touch the replica to recall the chest.',
  ),
  _spell(
    name: 'Shield of Faith',
    level: 1,
    school: 'Abjuration',
    castTime: 'Bonus Action',
    range: 60,
    components: [_v, _s, _m],
    material: 'a small parchment with a bit of holy text written on it',
    duration: '10 Minute',
    classes: ['Cleric', 'Paladin'],
    concentration: true,
    description:
        'A shimmering field appears and surrounds a creature of your choice within range, granting it a +2 bonus to AC for the duration.',
  ),
  _spell(
    name: 'Simulacrum',
    level: 7,
    school: 'Illusion',
    castTime: '12 Hour',
    range: 'Touch',
    components: [_v, _s, _m],
    material:
        'snow or ice in quantities sufficient to make a life-size copy of the duplicated creature; some hair, fingernail clippings, or other piece of that creature\'s body placed inside the snow or ice; and powdered ruby worth 1,500+ GP, sprinkled over the duplicate and consumed by the spell',
    materialCostGp: 1500,
    materialConsumed: true,
    duration: 'Until Dispelled',
    classes: ['Wizard'],
    description:
        'You shape an illusory duplicate of one Beast or Humanoid that is within range for the entire casting time of the spell. The duplicate is a creature, partially real and formed from ice or snow. It has the same statistics as the original creature, except it has half its HP maximum and is formed without any equipment.',
  ),
  _spell(
    name: 'Speak with Plants',
    level: 3,
    school: 'Transmutation',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s],
    duration: '10 Minute',
    classes: ['Bard', 'Druid', 'Ranger'],
    description:
        'You imbue plants within 30 feet of you with limited sentience and animation, giving them the ability to communicate with you and follow your simple commands. You can question plants about events in the area in the past 24 hours, gaining information about creatures that have passed, weather, and other circumstances.',
  ),
  _spell(
    name: 'Spider Climb',
    level: 2,
    school: 'Transmutation',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'a drop of bitumen and a spider',
    duration: '1 Hour',
    classes: ['Sorcerer', 'Warlock', 'Wizard'],
    concentration: true,
    description:
        'Until the spell ends, one willing creature you touch gains the ability to move up, down, and across vertical surfaces and upside down along ceilings, while leaving its hands free. The target also gains a Climb Speed equal to its Walk Speed.',
  ),
  _spell(
    name: 'Starry Wisp',
    level: 0,
    school: 'Evocation',
    castTime: 'Action',
    range: 60,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Bard', 'Druid'],
    attackType: 'Ranged',
    damageTypes: ['Radiant'],
    description:
        'You launch a mote of light at a creature or object within range. Make a ranged spell attack. On a hit, the target takes 1d8 Radiant damage and emits Dim Light in a 10-foot radius until the start of your next turn.\n\n*Cantrip Upgrade.* The damage increases by 1d8 at levels 5, 11, and 17.',
  ),
  _spell(
    name: 'Stone Shape',
    level: 4,
    school: 'Transmutation',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material:
        'soft clay, which must be worked into roughly the desired shape of the stone object',
    duration: 'Instantaneous',
    classes: ['Cleric', 'Druid', 'Wizard'],
    description:
        'You touch a stone object of Medium size or smaller or a section of stone no more than 5 feet in any dimension and form it into any shape that suits your purpose.',
  ),
  _spell(
    name: 'Telepathic Bond',
    level: 5,
    school: 'Divination',
    castTime: 'Action',
    range: 30,
    components: [_v, _s, _m],
    material: 'pieces of eggshell from two different kinds of creatures',
    ritual: true,
    duration: '1 Hour',
    classes: ['Bard', 'Wizard'],
    description:
        'You forge a telepathic link among up to eight willing creatures of your choice within range. Until the spell ends, the targets can communicate telepathically through the bond regardless of language. The bond is broken if any of the linked creatures travel to a different plane.',
  ),
  _spell(
    name: 'Teleportation Circle',
    level: 5,
    school: 'Conjuration',
    castTime: '1 Minute',
    range: 10,
    components: [_v, _m],
    material:
        'rare chalks and inks infused with precious gems worth 50+ GP, all consumed by the spell',
    materialCostGp: 50,
    materialConsumed: true,
    duration: '1 Round',
    classes: ['Bard', 'Sorcerer', 'Warlock', 'Wizard'],
    description:
        'As you cast the spell, you draw a 10-foot-diameter circle on the ground inscribed with sigils that link your location to a permanent teleportation circle of your choice whose sigil sequence you know. A shimmering portal opens within the circle and remains until the end of your next turn.',
  ),
  _spell(
    name: 'Tiny Hut',
    level: 3,
    school: 'Evocation',
    castTime: '1 Minute',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'a small crystal bead',
    ritual: true,
    duration: '8 Hour',
    classes: ['Bard', 'Wizard'],
    description:
        'A 10-foot-radius immobile dome of force springs into existence around and above you and remains stationary for the duration. The spell ends if you leave its area. Nine creatures of Medium size or smaller can fit inside the dome with you.',
  ),
  _spell(
    name: 'Tsunami',
    level: 8,
    school: 'Conjuration',
    castTime: '1 Minute',
    range: 5280,
    components: [_v, _s],
    duration: '6 Round',
    classes: ['Druid'],
    concentration: true,
    saveAbility: 'Strength',
    damageTypes: ['Bludgeoning'],
    description:
        'A wall of water 300 feet long, 300 feet high, and 50 feet thick springs into existence at a point you can see within range. Each creature in the wall\'s area must make a Strength save: 6d10 Bludgeoning damage on a fail or half on a save. The wall lasts for the duration, moving 50 feet away from you each round.',
  ),
  _spell(
    name: 'Unseen Servant',
    level: 1,
    school: 'Conjuration',
    castTime: 'Action',
    range: 60,
    components: [_v, _s, _m],
    material: 'a piece of string and a bit of wood',
    ritual: true,
    duration: '1 Hour',
    classes: ['Bard', 'Warlock', 'Wizard'],
    description:
        'You create an Invisible, mindless, shapeless force that performs simple tasks at your command until the spell ends. The servant has AC 10, 1 HP, and Strength 2 and can\'t attack. As a Bonus Action, you can mentally command the servant to move up to 15 feet and interact with an object.',
  ),
  _spell(
    name: 'Vitriolic Sphere',
    level: 4,
    school: 'Evocation',
    castTime: 'Action',
    range: 150,
    components: [_v, _s, _m],
    material: 'a drop of giant slug bile',
    duration: 'Instantaneous',
    classes: ['Sorcerer', 'Wizard'],
    saveAbility: 'Dexterity',
    damageTypes: ['Acid'],
    description:
        'You point at a location within range, and a glowing 1-foot ball of emerald acid streaks there and explodes in a 20-foot-radius Sphere. Each creature in the area must make a Dex save: 10d4 Acid damage on a fail (plus 5d4 at the end of its next turn) or half on a save and no damage at the end of its next turn.',
  ),
  _spell(
    name: 'Warding Bond',
    level: 2,
    school: 'Abjuration',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material:
        'a pair of platinum rings worth 50+ GP each, which you and the target must wear for the duration',
    materialCostGp: 100,
    duration: '1 Hour',
    classes: ['Cleric', 'Paladin'],
    description:
        'This spell wards a willing creature you touch and creates a mystic connection between you and the target until the spell ends. While the target is within 60 feet of you, it gains a +1 bonus to AC and saves and Resistance to all damage. Each time it takes damage, you take the same amount of damage.',
  ),

  // ─── Missing canonical spells — batch 2 (smites + summons) ─────────────
  _spell(
    name: 'Arcane Hand',
    level: 5,
    school: 'Evocation',
    castTime: 'Action',
    range: 120,
    components: [_v, _s, _m],
    material: 'an eggshell and a snakeskin glove',
    duration: '1 Minute',
    classes: ['Sorcerer', 'Wizard'],
    concentration: true,
    description:
        'You create a Large hand of shimmering, translucent force in an unoccupied space that you can see within range. The hand lasts for the duration. The hand has AC 20 and HP equal to your HP maximum. As a Bonus Action, you can move the hand up to 60 feet and choose effects: Clenched Fist (4d8 Force damage), Forceful Hand (push), Grasping Hand (grapple), or Interposing Hand (provide cover).',
  ),
  _spell(
    name: 'Aura of Life',
    level: 4,
    school: 'Abjuration',
    castTime: 'Action',
    range: 'Self',
    components: [_v],
    duration: '10 Minute',
    classes: ['Cleric', 'Paladin'],
    concentration: true,
    description:
        'Life-preserving energy radiates from you in a 30-foot Emanation for the duration. Each non-hostile creature in the Emanation (including you) has Resistance to Necrotic damage, and its HP maximum can\'t be reduced. A non-hostile, living creature with 0 HP regains 1 HP at the start of its turn while it\'s in the Emanation.',
  ),
  _spell(
    name: 'Awaken',
    level: 5,
    school: 'Transmutation',
    castTime: '8 Hour',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'an agate worth 1,000+ GP, which the spell consumes',
    materialCostGp: 1000,
    materialConsumed: true,
    duration: 'Instantaneous',
    classes: ['Bard', 'Druid'],
    description:
        'After spending the casting time tracing magical pathways within a precious gemstone, you touch a Huge or smaller Beast or Plant. The target gains an Intelligence of 10 if its Intelligence is lower, the ability to speak one language you know, and the ability to move its limbs (if Plant). The target is Charmed by you for 30 days.',
  ),
  _spell(
    name: 'Divine Smite',
    level: 1,
    school: 'Evocation',
    castTime: 'Bonus Action',
    range: 'Self',
    components: [_v],
    duration: 'Instantaneous',
    classes: ['Paladin'],
    damageTypes: ['Radiant'],
    description:
        'The next time you hit a creature with a Melee weapon attack during the current turn, the weapon flares with light, and the attack deals an extra 2d8 Radiant damage to the target. If the target is a Fiend or an Undead, the damage increases by 1d8.',
  ),
  _spell(
    name: 'Searing Smite',
    level: 1,
    school: 'Evocation',
    castTime: 'Bonus Action',
    range: 'Self',
    components: [_v],
    duration: '1 Minute',
    classes: ['Paladin'],
    saveAbility: 'Constitution',
    damageTypes: ['Fire'],
    description:
        'The next time you hit a creature with a weapon attack before the spell ends, your weapon flares with white-hot intensity, and the attack deals an extra 1d6 Fire damage. The target ignites in flames and at the start of each of its turns until the spell ends, the target must make a Constitution save or take 1d6 Fire damage.',
  ),
  _spell(
    name: 'Shining Smite',
    level: 2,
    school: 'Transmutation',
    castTime: 'Bonus Action',
    range: 'Self',
    components: [_v],
    duration: '1 Minute',
    classes: ['Paladin'],
    concentration: true,
    damageTypes: ['Radiant'],
    description:
        'The target hit by the strike takes an extra 2d6 Radiant damage from the attack. Until the spell ends, the target sheds Bright Light in a 5-foot radius, attack rolls against it have Advantage, and it can\'t benefit from the Invisible condition.',
  ),
  _spell(
    name: 'Summon Dragon',
    level: 5,
    school: 'Conjuration',
    castTime: 'Action',
    range: 60,
    components: [_v, _s, _m],
    material: 'an art object depicting a dragon worth 5,000+ GP',
    materialCostGp: 5000,
    duration: '1 Hour',
    classes: ['Wizard'],
    concentration: true,
    description:
        'You call forth a dragon spirit. It manifests in an unoccupied space you can see within range. This corporeal form uses the Draconic Spirit stat block. The creature is an ally to you and your allies and obeys your commands.',
  ),

  // ─── Missing canonical spells — batch 3 (gap closure) ─────────────────
  _spell(
    name: 'Sorcerous Burst',
    level: 0,
    school: 'Evocation',
    castTime: 'Action',
    range: 120,
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Sorcerer'],
    attackType: 'Ranged',
    damageTypes: [
      'Acid',
      'Cold',
      'Fire',
      'Lightning',
      'Poison',
      'Psychic',
      'Thunder',
    ],
    description:
        'You cast sorcerous energy at one creature or object within range. Make a ranged spell attack against the target. On a hit, the target takes 1d8 damage of a type you choose: Acid, Cold, Fire, Lightning, Poison, Psychic, or Thunder. If you roll an 8 on the d8, you can roll another d8 and add it to the damage; the maximum number of bonus d8s you can add equals your spellcasting ability modifier.\n\n**Cantrip Upgrade.** Damage increases by 1d8 at levels 5 (2d8), 11 (3d8), and 17 (4d8).',
  ),
  _spell(
    name: 'Floating Disk',
    level: 1,
    school: 'Conjuration',
    castTime: 'Action',
    range: 30,
    components: [_v, _s, _m],
    material: 'a drop of mercury',
    ritual: true,
    duration: '1 Hour',
    classes: ['Wizard'],
    description:
        'A circular, horizontal plane of force, 3 feet in diameter and 1 inch thick, springs into existence in an unoccupied space within range. The disk hovers 3 feet off the ground, can hold up to 500 lb, and follows you, remaining within 20 feet of you. Anything beyond that weight, or that takes the disk more than 100 feet from you, ends the spell.',
  ),
  _spell(
    name: 'Inflict Wounds',
    level: 1,
    school: 'Necromancy',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s],
    duration: 'Instantaneous',
    classes: ['Cleric'],
    saveAbility: 'Constitution',
    damageTypes: ['Necrotic'],
    description:
        'A creature you touch makes a Constitution saving throw, taking 2d10 Necrotic damage on a failed save or half as much on a successful one.\n\n**Using a Higher-Level Spell Slot.** Damage increases by 1d10 for each spell slot level above 1.',
  ),
  _spell(
    name: 'Arcanist\'s Magic Aura',
    level: 2,
    school: 'Illusion',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'a small square of silk',
    duration: '24 Hours',
    classes: ['Wizard'],
    description:
        'You place an illusion on a creature or object you touch so divination spells reveal false information about it. Choose one or both effects: False Aura makes the target appear magical (or non-magical), or registers as a different school of magic; Mask conceals a creature\'s creature type, instead reading as the type you choose. The effect lasts 24 hours.',
  ),
  _spell(
    name: 'Call Lightning',
    level: 3,
    school: 'Conjuration',
    castTime: 'Action',
    range: 120,
    components: [_v, _s],
    duration: '10 Minute',
    classes: ['Druid'],
    concentration: true,
    saveAbility: 'Dexterity',
    damageTypes: ['Lightning'],
    description:
        'A storm cloud appears at a point in the air you can see within range, in the shape of a Cylinder 10 feet tall with a 60-foot radius. When you cast the spell, choose a point under the cloud — a bolt of lightning flashes down. Each creature within 5 feet of that point makes a Dex save, taking 3d10 Lightning damage on a failure or half on a success. On each of your later turns, you can take a Magic action to call down another bolt.\n\n**Using a Higher-Level Spell Slot.** Damage increases by 1d10 for each spell slot level above 3.',
  ),
  _spell(
    name: 'Vampiric Touch',
    level: 3,
    school: 'Necromancy',
    castTime: 'Action',
    range: 'Self',
    components: [_v, _s],
    duration: '1 Minute',
    classes: ['Sorcerer', 'Warlock', 'Wizard'],
    concentration: true,
    attackType: 'Melee',
    damageTypes: ['Necrotic'],
    description:
        'The touch of your shadow-wreathed hand can siphon life force. Make a melee spell attack against a creature within your reach. On a hit, the target takes 3d6 Necrotic damage, and you regain HP equal to half the Necrotic damage dealt. Until the spell ends, you can make this attack again on each of your turns as a Magic action.\n\n**Using a Higher-Level Spell Slot.** Damage increases by 1d6 for each spell slot level above 3.',
  ),
  _spell(
    name: 'Blade Barrier',
    level: 6,
    school: 'Evocation',
    castTime: 'Action',
    range: 90,
    components: [_v, _s],
    duration: '10 Minute',
    classes: ['Cleric'],
    concentration: true,
    saveAbility: 'Dexterity',
    damageTypes: ['Force'],
    description:
        'You create a vertical wall of whirling, razor-sharp blades made of magical force. The wall is up to 100 feet long, 20 feet high, and 5 feet thick. The wall provides Three-Quarters Cover, and its space is Difficult Terrain. A creature in the wall\'s space when it appears or that enters it for the first time on a turn must make a Dex save: 6d10 Force damage on a fail or half on a save.',
  ),
  _spell(
    name: 'Create Undead',
    level: 6,
    school: 'Necromancy',
    castTime: '1 Minute',
    range: 10,
    components: [_v, _s, _m],
    material:
        'one clay pot filled with grave dirt, one clay pot filled with brackish water, and one 150 GP black onyx stone for each corpse',
    materialCostGp: 150,
    duration: 'Instantaneous',
    classes: ['Cleric', 'Warlock', 'Wizard'],
    description:
        'You can cast this spell only at night. Choose up to three corpses of Medium or Small Humanoids within range. Each becomes a Ghoul under your control. The spell\'s magic affects each Ghoul for 24 hours, after which it ignores your commands. To maintain control for another 24 hours, recast the spell on the Ghouls before the current 24-hour period ends.\n\n**Using a Higher-Level Spell Slot.** With a level 7 slot create or reassert control over four Ghouls; level 8: five Ghouls or two Ghasts/Wights; level 9: six Ghouls, three Ghasts/Wights, or two Mummies.',
  ),
  _spell(
    name: 'Irresistible Dance',
    level: 6,
    school: 'Enchantment',
    castTime: 'Action',
    range: 30,
    components: [_v],
    duration: '1 Minute',
    classes: ['Bard', 'Wizard'],
    concentration: true,
    saveAbility: 'Wisdom',
    conditions: ['Charmed'],
    description:
        'One creature that you can see within range must make a Wisdom saving throw. On a successful save, the target dances comically until the end of its next turn, during which it must spend all its movement to dance in place. On a failed save, the target has the Charmed condition for the duration. While Charmed, the target dances comically, must use all its movement to dance in place, has Disadvantage on Dexterity saves and attack rolls, and other creatures have Advantage on attack rolls against it.',
  ),
  _spell(
    name: 'Wind Walk',
    level: 6,
    school: 'Transmutation',
    castTime: '1 Minute',
    range: 30,
    components: [_v, _s, _m],
    material: 'fire and holy water',
    duration: '8 Hour',
    classes: ['Druid'],
    description:
        'You and up to ten willing creatures within range assume a gaseous form, appearing as a wisp of cloud. While in this cloud form, a creature has a Fly Speed of 300 feet and Resistance to damage from nonmagical weapons. Any equipment worn or carried transforms with the creature. The only actions a creature can take are Dash and reverting to normal form (which requires 1 minute and ends the spell on it).',
  ),
  _spell(
    name: 'Magnificent Mansion',
    level: 7,
    school: 'Conjuration',
    castTime: '1 Minute',
    range: 300,
    components: [_v, _s, _m],
    material:
        'a miniature portal carved from ivory, a small block of polished marble, and a tiny silver spoon, each item worth 5+ GP',
    duration: '24 Hours',
    classes: ['Bard', 'Wizard'],
    description:
        'You conjure an extradimensional dwelling in range that lasts for the duration. You choose where its one entrance is, a 5-foot-by-10-foot opening that only creatures you designate can enter and that you can dismiss at will. Inside, the mansion has a foyer, several chambers, and 100 servants. The atmosphere is clean and fresh; the temperature is mild; food and drink are conjured for up to 100 people.',
  ),
  // ─── SRD 5.2.1 gap closure (ported from SRD pack on removal) ──────────
  _spell(
    name: 'Contingency',
    level: 6,
    school: 'Abjuration',
    castTime: '1 Minute',
    range: 'Self',
    components: [_v, _s, _m],
    material: 'a gem-encrusted statuette of yourself worth 1,500+ GP',
    materialCostGp: 1500,
    materialConsumed: true,
    duration: '10 Days',
    classes: ['Wizard'],
    description:
        'Choose a spell of level 5 or lower that you can cast, that has a casting time of an action, and that can target you. You cast that spell—called the contingent spell—as part of casting Contingency, expending spell slots for both, but the contingent spell doesn\'t come into effect. Instead, it takes effect when a certain trigger occurs. You describe that trigger when you cast the two spells. For example, a Contingency cast with Water Breathing might stipulate that Water Breathing comes into effect when you are engulfed in water or a similar liquid. The contingent spell takes effect immediately after the trigger occurs for the first time, whether or not you want it to, and then Contingency ends. The contingent spell takes effect only on you, even if it can normally target others. You can use only one Contingency spell at a time. If you cast this spell again, the effect of another Contingency spell on you ends. Also, Contingency ends on you if its material component is ever not on your person.',
  ),
  _spell(
    name: 'Dissonant Whispers',
    level: 1,
    school: 'Enchantment',
    castTime: 'Action',
    range: 60,
    components: [_v],
    duration: 'Instantaneous',
    saveAbility: 'Wisdom',
    damageTypes: ['Psychic'],
    classes: ['Bard'],
    description:
        'One creature of your choice that you can see within range hears a discordant melody in its mind. The target makes a Wisdom saving throw. On a failed save, it takes 3d6 Psychic damage and must immediately use its Reaction, if available, to move as far away from you as it can, using the safest route. On a successful save, the target takes half as much damage only.',
  ),
  _spell(
    name: 'Dragon\'s Breath',
    level: 2,
    school: 'Transmutation',
    castTime: 'Bonus Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'a hot pepper',
    duration: '1 Minute',
    concentration: true,
    saveAbility: 'Dexterity',
    classes: ['Sorcerer', 'Wizard'],
    description:
        'You touch one willing creature, and choose Acid, Cold, Fire, Lightning, or Poison. Until the spell ends, the target can take a Magic action to exhale a 15-foot Cone. Each creature in that area makes a Dexterity saving throw, taking 3d6 damage of the chosen type on a failed save or half as much damage on a successful one.\n\n'
        '**At Higher Levels.** The damage increases by 1d6 for each spell slot level above 2.',
  ),
  _spell(
    name: 'Instant Summons',
    level: 6,
    school: 'Conjuration',
    castTime: '1 Minute',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'a sapphire worth 1,000+ GP',
    materialCostGp: 1000,
    materialConsumed: true,
    duration: 'Until Dispelled',
    ritual: true,
    classes: ['Wizard'],
    description:
        'You touch the sapphire used in the casting and an object weighing 10 pounds or less whose longest dimension is 6 feet or less. The spell leaves an Invisible mark on that object and invisibly inscribes the object\'s name on the sapphire. Each time you cast this spell, you must use a different sapphire. Thereafter, you can take a Magic action to speak the object\'s name and crush the sapphire. The object instantly appears in your hand regardless of physical or planar distances, and the spell ends. If another creature is holding or carrying the object, crushing the sapphire doesn\'t transport it, but instead you learn who that creature is and where that creature is currently located.',
  ),
  _spell(
    name: 'Phantasmal Force',
    level: 2,
    school: 'Illusion',
    castTime: 'Action',
    range: 60,
    components: [_v, _s, _m],
    material: 'a bit of fleece',
    duration: '1 Minute',
    concentration: true,
    saveAbility: 'Intelligence',
    classes: ['Bard', 'Sorcerer', 'Wizard'],
    description:
        'You attempt to craft an illusion in the mind of a creature you can see within range. The target makes an Intelligence saving throw. On a failed save, you create a phantasmal object, creature, or other phenomenon that is no larger than a 10-foot Cube and that is perceivable only to the target for the duration. The phantasm includes sound, temperature, and other stimuli. The target can take a Study action to examine the phantasm with an Intelligence (Investigation) check against your spell save DC. If the check succeeds, the target realizes that the phantasm is an illusion, and the spell ends. While affected by the spell, the target treats the phantasm as if it were real and rationalizes any illogical outcomes from interacting with it. For example, if the target steps through a phantasmal bridge and survives the fall, it believes the bridge exists and something else caused it to fall. An affected target can even take damage from the illusion if the phantasm represents a dangerous creature or hazard. On each of your turns, such a phantasm can deal 2d8 Psychic damage to the target if it is in the phantasm\'s area or within 5 feet of the phantasm. The target perceives the damage as a type appropriate to the illusion.',
  ),
  _spell(
    name: 'Sequester',
    level: 7,
    school: 'Transmutation',
    castTime: 'Action',
    range: 'Touch',
    components: [_v, _s, _m],
    material: 'gem dust worth 5,000+ GP',
    materialCostGp: 5000,
    materialConsumed: true,
    duration: 'Until Dispelled',
    classes: ['Wizard'],
    description:
        'With a touch, you magically sequester an object or a willing creature. For the duration, the target has the Invisible condition and can\'t be targeted by Divination spells, detected by magic, or viewed remotely with magic. If the target is a creature, it enters a state of suspended animation; it has the Unconscious condition, doesn\'t age, and doesn\'t need food, water, or air. You can set a condition for the spell to end early. The condition can be anything you choose, but it must occur or be visible within 1 mile of the target. Examples include "after 1,000 years" or "when the tarrasque awakens." This spell also ends if the target takes any damage.',
  ),
  _spell(
    name: 'Transport via Plants',
    level: 6,
    school: 'Conjuration',
    castTime: 'Action',
    range: 10,
    components: [_v, _s],
    duration: '1 Minute',
    classes: ['Druid'],
    description:
        'This spell creates a magical link between a Large or larger inanimate plant within range and another plant, at any distance, on the same plane of existence. You must have seen or touched the destination plant at least once before. For the duration, any creature can step into the target plant and exit from the destination plant by using 5 feet of movement.',
  ),
];
