import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../domain/entities/character.dart';
import '../../domain/entities/entity.dart';
import '../../domain/entities/events/event_envelope.dart';
import '../../domain/entities/events/event_types.dart';
import '../../domain/entities/saved_battle.dart';
import '../../domain/entities/schema/encounter_config.dart';
import '../../domain/entities/schema/world_schema.dart';
import '../../domain/entities/session.dart';
import '../../domain/services/free_encounter.dart';
import '../../domain/services/free_template.dart' show isFreeTemplate;
import '../../domain/services/saved_battle_restore.dart';
import '../services/event_bus.dart';
import '../services/pending_write_buffer.dart';
import '../services/undo_redo_mixin.dart';
import '../services/world_mirror_applier.dart';
import 'campaign_provider.dart';
import 'character_provider.dart';
import 'entity_provider.dart';
import 'event_bus_provider.dart';
import 'online_worlds_provider.dart';

const _uuid = Uuid();
final _rng = Random();

/// Combat state — aktif encounter + event log.
class CombatState {
  final List<Encounter> encounters;
  final String? activeEncounterId;
  final List<String> eventLog;
  final String sessionNotes;

  /// Battles saved by name, newest first.
  final List<SavedBattle> savedBattles;

  const CombatState({
    this.encounters = const [],
    this.activeEncounterId,
    this.eventLog = const [],
    this.sessionNotes = '',
    this.savedBattles = const [],
  });

  Encounter? get activeEncounter {
    if (activeEncounterId == null) return null;
    for (final e in encounters) {
      if (e.id == activeEncounterId) return e;
    }
    return null;
  }

  CombatState copyWith({
    List<Encounter>? encounters,
    String? activeEncounterId,
    List<String>? eventLog,
    String? sessionNotes,
    List<SavedBattle>? savedBattles,
  }) {
    return CombatState(
      encounters: encounters ?? this.encounters,
      activeEncounterId: activeEncounterId ?? this.activeEncounterId,
      eventLog: eventLog ?? this.eventLog,
      sessionNotes: sessionNotes ?? this.sessionNotes,
      savedBattles: savedBattles ?? this.savedBattles,
    );
  }
}

