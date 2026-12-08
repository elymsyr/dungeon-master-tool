import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/entities/online/world_role.dart';

/// Kimliksiz `world_members` DELETE'inden "ben mi çıkarıldım?" kararı.
///
/// RAPOR-4 #7: Realtime DELETE olaylarında RLS uygulanmıyor ve eski satırın
/// birincil anahtarı herkese gidiyor. `(world_id, user_id)` anahtarı kimin
/// hangi masada oynadığını sızdırıyordu; sunucu `world_members`'a vekil
/// anahtar verince DELETE yalnız `id` taşır. Bu sınıf o olayları dünya başına
/// birleştirir (dünya silinince her üye için bir olay gelir), kendi rolümüzü
/// sunucudan taze okur ve rol yoksa [onLeft]'i dünya başına **bir kez** çağırır.
///
/// Okuma hatası "bilinmiyor"dur, asla "çıkarıldın" sayılmaz: bir ağ kesintisi
/// oyuncunun yerel dünyasını sildirmesin.
class SelfLeaveDetector {
  SelfLeaveDetector({
    required this.fetchRole,
    required this.onLeft,
    this.debounce = const Duration(milliseconds: 500),
  });

  /// Sunucudan taze rol; hata fırlatabilir.
  final Future<WorldRole> Function(String worldId) fetchRole;
  final Future<void> Function(String worldId) onLeft;
  final Duration debounce;

  final _timers = <String, Timer>{};
  final _handled = <String>{};
  bool _disposed = false;

  void schedule(String worldId) {
    if (_disposed || _handled.contains(worldId)) return;
    _timers.remove(worldId)?.cancel();
    _timers[worldId] = Timer(debounce, () {
      _timers.remove(worldId);
      unawaited(_check(worldId));
    });
  }

  Future<void> _check(String worldId) async {
    final WorldRole role;
    try {
      role = await fetchRole(worldId);
    } catch (e) {
      debugPrint('SelfLeaveDetector($worldId): rol okunamadı, atlandı: $e');
      return;
    }
    // await'ten sonra: aynı anda biten iki kontrolden yalnız biri geçer.
    if (_disposed || role != WorldRole.none || !_handled.add(worldId)) return;
    await onLeft(worldId);
  }

  void dispose() {
    _disposed = true;
    for (final t in _timers.values) {
      t.cancel();
    }
    _timers.clear();
  }
}
