// ignore_for_file: depend_on_referenced_packages
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dungeon_master_tool/application/services/player_map.dart';
import 'package:dungeon_master_tool/application/services/projection_output_online.dart';
import 'package:dungeon_master_tool/core/config/app_paths.dart';
import 'package:dungeon_master_tool/domain/entities/projection/battle_map_snapshot.dart';
import 'package:dungeon_master_tool/domain/entities/projection/projection_item.dart';
import 'package:dungeon_master_tool/domain/entities/projection/projection_state.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:supabase_flutter/supabase_flutter.dart';

/// Online oyuncu, sisin altındaki haritayı dosya olarak da almamalı.
Future<ui.Image> _image(int w, int h, void Function(Canvas) draw) {
  final recorder = ui.PictureRecorder();
  draw(Canvas(recorder));
  return recorder.endRecording().toImage(w, h);
}

Future<List<int>> _png(ui.Image image) async =>
    (await image.toByteData(format: ui.ImageByteFormat.png))!
        .buffer
        .asUint8List();

ProjectionState _state(BattleMapSnapshot snap) => ProjectionState(items: [
      BattleMapProjection(
          id: 'b', label: 'x', encounterId: 'e', snapshot: snap),
    ]);

BattleMapSnapshot _snap(ProjectionState s) =>
    (s.items.single as BattleMapProjection).snapshot;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the composed map is black under the fog, clear elsewhere', () async {
    final dir = await Directory.systemTemp.createTemp('player_map');
    addTearDown(() => dir.delete(recursive: true));
    AppPaths.cacheDir = dir.path;

    // White 400×200 map; the left half is fogged.
    final map = File('${dir.path}/map.png');
    await map.writeAsBytes(await _png(await _image(
        400, 200, (c) => c.drawPaint(Paint()..color = const Color(0xFFFFFFFF)))));
    final fog = await _png(await _image(
        400,
        200,
        (c) => c.drawRect(const Rect.fromLTWH(0, 0, 200, 200),
            Paint()..color = const Color(0xFF000000))));

    final path = await PlayerMapComposer((ref) async => File(ref)).compose(
      BattleMapSnapshot(
        mapPath: map.path,
        fogDataBase64: base64Encode(fog),
        canvasWidth: 400,
        canvasHeight: 200,
      ),
    );

    final out = img.decodeJpg(await File(path!).readAsBytes())!;
    expect(out.width, 400);
    expect(out.getPixel(50, 100).r, lessThan(10));
    expect(out.getPixel(1, 1).r, lessThan(10)); // canvas edge stays covered
    expect(out.getPixel(350, 100).r, greaterThan(245));
  });

  test('an unreadable map composes to nothing', () async {
    final path = await PlayerMapComposer((_) async => null).compose(
      const BattleMapSnapshot(mapPath: 'gone.png', fogDataBase64: 'AAAA'),
    );
    expect(path, isNull);
  });

  test('the cloud manifest never carries the original map while fogged',
      () async {
    final sent = <String>[];
    final client = SupabaseClient('http://localhost', 'key',
        httpClient: MockClient((request) async {
      sent.add(request.body);
      return http.Response('', 201, request: request);
    }));
    addTearDown(client.dispose);
    final output = ProjectionOutputOnline(
        client: client,
        worldId: 'w',
        media: null,
        resolve: (_) async => null);
    await output.activate();
    await output.pushFull(_state(const BattleMapSnapshot(
        mapPath: '/m/secret-map.png', fogDataBase64: 'AAAA')));
    // A later live patch must not bring it back either.
    await output.pushBattleMapPatch('b', {'gridSize': 60});
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(sent, hasLength(2));
    expect(sent.join(), isNot(contains('secret-map')));
    output.dispose();
  });

  group('publisher', () {
    const fogged = BattleMapSnapshot(mapPath: '/m/secret.png', fogDataBase64: 'f1');

    test('no fog: the map goes out as it is', () {
      final publisher = PlayerMapPublisher(
          compose: (_) async => fail('no compose'),
          publish: (_) async => null,
          onReady: () {});
      const open = BattleMapSnapshot(mapPath: '/m/open.png');
      expect(_snap(publisher.apply(_state(open))).mapPath, '/m/open.png');
    });

    test('fog: never the original, the composed copy once ready', () async {
      final ready = Completer<void>();
      final publisher = PlayerMapPublisher(
        compose: (_) async => '/tmp/composed.jpg',
        publish: (_) async => 'dmt-content://abc.jpg',
        onReady: () => ready.isCompleted ? null : ready.complete(),
        minGap: Duration.zero,
      );
      expect(_snap(publisher.apply(_state(fogged))).mapPath, isNull);
      await ready.future;
      expect(_snap(publisher.apply(_state(fogged))).mapPath,
          'dmt-content://abc.jpg');
      // Fog changed: the last copy of the same map bridges the gap.
      expect(
          _snap(publisher.apply(
                  _state(fogged.copyWith(fogDataBase64: 'f2'))))
              .mapPath,
          'dmt-content://abc.jpg');
      // Another map: nothing until its own copy is ready.
      expect(
          _snap(publisher.apply(
                  _state(fogged.copyWith(mapPath: '/m/other.png'))))
              .mapPath,
          isNull);
    });

    test('a failed copy leaves the map out', () async {
      final publisher = PlayerMapPublisher(
        compose: (_) async => '/tmp/composed.jpg',
        publish: (_) async => null,
        onReady: () => fail('nothing to send'),
        minGap: Duration.zero,
      );
      publisher.apply(_state(fogged));
      await pumpEventQueue();
      expect(_snap(publisher.apply(_state(fogged))).mapPath, isNull);
    });
  });
}