class CombatNotifier extends StateNotifier<CombatState>
    with UndoRedoMixin<CombatState> {
  final Map<String, Entity> Function() _getEntities;
  final WorldSchema Function() _getSchema;
  final List<Character> Function() _getCharacters;

  final Map<String, dynamic>? Function() _getCampaignData;
  final AppEventBus _eventBus;
  // F3 row-level: writes `combat_state` key only in `world_settings.settings_json`.
  // Replaces the previous global markDirty path that triggered a full
  // `world_repository.save` (delete+insertAll on world_entities included).
  final Future<void> Function(Map<String, dynamic> patch) _saveSettingsPatch;
  // HP/ac write-back for characters (encounter ↔ character card sync).
  final Future<void> Function(Character) _saveCharacter;
  /// True iff combat_state YOK ama yine de _loaded set'i güvenli — offline
  /// world ya da online world'da initial cloud sync settled. Cross-device
  /// open'da empty local + pending cloud durumunda false döner; sonra
  /// applyInitialState settled marker'ı set'leyince ve combatProvider
  /// rebuild olunca true döner.
  final bool Function() _isLoadWithoutDataSafe;

  // True once _loadFromCampaign consumed real campaign data (or confirmed
  // truly empty cloud state). Gates write paths so the momentary
  // beginLoad → completeLoad + cross-device pre-sync window cannot patch
  // combat_state with the default empty payload (which would propagate via
  // saveSettingsPatch → cloud → all devices).
  bool _loaded = false;

  CombatNotifier(this._getEntities, this._getSchema, this._getCharacters,
      this._getCampaignData, this._eventBus, this._saveSettingsPatch,
      this._saveCharacter, this._isLoadWithoutDataSafe)
      : super(const CombatState()) {
    _loadFromCampaign();
  }

  Character? _characterByEntityId(String? entityId) {
    if (entityId == null) return null;
    for (final c in _getCharacters()) {
      if (c.entity.id == entityId) return c;
    }
    return null;
  }

  /// Mirror selected combat fields back onto the source character entity so
  /// the character card and encounter row stay in sync. Writes BOTH the
  /// flat top-level keys (header HP indicator reads these via
  /// EffectiveCharacter) AND the nested `combat_stats` sub-map (the
  /// in-card Combat Stats section reads these). Skipping the nested write
  /// caused the card's inner HP value to drift behind the header bar after
  /// encounter +/- edits.
  void _syncCharacterFields(String? entityId,
      {int? hp, int? maxHp, int? ac}) {
    if (isFreeTemplate(_getSchema())) {
      _syncFreeCharacter(entityId, {'hp': ?hp, 'max_hp': ?maxHp});
      return;
    }
    final character = _characterByEntityId(entityId);
    if (character == null) return;
    final fields = Map<String, dynamic>.from(character.entity.fields);
    var changed = false;
    if (hp != null && fields['hp'] != hp) {
      fields['hp'] = hp;
      changed = true;
    }
    if (maxHp != null && fields['max_hp'] != maxHp) {
      fields['max_hp'] = maxHp;
      changed = true;
    }
    if (ac != null && fields['ac'] != ac) {
      fields['ac'] = ac;
      changed = true;
    }
    final csKey = _encounterConfig.combatStatsFieldKey;
    final rawCs = fields[csKey];
    if (rawCs is Map) {
      final cs = Map<String, dynamic>.from(rawCs);
      var csChanged = false;
      if (hp != null && cs['hp']?.toString() != hp.toString()) {
        cs['hp'] = hp.toString();
        csChanged = true;
      }
      if (maxHp != null && cs['max_hp']?.toString() != maxHp.toString()) {
        cs['max_hp'] = maxHp.toString();
        csChanged = true;
      }
      if (ac != null && cs['ac']?.toString() != ac.toString()) {
        cs['ac'] = ac.toString();
        csChanged = true;
      }
      if (csChanged) {
        fields[csKey] = cs;
        changed = true;
      }
    }
    if (!changed) return;
    final patched = character.copyWith(
      entity: character.entity.copyWith(fields: fields),
    );
    // ignore: discarded_futures
    _saveCharacter(patched);
  }

  /// Free template: [changes] go into the character's Combat stats block
  /// (DESIGN §14.4), nowhere else.
  void _syncFreeCharacter(String? entityId, Map<String, Object> changes) {
    final character = _characterByEntityId(entityId);
    if (character == null) return;
    final key = combatBlockKey(_getSchema(), character.entity.categorySlug);
    if (key == null) return;
    final raw = character.entity.fields[key];
    final block = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    if (changes.entries.every((e) => block[e.key] == e.value)) return;
    final fields = {...character.entity.fields, key: {...block, ...changes}};
    // ignore: discarded_futures
    _saveCharacter(character.copyWith(
      entity: character.entity.copyWith(fields: fields),
    ));
  }

  String? get _campaignId => _getCampaignData()?['world_id'] as String?;

  void _loadFromCampaign() {
    final data = _getCampaignData();
    if (data == null) return;
    final combatData = data['combat_state'];
    if (combatData is Map) {
      loadSessionState(Map<String, dynamic>.from(combatData));
    }
    state = state.copyWith(
      savedBattles: SavedBattle.parseList(data[_savedBattlesKey]),
    );
    clearUndoRedo();
    // Cross-device açılışta combat_state daha bulutta gelmemiş olabilir;
    // _loaded'ı true set'lemek session_screen'in auto-create-encounter
    // post-frame'inin "Encounter 1" fake'ini bulut'a yazıp tüm cihazlara
    // yaymasına yol açar. combatData GERÇEK Map ise ya da
    // `worldInitialSyncSettledProvider` worldId için settled ise (veya
    // world offline'sa) safe — değilse pending kabul edip _loaded false
    // bırak, bir sonraki revision bump'ta (applyInitialState bitişi)
    // combatProvider rebuild → yeniden değerlendirilir.
    if (combatData is Map || _isLoadWithoutDataSafe()) {
      _loaded = true;
    }
  }

  void undo() {
    final restored = popUndo(state);
    if (restored != null) {
      state = restored.copyWith(savedBattles: state.savedBattles);
      _saveAndNotify();
    }
  }

  void redo() {
    final restored = popRedo(state);
    if (restored != null) {
      state = restored.copyWith(savedBattles: state.savedBattles);
      _saveAndNotify();
    }
  }

  void _saveAndNotify() {
    // Guard: never write back until initial load consumed real campaign data.
    // Without this, edits (or the auto-create-encounter post-frame) during the
    // beginLoad→completeLoad window would patch combat_state with an empty
    // payload, clobbering the persisted state for that world.
    if (!_loaded) return;
    final data = _getCampaignData();
    final session = getSessionState();
    if (data != null) {
      data['combat_state'] = session;
    }
    // F3 row-level: patch only `combat_state` in settings_json. No global
    // markDirty → autosave debounce skipped entirely; `world_entities`
    // delete+insertAll cycle no longer fires for combat ticks.
    // ignore: discarded_futures
    _saveSettingsPatch({'combat_state': session});
  }

  // A free template's comes from its Combat stats blocks (DESIGN §14).
  EncounterConfig get _encounterConfig => encounterConfigOf(_getSchema());

  // --- Encounter Management ---

  void createEncounter(String name) {
    // Skip during the pre-load window — auto-create-encounter post-frame in
    // session_screen.dart fires when encounters list is empty; without this
    // guard a fresh world load would land a bogus "Encounter 1" before the
    // real combat_state arrived via revision bump.
    if (!_loaded) return;
    pushUndo(state);
    final enc = Encounter(id: _uuid.v4(), name: name);
    state = state.copyWith(
      encounters: [...state.encounters, enc],
      activeEncounterId: enc.id,
    );
    _log('New encounter: $name');
    _saveAndNotify();
  }

  void switchEncounter(String eid) {
    state = state.copyWith(activeEncounterId: eid);
  }

  void deleteEncounter(String eid) {
    if (state.encounters.length <= 1) return;
    pushUndo(state);
    final updated = state.encounters.where((e) => e.id != eid).toList();
    final newActive = state.activeEncounterId == eid ? updated.first.id : state.activeEncounterId;
    state = state.copyWith(encounters: updated, activeEncounterId: newActive);
    _saveAndNotify();
  }

  // --- Saved battles ---

  static const _savedBattlesKey = 'saved_battles';

  /// The saved battle called [name], if any (case does not matter).
  SavedBattle? savedBattleNamed(String name) {
    final wanted = name.trim().toLowerCase();
    return state.savedBattles
        .where((b) => b.name.toLowerCase() == wanted)
        .firstOrNull;
  }

  /// Saves the encounter as it is now under [name], replacing a saved battle
  /// of the same name.
  void saveBattle(String encounterId, String name) {
    final enc = state.encounters.where((e) => e.id == encounterId).firstOrNull;
    if (!_loaded || enc == null || name.trim().isEmpty) return;
    final old = savedBattleNamed(name);
    final battle = SavedBattle(
      id: old?.id ?? _uuid.v4(),
      name: name.trim(),
      savedAt: DateTime.now(),
      // Round-trip: a deep copy that later edits of the encounter cannot reach.
      data: jsonDecode(jsonEncode(enc.toJson())) as Map<String, dynamic>,
    );
    _setSavedBattles([
      battle,
      ...state.savedBattles.where((b) => b.id != battle.id),
    ]);
  }

  /// True when [encounterId] holds exactly what one of the saved battles
  /// does, or nothing at all: closing it loses nothing.
  bool isBattleSaved(String encounterId) {
    final enc = state.encounters.where((e) => e.id == encounterId).firstOrNull;
    if (enc == null || isBlankEncounter(enc)) return true;
    final now = battleSignature(enc);
    return state.savedBattles.any((b) => battleSignature(b.encounter) == now);
  }

  /// Clears the table: a blank encounter takes [encounterId]'s place.
  void closeBattle(String encounterId) {
    final at = state.encounters.indexWhere((e) => e.id == encounterId);
    if (!_loaded || at < 0) return;
    pushUndo(state);
    final encounters = [...state.encounters];
    final closed = encounters[at];
    final others = [
      for (final e in encounters)
        if (e.id != encounterId) e.name,
    ];
    final blank = Encounter(
      id: _uuid.v4(),
      name: freeEncounterName('Encounter ${at + 1}', others),
    );
    encounters[at] = blank;
    state = state.copyWith(
      encounters: encounters,
      activeEncounterId: state.activeEncounterId == encounterId
          ? blank.id
          : state.activeEncounterId,
    );
    _log('Closed battle: ${closed.name}');
    _saveAndNotify();
  }

  /// Puts a saved battle on the table: in place of the active encounter when
  /// that one is blank, as a new encounter otherwise, so nothing is lost.
  void loadBattle(String battleId) {
    final battle = state.savedBattles
        .where((b) => b.id == battleId)
        .firstOrNull;
    if (!_loaded || battle == null) return;
    pushUndo(state);
    final active = state.activeEncounter;
    final replace = active != null && isBlankEncounter(active);
    final kept = [
      for (final e in state.encounters)
        if (!replace || e.id != active.id) e,
    ];
    var enc = copyEncounter(
      battle.encounter,
      id: _uuid.v4(),
      name: freeEncounterName(battle.name, kept.map((e) => e.name)),
      newId: _uuid.v4,
    );
    // A player's HP lives on their character card, not in the saved battle.
    enc = enc.copyWith(
      combatants: [for (final c in enc.combatants) _withCurrentVitals(c)],
    );
    state = state.copyWith(
      encounters: replace
          ? [for (final e in state.encounters) e.id == active.id ? enc : e]
          : [...kept, enc],
      activeEncounterId: enc.id,
    );
    _log('Loaded battle: ${battle.name}');
    _saveAndNotify();
  }

  void deleteBattle(String battleId) {
    if (!_loaded) return;
    _setSavedBattles([
      for (final b in state.savedBattles)
        if (b.id != battleId) b,
    ]);
  }

  /// Its own settings key: the combat state is rewritten on every token move
  /// and the saved battles should not ride along.
  void _setSavedBattles(List<SavedBattle> battles) {
    state = state.copyWith(savedBattles: battles);
    final json = [for (final b in battles) b.toJson()];
    _getCampaignData()?[_savedBattlesKey] = json;
    // ignore: discarded_futures
    _saveSettingsPatch({_savedBattlesKey: json});
  }

  Combatant _withCurrentVitals(Combatant c) {
    final character = _characterByEntityId(c.entityId);
    if (character == null) return c;
    final schema = _getSchema();
    final int hp, maxHp;
    var ac = c.ac;
    if (isFreeTemplate(schema)) {
      final v = freeCombatantValues(schema, character.entity);
      if (v.stats.isEmpty) return c;
      (hp, maxHp) = (v.hp, v.maxHp);
    } else {
      final fields = character.entity.fields;
      final block = fields[_encounterConfig.combatStatsFieldKey];
      final from = block is Map ? block : fields;
      maxHp = _parseInt(from, 'max_hp', c.maxHp);
      hp = _parseInt(from, 'hp', c.hp);
      ac = _parseInt(from, 'ac', c.ac);
    }
    return c.copyWith(
      hp: hp,
      maxHp: maxHp,
      ac: ac,
      stats: {
        ...c.stats,
        'hp': '$hp',
        'max_hp': '$maxHp',
        if (c.stats.containsKey('ac')) 'ac': '$ac',
      },
    );
  }

  // --- Helpers ---

  /// Encounter'a eklenebilen kategori slug'ları. v1 schema'da `combat_stats`
  /// map field'ı vardı; v2 schema (builtin_dnd5e_v2) flat field'lara geçti
  /// (ac, hp_average, initiative_modifier...). Tek doğru gate
  /// `allowedInSections.contains('encounter')` — schema-author intent'i de
  /// yansıtıyor.
  Set<String> get combatCapableSlugs {
    final schema = _getSchema();
    final slugs = <String>{};
    for (final cat in schema.categories) {
      if (cat.allowedInSections.contains('encounter')) {
        slugs.add(cat.slug);
      }
    }
    return slugs;
  }

  /// Entity'nin encounter'a eklenebilir olup olmadığını kontrol eder.
  /// Characters (oyuncu karakterleri) her zaman eklenebilir — kategori
  /// slug'ı schema'da encounter section'da listelenmese bile.
  bool canAddToEncounter(String entityId) {
    if (_characterByEntityId(entityId) != null) return true;
    final entities = _getEntities();
    final entity = entities[entityId];
    if (entity == null) return false;
    return combatCapableSlugs.contains(entity.categorySlug);
  }

  // --- Combatant Management ---

  void addCombatantFromEntity(String entityId) {
    final enc = state.activeEncounter;
    if (enc == null) return;
    if (!canAddToEncounter(entityId)) return;
    final entities = _getEntities();
    // Player chars owned by another player may not exist in entityProvider
    // (entityProvider only injects chars where `worldId == activeWorldId`
    // AND the char is in the local hub list). Fall back to the char's own
    // embedded entity in that case.
    final entity = entities[entityId] ??
        _characterByEntityId(entityId)?.entity;
    if (entity == null) return;
    final isCharacter = _characterByEntityId(entityId) != null;
    _addCombatant(entity, isCharacter: isCharacter);
  }

  /// World-character path: caller already has a decoded [Character] (e.g.
  /// from `worldCharactersProvider` mirror — other player's owned char that
  /// the DM's `characterListProvider` may not hydrate). Adds the combatant
  /// directly without round-tripping through entityProvider.
  void addCombatantForCharacter(Character character) {
    final enc = state.activeEncounter;
    if (enc == null) return;
    final existingIds = enc.combatants.map((c) => c.entityId).toSet();
    if (existingIds.contains(character.entity.id)) return;
    _addCombatant(character.entity, isCharacter: true);
  }

  void _addCombatant(Entity entity, {required bool isCharacter}) {
    final enc = state.activeEncounter;
    if (enc == null) return;
    pushUndo(state);

    final schema = _getSchema();
    if (isFreeTemplate(schema)) {
      _addFreeCombatant(schema, entity);
      return;
    }
    final cfg = _encounterConfig;
    final combatStats = entity.fields[cfg.combatStatsFieldKey];

    // Initiative — v1 reads dice spec from combatStats.initiative; v2 monster
    // /animal flat schema uses initiative_modifier (int) or initiative_score.
    String? initSpec;
    if (combatStats is Map) {
      initSpec = combatStats[cfg.initiativeSubField]?.toString();
    }
    initSpec ??= _flatInitSpec(entity.fields);
    // Fresh combatants start at their flat modifier only (no roll, no
    // rolled value) — the DM rolls (or edits) initiative explicitly.
    // Characters expose a flat spec (e.g. "+3"); monsters expose
    // `initiative_modifier`.
    final initMod = _flatModValue(initSpec);

    // HP, AC — combatStats map > flat fields. Char (player) entity flat
    // schema stores `hp`/`max_hp` (current+max); monster/animal v2 uses
    // `hp_average` (single value) + `ac`. For characters we preserve the
    // live current HP; non-char entities start at full HP.
    final int maxHp;
    final int currentHp;
    final int ac;
    if (combatStats is Map) {
      final fallback = _parseFlatInt(entity.fields, 'hp_average', 10);
      maxHp = _parseInt(combatStats, 'max_hp',
          _parseInt(combatStats, 'hp', fallback));
      currentHp = _parseInt(combatStats, 'hp', maxHp);
      ac = _parseInt(combatStats, 'ac', _parseFlatInt(entity.fields, 'ac', 10));
    } else if (isCharacter) {
      final flatMax = _parseFlatInt(entity.fields, 'max_hp', 0);
      final flatHp = _parseFlatInt(entity.fields, 'hp', flatMax);
      maxHp = flatMax > 0 ? flatMax : flatHp;
      currentHp = flatHp.clamp(0, maxHp == 0 ? flatHp : maxHp);
      ac = _parseFlatInt(entity.fields, 'ac', 10);
    } else {
      final avgHp = _parseFlatInt(entity.fields, 'hp_average', 10);
      maxHp = avgHp;
      currentHp = avgHp;
      ac = _parseFlatInt(entity.fields, 'ac', 10);
    }

    // Deep snapshot of source stats — encounter is a COPY, never reads
    // back from the live entity. v1 carries the combatStats map; v2 has
    // flat fields, so synthesize an equivalent map.
    final Map<String, dynamic> snapshotStats;
    if (combatStats is Map) {
      snapshotStats = Map<String, dynamic>.from(combatStats);
    } else {
      snapshotStats = <String, dynamic>{
        for (final k in const ['hp_average', 'ac', 'initiative_modifier',
            'initiative_score', 'speed', 'cr'])
          if (entity.fields[k] != null) k: entity.fields[k],
      };
    }
    snapshotStats['hp'] = currentHp.toString();
    snapshotStats['max_hp'] = maxHp.toString();
    snapshotStats['ac'] = ac.toString();

    final combatant = Combatant(
      id: _uuid.v4(),
      name: entity.name,
      init: initMod,
      ac: ac,
      hp: currentHp,
      maxHp: maxHp,
      entityId: entity.id,
      stats: snapshotStats,
    );

    _pushCombatant(enc, combatant, '(Init: $initMod, AC: $ac, HP: $currentHp/$maxHp)');
  }

  /// Free template (DESIGN §14.4): the card's block values become this
  /// combatant's own copy, its card list the conditions it starts with.
  void _addFreeCombatant(WorldSchema schema, Entity entity) {
    final enc = state.activeEncounter!;
    final v = freeCombatantValues(schema, entity);
    final init = _flatModValue(freeSortSpec(schema, v.stats));
    final cards = encounterConditionsValue(schema);
    final entities = _getEntities();
    final combatant = Combatant(
      id: _uuid.v4(),
      name: entity.name,
      init: init,
      ac: int.tryParse('${v.stats['ac'] ?? ''}') ?? 0,
      hp: v.hp,
      maxHp: v.maxHp,
      entityId: entity.id,
      stats: v.stats,
      conditions: [
        if (cards != null && v.stats[cards.key] is List)
          for (final id in v.stats[cards.key] as List)
            if (entities['$id'] case final e?)
              CombatCondition(name: e.name, entityId: e.id),
      ],
    );
    _pushCombatant(enc, combatant, '(Init: $init, HP: ${v.hp}/${v.maxHp})');
  }

  /// Adds [added] (numbered if it is a copy) and logs it with [logDetail].
  void _pushCombatant(Encounter current, Combatant added, String logDetail) {
    final (enc, combatant) = _numberDuplicates(current, added);
    _log('Added ${combatant.name} $logDetail');
    _updateEncounter(enc.copyWith(combatants: [...enc.combatants, combatant]));
    _sortByInitiative();
    _saveAndNotify();
    _eventBus.emit(EventEnvelope.now(
      EventTypes.sessionCombatantAdded,
      {
        'session_id': enc.id,
        'combatant_id': combatant.id,
        'name': combatant.name,
      },
      campaignId: _campaignId,
    ));
  }

  /// Several copies of the same card (two Cultists) get numbered — "Cultist 1",
  /// "Cultist 2" — so they can be told apart in the table and on the map,
  /// where tokens show the combatant's name. The unnumbered first copy is
  /// renamed when the second one arrives; numbering continues after the
  /// highest number still in the encounter. Player characters are never
  /// numbered.
  (Encounter, Combatant) _numberDuplicates(Encounter enc, Combatant added) {
    final entityId = added.entityId;
    if (entityId == null || _characterByEntityId(entityId) != null) {
      return (enc, added);
    }
    final same = enc.combatants.where((c) => c.entityId == entityId).toList();
    if (same.isEmpty) return (enc, added);
    final base = added.name;
    final numbered = RegExp('^${RegExp.escape(base)} (\\d+)\$');
    var next = 0;
    for (final c in same) {
      final m = numbered.firstMatch(c.name);
      if (m != null) next = max(next, int.parse(m.group(1)!));
    }
    final renamed = [
      for (final c in enc.combatants)
        if (c.entityId == entityId && c.name == base)
          c.copyWith(name: '$base ${++next}')
        else
          c,
    ];
    return (
      enc.copyWith(combatants: renamed),
      added.copyWith(name: '$base ${next + 1}'),
    );
  }

  void addDirectRow(String name, {Map<String, String> stats = const {}}) {
    final enc = state.activeEncounter;
    if (enc == null) return;
    pushUndo(state);
    final cfg = _encounterConfig;

    final init = int.tryParse(stats[cfg.initiativeSubField] ?? '') ?? 0;
    final hp = int.tryParse(stats['hp'] ?? '') ?? 10;
    final maxHp = int.tryParse(stats['max_hp'] ?? '') ?? hp;
    final ac = int.tryParse(stats['ac'] ?? '') ?? 10;

    final combatant = Combatant(
      id: _uuid.v4(),
      name: name,
      init: init,
      ac: ac,
      hp: hp,
      maxHp: maxHp,
      // The table's columns read the row's own copy. A free template has no
      // AC of its own, so none is made up for it.
      stats: {
        ...stats,
        'hp': '$hp',
        'max_hp': '$maxHp',
        if (!isFreeTemplate(_getSchema())) 'ac': '$ac',
      },
    );

    _updateEncounter(enc.copyWith(combatants: [...enc.combatants, combatant]));
    _log('Added $name (Init: $init, AC: $ac, HP: $hp/$maxHp)');
    _sortByInitiative();
    _saveAndNotify();
  }

  void addAllPlayers() {
    final enc = state.activeEncounter;
    if (enc == null) return;
    final existingIds = enc.combatants.map((c) => c.entityId).toSet();
    final worldId = _campaignId;
    for (final c in _getCharacters()) {
      if (c.worldId != worldId) continue;
      if (existingIds.contains(c.entity.id)) continue;
      addCombatantFromEntity(c.entity.id);
    }
  }

  void deleteCombatant(String combatantId) {
    final enc = state.activeEncounter;
    if (enc == null) return;
    pushUndo(state);
    final updated = enc.combatants.where((c) => c.id != combatantId).toList();
    _updateEncounter(enc.copyWith(combatants: updated));
    _saveAndNotify();
  }

  void clearAll() {
    final enc = state.activeEncounter;
    if (enc == null) return;
    pushUndo(state);
    _updateEncounter(enc.copyWith(combatants: [], turnIndex: -1, round: 1));
    _log('Combat cleared');
    _saveAndNotify();
  }

  // --- Turn & Round ---

  void nextTurn() {
    final enc = state.activeEncounter;
    if (enc == null || enc.combatants.isEmpty) return;
    pushUndo(state);

    var newIndex = enc.turnIndex + 1;
    var newRound = enc.round;

    if (newIndex >= enc.combatants.length) {
      newIndex = 0;
      newRound++;
    }

    // Condition süreleri düşür — sadece yeni round başında
    final isNewRound = newRound > enc.round;
    final updatedCombatants = isNewRound
        ? enc.combatants.map((c) {
            if (c.conditions.isEmpty) return c;
            final updatedConditions = c.conditions.map((cond) {
              if (cond.duration == null || cond.duration! <= 0) return cond;
              return cond.copyWith(duration: cond.duration! - 1);
            }).where((cond) => cond.duration == null || cond.duration! > 0).toList();
            return c.copyWith(conditions: updatedConditions);
          }).toList()
        : enc.combatants;

    _updateEncounter(enc.copyWith(
      combatants: updatedCombatants,
      turnIndex: newIndex,
      round: newRound,
    ));

    final current = updatedCombatants[newIndex];
    if (newIndex == 0 && newRound > enc.round) {
      _log('Round $newRound — ${current.name}\'s turn');
    } else {
      _log('${current.name}\'s turn');
    }
    _saveAndNotify();
    _eventBus.emit(EventEnvelope.now(
      EventTypes.sessionTurnAdvanced,
      {
        'session_id': enc.id,
        'new_active_combatant_id': current.id,
      },
      campaignId: _campaignId,
    ));
  }

  /// Reroll initiative for every combatant in the active encounter. [dSides]
  /// selects the base die (default d20 — the user no longer picks). Each
  /// combatant's roll = 1d[dSides] + eval(entity.combat_stats[initiative]).
  ///
  /// Every combatant rolls on every call — including monsters/creatures with
  /// a flat `initiative_score`. Their roll modifier comes from the flat
  /// `initiative_modifier` (or the dice spec), so repeated "Roll Initiative"
  /// taps keep producing fresh values instead of a frozen score.
  void rollInitiatives({int dSides = 20}) {
    final enc = state.activeEncounter;
    if (enc == null) return;
    pushUndo(state);

    final entities = _getEntities();
    final cfg = _encounterConfig;

    final free = isFreeTemplate(_getSchema());
    final rolled = enc.combatants.map((c) {
      final spec = _initSpecFor(c, entities, cfg);
      // Free (V18): the spec is the whole roll; nothing to roll keeps it.
      if (free) {
        return spec == null ? c : c.copyWith(init: _evalDiceSpec(spec));
      }
      return c.copyWith(init: _rollInitFromSpec(spec, dSides: dSides));
    }).toList();

    _updateEncounter(enc.copyWith(combatants: rolled));
    _sortByInitiative();

    final summary = rolled.map((c) => '${c.name}(${c.init})').join(', ');
    _log('Initiative: $summary');
    _saveAndNotify();
  }

  /// Reset every combatant's initiative to its flat modifier only — the same
  /// value a fresh combatant starts with (no dice roll, no rolled value).
  /// Undoes a "Roll Initiative" in one tap.
  void resetInitModifiers() {
    final enc = state.activeEncounter;
    if (enc == null) return;
    pushUndo(state);

    final entities = _getEntities();
    final cfg = _encounterConfig;

    final reset = enc.combatants.map((c) {
      return c.copyWith(init: _flatModValue(_initSpecFor(c, entities, cfg)));
    }).toList();

    _updateEncounter(enc.copyWith(combatants: reset));
    _sortByInitiative();
    _log('Initiative reset to modifiers');
    _saveAndNotify();
  }

  /// Resolve the initiative dice spec for a combatant: the dice spec from the
  /// entity's `combat_stats[initiative]` first, then the flat
  /// `initiative_modifier`. Null when nothing is exposed (→ flat value 0).
  String? _initSpecFor(Combatant c, Map<String, Entity> entities, EncounterConfig cfg) {
    final schema = _getSchema();
    final free = isFreeTemplate(schema);
    // Free: a row without a card (quick add) rolls from its own copy.
    if (c.entityId == null) return free ? freeSortSpec(schema, c.stats) : null;
    final entity = entities[c.entityId] ??
        _characterByEntityId(c.entityId)?.entity;
    if (free) {
      return freeSortSpec(
          schema,
          entity == null ? c.stats : freeCombatantValues(schema, entity).stats);
    }
    if (entity == null) return null;
    final cs = entity.fields[cfg.combatStatsFieldKey];
    if (cs is Map) return cs[cfg.initiativeSubField]?.toString();
    return _flatInitSpec(entity.fields);
  }

  /// Resolve the HP dice spec for a combatant: the snapshot's `hp_dice` copy
  /// first (defensive), then the source entity's flat `hp_dice` field (the
  /// builtin v2 monster/NPC schema stores it top-level). Null when nothing
  /// exposes one → the row has nothing to roll.
  String? _hpDiceSpecFor(Combatant c, Map<String, Entity> entities) {
    final snapshot = c.stats['hp_dice']?.toString() ?? '';
    if (snapshot.trim().isNotEmpty) return snapshot;
    if (c.entityId == null) return null;
    final entity = entities[c.entityId] ??
        _characterByEntityId(c.entityId)?.entity;
    if (entity == null) return null;
    final v = entity.fields['hp_dice'];
    if (v == null) return null;
    final spec = v.toString().trim();
    return spec.isEmpty ? null : spec;
  }

  /// Roll 1d[dSides] + the parsed dice spec for an initiative roll.
  /// Spec accepts an arbitrary mix of flat modifiers and dice rolls,
  /// e.g. `-2`, `+1d4`, `1d20+3`, `+2+1d6-1`. Empty / null → just 1d[dSides].
  int _rollInitFromSpec(String? spec, {int dSides = 20}) {
    final base = _rng.nextInt(dSides) + 1;
    return base + _evalDiceSpec(spec);
  }

  /// Evaluate a dice expression to an integer (rolls all `NdM` terms).
  /// Tokens: `[+|-]?(NdM|N)`. Whitespace is ignored. Unrecognized input → 0.
  static final RegExp _diceSpecRegex =
      RegExp(r'([+-])?(\d*)d(\d+)|([+-])?(\d+)', caseSensitive: false);

  static int _evalDiceSpec(String? spec) {
    if (spec == null) return 0;
    final s = spec.replaceAll(' ', '');
    if (s.isEmpty) return 0;
    var total = 0;
    for (final m in _diceSpecRegex.allMatches(s)) {
      if (m.group(3) != null) {
        // NdM term
        final sign = m.group(1) == '-' ? -1 : 1;
        final n = (m.group(2) == null || m.group(2)!.isEmpty)
            ? 1
            : int.parse(m.group(2)!);
        final sides = int.parse(m.group(3)!);
        if (sides <= 0 || n <= 0) continue;
        var sum = 0;
        for (var i = 0; i < n; i++) {
          sum += _rng.nextInt(sides) + 1;
        }
        total += sign * sum;
      } else if (m.group(5) != null) {
        // Flat integer term
        final sign = m.group(4) == '-' ? -1 : 1;
        total += sign * int.parse(m.group(5)!);
      }
    }
    return total;
  }

  /// Sum of only the flat (non-dice) terms in a dice spec — the "modifier"
  /// value a combatant starts with and that Reset Initiative restores.
  /// `NdM` terms are ignored (they only contribute when actually rolling).
  static int _flatModValue(String? spec) {
    if (spec == null) return 0;
    final s = spec.replaceAll(' ', '');
    if (s.isEmpty) return 0;
    var total = 0;
    for (final m in _diceSpecRegex.allMatches(s)) {
      if (m.group(5) != null) {
        final sign = m.group(4) == '-' ? -1 : 1;
        total += sign * int.parse(m.group(5)!);
      }
    }
    return total;
  }

  // --- HP & Conditions ---

  void modifyHp(String combatantId, int delta) {
    final enc = state.activeEncounter;
    if (enc == null) return;
    pushUndo(state);

    final updated = enc.combatants.map((c) {
      if (c.id != combatantId) return c;
      final newHp = (c.hp + delta).clamp(0, c.maxHp);
      final newStats = Map<String, dynamic>.from(c.stats);
      newStats['hp'] = newHp.toString();
      return c.copyWith(hp: newHp, stats: newStats);
    }).toList();

    _updateEncounter(enc.copyWith(combatants: updated));

    final c = updated.firstWhere((c) => c.id == combatantId);
    _log('${c.name} HP ${delta > 0 ? '+' : ''}$delta (${c.hp}/${c.maxHp})');

    _syncCharacterFields(c.entityId, hp: c.hp, maxHp: c.maxHp);
    _saveAndNotify();
    _eventBus.emit(EventEnvelope.now(
      EventTypes.sessionCombatantUpdated,
      {
        'session_id': enc.id,
        'combatant_id': combatantId,
        'changes': {'hp': c.hp},
      },
      campaignId: _campaignId,
    ));
  }

  /// Update a single combat-stat subfield on the combatant's snapshot.
  /// Pure combatant mutation — never touches the source entity.
  void setStat(String combatantId, String subKey, String value) {
    final enc = state.activeEncounter;
    if (enc == null) return;
    pushUndo(state);

    final isInit = subKey == _encounterConfig.initiativeSubField;

    final updated = enc.combatants.map((c) {
      if (c.id != combatantId) return c;
      final newStats = Map<String, dynamic>.from(c.stats);
      newStats[subKey] = value;

      // Mirror canonical fields so the rest of the codebase (UI badges,
      // sorting, condition logic) reads consistent values.
      int hp = c.hp;
      int maxHp = c.maxHp;
      int ac = c.ac;
      int init = c.init;
      final asInt = int.tryParse(value);
      if (asInt != null) {
        if (subKey == 'hp') hp = asInt.clamp(0, maxHp);
        if (subKey == 'max_hp') {
          maxHp = asInt;
          if (hp > maxHp) hp = maxHp;
        }
        if (subKey == 'ac') ac = asInt;
        // A manual initiative edit overrides the last rolled value so the
        // table shows it and it feeds the sort below.
        if (isInit) init = asInt;
      }
      return c.copyWith(stats: newStats, hp: hp, maxHp: maxHp, ac: ac, init: init);
    }).toList();

    _updateEncounter(enc.copyWith(combatants: updated));
    // Manual initiative edits re-sort the encounter by the new value.
    if (isInit) _sortByInitiative();
    final c = updated.firstWhere((c) => c.id == combatantId);
    if (isFreeTemplate(_getSchema())) {
      // A player's numbers go back to the sheet; the rolled order does not.
      final n = int.tryParse(value);
      _syncFreeCharacter(c.entityId, {
        'hp': c.hp,
        'max_hp': c.maxHp,
        if (!isInit && n != null) subKey: n,
      });
    } else {
      _syncCharacterFields(c.entityId, hp: c.hp, maxHp: c.maxHp, ac: c.ac);
    }
    _saveAndNotify();
  }

  /// The DM drags a row (DESIGN §14.3); the turn stays with whoever had it.
  void reorderCombatant(int from, int to) {
    final enc = state.activeEncounter;
    if (enc == null || from == to) return;
    pushUndo(state);
    final list = [...enc.combatants];
    final active = enc.turnIndex >= 0 && enc.turnIndex < list.length
        ? list[enc.turnIndex].id
        : null;
    list.insert(to, list.removeAt(from));
    _updateEncounter(enc.copyWith(
      combatants: list,
      turnIndex: active == null ? enc.turnIndex : list.indexWhere((c) => c.id == active),
    ));
    _saveAndNotify();
  }

  /// Roll a combatant's HP dice (from its source entity's `hp_dice` spec,
  /// e.g. `2d8+2`) and return the result. The encounter HP editor's roll
  /// button uses this to renew max HP (and fill the bar). Pure read — no
  /// state mutation. Null when no dice spec is available.
  int? rollHpDice(String combatantId) {
    final enc = state.activeEncounter;
    if (enc == null) return null;
    Combatant? match;
    for (final c in enc.combatants) {
      if (c.id == combatantId) {
        match = c;
        break;
      }
    }
    if (match == null) return null;
    final spec = _hpDiceSpecFor(match, _getEntities());
    if (spec == null) return null;
    return _evalDiceSpec(spec);
  }

  void addCondition(String combatantId, String condName, int? duration, {String? entityId}) {
    final enc = state.activeEncounter;
    if (enc == null) return;
    pushUndo(state);

    final updated = enc.combatants.map((c) {
      if (c.id != combatantId) return c;
      return c.copyWith(conditions: [
        ...c.conditions,
        CombatCondition(
          name: condName,
          duration: duration,
          initialDuration: duration,
          entityId: entityId,
        ),
      ]);
    }).toList();

    _updateEncounter(enc.copyWith(combatants: updated));
    _log('${updated.firstWhere((c) => c.id == combatantId).name} gains $condName${duration != null ? ' ($duration rounds)' : ''}');
    _saveAndNotify();
  }

  void removeCondition(String combatantId, String condName) {
    final enc = state.activeEncounter;
    if (enc == null) return;
    pushUndo(state);

    final updated = enc.combatants.map((c) {
      if (c.id != combatantId) return c;
      return c.copyWith(conditions: c.conditions.where((cond) => cond.name != condName).toList());
    }).toList();

    _updateEncounter(enc.copyWith(combatants: updated));
    _saveAndNotify();
  }

  void updateConditionDuration(String combatantId, String condName, int? newDuration) {
    final enc = state.activeEncounter;
    if (enc == null) return;
    pushUndo(state);

    final updated = enc.combatants.map((c) {
      if (c.id != combatantId) return c;
      return c.copyWith(conditions: c.conditions.map((cond) {
        if (cond.name != condName) return cond;
        return cond.copyWith(
          duration: newDuration,
          initialDuration: newDuration ?? cond.initialDuration,
        );
      }).toList());
    }).toList();

    _updateEncounter(enc.copyWith(combatants: updated));
    _saveAndNotify();
  }

  // --- Serialization ---

  Map<String, dynamic> getSessionState() {
    // Deep JSON round-trip: freezed/json_serializable default keeps nested
    // Combatant/CombatCondition as object refs in `Encounter.toJson()` (no
    // explicitToJson). Without this, the map stored in `combat_state`
    // retains freezed instances and `loadSessionState` crashes casting them
    // back to `Map<String, dynamic>`.
    final raw = {
      'encounters': state.encounters.map((e) => e.toJson()).toList(),
      'active_encounter_id': state.activeEncounterId,
      'event_log': state.eventLog,
      'session_notes': state.sessionNotes,
    };
    return jsonDecode(jsonEncode(raw)) as Map<String, dynamic>;
  }

  void loadSessionState(Map<String, dynamic> data) {
    final encList = (data['encounters'] as List?)?.map((e) =>
      Encounter.fromJson(Map<String, dynamic>.from(e as Map))
    ).toList() ?? [];

    // Legacy heal: builds prior to the `stats` JSON fix dropped the per-
    // combatant stats snapshot on save → reload landed `stats: {}` and the
    // encounter table cells (which read from stats) drew 0/1. The typed
    // hp/maxHp/ac/init int fields always rode through, so we rebuild a
    // minimal stats map from them when missing.
    final healed = encList.map((enc) {
      final combatants = enc.combatants.map((c) {
        if (c.stats.isNotEmpty) return c;
        return c.copyWith(stats: <String, dynamic>{
          'hp': c.hp.toString(),
          'max_hp': c.maxHp.toString(),
          'ac': c.ac.toString(),
          'initiative': c.init.toString(),
        });
      }).toList();
      return enc.copyWith(combatants: combatants);
    }).toList();

    final eventLog = (data['event_log'] as List?)?.cast<String>() ?? const [];
    final sessionNotes = data['session_notes'] as String? ?? '';

    state = state.copyWith(
      encounters: healed,
      activeEncounterId: data['active_encounter_id'] as String? ?? (healed.isNotEmpty ? healed.first.id : null),
      eventLog: eventLog,
      sessionNotes: sessionNotes,
    );
  }

  // --- Internal ---

  void _updateEncounter(Encounter updated) {
    final encounters = state.encounters.map((e) => e.id == updated.id ? updated : e).toList();
    state = state.copyWith(encounters: encounters);
  }

  void _sortByInitiative() {
    final enc = state.activeEncounter;
    if (enc == null) return;

    // Free templates choose the direction (DESIGN §14.3).
    final asc = isFreeTemplate(_getSchema()) &&
        _encounterConfig.sortDirection == 'asc';
    final sorted = List<Combatant>.from(enc.combatants)
      ..sort((a, b) => asc ? a.init.compareTo(b.init) : b.init.compareTo(a.init));

    _updateEncounter(enc.copyWith(combatants: sorted));
  }

  /// Manuel günlük girdisi ve zar sonuçları. `_log` yalnız state'i
  /// değiştiriyor; kaydetmeyi çağıranlara bırakmış — ama bu yol bir
  /// aksiyonun içinden gelmediği için kaydeden kimse yoktu. Girdi sadece
  /// bellekte kalıyor, bir eşleme (o zaman LAN) `reload()` yapınca
  /// combat_state DB'den yeniden okunup girdiler siliniyordu ("günlük eski veriye döndü").
  void addLog(String message) {
    _log(message);
    _saveAndNotify();
  }

  static const _eventLogCap = 500;

  void _log(String message) {
    final next = [...state.eventLog, message];
    if (next.length > _eventLogCap) {
      next.removeRange(0, next.length - _eventLogCap);
    }
    state = state.copyWith(eventLog: next);
  }

  /// World-scoped free-form notes (Notes pane in session tab). Persisted as
  /// `combat_state.session_notes` — rides the existing settings patch path.
  /// Skips pushUndo: text edits should not pollute the encounter undo stack.
  void updateSessionNotes(String value) {
    if (state.sessionNotes == value) return;
    state = state.copyWith(sessionNotes: value);
    _saveAndNotify();
  }

  // --- Battle Map ---

  void saveMapData({
    required String encounterId,
    String? mapPath,
    Map<String, dynamic>? tokenPositions,
    Map<String, double>? tokenSizeMultipliers,
    int? tokenSize,
    List<String>? hiddenTokenIds,
  }) {
    // A write still on its way can outlive a closed or deleted encounter.
    final enc = state.encounters.where((e) => e.id == encounterId).firstOrNull;
    if (enc == null) return;
    _updateEncounter(enc.copyWith(
      mapPath: mapPath ?? enc.mapPath,
      tokenPositions: tokenPositions ?? enc.tokenPositions,
      tokenSizeMultipliers: tokenSizeMultipliers ?? enc.tokenSizeMultipliers,
      tokenSize: tokenSize ?? enc.tokenSize,
      hiddenTokenIds: hiddenTokenIds ?? enc.hiddenTokenIds,
    ));
    _saveAndNotify();
  }

  /// The pictures placed on the map (`MapImage.toJson()`, bottom to top).
  void saveMapImages({
    required String encounterId,
    required List<Map<String, dynamic>> images,
  }) {
    final enc = state.encounters.where((e) => e.id == encounterId).firstOrNull;
    if (enc == null) return;
    _updateEncounter(enc.copyWith(mapImages: images));
    _saveAndNotify();
  }

  /// Toggle a token's player-visibility. Hidden tokens are filtered out of the
  /// player projection entirely (see [BattleMapSnapshotBuilder]) and render
  /// ghosted on the DM map. Affects the active encounter.
  void toggleTokenHidden(String combatantId) {
    final enc = state.activeEncounter;
    if (enc == null) return;
    final hidden = List<String>.from(enc.hiddenTokenIds);
    if (hidden.contains(combatantId)) {
      hidden.remove(combatantId);
    } else {
      hidden.add(combatantId);
    }
    _updateEncounter(enc.copyWith(hiddenTokenIds: hidden));
    final c = enc.combatants.firstWhere(
      (c) => c.id == combatantId,
      orElse: () => Combatant(id: combatantId, name: 'Token'),
    );
    _log('${c.name} ${hidden.contains(combatantId) ? 'hidden from' : 'revealed to'} players');
    _saveAndNotify();
  }

  void saveFogAndAnnotation({
    required String encounterId,
    String? fogData,
    String? annotationData,
    String? measurementsData,
    String? strokesData,
    String? sceneVectorJson,
  }) {
    // A write still on its way can outlive a closed or deleted encounter.
    final enc = state.encounters.where((e) => e.id == encounterId).firstOrNull;
    if (enc == null) return;
    _updateEncounter(enc.copyWith(
      fogData: fogData,
      annotationData: annotationData,
      measurementsData: measurementsData,
      strokesData: strokesData,
      // Vector scene blob (Phase 6 shapes; future walls/lights). Null = leave
      // unchanged; '' clears it; a non-empty string replaces it.
      sceneVectorJson: sceneVectorJson ?? enc.sceneVectorJson,
    ));
    _saveAndNotify();
  }

  void updateGridSettings({
    required String encounterId,
    required int gridSize,
    double? gridCell,
    double? gridOffsetX,
    double? gridOffsetY,
    required bool gridVisible,
    required bool gridSnap,
    required int feetPerCell,
    int? diagonalRule,
    bool? showAllHp,
    bool? hideTokenHud,
    bool? gridCoordinates,
  }) {
    // A write still on its way can outlive a closed or deleted encounter.
    final enc = state.encounters.where((e) => e.id == encounterId).firstOrNull;
    if (enc == null) return;
    _updateEncounter(enc.copyWith(
      gridSize: gridSize,
      gridCell: gridCell ?? enc.gridCell,
      gridOffsetX: gridOffsetX ?? enc.gridOffsetX,
      gridOffsetY: gridOffsetY ?? enc.gridOffsetY,
      gridVisible: gridVisible,
      gridSnap: gridSnap,
      feetPerCell: feetPerCell,
      diagonalRule: diagonalRule ?? enc.diagonalRule,
      showAllHp: showAllHp ?? enc.showAllHp,
      hideTokenHud: hideTokenHud ?? enc.hideTokenHud,
      gridCoordinates: gridCoordinates ?? enc.gridCoordinates,
    ));
    _saveAndNotify();
  }

  void renameEncounter(String encounterId, String name) {
    final enc = state.encounters.firstWhere((e) => e.id == encounterId, orElse: () => throw StateError('Encounter not found'));
    _updateEncounter(enc.copyWith(name: name));
    _saveAndNotify();
  }
}

