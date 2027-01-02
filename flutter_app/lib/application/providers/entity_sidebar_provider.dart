import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'visible_entity_provider.dart';

/// Compact row consumed by the sidebar list. A class and not a record: writing
/// a record into a typed list checks its whole shape, and sorting three
/// thousand of them spent 60 ms on those checks alone.
class EntitySummary {
  const EntitySummary({
    required this.id,
    required this.name,
    required this.categorySlug,
    required this.source,
    required this.tags,
    required this.packageId,
    required this.linked,
  });
  final String id, name, categorySlug, source;
  final List<String> tags;
  final String? packageId;
  final bool linked;
}

/// Memoized summary list. Riverpod identity-compares the provider output,
/// so as long as `visibleEntityProvider`'s map reference is stable the
/// sidebar `ref.watch` returns the same list — no 7 K-row reallocation
/// per keyboard `viewInsets` change.
///
/// `.select((map) => map.values.map(...).toList())` previously allocated a
/// fresh `List` on every read (List has no value equality), so Riverpod
/// always saw a "changed" result and forced a rebuild.
final entitySummaryListProvider = Provider<List<EntitySummary>>(
  // `visibleEntityProvider` is scope-overridden inside PackageScreen
  // (transitively via the `entityProvider` override). Riverpod requires
  // every dependent provider to declare its scoped deps so it can re-
  // create them in the overriding scope — without this, the assertion at
  // `container.dart:452` fires when the sidebar mounts inside the
  // ProviderScope.
  dependencies: [visibleEntityProvider],
  (ref) {
    final map = ref.watch(visibleEntityProvider);
    return [
      for (final e in map.values)
        EntitySummary(
          id: e.id,
          name: e.name,
          categorySlug: e.categorySlug,
          source: e.source,
          tags: e.tags,
          packageId: e.packageId,
          linked: e.linked,
        ),
    ];
  },
);
