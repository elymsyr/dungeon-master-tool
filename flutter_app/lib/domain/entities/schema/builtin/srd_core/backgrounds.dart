// SRD 5.2.1 Backgrounds (Free Rules 2024 §1.4): all 16 standard backgrounds —
// Acolyte, Artisan, Charlatan, Criminal, Entertainer, Farmer, Guard, Guide,
// Hermit, Merchant, Noble, Sage, Sailor, Scribe, Soldier, Wayfarer. Each
// grants two skill proficiencies, one tool/instrument proficiency, an origin
// feat, and 3-32 GP plus a typed starting-kit option. Equipment option B is
// a flat 50 GP per background. `granted_skill_refs` + `granted_tool_refs`
// feed the resolver; `equipment_choice_groups` feeds the wizard's equipment
// step.

import '_helpers.dart';

List<Map<String, dynamic>> srdBackgrounds() => [
      packEntity(
        slug: 'background',
        name: 'Acolyte',
        description:
            'You spent your formative years tending an altar, mediating between the mortal and the divine.',
        attributes: {
          'ability_score_options': [
            lookup('ability', 'Intelligence'),
            lookup('ability', 'Wisdom'),
            lookup('ability', 'Charisma'),
          ],
          'asi_distribution_options': const ['+2/+1', '+1/+1/+1'],
          'origin_feat_ref': ref('feat', 'Magic Initiate'),
          'granted_skill_refs': [
            lookup('skill', 'Insight'),
            lookup('skill', 'Religion'),
          ],
          'granted_tool_refs': [
            ref('tool', 'Calligrapher\'s Supplies'),
          ],
          'starting_gold_gp': 8,
          'gold_alternative_gp': 50,
          'equipment_choice_groups': [
            eqGroup(
              groupId: 'starting_kit',
              label: 'Starting Equipment',
              options: [
                eqOption(
                  optionId: 'A',
                  label: 'Calligrapher\'s Supplies, Book, Holy Symbol, Parchment, Robe, 8 GP',
                  items: [
                    eqItem('tool', 'Calligrapher\'s Supplies'),
                    eqItem('adventuring-gear', 'Book'),
                    eqItem('adventuring-gear', 'Amulet (Holy Symbol)'),
                    eqItem('adventuring-gear', 'Parchment', qty: 10),
                    eqItem('adventuring-gear', 'Robe'),
                  ],
                  goldGp: 8,
                ),
                eqOption(optionId: 'B', label: '50 GP', goldGp: 50),
              ],
            ),
          ],
        },
      ),
      packEntity(
        slug: 'background',
        name: 'Criminal',
        description:
            'You learned to operate outside the law — picking pockets, breaking into homes, or fencing stolen goods.',
        attributes: {
          'ability_score_options': [
            lookup('ability', 'Dexterity'),
            lookup('ability', 'Constitution'),
            lookup('ability', 'Intelligence'),
          ],
          'asi_distribution_options': const ['+2/+1', '+1/+1/+1'],
          'origin_feat_ref': ref('feat', 'Alert'),
          'granted_skill_refs': [
            lookup('skill', 'Sleight of Hand'),
            lookup('skill', 'Stealth'),
          ],
          'granted_tool_refs': [
            ref('tool', 'Thieves\' Tools'),
          ],
          'starting_gold_gp': 16,
          'gold_alternative_gp': 50,
          'equipment_choice_groups': [
            eqGroup(
              groupId: 'starting_kit',
              label: 'Starting Equipment',
              options: [
                eqOption(
                  optionId: 'A',
                  label: '2 Daggers, Thieves\' Tools, Crowbar, 2 Pouches, Traveler\'s Clothes, 16 GP',
                  items: [
                    eqItem('weapon', 'Dagger', qty: 2),
                    eqItem('tool', 'Thieves\' Tools'),
                    eqItem('adventuring-gear', 'Crowbar'),
                    eqItem('adventuring-gear', 'Pouch', qty: 2),
                    eqItem('adventuring-gear', 'Clothes, Traveler\'s'),
                  ],
                  goldGp: 16,
                ),
                eqOption(optionId: 'B', label: '50 GP', goldGp: 50),
              ],
            ),
          ],
        },
      ),
      packEntity(
        slug: 'background',
        name: 'Sage',
        description:
            'You spent years devoted to the study of the multiverse and have an academic\'s breadth of knowledge.',
        attributes: {
          'ability_score_options': [
            lookup('ability', 'Constitution'),
            lookup('ability', 'Intelligence'),
            lookup('ability', 'Wisdom'),
          ],
          'asi_distribution_options': const ['+2/+1', '+1/+1/+1'],
          'origin_feat_ref': ref('feat', 'Magic Initiate'),
          'granted_skill_refs': [
            lookup('skill', 'Arcana'),
            lookup('skill', 'History'),
          ],
          'granted_tool_refs': [
            ref('tool', 'Calligrapher\'s Supplies'),
          ],
          'starting_gold_gp': 8,
          'gold_alternative_gp': 50,
          'equipment_choice_groups': [
            eqGroup(
              groupId: 'starting_kit',
              label: 'Starting Equipment',
              options: [
                eqOption(
                  optionId: 'A',
                  label: 'Quarterstaff, Calligrapher\'s Supplies, Book, Parchment, Robe, 8 GP',
                  items: [
                    eqItem('weapon', 'Quarterstaff'),
                    eqItem('tool', 'Calligrapher\'s Supplies'),
                    eqItem('adventuring-gear', 'Book'),
                    eqItem('adventuring-gear', 'Parchment', qty: 8),
                    eqItem('adventuring-gear', 'Robe'),
                  ],
                  goldGp: 8,
                ),
                eqOption(optionId: 'B', label: '50 GP', goldGp: 50),
              ],
            ),
          ],
        },
      ),
      packEntity(
        slug: 'background',
        name: 'Soldier',
        description:
            'You trained as a soldier, learning warfare in service to a banner, mercenary company, or warlord.',
        attributes: {
          'ability_score_options': [
            lookup('ability', 'Strength'),
            lookup('ability', 'Dexterity'),
            lookup('ability', 'Constitution'),
          ],
          'asi_distribution_options': const ['+2/+1', '+1/+1/+1'],
          'origin_feat_ref': ref('feat', 'Savage Attacker'),
          'granted_skill_refs': [
            lookup('skill', 'Athletics'),
            lookup('skill', 'Intimidation'),
          ],
          // SRD 5.2.1 p. 83: Soldier picks one Gaming Set variant. The wizard
          // surfaces this as a variant picker rather than a fixed grant.
          'granted_tool_variant_group': 'gaming_set',
          'starting_gold_gp': 14,
          'gold_alternative_gp': 50,
          'equipment_choice_groups': [
            eqGroup(
              groupId: 'starting_kit',
              label: 'Starting Equipment',
              options: [
                eqOption(
                  optionId: 'A',
                  label: 'Spear, Shortbow, 20 Arrows, Gaming Set, Healer\'s Kit, Quiver, Traveler\'s Clothes, 14 GP',
                  items: [
                    eqItem('weapon', 'Spear'),
                    eqItem('weapon', 'Shortbow'),
                    eqItem('ammunition', 'Arrows', qty: 20),
                    eqItem('adventuring-gear', 'Healer\'s Kit'),
                    eqItem('adventuring-gear', 'Quiver'),
                    eqItem('adventuring-gear', 'Clothes, Traveler\'s'),
                  ],
                  goldGp: 14,
                ),
                eqOption(optionId: 'B', label: '50 GP', goldGp: 50),
              ],
            ),
          ],
        },
      ),

      // Originals written for this app; see renamed_cards.dart.
      packEntity(
        slug: 'background',
        name: 'Workshop Apprentice',
        description:
            'You grew up sweeping a master\'s workshop and slowly earned a place at the bench.',
        attributes: {
          'ability_score_options': [
            lookup('ability', 'Strength'),
            lookup('ability', 'Dexterity'),
            lookup('ability', 'Intelligence'),
          ],
          'asi_distribution_options': const ['+2/+1', '+1/+1/+1'],
          'origin_feat_ref': ref('feat', 'Handy Artisan'),
          'granted_skill_refs': [
            lookup('skill', 'Investigation'),
            lookup('skill', 'Persuasion'),
          ],
          'granted_tool_refs': [
            ref('tool', 'Smith\'s Tools'),
          ],
          'starting_gold_gp': 32,
          'gold_alternative_gp': 50,
          'equipment_choice_groups': [
            eqGroup(
              groupId: 'starting_kit',
              label: 'Starting Equipment',
              options: [
                eqOption(
                  optionId: 'A',
                  label: 'Smith\'s Tools, 2 Pouches, Traveler\'s Clothes, 32 GP',
                  items: [
                    eqItem('tool', 'Smith\'s Tools'),
                    eqItem('adventuring-gear', 'Pouch', qty: 2),
                    eqItem('adventuring-gear', 'Clothes, Traveler\'s'),
                  ],
                  goldGp: 32,
                ),
                eqOption(optionId: 'B', label: '50 GP', goldGp: 50),
              ],
            ),
          ],
        },
      ),
      packEntity(
        slug: 'background',
        name: 'Swindler',
        description:
            'You lived by a smooth tongue, false names and other people\'s trust.',
        attributes: {
          'ability_score_options': [
            lookup('ability', 'Dexterity'),
            lookup('ability', 'Constitution'),
            lookup('ability', 'Charisma'),
          ],
          'asi_distribution_options': const ['+2/+1', '+1/+1/+1'],
          'origin_feat_ref': ref('feat', 'Skilled'),
          'granted_skill_refs': [
            lookup('skill', 'Deception'),
            lookup('skill', 'Sleight of Hand'),
          ],
          'granted_tool_refs': [
            ref('tool', 'Forgery Kit'),
          ],
          'starting_gold_gp': 15,
          'gold_alternative_gp': 50,
          'equipment_choice_groups': [
            eqGroup(
              groupId: 'starting_kit',
              label: 'Starting Equipment',
              options: [
                eqOption(
                  optionId: 'A',
                  label: 'Forgery Kit, Costume, Fine Clothes, Pouch, 15 GP',
                  items: [
                    eqItem('tool', 'Forgery Kit'),
                    eqItem('adventuring-gear', 'Costume'),
                    eqItem('adventuring-gear', 'Clothes, Fine'),
                    eqItem('adventuring-gear', 'Pouch'),
                  ],
                  goldGp: 15,
                ),
                eqOption(optionId: 'B', label: '50 GP', goldGp: 50),
              ],
            ),
          ],
        },
      ),
      packEntity(
        slug: 'background',
        name: 'Traveling Performer',
        description:
            'Road, stage and applause raised you as you played from town to town.',
        attributes: {
          'ability_score_options': [
            lookup('ability', 'Strength'),
            lookup('ability', 'Dexterity'),
            lookup('ability', 'Charisma'),
          ],
          'asi_distribution_options': const ['+2/+1', '+1/+1/+1'],
          'origin_feat_ref': ref('feat', 'Camp Minstrel'),
          'granted_skill_refs': [
            lookup('skill', 'Acrobatics'),
            lookup('skill', 'Performance'),
          ],
          'granted_tool_refs': [
            ref('tool', 'Flute'),
          ],
          'starting_gold_gp': 11,
          'gold_alternative_gp': 50,
          'equipment_choice_groups': [
            eqGroup(
              groupId: 'starting_kit',
              label: 'Starting Equipment',
              options: [
                eqOption(
                  optionId: 'A',
                  label: 'Flute, Costume, Mirror, 2 Pouches, Traveler\'s Clothes, 11 GP',
                  items: [
                    eqItem('tool', 'Flute'),
                    eqItem('adventuring-gear', 'Costume'),
                    eqItem('adventuring-gear', 'Mirror'),
                    eqItem('adventuring-gear', 'Pouch', qty: 2),
                    eqItem('adventuring-gear', 'Clothes, Traveler\'s'),
                  ],
                  goldGp: 11,
                ),
                eqOption(optionId: 'B', label: '50 GP', goldGp: 50),
              ],
            ),
          ],
        },
      ),
      packEntity(
        slug: 'background',
        name: 'Field Hand',
        description:
            'Seasons of ploughing and tending animals made you patient and strong.',
        attributes: {
          'ability_score_options': [
            lookup('ability', 'Strength'),
            lookup('ability', 'Constitution'),
            lookup('ability', 'Wisdom'),
          ],
          'asi_distribution_options': const ['+2/+1', '+1/+1/+1'],
          'origin_feat_ref': ref('feat', 'Thick-Skinned'),
          'granted_skill_refs': [
            lookup('skill', 'Animal Handling'),
            lookup('skill', 'Nature'),
          ],
          'granted_tool_refs': [
            ref('tool', 'Carpenter\'s Tools'),
          ],
          'starting_gold_gp': 30,
          'gold_alternative_gp': 50,
          'equipment_choice_groups': [
            eqGroup(
              groupId: 'starting_kit',
              label: 'Starting Equipment',
              options: [
                eqOption(
                  optionId: 'A',
                  label: 'Carpenter\'s Tools, Shovel, Iron Pot, Healer\'s Kit, Traveler\'s Clothes, 30 GP',
                  items: [
                    eqItem('tool', 'Carpenter\'s Tools'),
                    eqItem('adventuring-gear', 'Shovel'),
                    eqItem('adventuring-gear', 'Pot, Iron'),
                    eqItem('adventuring-gear', 'Healer\'s Kit'),
                    eqItem('adventuring-gear', 'Clothes, Traveler\'s'),
                  ],
                  goldGp: 30,
                ),
                eqOption(optionId: 'B', label: '50 GP', goldGp: 50),
              ],
            ),
          ],
        },
      ),
      packEntity(
        slug: 'background',
        name: 'Gate Watch',
        description:
            'You stood long nights at a gate, watching for trouble before it arrived.',
        attributes: {
          'ability_score_options': [
            lookup('ability', 'Strength'),
            lookup('ability', 'Intelligence'),
            lookup('ability', 'Wisdom'),
          ],
          'asi_distribution_options': const ['+2/+1', '+1/+1/+1'],
          'origin_feat_ref': ref('feat', 'Alert'),
          'granted_skill_refs': [
            lookup('skill', 'Athletics'),
            lookup('skill', 'Perception'),
          ],
          'granted_tool_refs': [
            ref('tool', 'Gaming Set'),
          ],
          'starting_gold_gp': 12,
          'gold_alternative_gp': 50,
          'equipment_choice_groups': [
            eqGroup(
              groupId: 'starting_kit',
              label: 'Starting Equipment',
              options: [
                eqOption(
                  optionId: 'A',
                  label: 'Spear, Light Crossbow, 20 Bolts, Gaming Set, Hooded Lantern, Manacles, Quiver, Traveler\'s Clothes, 12 GP',
                  items: [
                    eqItem('weapon', 'Spear'),
                    eqItem('weapon', 'Light Crossbow'),
                    eqItem('ammunition', 'Bolts', qty: 20),
                    eqItem('tool', 'Gaming Set'),
                    eqItem('adventuring-gear', 'Lantern, Hooded'),
                    eqItem('adventuring-gear', 'Manacles'),
                    eqItem('adventuring-gear', 'Quiver'),
                    eqItem('adventuring-gear', 'Clothes, Traveler\'s'),
                  ],
                  goldGp: 12,
                ),
                eqOption(optionId: 'B', label: '50 GP', goldGp: 50),
              ],
            ),
          ],
        },
      ),
      packEntity(
        slug: 'background',
        name: 'Trail Scout',
        description:
            'You led others through wild country and learned to read its signs.',
        attributes: {
          'ability_score_options': [
            lookup('ability', 'Dexterity'),
            lookup('ability', 'Constitution'),
            lookup('ability', 'Wisdom'),
          ],
          'asi_distribution_options': const ['+2/+1', '+1/+1/+1'],
          'origin_feat_ref': ref('feat', 'Magic Initiate'),
          'granted_skill_refs': [
            lookup('skill', 'Stealth'),
            lookup('skill', 'Survival'),
          ],
          'granted_tool_refs': [
            ref('tool', 'Cartographer\'s Tools'),
          ],
          'starting_gold_gp': 3,
          'gold_alternative_gp': 50,
          'equipment_choice_groups': [
            eqGroup(
              groupId: 'starting_kit',
              label: 'Starting Equipment',
              options: [
                eqOption(
                  optionId: 'A',
                  label: 'Shortbow, 20 Arrows, Cartographer\'s Tools, Bedroll, Quiver, Traveler\'s Clothes, 3 GP',
                  items: [
                    eqItem('weapon', 'Shortbow'),
                    eqItem('ammunition', 'Arrows', qty: 20),
                    eqItem('tool', 'Cartographer\'s Tools'),
                    eqItem('adventuring-gear', 'Bedroll'),
                    eqItem('adventuring-gear', 'Quiver'),
                    eqItem('adventuring-gear', 'Clothes, Traveler\'s'),
                  ],
                  goldGp: 3,
                ),
                eqOption(optionId: 'B', label: '50 GP', goldGp: 50),
              ],
            ),
          ],
        },
      ),
      packEntity(
        slug: 'background',
        name: 'Recluse',
        description:
            'You spent years alone with your thoughts, herbs and a quiet shelter.',
        attributes: {
          'ability_score_options': [
            lookup('ability', 'Constitution'),
            lookup('ability', 'Wisdom'),
            lookup('ability', 'Charisma'),
          ],
          'asi_distribution_options': const ['+2/+1', '+1/+1/+1'],
          'origin_feat_ref': ref('feat', 'Battlefield Mender'),
          'granted_skill_refs': [
            lookup('skill', 'Medicine'),
            lookup('skill', 'Religion'),
          ],
          'granted_tool_refs': [
            ref('tool', 'Herbalism Kit'),
          ],
          'starting_gold_gp': 8,
          'gold_alternative_gp': 50,
          'equipment_choice_groups': [
            eqGroup(
              groupId: 'starting_kit',
              label: 'Starting Equipment',
              options: [
                eqOption(
                  optionId: 'A',
                  label: 'Quarterstaff, Herbalism Kit, Bedroll, Lamp, 3 Oil, 5 Parchment, Robe, 8 GP',
                  items: [
                    eqItem('weapon', 'Quarterstaff'),
                    eqItem('tool', 'Herbalism Kit'),
                    eqItem('adventuring-gear', 'Bedroll'),
                    eqItem('adventuring-gear', 'Lamp'),
                    eqItem('adventuring-gear', 'Oil', qty: 3),
                    eqItem('adventuring-gear', 'Parchment', qty: 5),
                    eqItem('adventuring-gear', 'Robe'),
                  ],
                  goldGp: 8,
                ),
                eqOption(optionId: 'B', label: '50 GP', goldGp: 50),
              ],
            ),
          ],
        },
      ),
      packEntity(
        slug: 'background',
        name: 'Market Dealer',
        description:
            'Stalls, caravans and bargains taught you the price of everything.',
        attributes: {
          'ability_score_options': [
            lookup('ability', 'Constitution'),
            lookup('ability', 'Intelligence'),
            lookup('ability', 'Charisma'),
          ],
          'asi_distribution_options': const ['+2/+1', '+1/+1/+1'],
          'origin_feat_ref': ref('feat', 'Fortune\'s Favor'),
          'granted_skill_refs': [
            lookup('skill', 'Animal Handling'),
            lookup('skill', 'Persuasion'),
          ],
          'granted_tool_refs': [
            ref('tool', 'Navigator\'s Tools'),
          ],
          'starting_gold_gp': 22,
          'gold_alternative_gp': 50,
          'equipment_choice_groups': [
            eqGroup(
              groupId: 'starting_kit',
              label: 'Starting Equipment',
              options: [
                eqOption(
                  optionId: 'A',
                  label: 'Navigator\'s Tools, 2 Pouches, Traveler\'s Clothes, 22 GP',
                  items: [
                    eqItem('tool', 'Navigator\'s Tools'),
                    eqItem('adventuring-gear', 'Pouch', qty: 2),
                    eqItem('adventuring-gear', 'Clothes, Traveler\'s'),
                  ],
                  goldGp: 22,
                ),
                eqOption(optionId: 'B', label: '50 GP', goldGp: 50),
              ],
            ),
          ],
        },
      ),
      packEntity(
        slug: 'background',
        name: 'Highborn',
        description:
            'You were raised among titles, manners and expectations.',
        attributes: {
          'ability_score_options': [
            lookup('ability', 'Strength'),
            lookup('ability', 'Intelligence'),
            lookup('ability', 'Charisma'),
          ],
          'asi_distribution_options': const ['+2/+1', '+1/+1/+1'],
          'origin_feat_ref': ref('feat', 'Skilled'),
          'granted_skill_refs': [
            lookup('skill', 'History'),
            lookup('skill', 'Persuasion'),
          ],
          'granted_tool_refs': [
            ref('tool', 'Gaming Set'),
          ],
          'starting_gold_gp': 29,
          'gold_alternative_gp': 50,
          'equipment_choice_groups': [
            eqGroup(
              groupId: 'starting_kit',
              label: 'Starting Equipment',
              options: [
                eqOption(
                  optionId: 'A',
                  label: 'Gaming Set, Fine Clothes, Perfume, Signet Ring, 29 GP',
                  items: [
                    eqItem('tool', 'Gaming Set'),
                    eqItem('adventuring-gear', 'Clothes, Fine'),
                    eqItem('adventuring-gear', 'Perfume'),
                    eqItem('adventuring-gear', 'Signet Ring'),
                  ],
                  goldGp: 29,
                ),
                eqOption(optionId: 'B', label: '50 GP', goldGp: 50),
              ],
            ),
          ],
        },
      ),
      packEntity(
        slug: 'background',
        name: 'Deckhand',
        description:
            'You worked ropes and sails and know the moods of the sea.',
        attributes: {
          'ability_score_options': [
            lookup('ability', 'Strength'),
            lookup('ability', 'Dexterity'),
            lookup('ability', 'Wisdom'),
          ],
          'asi_distribution_options': const ['+2/+1', '+1/+1/+1'],
          'origin_feat_ref': ref('feat', 'Rough-and-Tumble'),
          'granted_skill_refs': [
            lookup('skill', 'Acrobatics'),
            lookup('skill', 'Perception'),
          ],
          'granted_tool_refs': [
            ref('tool', 'Navigator\'s Tools'),
          ],
          'starting_gold_gp': 20,
          'gold_alternative_gp': 50,
          'equipment_choice_groups': [
            eqGroup(
              groupId: 'starting_kit',
              label: 'Starting Equipment',
              options: [
                eqOption(
                  optionId: 'A',
                  label: 'Dagger, Navigator\'s Tools, Rope, Traveler\'s Clothes, 20 GP',
                  items: [
                    eqItem('weapon', 'Dagger'),
                    eqItem('tool', 'Navigator\'s Tools'),
                    eqItem('adventuring-gear', 'Rope'),
                    eqItem('adventuring-gear', 'Clothes, Traveler\'s'),
                  ],
                  goldGp: 20,
                ),
                eqOption(optionId: 'B', label: '50 GP', goldGp: 50),
              ],
            ),
          ],
        },
      ),
      packEntity(
        slug: 'background',
        name: 'Copyist',
        description:
            'Endless pages copied by candlelight gave you a steady hand and a careful eye.',
        attributes: {
          'ability_score_options': [
            lookup('ability', 'Dexterity'),
            lookup('ability', 'Intelligence'),
            lookup('ability', 'Wisdom'),
          ],
          'asi_distribution_options': const ['+2/+1', '+1/+1/+1'],
          'origin_feat_ref': ref('feat', 'Skilled'),
          'granted_skill_refs': [
            lookup('skill', 'Investigation'),
            lookup('skill', 'Perception'),
          ],
          'granted_tool_refs': [
            ref('tool', 'Calligrapher\'s Supplies'),
          ],
          'starting_gold_gp': 24,
          'gold_alternative_gp': 50,
          'equipment_choice_groups': [
            eqGroup(
              groupId: 'starting_kit',
              label: 'Starting Equipment',
              options: [
                eqOption(
                  optionId: 'A',
                  label: 'Calligrapher\'s Supplies, Fine Clothes, Lamp, 3 Oil, 12 Parchment, 24 GP',
                  items: [
                    eqItem('tool', 'Calligrapher\'s Supplies'),
                    eqItem('adventuring-gear', 'Clothes, Fine'),
                    eqItem('adventuring-gear', 'Lamp'),
                    eqItem('adventuring-gear', 'Oil', qty: 3),
                    eqItem('adventuring-gear', 'Parchment', qty: 12),
                  ],
                  goldGp: 24,
                ),
                eqOption(optionId: 'B', label: '50 GP', goldGp: 50),
              ],
            ),
          ],
        },
      ),
      packEntity(
        slug: 'background',
        name: 'Street Orphan',
        description:
            'With no home of your own, you got by on the streets using wit and nerve.',
        attributes: {
          'ability_score_options': [
            lookup('ability', 'Dexterity'),
            lookup('ability', 'Wisdom'),
            lookup('ability', 'Charisma'),
          ],
          'asi_distribution_options': const ['+2/+1', '+1/+1/+1'],
          'origin_feat_ref': ref('feat', 'Fortune\'s Favor'),
          'granted_skill_refs': [
            lookup('skill', 'Insight'),
            lookup('skill', 'Stealth'),
          ],
          'granted_tool_refs': [
            ref('tool', 'Thieves\' Tools'),
          ],
          'starting_gold_gp': 16,
          'gold_alternative_gp': 50,
          'equipment_choice_groups': [
            eqGroup(
              groupId: 'starting_kit',
              label: 'Starting Equipment',
              options: [
                eqOption(
                  optionId: 'A',
                  label: '2 Daggers, Thieves\' Tools, Gaming Set, Bedroll, 2 Pouches, Traveler\'s Clothes, 16 GP',
                  items: [
                    eqItem('weapon', 'Dagger', qty: 2),
                    eqItem('tool', 'Thieves\' Tools'),
                    eqItem('tool', 'Gaming Set'),
                    eqItem('adventuring-gear', 'Bedroll'),
                    eqItem('adventuring-gear', 'Pouch', qty: 2),
                    eqItem('adventuring-gear', 'Clothes, Traveler\'s'),
                  ],
                  goldGp: 16,
                ),
                eqOption(optionId: 'B', label: '50 GP', goldGp: 50),
              ],
            ),
          ],
        },
      ),
    ];