int _parseInt(dynamic map, String key, int fallback) {
  if (map is! Map) return fallback;
  final v = map[key];
  if (v is int) return v;
  return int.tryParse(v?.toString() ?? '') ?? fallback;
}

/// Entity'nin flat field map'inden int al — v2 monster/animal schema'sı için.
int _parseFlatInt(Map<String, dynamic> fields, String key, int fallback) {
  final v = fields[key];
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v?.toString() ?? '') ?? fallback;
}

/// Flat schema init için spec hesapla. v2 monster: `initiative_modifier`
/// (int). Eksikse `initiative_score - 10` ya da boş.
String? _flatInitSpec(Map<String, dynamic> fields) {
  final mod = fields['initiative_modifier'];
  if (mod is num) {
    final n = mod.toInt();
    return n >= 0 ? '+$n' : '$n';
  }
  if (mod is String && mod.isNotEmpty) return mod;
  return null;
}

final combatProvider = StateNotifierProvider<CombatNotifier, CombatState>((ref) {
  ref.watch(activeCampaignProvider); // rebuild when campaign changes
  // beginLoad clears _data synchronously; completeLoad repopulates it and bumps
  // campaignRevisionProvider. Without this watch the notifier would be
  // constructed against null data and stay empty for the world's lifetime —
  // any later edit would patch combat_state with the empty payload, wiping
  // encounters/event log/battlemap on next reopen. Matches worldSchemaProvider.
  ref.watch(campaignRevisionProvider);
  // applyInitialState bittikten sonra settled marker'a worldId eklenir; bu
  // watch revision bump'la birlikte combatProvider'ı rebuild eder ki _loaded
  // gate (cross-device empty load için) yeniden değerlendirilsin.
  ref.watch(worldInitialSyncSettledProvider);
  return CombatNotifier(
    () => ref.read(entityProvider),
    () => ref.read(worldSchemaProvider),
    // Hub chars + aktif online dünyanın `world_characters` mirror'u.
    // `characterListProvider` tek başına başka oyuncuların PC'lerini
    // içermiyor → onların HP/AC yazma-geri yolu sessizce düşüyordu.
    () => ref.read(combatCharactersProvider),
    () => ref.read(activeCampaignProvider.notifier).data,
    ref.read(eventBusProvider),
    (patch) async {
      // Debounced via PendingWriteBuffer (combatTick = 500ms). Closure
      // captures the latest patch; aynı key'e ardışık tick'ler timer
      // reset eder → tek read-merge-write.
      final worldId = ref
              .read(activeCampaignProvider.notifier)
              .data?['world_id'] as String? ??
          'local';
      ref.read(pendingWriteBufferProvider).schedule(
            key: 'settings:$worldId:${patch.keys.join(',')}',
            kind: WriteKind.combatTick,
            action: () => ref
                .read(activeCampaignProvider.notifier)
                .saveSettingsPatch(patch),
          );
    },
    (character) =>
        ref.read(characterListProvider.notifier).updateInWorld(character),
    () {
      // _isLoadWithoutDataSafe: combat_state YOK ama _loaded güvenli mi?
      // - World offline → bulut yok, anında safe.
      // - World online + initial sync settled → bulut "boş" diye onayladı, safe.
      // - World online + sync pending → kritik kapı, defer (false).
      final worldId = ref
          .read(activeCampaignProvider.notifier)
          .data?['world_id'] as String?;
      if (worldId == null) return true; // local fallback, no cloud
      final isOnline = ref.read(onlineWorldIdsProvider).contains(worldId);
      if (!isOnline) return true;
      return ref.read(worldInitialSyncSettledProvider).contains(worldId);
    },
  );
});
