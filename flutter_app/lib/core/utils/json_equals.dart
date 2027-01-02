/// Deep equality of two JSON-like values (maps, lists, scalars).
///
/// Same answer as `DeepCollectionEquality`, without its cost: that one hashes
/// every entry of both maps first, which took 70 ms on a desktop (several
/// times that on a phone) when a world of three thousand cards was reopened.
bool jsonEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map) {
    if (b is! Map || a.length != b.length) return false;
    for (final e in a.entries) {
      final other = b[e.key];
      if (other == null && !b.containsKey(e.key)) return false;
      if (!jsonEquals(e.value, other)) return false;
    }
    return true;
  }
  if (a is List) {
    if (b is! List || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!jsonEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}
