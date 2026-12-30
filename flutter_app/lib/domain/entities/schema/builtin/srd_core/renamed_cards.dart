/// Cards rewritten in our own words and renamed (they are in neither SRD).
/// Key: `slug:new name`, value: the name the card shipped under before.
///
/// The old name keeps minting the card's id, so characters and worlds that
/// hold the id still find it, and `{slug, name}` soft refs that spell the old
/// name resolve to the renamed card.
const renamedCards = <String, String>{
  'feat:Handy Artisan': 'Crafter',
  'feat:Battlefield Mender': 'Healer',
  'feat:Fortune\'s Favor': 'Lucky',
  'feat:Camp Minstrel': 'Musician',
  'feat:Rough-and-Tumble': 'Tavern Brawler',
  'feat:Thick-Skinned': 'Tough',
  'feat:Nimble Climber': 'Athlete',
  'feat:Running Strike': 'Charger',
  'feat:Bolt Adept': 'Crossbow Expert',
  'feat:Parrying Blade': 'Defensive Duelist',
  'feat:Twin Blades': 'Dual Wielder',
  'feat:Hard to Kill': 'Durable',
  'feat:Element Attuned': 'Elemental Adept',
  'feat:Faerie Gift': 'Fey-Touched',
  'feat:Crushing Blows': 'Great Weapon Master',
  'feat:Iron Shell': 'Heavy Armor Master',
  'feat:Rallying Voice': 'Inspiring Leader',
  'feat:Quick Study': 'Keen Mind',
  'feat:Light Armor Training': 'Lightly Armored',
  'feat:Spell Hunter': 'Mage Slayer',
  'feat:Battle Tricks': 'Martial Adept',
  'feat:Fitted Mail': 'Medium Armor Master',
  'feat:Fleet Footed': 'Mobile',
  'feat:Shield and Mail Training': 'Moderately Armored',
  'feat:Saddle Fighter': 'Mounted Combatant',
  'feat:Sharp Eyes': 'Observant',
  'feat:Long-Haft Fighter': 'Polearm Master',
  'feat:Iron Resolve': 'Resilient',
  'feat:Patient Ritualist': 'Ritual Caster',
  'feat:Stand Your Ground': 'Sentinel',
  'feat:Gloom Gift': 'Shadow-Touched',
  'feat:True Shot': 'Sharpshooter',
  'feat:Shield Wall': 'Shield Master',
  'feat:Practiced Hand': 'Skill Expert',
  'feat:Far Caster': 'Spell Sniper',
  'feat:Unseen Hand': 'Telekinetic',
  'feat:Mind Speaker': 'Telepathic',
  'feat:Battle Focus': 'War Caster',
  'feat:Arms Training': 'Weapon Master',
  'feat:Sightless Combat': 'Blind Fighting',
  'feat:Shielding Ally': 'Interception',
  'feat:Throwing Style': 'Thrown Weapon Fighting',
  'feat:Bare-Handed Style': 'Unarmed Fighting',
  'background:Workshop Apprentice': 'Artisan',
  'background:Swindler': 'Charlatan',
  'background:Traveling Performer': 'Entertainer',
  'background:Field Hand': 'Farmer',
  'background:Gate Watch': 'Guard',
  'background:Trail Scout': 'Guide',
  'background:Recluse': 'Hermit',
  'background:Market Dealer': 'Merchant',
  'background:Highborn': 'Noble',
  'background:Deckhand': 'Sailor',
  'background:Copyist': 'Scribe',
  'background:Street Orphan': 'Wayfarer',
  'subspecies:Highland Dwarf': 'Mountain Dwarf',
  'subspecies:Hearty Halfling': 'Stout Halfling',
};

/// `slug:old name` -> new name.
final Map<String, String> renamedCardNewNames = {
  for (final e in renamedCards.entries)
    '${e.key.substring(0, e.key.indexOf(':'))}:${e.value}':
        e.key.substring(e.key.indexOf(':') + 1),
};
