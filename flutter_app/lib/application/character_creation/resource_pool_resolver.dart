import '../../domain/entities/entity.dart';
import '../../domain/services/count_formula.dart';
import 'auto_granted_feats.dart';

/// Pure resolver for class resource pools (Rage uses, Bardic Inspiration,
/// Channel Divinity, Ki / Focus Points, Wild Shape, Lay on Hands, etc.).
/// Walks every feat the active class or subclass grants at or below [level]
/// (see [autoGrantedFeatsAt]), picks each `resource_pool_grants` row,
/// and resolves a max value at [level] from either:
///
///   1. `count_by_level` — uses the entry with the highest `lvl ≤ level`
///   2. `count_formula` — evaluated via [evalCountFormula] when
///      `abilities` / `classLevels` are supplied (e.g. `paladin_level_x5`,
///      `monk_level`, `cha_mod_min_1`). Skipped when context is empty so
///      planner-only callers fall through to the literal `count`.
///   3. `count` literal — final fallback.
///
/// Returns a map of `pool_ref.name` → max count. Empty when no class is
/// supplied or no feats apply at this level.
Map<String, int> resolveResourcePoolsAt({
  required Entity? classEntity,
  required Entity? subclassEntity,
  required int level,
  required Map<String, Entity> entities,
  Map<String, int> abilities = const {},
  Map<String, int> classLevels = const {},
}) {
  final out = <String, int>{};
  for (final feat in autoGrantedFeatsAt(
    classEntity: classEntity,
    subclassEntity: subclassEntity,
    level: level,
    entities: entities,
  )) {
    final rows = feat.fields['resource_pool_grants'];
    if (rows is! List) continue;
    for (final row in rows) {
      if (row is! Map) continue;
      // `pool_ref` arrives either as an unresolved `{slug, name}` placeholder
      // (hand-authored / freshly imported content) or as the entity id the
      // pack builder resolved it to. Both must key the same pool *name* —
      // this resolver only feeds the level-up dialog's "what changes"
      // preview, which lists pools by name. The sheet's live capacity comes
      // from `CharacterResolver.resourcePools`, never from here.
      final poolName = _poolName(row['pool_ref'], entities);
      if (poolName == null || poolName.isEmpty) continue;

      final value = _resolveValue(
        row,
        level,
        abilities: abilities,
        classLevels: classLevels,
        entities: entities,
      );
      if (value == null) continue;
      // If multiple rows grant the same pool (e.g. base + subclass
      // upgrade), keep the larger value so the player isn't downgraded.
      final cur = out[poolName] ?? 0;
      if (value > cur) out[poolName] = value;
    }
  }
  return out;
}

/// Resolve a `pool_ref` cell down to the pool's name.
String? _poolName(Object? poolRef, Map<String, Entity> entities) {
  if (poolRef is Map) return poolRef['name']?.toString();
  if (poolRef is String && poolRef.isNotEmpty) return entities[poolRef]?.name;
  return null;
}


int? _resolveValue(
  Map row,
  int level, {
  required Map<String, int> abilities,
  required Map<String, int> classLevels,
  required Map<String, Entity> entities,
}) {
  final table = row['count_by_level'];
  if (table is Map) {
    int? best;
    int? bestLvl;
    for (final e in table.entries) {
      final lvl = e.key is int ? e.key as int : int.tryParse('${e.key}');
      final v = e.value is int ? e.value as int : int.tryParse('${e.value}');
      if (lvl == null || v == null) continue;
      if (lvl > level) continue;
      if (bestLvl == null || lvl > bestLvl) {
        bestLvl = lvl;
        best = v;
      }
    }
    if (best != null) return best;
  }
  if (abilities.isNotEmpty || classLevels.isNotEmpty) {
    final formulaMax = evalCountFormula(
      row['count_formula']?.toString(),
      abilities: abilities,
      classLevels: classLevels,
      entitiesById: entities,
    );
    if (formulaMax != null) return formulaMax;
  }
  final countRaw = row['count'];
  if (countRaw is int) return countRaw;
  if (countRaw is String) {
    final parsed = int.tryParse(countRaw);
    if (parsed != null) return parsed;
  }
  return null;
}

/// `granted_pool_uses_remaining` after a rest (a missing id = full). Pools
/// are the resolved sheet's rows (`pool_ref`, `max`, `recharge`):
/// `short_rest` refills on any rest, `long_rest` on a Long Rest, and
/// `short_rest_one` gives one use back on a Short Rest and all on a Long Rest
/// (SRD 5.2.1 Rage, Channel Divinity, Wild Shape, Second Wind).
Map<String, int> rechargePoolUses(
  Map<String, int> remaining,
  List<Map<String, dynamic>> pools, {
  required bool long,
}) {
  final out = Map<String, int>.from(remaining);
  for (final p in pools) {
    final id = p['pool_ref'];
    if (id is! String || !out.containsKey(id)) continue;
    final recharge = p['recharge']?.toString();
    if (recharge == 'short_rest' ||
        (long && (recharge == 'long_rest' || recharge == 'short_rest_one'))) {
      out.remove(id);
    } else if (recharge == 'short_rest_one') {
      final max = p['max'] is int ? p['max'] as int : 0;
      final next = out[id]! + 1;
      if (next >= max) {
        out.remove(id);
      } else {
        out[id] = next;
      }
    }
  }
  return out;
}
