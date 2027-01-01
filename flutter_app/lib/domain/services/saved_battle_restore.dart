import '../entities/session.dart';

/// True when [e] has nothing worth keeping, so a loaded battle can take its
/// place.
bool isBlankEncounter(Encounter e) =>
    (e.mapPath ?? '').isEmpty &&
    e.combatants.isEmpty &&
    e.mapImages.isEmpty &&
    (e.fogData ?? '').isEmpty &&
    (e.annotationData ?? '').isEmpty &&
    (e.strokesData ?? '').isEmpty &&
    (e.measurementsData ?? '').isEmpty &&
    e.sceneVectorJson.isEmpty;

/// A new encounter out of a saved one: its own ids, so the same battle can be
/// loaded twice without the two copies sharing combatants.
Encounter copyEncounter(
  Encounter saved, {
  required String id,
  required String name,
  required String Function() newId,
}) {
  final ids = {for (final c in saved.combatants) c.id: newId()};
  Map<String, T> remap<T>(Map<String, T> m) => {
    for (final e in m.entries) ids[e.key] ?? e.key: e.value,
  };
  return saved.copyWith(
    id: id,
    name: name,
    combatants: [
      for (final c in saved.combatants) c.copyWith(id: ids[c.id]!),
    ],
    tokenPositions: remap(saved.tokenPositions),
    tokenSizeMultipliers: remap(saved.tokenSizeMultipliers),
    hiddenTokenIds: [for (final t in saved.hiddenTokenIds) ids[t] ?? t],
  );
}

/// [wanted], or "wanted (2)" when [taken] already has it.
String freeEncounterName(String wanted, Iterable<String> taken) {
  final used = taken.toSet();
  var name = wanted;
  for (var n = 2; used.contains(name); n++) {
    name = '$wanted ($n)';
  }
  return name;
}
