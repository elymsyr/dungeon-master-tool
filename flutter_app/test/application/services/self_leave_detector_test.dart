// RAPOR-4 #7 — kimliksiz world_members DELETE'inden "çıkarıldım" kararı.
//
//   flutter test test/application/services/self_leave_detector_test.dart --concurrency=1

import 'package:dungeon_master_tool/application/services/self_leave_detector.dart';
import 'package:dungeon_master_tool/domain/entities/online/world_role.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const tick = Duration(milliseconds: 5);
  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 30));

  late List<String> left;
  late int fetches;

  SelfLeaveDetector make(Future<WorldRole> Function(String) fetch) {
    left = [];
    fetches = 0;
    return SelfLeaveDetector(
      debounce: tick,
      fetchRole: (w) {
        fetches++;
        return fetch(w);
      },
      onLeft: (w) async => left.add(w),
    );
  }

  test('başka bir üye çıktı: hâlâ üyeyim, hiçbir şey olmaz', () async {
    final d = make((_) async => WorldRole.player);
    d.schedule('w1');
    await settle();
    expect(left, isEmpty);
  });

  test('dünya silindi: N olay tek kontrol, tek onLeft', () async {
    final d = make((_) async => WorldRole.none);
    for (var i = 0; i < 6; i++) {
      d.schedule('w1');
    }
    await settle();
    expect(fetches, 1);
    expect(left, ['w1']);
    // Geç gelen olay yeniden tetiklemez.
    d.schedule('w1');
    await settle();
    expect(left, ['w1']);
  });

  test('okuma hatası "çıkarıldın" sayılmaz', () async {
    final d = make((_) async => throw Exception('offline'));
    d.schedule('w1');
    await settle();
    expect(left, isEmpty);
  });

  test('eşzamanlı iki kontrol: onLeft bir kez', () async {
    final d = make((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 15));
      return WorldRole.none;
    });
    d.schedule('w1');
    await Future<void>.delayed(const Duration(milliseconds: 8));
    d.schedule('w1'); // ilk kontrol sürerken
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(fetches, 2);
    expect(left, ['w1']);
  });

  test('dünyalar birbirinden bağımsız; dispose bekleyeni iptal eder', () async {
    final d = make((w) async => w == 'w2' ? WorldRole.none : WorldRole.dm);
    d.schedule('w1');
    d.schedule('w2');
    await settle();
    expect(left, ['w2']);
    d.schedule('w3');
    d.dispose();
    await settle();
    expect(fetches, 2);
  });
}
