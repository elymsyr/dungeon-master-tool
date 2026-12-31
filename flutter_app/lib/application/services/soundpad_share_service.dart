import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/entities/audio/world_soundpad.dart';

/// `world_soundpad` satırı (migration 133): DM'in dünyaya eklediği sesler ve
/// o anda çalan.
class SoundpadShare {
  const SoundpadShare({
    required this.sounds,
    required this.playback,
    this.age = Duration.zero,
  });

  final List<WorldSound> sounds;
  final SoundPlayback playback;

  /// Satır en son ne kadar önce yazıldı — sunucu saatiyle.
  final Duration age;
}

/// Soundpad'in kendi Realtime kanalı. Dünya ayna kanalından ayrı: tablo
/// yayında değilse kanal hata verir, bu öteki paylaşımları düşürmemeli.
class SoundpadShareService {
  SoundpadShareService(this.client);

  final SupabaseClient client;

  static const _table = 'world_soundpad';

  /// DM: verilen alanları yazar.
  Future<void> publish(
    String worldId, {
    List<WorldSound>? sounds,
    SoundPlayback? playback,
  }) async {
    await client.from(_table).upsert({
      'world_id': worldId,
      if (sounds != null) 'sounds': [for (final s in sounds) s.toJson()],
      if (playback != null) 'playback': playback.toJson(),
    });
  }

  Future<SoundpadShare?> fetch(String worldId) async {
    final rows = await client
        .rpc('get_world_soundpad', params: {'p_world_id': worldId});
    final row = (rows as List).firstOrNull as Map?;
    if (row == null) return null;
    return SoundpadShare(
      sounds: WorldSound.listFromJson(row['sounds']),
      playback: SoundPlayback.fromJson(row['playback']),
      age: Duration(seconds: (row['age_seconds'] as num?)?.toInt() ?? 0),
    );
  }

  /// Oyuncu: her yazmada [onRow], her (yeniden) bağlanmada [onSubscribed].
  /// Dönen fonksiyon kanalı kapatır.
  Future<void> Function() watch(
    String worldId, {
    required void Function(SoundpadShare share) onRow,
    required void Function() onSubscribed,
  }) {
    final channel = client.channel('dmt:soundpad:$worldId');
    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: _table,
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'world_id',
            value: worldId,
          ),
          callback: (payload) {
            final row = payload.newRecord;
            if (row.isEmpty) return;
            onRow(SoundpadShare(
              sounds: WorldSound.listFromJson(row['sounds']),
              playback: SoundPlayback.fromJson(row['playback']),
            ));
          },
        )
        .subscribe((status, error) {
      if (status == RealtimeSubscribeStatus.subscribed) {
        onSubscribed();
      } else if (error != null) {
        debugPrint('SoundpadShare "$worldId" $status: $error');
      }
    });
    return () => client.removeChannel(channel);
  }
}
