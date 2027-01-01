import 'session.dart';

/// A battle the DM saved by name: the whole [Encounter] (map, grid, tokens,
/// fog, drawings, placed pictures, HP and turn order) as it was. Lives in the
/// world's settings under `saved_battles`.
class SavedBattle {
  final String id;
  final String name;
  final DateTime savedAt;

  /// `Encounter.toJson()`, deep.
  final Map<String, dynamic> data;

  const SavedBattle({
    required this.id,
    required this.name,
    required this.savedAt,
    required this.data,
  });

  Encounter get encounter => Encounter.fromJson(data);

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'saved_at': savedAt.toIso8601String(),
    'encounter': data,
  };

  /// The stored list; entries that cannot be read are dropped.
  static List<SavedBattle> parseList(Object? raw) => [
    if (raw is List)
      for (final e in raw)
        if (e is Map && e['id'] is String && e['encounter'] is Map)
          SavedBattle(
            id: e['id'] as String,
            name: '${e['name'] ?? ''}',
            savedAt:
                DateTime.tryParse('${e['saved_at'] ?? ''}') ??
                DateTime.fromMillisecondsSinceEpoch(0),
            data: Map<String, dynamic>.from(e['encounter'] as Map),
          ),
  ];
}
