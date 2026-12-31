import 'dart:convert';

import 'package:dungeon_master_tool/domain/entities/audio/world_soundpad.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Object? roundTrip(Object? v) => jsonDecode(jsonEncode(v));

  test('ses listesi gidip gelince aynı kalır, bozuk öğe atlanır', () {
    const theme = WorldSound(
      id: 'rain',
      kind: WorldSoundKind.theme,
      name: 'Rain',
      states: {
        'normal': {'base': 'dmt-content://a.ogg'},
      },
      bytes: 12,
    );
    const official = WorldSound(
      id: 'amb-rain',
      kind: WorldSoundKind.ambience,
      name: 'Rain',
      packId: 'amb-rain',
      author: 'DMT',
    );
    final back = WorldSound.listFromJson(roundTrip([
      theme.toJson(),
      official.toJson(),
      {'kind': 'theme'},
      'x',
    ]));

    expect(back.map((s) => s.key), ['theme:rain', 'ambience:amb-rain']);
    expect(back.first.states['normal'], {'base': 'dmt-content://a.ogg'});
    expect(back.first.refs, ['dmt-content://a.ogg']);
    expect(back.first.isOfficial, isFalse);
    expect(back.last.isOfficial, isTrue);
    expect(back.last.refs, isEmpty);
  });

  test('çalma durumu gidip gelince aynı kalır', () {
    const playback = SoundPlayback(
      themeId: 'rain',
      stateName: 'combat',
      intensity: 2,
      ambience: [AmbienceCue(), AmbienceCue(id: 'fire', volume: 0.5, file: 1)],
      sfx: SfxCue(id: 'door', seq: 3, file: 2),
    );
    final back = SoundPlayback.fromJson(roundTrip(playback.toJson()));

    expect(back.themeId, 'rain');
    expect(back.stateName, 'combat');
    expect(back.intensity, 2);
    expect(back.ambience, playback.ambience);
    expect(back.sfx!.seq, 3);
    expect(back.sfx!.file, 2);
    expect(back.isSilent, isFalse);
  });

  test('boş ya da bozuk durum sessizliktir', () {
    expect(SoundPlayback.fromJson(null).isSilent, isTrue);
    expect(SoundPlayback.fromJson(const {}).isSilent, isTrue);
    expect(const SoundPlayback(ambience: [AmbienceCue()]).isSilent, isTrue);
  });
}
