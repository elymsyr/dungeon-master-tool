// SRD 5.2.1 Feats (pp. 87–88: Origin / General / Fighting Style / Epic Boon).
//
// Per-feat fields populated:
//   category_ref → Tier-0 feat-category lookup (Origin / General / Fighting
//     Style / Epic Boon).
//   prereq_min_character_level — parsed from "Level N+" prerequisite.
//   prereq_requires_spellcasting — true when "Spellcasting Feature" listed.
//   prereq_ability_ref + prereq_min_score — when "<Ability> N+" listed.
//   prerequisite — narrative repeat of the prereq line.
//   repeatable + repeatable_limit (null = unlimited).
//   asi_ability_options + asi_amount + asi_max_score — typed ASI gate.
//   benefits — markdown body.

import '_helpers.dart';

List<Map<String, dynamic>> srdFeats() => [
      // ─── Origin Feats ────────────────────────────────────────────────────
      packEntity(
        slug: 'feat',
        name: 'Alert',
        description:
            'You spot trouble before it happens and can swap places with an ally at the start of combat.',
        attributes: {
          'category_ref': lookup('feat-category', 'Origin'),
          'repeatable': false,
          'benefits':
              'You gain the following benefits.\n\n'
                  '**Initiative Proficiency.** When you roll Initiative, you can add your Proficiency Bonus to the roll.\n\n'
                  '**Initiative Swap.** Immediately after you roll Initiative, you can swap your Initiative with the Initiative of one willing ally in the same combat. You can\'t make this swap if you or the ally has the Incapacitated condition.',
        },
      ),
      packEntity(
        slug: 'feat',
        name: 'Magic Initiate',
        description:
            'You learn two cantrips and a level 1 spell from the Cleric, Druid, or Wizard list.',
        attributes: {
          'category_ref': lookup('feat-category', 'Origin'),
          'repeatable': true,
          'player_choices': [
            {
                'group_id': 'list',
                'label': 'Spell List',
                'prompt': 'Choose which class list this feat draws from.',
                'pick_kind': 'enum',
                'pick': 1,
                'options': [
                  {'id': 'Cleric', 'label': 'Cleric'},
                  {'id': 'Druid', 'label': 'Druid'},
                  {'id': 'Wizard', 'label': 'Wizard'},
                ],
              },
            {
                'group_id': 'cantrips',
                'label': 'Cantrips',
                'prompt': 'Pick two cantrips from the chosen list.',
                'pick_kind': 'spell_from_list',
                'pick': 2,
                'list_group_id': 'list',
                'spell_level': 0,
              },
            {
                'group_id': 'level1',
                'label': 'Level 1 Spell',
                'prompt': 'Pick one level-1 spell from the chosen list.',
                'pick_kind': 'spell_from_list',
                'pick': 1,
                'list_group_id': 'list',
                'spell_level': 1,
              },
          ],
          'benefits':
              'You gain the following benefits.\n\n'
                  '**Two Cantrips.** You learn two cantrips of your choice from the Cleric, Druid, or Wizard spell list. Intelligence, Wisdom, or Charisma is your spellcasting ability for this feat\'s spells (choose when you select this feat).\n\n'
                  '**Level 1 Spell.** Choose a level 1 spell from the same list you selected for this feat\'s cantrips. You always have that spell prepared. You can cast it once without a spell slot, and you regain the ability to cast it in that way when you finish a Long Rest. You can also cast the spell using any spell slots you have.\n\n'
                  '**Spell Change.** Whenever you gain a new level, you can replace one of the spells you chose for this feat with a different spell of the same level from the chosen spell list.\n\n'
                  '**Repeatable.** You can take this feat more than once, but you must choose a different spell list each time.',
        },
      ),
      packEntity(
        slug: 'feat',
        name: 'Savage Attacker',
        description:
            'Once per turn you can re-roll a weapon\'s damage and use either result.',
        attributes: {
          'category_ref': lookup('feat-category', 'Origin'),
          'repeatable': false,
          'benefits':
              'You\'ve trained to deal particularly damaging strikes. Once per turn when you hit a target with a weapon, you can roll the weapon\'s damage dice twice and use either roll against the target.',
        },
      ),
      packEntity(
        slug: 'feat',
        name: 'Skilled',
        description:
            'You gain proficiency with three skills or tools of your choice.',
        attributes: {
          'category_ref': lookup('feat-category', 'Origin'),
          'repeatable': true,
          'player_choices': [
            {
                'group_id': 'picks',
                'label': 'Skill or Tool',
                'prompt':
                    'Pick three — any combination of skills and tools.',
                'pick_kind': 'skill_or_tool',
                'pick': 3,
              },
          ],
          'benefits':
              'You gain proficiency in any combination of three skills or tools of your choice.\n\n'
                  '**Repeatable.** You can take this feat more than once.',
        },
      ),

      // ─── General Feats ───────────────────────────────────────────────────
      packEntity(
        slug: 'feat',
        name: 'Ability Score Improvement',
        description:
            'Increase one ability score by 2 or two ability scores by 1 (max 20).',
        attributes: {
          'category_ref': lookup('feat-category', 'General'),
          'prereq_min_character_level': 4,
          'prerequisite': 'Level 4+',
          'repeatable': true,
          'asi_ability_options': [
            lookup('ability', 'Strength'),
            lookup('ability', 'Dexterity'),
            lookup('ability', 'Constitution'),
            lookup('ability', 'Intelligence'),
            lookup('ability', 'Wisdom'),
            lookup('ability', 'Charisma'),
          ],
          'asi_amount': 2,
          'asi_max_score': 20,
          'benefits':
              'Increase one ability score of your choice by 2, or increase two ability scores of your choice by 1. This feat can\'t increase an ability score above 20.\n\n'
                  '**Repeatable.** You can take this feat more than once.',
        },
      ),
      packEntity(
        slug: 'feat',
        name: 'Grappler',
        description:
            'Your Unarmed Strikes can both damage and grapple, with Advantage on attacks against creatures you\'ve grappled.',
        attributes: {
          'category_ref': lookup('feat-category', 'General'),
          'prereq_min_character_level': 4,
          'prerequisite':
              'Level 4+, Strength or Dexterity 13+',
          'prereq_min_score': 13,
          'repeatable': false,
          'asi_ability_options': [
            lookup('ability', 'Strength'),
            lookup('ability', 'Dexterity'),
          ],
          'asi_amount': 1,
          'asi_max_score': 20,
          'benefits':
              'You gain the following benefits.\n\n'
                  '**Ability Score Increase.** Increase your Strength or Dexterity score by 1, to a maximum of 20.\n\n'
                  '**Punch and Grab.** When you hit a creature with an Unarmed Strike as part of the Attack action on your turn, you can use both the Damage and the Grapple option. You can use this benefit only once per turn.\n\n'
                  '**Attack Advantage.** You have Advantage on attack rolls against a creature Grappled by you.\n\n'
                  '**Fast Wrestler.** You don\'t have to spend extra movement to move a creature Grappled by you if the creature is your size or smaller.',
        },
      ),

      // ─── Fighting Style Feats ────────────────────────────────────────────
      packEntity(
        slug: 'feat',
        name: 'Archery',
        description: '+2 to attack rolls with Ranged weapons.',
        attributes: {
          'category_ref': lookup('feat-category', 'Fighting Style'),
          'prerequisite': 'Fighting Style Feature',
          'repeatable': false,
          'benefits':
              'You gain a +2 bonus to attack rolls you make with Ranged weapons.',
        },
      ),
      packEntity(
        slug: 'feat',
        name: 'Defense',
        description: '+1 AC while wearing armor.',
        attributes: {
          'category_ref': lookup('feat-category', 'Fighting Style'),
          'prerequisite': 'Fighting Style Feature',
          'repeatable': false,
          'ac_bonus': 1,
          'mechanical_notes': 'Only while wearing Light, Medium, or Heavy armor',
          'benefits':
              'While you\'re wearing Light, Medium, or Heavy armor, you gain a +1 bonus to Armor Class.',
        },
      ),
      packEntity(
        slug: 'feat',
        name: 'Great Weapon Fighting',
        description:
            'Treat 1s and 2s on damage dice as 3s when wielding a two-handed melee weapon.',
        attributes: {
          'category_ref': lookup('feat-category', 'Fighting Style'),
          'prerequisite': 'Fighting Style Feature',
          'repeatable': false,
          'benefits':
              'When you roll damage for an attack you make with a Melee weapon that you are holding with two hands, you can treat any 1 or 2 on a damage die as a 3. The weapon must have the Two-Handed or Versatile property to gain this benefit.',
        },
      ),
      packEntity(
        slug: 'feat',
        name: 'Two-Weapon Fighting',
        description:
            'Add your ability modifier to the damage of the off-hand attack.',
        attributes: {
          'category_ref': lookup('feat-category', 'Fighting Style'),
          'prerequisite': 'Fighting Style Feature',
          'repeatable': false,
          'benefits':
              'When you make an extra attack as a result of using a weapon that has the Light property, you can add your ability modifier to the damage of that attack if you aren\'t already adding it to the damage.',
        },
      ),

      // ─── Epic Boon Feats ─────────────────────────────────────────────────
      packEntity(
        slug: 'feat',
        name: 'Boon of Combat Prowess',
        description:
            'Once per turn convert a missed attack into a hit.',
        attributes: {
          'category_ref': lookup('feat-category', 'Epic Boon'),
          'prereq_min_character_level': 19,
          'prerequisite': 'Level 19+',
          'repeatable': false,
          'asi_ability_options': [
            lookup('ability', 'Strength'),
            lookup('ability', 'Dexterity'),
            lookup('ability', 'Constitution'),
            lookup('ability', 'Intelligence'),
            lookup('ability', 'Wisdom'),
            lookup('ability', 'Charisma'),
          ],
          'asi_amount': 1,
          'asi_max_score': 30,
          'benefits':
              'You gain the following benefits.\n\n'
                  '**Ability Score Increase.** Increase one ability score of your choice by 1, to a maximum of 30.\n\n'
                  '**Peerless Aim.** When you miss with an attack roll, you can hit instead. Once you use this benefit, you can\'t use it again until the start of your next turn.',
        },
      ),
      packEntity(
        slug: 'feat',
        name: 'Boon of Dimensional Travel',
        description:
            'After Attack or Magic action, teleport up to 30 feet.',
        attributes: {
          'category_ref': lookup('feat-category', 'Epic Boon'),
          'prereq_min_character_level': 19,
          'prerequisite': 'Level 19+',
          'repeatable': false,
          'asi_ability_options': [
            lookup('ability', 'Strength'),
            lookup('ability', 'Dexterity'),
            lookup('ability', 'Constitution'),
            lookup('ability', 'Intelligence'),
            lookup('ability', 'Wisdom'),
            lookup('ability', 'Charisma'),
          ],
          'asi_amount': 1,
          'asi_max_score': 30,
          'benefits':
              'You gain the following benefits.\n\n'
                  '**Ability Score Increase.** Increase one ability score of your choice by 1, to a maximum of 30.\n\n'
                  '**Blink Steps.** Immediately after you take the Attack action or the Magic action, you can teleport up to 30 feet to an unoccupied space you can see.',
        },
      ),
      packEntity(
        slug: 'feat',
        name: 'Boon of Fate',
        description:
            'Roll 2d4 to alter the result of a D20 Test you witness.',
        attributes: {
          'category_ref': lookup('feat-category', 'Epic Boon'),
          'prereq_min_character_level': 19,
          'prerequisite': 'Level 19+',
          'repeatable': false,
          'asi_ability_options': [
            lookup('ability', 'Strength'),
            lookup('ability', 'Dexterity'),
            lookup('ability', 'Constitution'),
            lookup('ability', 'Intelligence'),
            lookup('ability', 'Wisdom'),
            lookup('ability', 'Charisma'),
          ],
          'asi_amount': 1,
          'asi_max_score': 30,
          'benefits':
              'You gain the following benefits.\n\n'
                  '**Ability Score Increase.** Increase one ability score of your choice by 1, to a maximum of 30.\n\n'
                  '**Improve Fate.** When you or another creature within 60 feet of you succeeds on or fails a D20 Test, you can roll 2d4 and apply the total rolled as a bonus or penalty to the d20 roll. Once you use this benefit, you can\'t use it again until you roll Initiative or finish a Short or Long Rest.',
        },
      ),
      packEntity(
        slug: 'feat',
        name: 'Boon of Irresistible Offense',
        description:
            'Damage ignores Resistance; crits deal extra damage equal to the boosted ability score.',
        attributes: {
          'category_ref': lookup('feat-category', 'Epic Boon'),
          'prereq_min_character_level': 19,
          'prerequisite': 'Level 19+',
          'repeatable': false,
          'asi_ability_options': [
            lookup('ability', 'Strength'),
            lookup('ability', 'Dexterity'),
          ],
          'asi_amount': 1,
          'asi_max_score': 30,
          'benefits':
              'You gain the following benefits.\n\n'
                  '**Ability Score Increase.** Increase your Strength or Dexterity score by 1, to a maximum of 30.\n\n'
                  '**Overcome Defenses.** The Bludgeoning, Piercing, and Slashing damage you deal always ignores Resistance.\n\n'
                  '**Overwhelming Strike.** When you roll a 20 on the d20 for an attack roll, you can deal extra damage to the target equal to the ability score increased by this feat. The extra damage\'s type is the same as the attack\'s type.',
        },
      ),
      packEntity(
        slug: 'feat',
        name: 'Boon of Spell Recall',
        description:
            'Roll 1d4 each spell cast with a level 1–4 slot; on a match the slot isn\'t expended.',
        attributes: {
          'category_ref': lookup('feat-category', 'Epic Boon'),
          'prereq_min_character_level': 19,
          'prereq_requires_spellcasting': true,
          'prerequisite': 'Level 19+, Spellcasting Feature',
          'repeatable': false,
          'asi_ability_options': [
            lookup('ability', 'Intelligence'),
            lookup('ability', 'Wisdom'),
            lookup('ability', 'Charisma'),
          ],
          'asi_amount': 1,
          'asi_max_score': 30,
          'benefits':
              'You gain the following benefits.\n\n'
                  '**Ability Score Increase.** Increase your Intelligence, Wisdom, or Charisma score by 1, to a maximum of 30.\n\n'
                  '**Free Casting.** Whenever you cast a spell with a level 1–4 spell slot, roll 1d4. If the number you roll is the same as the slot\'s level, the slot isn\'t expended.',
        },
      ),
      packEntity(
        slug: 'feat',
        name: 'Boon of the Night Spirit',
        description:
            'Become Invisible in dim light or darkness and take Resistance to most damage.',
        attributes: {
          'category_ref': lookup('feat-category', 'Epic Boon'),
          'prereq_min_character_level': 19,
          'prerequisite': 'Level 19+',
          'repeatable': false,
          'asi_ability_options': [
            lookup('ability', 'Strength'),
            lookup('ability', 'Dexterity'),
            lookup('ability', 'Constitution'),
            lookup('ability', 'Intelligence'),
            lookup('ability', 'Wisdom'),
            lookup('ability', 'Charisma'),
          ],
          'asi_amount': 1,
          'asi_max_score': 30,
          'mechanical_notes':
              'While in Dim Light or Darkness: Resistance to all damage '
              'except Psychic and Radiant',
          'benefits':
              'You gain the following benefits.\n\n'
                  '**Ability Score Increase.** Increase one ability score of your choice by 1, to a maximum of 30.\n\n'
                  '**Merge with Shadows.** While within Dim Light or Darkness, you can give yourself the Invisible condition as a Bonus Action. The condition ends on you immediately after you take an action, a Bonus Action, or a Reaction.\n\n'
                  '**Shadowy Form.** While within Dim Light or Darkness, you have Resistance to all damage except Psychic and Radiant.',
        },
      ),
      packEntity(
        slug: 'feat',
        name: 'Boon of Truesight',
        description: 'Gain Truesight 60 feet.',
        attributes: {
          'category_ref': lookup('feat-category', 'Epic Boon'),
          'prereq_min_character_level': 19,
          'prerequisite': 'Level 19+',
          'repeatable': false,
          'asi_ability_options': [
            lookup('ability', 'Strength'),
            lookup('ability', 'Dexterity'),
            lookup('ability', 'Constitution'),
            lookup('ability', 'Intelligence'),
            lookup('ability', 'Wisdom'),
            lookup('ability', 'Charisma'),
          ],
          'asi_amount': 1,
          'asi_max_score': 30,
          'granted_senses': [
            {'sense_ref': lookup('sense', 'Truesight'), 'range_ft': 60},
          ],
          'benefits':
              'You gain the following benefits.\n\n'
                  '**Ability Score Increase.** Increase one ability score of your choice by 1, to a maximum of 30.\n\n'
                  '**Truesight.** You have Truesight with a range of 60 feet.',
        },
      ),



      packEntity(slug: 'feat', name: 'Dueling', description: 'You wield a one-handed weapon with finesse.', attributes: {'category_ref': lookup('feat-category', 'Fighting Style'), 'repeatable': false, 'benefits': 'When you are wielding a melee weapon in one hand and no other weapons, you gain a +2 bonus to damage rolls with that weapon.'}),
      packEntity(slug: 'feat', name: 'Protection', description: 'You impose Disadvantage on attacks against allies.', attributes: {'category_ref': lookup('feat-category', 'Fighting Style'), 'repeatable': false, 'benefits': 'When a creature you can see attacks a target other than you that is within 5 feet of you, you can use your Reaction to impose Disadvantage on the attack roll. You must be wielding a Shield.'}),

      // Originals written for this app; see renamed_cards.dart.
      packEntity(slug: 'feat', name: 'Handy Artisan', description: 'Years at the workbench: you know several trades and waste neither coin nor time.', attributes: {'category_ref': lookup('feat-category', 'Origin'), 'repeatable': false, 'player_choices': [
        {
            'group_id': 'tools',
            'label': "Artisan's Tools",
            'prompt': "Pick three Artisan's Tools.",
            'pick_kind': 'tool_category',
            'pick': 3,
            'tool_category_name': "Artisan's Tools",
          },
      ], 'benefits': '**Trade Tools.** Gain proficiency with three kinds of Artisan\'s Tools you pick.\n\n**Haggler.** Mundane goods cost you 20% less.\n\n**Quick Hands.** Making a mundane item takes you one fifth of the usual time.'}),
      packEntity(slug: 'feat', name: 'Battlefield Mender', description: 'You patch wounds fast and get the most out of a Healer\'s Kit.', attributes: {'category_ref': lookup('feat-category', 'Origin'), 'repeatable': false, 'benefits': '**Field Dressing.** With a Healer\'s Kit, use a Utilize action and one use of the kit on a creature within 5 feet. It may spend one of its Hit Point Dice; you roll it, and it recovers that roll plus your Proficiency Bonus.\n\n**Steady Recovery.** Once per turn, if a Hit Point Die you spend during a Short or Long Rest shows a 1, roll it again and keep the higher result.'}),
      packEntity(slug: 'feat', name: 'Fortune\'s Favor', description: 'Chance leans your way. Spend Fortune Points to tip a d20 roll.', attributes: {'category_ref': lookup('feat-category', 'Origin'), 'repeatable': false, 'resource_pool_grants': [
        {
          'pool_ref': lookup('resource-pool', 'pool:luck_points'),
          'recharge': 'long_rest',
          'count_formula': 'pb',
        },
      ], 'benefits': '**Fortune Points.** You hold as many Fortune Points as your Proficiency Bonus. They all return after a Long Rest.\n\n**Tip the Scales.** Spend one point to gain Advantage on a d20 Test you make.\n\n**Foil a Blow.** Spend one point to impose Disadvantage on an attack roll aimed at you.'}),
      packEntity(slug: 'feat', name: 'Camp Minstrel', description: 'Your playing lifts the spirits of those resting around you.', attributes: {'category_ref': lookup('feat-category', 'Origin'), 'repeatable': false, 'player_choices': [
        {
            'group_id': 'instruments',
            'label': 'Musical Instruments',
            'prompt': 'Pick three Musical Instruments.',
            'pick_kind': 'tool_category',
            'pick': 3,
            'tool_category_name': 'Musical Instrument',
          },
      ], 'benefits': '**Instruments.** Gain proficiency with three musical instruments you pick.\n\n**Rallying Tune.** At the end of a Short or Long Rest, play an instrument you\'re proficient with. A number of listening allies equal to your Proficiency Bonus gain Heroic Inspiration.'}),
      packEntity(slug: 'feat', name: 'Rough-and-Tumble', description: 'Fists, stools, bottles: you fight well with whatever is within reach.', attributes: {'category_ref': lookup('feat-category', 'Origin'), 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Strength', 'Constitution'], 'player_choices': [
        {
            'group_id': 'asi',
            'label': 'Ability Score Increase',
            'prompt': 'Pick which score to raise by +1.',
            'pick_kind': 'ability',
            'pick': 1,
            'ability_options': ['STR', 'CON'],
          },
      ], 'benefits': '**Score Boost.** Raise Strength or Constitution by 1. The score can\'t go above 20.\n\n**Hard Knuckles.** Your Unarmed Strike may deal 1d4 + your Strength modifier Bludgeoning damage.\n\n**Anything Goes.** You have proficiency with Improvised Weapons.\n\n**Shove Off.** When an Unarmed Strike from your Attack action lands, you may also push the target 5 feet away.'}),
      packEntity(slug: 'feat', name: 'Thick-Skinned', description: 'You can take far more punishment than most.', attributes: {'category_ref': lookup('feat-category', 'Origin'), 'repeatable': false, 'hp_bonus_per_level': 2, 'benefits': 'Add twice your character level to your Hit Point maximum when you gain this feat, and 2 more with every level after that.'}),
      packEntity(slug: 'feat', name: 'Nimble Climber', description: 'Your body is trained for scrambling, leaping and getting back up.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+', 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Strength', 'Dexterity'], 'benefits': '**Score Boost.** Raise Strength or Dexterity by 1. The score can\'t go above 20.\n\n**Climber.** Climbing costs no extra movement.\n\n**Short Run-Up.** A 5-foot run-up is enough for a running long or high jump.\n\n**Spring Up.** Getting up from Prone costs just 5 feet of movement.'}),
      packEntity(slug: 'feat', name: 'Running Strike', description: 'You turn a short sprint into a heavy blow.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+', 'repeatable': false, 'benefits': '**Momentum.** During your Attack action, one attack may be swapped for a melee attack made after at least 10 feet of straight movement toward the target. On a hit it deals 2d8 extra damage of the same type and may push the target up to 10 feet.'}),
      packEntity(slug: 'feat', name: 'Bolt Adept', description: 'Crossbows are second nature to you, even at arm\'s length.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+; Dexterity 13+', 'prereq_ability_ref': lookup('ability', 'Dexterity'), 'prereq_min_score': 13, 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Dexterity'], 'benefits': '**Score Boost.** Raise Dexterity by 1. The score can\'t go above 20.\n\n**Fast Loading.** The Loading property doesn\'t slow you with crossbows you\'re proficient with.\n\n**Point Blank.** An enemy within 5 feet gives no Disadvantage to your crossbow shots.\n\n**Second Bolt.** After attacking with a one-handed weapon in your Attack action, you may use a Bonus Action to fire a Hand Crossbow you hold.'}),
      packEntity(slug: 'feat', name: 'Parrying Blade', description: 'A light weapon in your hand can turn a blow aside.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+; Dexterity 13+', 'prereq_ability_ref': lookup('ability', 'Dexterity'), 'prereq_min_score': 13, 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Dexterity'], 'benefits': '**Score Boost.** Raise Dexterity by 1. The score can\'t go above 20.\n\n**Deflect.** While holding a Finesse weapon, when a melee attack hits you, use your Reaction to add your Proficiency Bonus to AC against it, which may turn the hit into a miss.'}),
      packEntity(slug: 'feat', name: 'Twin Blades', description: 'Fighting with a weapon in each hand comes easily to you.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+', 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Strength', 'Dexterity'], 'benefits': '**Score Boost.** Raise Strength or Dexterity by 1. The score can\'t go above 20.\n\n**Off-Hand Strike.** After an attack with a one-handed melee weapon that isn\'t Two-Handed, use a Bonus Action to attack with a different weapon you hold; it need not be Light.\n\n**Quick Draw.** Draw or put away two one-handed weapons at once.\n\n**Crossed Guard.** With a melee weapon in each hand, gain +1 AC.'}),
      packEntity(slug: 'feat', name: 'Hard to Kill', description: 'You cling to life stubbornly and shake off injuries.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+', 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Constitution'], 'benefits': '**Score Boost.** Raise Constitution by 1. The score can\'t go above 20.\n\n**Refuse to Fall.** Your Death Saves are made with Advantage.\n\n**Second Breath.** As a Bonus Action, spend a Hit Point Die and regain the roll plus your Constitution modifier (at least 1). This works once per Short or Long Rest.'}),
      packEntity(slug: 'feat', name: 'Element Attuned', description: 'Your magic of one element bites through protections.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+; Spellcasting Feature', 'prereq_requires_spellcasting': true, 'repeatable': true, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Intelligence', 'Wisdom', 'Charisma'], 'benefits': '**Score Boost.** Raise Intelligence, Wisdom or Charisma by 1. The score can\'t go above 20.\n\n**Chosen Element.** Pick Acid, Cold, Fire, Lightning or Thunder. Your spells ignore Resistance to it, and a 1 on their damage dice of that type counts as 2.\n\n**Repeatable.** You may take this feat again with another element.'}),
      packEntity(slug: 'feat', name: 'Faerie Gift', description: 'A brush with the faerie realm left you with a little of its magic.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+', 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Intelligence', 'Wisdom', 'Charisma'], 'always_prepared_spell_refs': [ref('spell', 'Misty Step')], 'benefits': '**Score Boost.** Raise Intelligence, Wisdom or Charisma by 1. The score can\'t go above 20.\n\n**Borrowed Magic.** You know Misty Step and one level 1 Divination or Enchantment spell of your choice. Cast each once per Long Rest without a slot, or with your slots. Pick Intelligence, Wisdom or Charisma as their casting ability.'}),
      packEntity(slug: 'feat', name: 'Crushing Blows', description: 'Big weapons hit even harder in your hands.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+', 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Strength'], 'benefits': '**Score Boost.** Raise Strength by 1. The score can\'t go above 20.\n\n**Follow Through.** Once on your turn, after a Critical Hit or after dropping a creature to 0 HP with a melee weapon, you may make one more melee weapon attack as a Bonus Action.\n\n**Weight Behind It.** Once on your turn, a hit with a Heavy weapon deals 1d12 extra damage of the weapon\'s type.'}),
      packEntity(slug: 'feat', name: 'Iron Shell', description: 'In heavy armor, ordinary blows barely reach you.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+; proficiency with Heavy Armor', 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Strength'], 'benefits': '**Score Boost.** Raise Strength by 1. The score can\'t go above 20.\n\n**Blunted.** While in Heavy Armor and not Incapacitated, nonmagical Bludgeoning, Piercing and Slashing damage against you drops by your Proficiency Bonus.'}),
      packEntity(slug: 'feat', name: 'Rallying Voice', description: 'A few well-chosen words steel your companions.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+; Charisma 13+', 'prereq_ability_ref': lookup('ability', 'Charisma'), 'prereq_min_score': 13, 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Charisma'], 'mechanical_notes': '10-minute talk: up to six creatures gain Temporary HP equal to your level + CHA modifier (once per Long Rest each)', 'benefits': '**Score Boost.** Raise Charisma by 1. The score can\'t go above 20.\n\n**Pep Talk.** Talk for 10 minutes to as many as six creatures within 30 feet that hear and understand you. Each gets Temporary Hit Points equal to your level plus your Charisma modifier, and can\'t benefit again until a Long Rest.'}),
      packEntity(slug: 'feat', name: 'Quick Study', description: 'What you see and read stays with you.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+', 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Intelligence'], 'benefits': '**Score Boost.** Raise Intelligence by 1. The score can\'t go above 20.\n\n**Clear Memory.** You recall exactly anything you saw or read within the last month, and add your Proficiency Bonus to Intelligence checks to remember things if it isn\'t already added.'}),
      packEntity(slug: 'feat', name: 'Light Armor Training', description: 'You\'ve learned to move in light armor.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+', 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Strength', 'Dexterity'], 'granted_armor_proficiencies': [lookup('armor-category', 'Light')], 'benefits': '**Score Boost.** Raise Strength or Dexterity by 1. The score can\'t go above 20.\n\n**Training.** You are trained with Light Armor.'}),
      packEntity(slug: 'feat', name: 'Spell Hunter', description: 'You know how to unsettle spellcasters and keep your wits.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+', 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Strength', 'Dexterity'], 'benefits': '**Score Boost.** Raise Strength or Dexterity by 1. The score can\'t go above 20.\n\n**Break Focus.** A creature you damage makes its save to keep Concentration with Disadvantage.\n\n**Shake It Off.** On a failed Intelligence, Wisdom or Charisma save, spend 10 feet of movement to reroll and use the new result.'}),
      packEntity(slug: 'feat', name: 'Battle Tricks', description: 'You\'ve picked up a couple of trained combat moves.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+', 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Strength', 'Dexterity'], 'benefits': '**Score Boost.** Raise Strength or Dexterity by 1. The score can\'t go above 20.\n\n**Two Moves.** Learn two Battle Master maneuvers. Their save DC is 8 + your Proficiency Bonus + your Strength or Dexterity modifier.\n\n**One Die.** You have one d6 Superiority Die to fuel them. It returns after a Short or Long Rest.'}),
      packEntity(slug: 'feat', name: 'Fitted Mail', description: 'Medium armor sits on you like a second skin.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+; proficiency with Medium Armor', 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Dexterity'], 'benefits': '**Score Boost.** Raise Dexterity by 1. The score can\'t go above 20.\n\n**Quiet Fit.** Medium Armor gives you no Disadvantage on Stealth.\n\n**Freer Movement.** In Medium Armor, add up to 3 instead of 2 to AC from Dexterity, if your Dexterity is 16 or more.'}),
      packEntity(slug: 'feat', name: 'Fleet Footed', description: 'You\'re faster than most and hard to pin down.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+', 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Dexterity', 'Strength'], 'benefits': '**Score Boost.** Raise Dexterity or Strength by 1. The score can\'t go above 20.\n\n**Long Stride.** Your Speed is 10 feet higher.\n\n**Sure Sprint.** On a turn you Dash, Difficult Terrain costs nothing extra.\n\n**Slip Away.** After you make a melee attack against a creature, it gets no Opportunity Attack on you for the rest of the turn.'}),
      packEntity(slug: 'feat', name: 'Shield and Mail Training', description: 'You\'ve drilled with heavier gear and a shield.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+; proficiency with Light Armor', 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Strength', 'Dexterity'], 'granted_armor_proficiencies': [lookup('armor-category', 'Medium'), lookup('armor-category', 'Shield')], 'benefits': '**Score Boost.** Raise Strength or Dexterity by 1. The score can\'t go above 20.\n\n**Training.** You are trained with Medium Armor and Shields.'}),
      packEntity(slug: 'feat', name: 'Saddle Fighter', description: 'You and your mount fight as one.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+', 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Strength', 'Dexterity', 'Wisdom'], 'benefits': '**Score Boost.** Raise Strength, Dexterity or Wisdom by 1. The score can\'t go above 20.\n\n**High Ground.** You attack with Advantage in melee against an unmounted creature smaller than your mount.\n\n**Take the Hit.** While riding, use your Reaction to make an attack aimed at your mount target you instead.\n\n**Keep It Safe.** When your mount makes a Dexterity save for half damage, it takes none on a success and half on a failure.'}),
      packEntity(slug: 'feat', name: 'Sharp Eyes', description: 'Little escapes your notice.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+', 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Intelligence', 'Wisdom'], 'benefits': '**Score Boost.** Raise Intelligence or Wisdom by 1. The score can\'t go above 20.\n\n**Fast Look.** You may Search as a Bonus Action.\n\n**Read Lips.** If you see a speaker\'s mouth and know the language, you can follow what is said.\n\n**Always Watching.** Your Passive Perception and Passive Investigation are 5 higher.'}),
      packEntity(slug: 'feat', name: 'Long-Haft Fighter', description: 'Long hafted weapons give you control of the space around you.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+', 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Strength', 'Dexterity'], 'benefits': '**Score Boost.** Raise Strength or Dexterity by 1. The score can\'t go above 20.\n\n**Butt End.** After attacking with only a Glaive, Halberd, Pike or Quarterstaff, use a Bonus Action to strike with the other end for 1d4 Bludgeoning damage.\n\n**Keep Back.** While holding one of those weapons, a creature entering your reach provokes an Opportunity Attack.'}),
      packEntity(slug: 'feat', name: 'Iron Resolve', description: 'You\'ve hardened one of your weak points.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+', 'repeatable': true, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Strength', 'Dexterity', 'Constitution', 'Intelligence', 'Wisdom', 'Charisma'], 'grants_save_prof_from_asi': true, 'benefits': '**Score Boost.** Raise one ability score of your choice by 1. The score can\'t go above 20.\n\n**Stronger Saves.** Gain proficiency in saving throws with that ability.\n\n**Repeatable.** You may take this feat again for a different ability.'}),
      packEntity(slug: 'feat', name: 'Patient Ritualist', description: 'You keep a book of rituals and perform them with care.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+; Intelligence or Wisdom 13+', 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Intelligence', 'Wisdom'], 'benefits': '**Score Boost.** Raise Intelligence or Wisdom by 1. The score can\'t go above 20.\n\n**Ritual Book.** Your book starts with two level 1 Ritual spells from one class list; the raised ability casts them.\n\n**Growing Book.** You can copy a Ritual spell you find if its level is at most half your character level (rounded up), spending 2 hours and 50 GP per spell level.'}),
      packEntity(slug: 'feat', name: 'Stand Your Ground', description: 'Foes find it hard to get past you.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+', 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Strength', 'Dexterity'], 'benefits': '**Score Boost.** Raise Strength or Dexterity by 1. The score can\'t go above 20.\n\n**Pinned.** A creature you hit with an Opportunity Attack has Speed 0 until the turn ends.\n\n**No Easy Exit.** Disengaging doesn\'t stop you from making Opportunity Attacks.\n\n**Cover an Ally.** When a creature within 5 feet attacks someone else who lacks this feat, use your Reaction to make a melee weapon attack against the attacker.'}),
      packEntity(slug: 'feat', name: 'Gloom Gift', description: 'Something from the dark left its mark, and some of its magic.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+', 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Intelligence', 'Wisdom', 'Charisma'], 'always_prepared_spell_refs': [ref('spell', 'Invisibility')], 'benefits': '**Score Boost.** Raise Intelligence, Wisdom or Charisma by 1. The score can\'t go above 20.\n\n**Dim Magic.** You know Invisibility and one level 1 Illusion or Necromancy spell of your choice. Cast each once per Long Rest without a slot, or with your slots.'}),
      packEntity(slug: 'feat', name: 'True Shot', description: 'Distance and cover trouble your shots very little.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+', 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Dexterity'], 'benefits': '**Score Boost.** Raise Dexterity by 1. The score can\'t go above 20.\n\n**Far Targets.** Long range gives no Disadvantage to your ranged weapon attacks.\n\n**Through the Gap.** Your ranged weapon attacks ignore Half and Three-Quarters Cover.\n\n**Vital Spot.** Once on your turn, a ranged weapon hit deals 1d10 extra damage.'}),
      packEntity(slug: 'feat', name: 'Shield Wall', description: 'Your shield is a weapon and a wall at once.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+; proficiency with Shields', 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Strength'], 'benefits': '**Score Boost.** Raise Strength by 1. The score can\'t go above 20.\n\n**Ram.** After taking the Attack action with a Shield in hand, use a Bonus Action to shove with it a creature within 5 feet; on a failed Strength save it takes 2d4 Bludgeoning damage and falls Prone, as you choose.\n\n**Duck Behind.** When a Dexterity save would halve damage, use your Reaction to take none on a success and half on a failure, while wielding the Shield.'}),
      packEntity(slug: 'feat', name: 'Practiced Hand', description: 'Practice has widened and deepened what you can do.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+', 'repeatable': true, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Strength', 'Dexterity', 'Constitution', 'Intelligence', 'Wisdom', 'Charisma'], 'bonus_skill_pick_count': 1, 'bonus_expertise_pick_count': 1, 'benefits': '**Score Boost.** Raise one ability score of your choice by 1. The score can\'t go above 20.\n\n**New Skill.** Gain proficiency in one skill.\n\n**Mastered Skill.** Gain Expertise in one skill you are proficient in and don\'t yet have Expertise with.'}),
      packEntity(slug: 'feat', name: 'Far Caster', description: 'Your aimed spells travel farther and find their mark.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+; Spellcasting Feature', 'prereq_requires_spellcasting': true, 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Intelligence', 'Wisdom', 'Charisma'], 'benefits': '**Score Boost.** Raise Intelligence, Wisdom or Charisma by 1. The score can\'t go above 20.\n\n**Double Range.** Spells that need an attack roll have twice the range.\n\n**Past Cover.** Your ranged spell attacks ignore Half and Three-Quarters Cover.\n\n**Extra Cantrip.** Learn one attack-roll cantrip from any class list.'}),
      packEntity(slug: 'feat', name: 'Unseen Hand', description: 'You can move things with a thought.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+', 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Intelligence', 'Wisdom', 'Charisma'], 'granted_cantrip_refs': [ref('spell', 'Mage Hand')], 'benefits': '**Score Boost.** Raise Intelligence, Wisdom or Charisma by 1. The score can\'t go above 20.\n\n**Silent Mage Hand.** You learn Mage Hand; your hand is invisible and reaches 30 feet.\n\n**Mind Push.** As a Bonus Action, target a creature within 30 feet; on a failed Strength save it moves 5 feet toward or away from you.'}),
      packEntity(slug: 'feat', name: 'Mind Speaker', description: 'Your thoughts can reach other minds.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+', 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Intelligence', 'Wisdom', 'Charisma'], 'always_prepared_spell_refs': [ref('spell', 'Detect Thoughts')], 'benefits': '**Score Boost.** Raise Intelligence, Wisdom or Charisma by 1. The score can\'t go above 20.\n\n**Silent Speech.** Speak mind to mind with a creature you see within 60 feet; no shared language is needed for it to understand you.\n\n**Listen In.** Cast Detect Thoughts once per Long Rest without a slot.'}),
      packEntity(slug: 'feat', name: 'Battle Focus', description: 'You keep your spells steady in the thick of a fight.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+; Spellcasting Feature', 'prereq_requires_spellcasting': true, 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Intelligence', 'Wisdom', 'Charisma'], 'benefits': '**Score Boost.** Raise Intelligence, Wisdom or Charisma by 1. The score can\'t go above 20.\n\n**Unshaken.** You have Advantage on saves to keep Concentration.\n\n**Spell as Riposte.** An Opportunity Attack may instead be a spell with a casting time of an Action that targets only that creature.'}),
      packEntity(slug: 'feat', name: 'Arms Training', description: 'You\'ve trained with a wider set of weapons.', attributes: {'category_ref': lookup('feat-category', 'General'), 'prereq_min_character_level': 4, 'prerequisite': 'Level 4+', 'repeatable': false, 'asi_amount': 1, 'asi_max_score': 20, 'asi_ability_options': ['Strength', 'Dexterity'], 'benefits': '**Score Boost.** Raise Strength or Dexterity by 1. The score can\'t go above 20.\n\n**Four Weapons.** Gain proficiency with four weapons you choose.'}),
      packEntity(slug: 'feat', name: 'Sightless Combat', description: 'You can fight what you can\'t see.', attributes: {'category_ref': lookup('feat-category', 'Fighting Style'), 'repeatable': false, 'granted_senses': [
        {'sense_ref': lookup('sense', 'Blindsight'), 'range_ft': 10},
      ], 'benefits': 'You gain Blindsight out to 10 feet. There you perceive anything not behind Total Cover, including in Darkness, while Blinded, or when a creature is Invisible.'}),
      packEntity(slug: 'feat', name: 'Shielding Ally', description: 'You step in to soften a blow meant for someone beside you.', attributes: {'category_ref': lookup('feat-category', 'Fighting Style'), 'repeatable': false, 'benefits': 'If a creature you see hits someone else within 5 feet of you, use your Reaction to cut the damage by 1d10 + your Proficiency Bonus (not below 0). You need a Shield or a Simple or Martial weapon in hand.'}),
      packEntity(slug: 'feat', name: 'Throwing Style', description: 'Hurled weapons leave your hand quickly and hit hard.', attributes: {'category_ref': lookup('feat-category', 'Fighting Style'), 'repeatable': false, 'benefits': 'Drawing a Thrown weapon is part of the attack you make with it, and a ranged hit with a Thrown weapon deals +2 damage.'}),
      packEntity(slug: 'feat', name: 'Bare-Handed Style', description: 'Your empty hands are dangerous.', attributes: {'category_ref': lookup('feat-category', 'Fighting Style'), 'repeatable': false, 'benefits': 'Unarmed Strikes deal d6 damage, or d8 if you hold no weapon and no Shield. A creature you have Grappled with your Unarmed Strike can also take Bludgeoning damage equal to your Strength modifier.'}),
    ];
