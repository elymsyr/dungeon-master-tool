import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import '../../core/config/app_paths.dart';
import '../../domain/entities/projection/battle_map_snapshot.dart';
import '../../domain/entities/projection/projection_item.dart';
import '../../domain/entities/projection/projection_state.dart';
import '../../domain/value_objects/asset_ref.dart';
import '../../domain/value_objects/map_image.dart';
import '../../presentation/screens/battle_map/render/fog_render.dart';
import '../../presentation/screens/battle_map/render/map_image_render.dart';

/// Online oyuncuya giden battle map'te sisin altı gitmez: sis varsa manifest'e
/// orijinal harita ve yerleştirilmiş resimler yerine, sisi üstüne basılmış tek
/// bir resim konur. Sis overlay'i yine gider, eski istemciler de aynı görür.
///
/// Resim arka planda üretilir; hazır olana kadar bir önceki kopya (aynı harita
/// için) kullanılır, o da yoksa harita boş gider — orijinal asla.
class PlayerMapPublisher {
  PlayerMapPublisher({
    required this.compose,
    required this.publish,
    required this.onReady,
    this.pin,
    this.minGap = const Duration(seconds: 3),
  });

  /// Sisli kopyayı diske yazar, yolunu döner (harita okunamadıysa null).
  final Future<String?> Function(BattleMapSnapshot snap) compose;

  /// Yerel dosyayı buluta çıkarır, ref'ini döner.
  final Future<String?> Function(String path) publish;

  /// Yeni bir kopya hazır — manifest yeniden gönderilmeli.
  final void Function() onReady;

  /// Yayındaki kopyaların sha'ları (bulut yetim temizliği silmesin).
  final void Function(Iterable<String> shas)? pin;

  /// İki üretim arası en az süre (yükleme imzasının dakikalık sınırı var).
  final Duration minGap;

  final Map<String, ({String sig, String? base, String ref})> _done = {};
  final Map<String, ({String sig, BattleMapSnapshot snap})> _wanted = {};
  bool _running = false;
  int _generation = 0;

  ProjectionState apply(ProjectionState state) => state.copyWith(
        items: [
          for (final item in state.items)
            if (item is BattleMapProjection)
              item.copyWith(snapshot: _safe(item.id, item.snapshot))
            else
              item,
        ],
      );

  BattleMapSnapshot _safe(String itemId, BattleMapSnapshot snap) {
    final fog = snap.fogDataBase64;
    if (fog == null || fog.isEmpty) {
      _wanted.remove(itemId);
      return snap;
    }
    if (snap.mapPath == null && snap.images.isEmpty) return snap;
    final sig = sha1
        .convert(utf8.encode(jsonEncode([
          snap.mapPath,
          [for (final i in snap.images) i.toJson()],
          fog,
          snap.canvasWidth,
          snap.canvasHeight,
        ])))
        .toString();
    final done = _done[itemId];
    if (done?.sig == sig) {
      _wanted.remove(itemId);
    } else {
      _wanted[itemId] = (sig: sig, snap: snap);
      unawaited(_pump());
    }
    final ref = done != null && done.base == snap.mapPath ? done.ref : null;
    return snap.copyWith(
      mapPath: ref,
      clearMapPath: ref == null,
      images: const [],
    );
  }

  Future<void> _pump() async {
    if (_running) return;
    _running = true;
    final generation = _generation;
    try {
      while (_wanted.isNotEmpty && generation == _generation) {
        final itemId = _wanted.keys.first;
        final job = _wanted.remove(itemId)!;
        String? ref;
        try {
          final path = await compose(job.snap);
          if (path != null) ref = await publish(path);
        } catch (e, st) {
          debugPrint('PlayerMapPublisher: $e\n$st');
        }
        if (generation != _generation) break;
        // Başarısızsa saklanmaz: bir sonraki manifest yazımı yeniden ister.
        if (ref != null) {
          _done[itemId] = (sig: job.sig, base: job.snap.mapPath, ref: ref);
          pin?.call([
            for (final d in _done.values) ?AssetRef(d.ref).contentSha,
          ]);
          onReady();
        }
        await Future<void>.delayed(minGap);
      }
    } finally {
      if (generation == _generation) _running = false;
    }
  }

  void clear() {
    _generation++;
    _running = false;
    _done.clear();
    _wanted.clear();
    pin?.call(const []);
  }
}

/// Harita + resimler + sis → tek JPEG.
class PlayerMapComposer {
  PlayerMapComposer(this.resolve);

  final Future<File?> Function(String ref) resolve;

  static const int _maxEdge = 3072;
  static const int _keep = 4;

  Future<String?> compose(BattleMapSnapshot snap) async {
    final w = snap.canvasWidth.toDouble(), h = snap.canvasHeight.toDouble();
    if (w <= 0 || h <= 0) return null;
    ui.Image? background;
    if (snap.mapPath != null) {
      background = await _load(snap.mapPath!);
      if (background == null) return null;
    }
    final placed = <(MapImage, ui.Image)>[];
    for (final i in snap.images) {
      final bitmap = await _load(i.path);
      if (bitmap != null) placed.add((i, bitmap));
    }
    final rawFog = await _decode(base64Decode(snap.fogDataBase64!));
    final fog = blurFog(rawFog, Size(w, h));

    final scale = math.min(1.0, _maxEdge / math.max(w, h));
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(scale);
    final dest = Rect.fromLTWH(0, 0, w, h);
    canvas.clipRect(dest);
    canvas.drawRect(dest, Paint()..color = const Color(0xFF1A1A1A));
    if (background != null) {
      canvas.drawImageRect(
        background,
        Rect.fromLTWH(
            0, 0, background.width.toDouble(), background.height.toDouble()),
        dest,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
    for (final (image, bitmap) in placed) {
      paintMapImage(canvas, image, bitmap);
    }
    paintFog(canvas, fog, dest, 1);

    final picture = recorder.endRecording();
    final out = await picture.toImage(
        math.max(1, (w * scale).round()), math.max(1, (h * scale).round()));
    final rgba = await out.toByteData(format: ui.ImageByteFormat.rawRgba);
    final width = out.width, height = out.height;
    for (final bitmap in [
      ?background,
      for (final (_, bitmap) in placed) bitmap,
      rawFog,
      fog,
      out,
    ]) {
      bitmap.dispose();
    }
    picture.dispose();
    if (rgba == null) return null;
    final jpg = await compute(
        _encodeJpg, (rgba.buffer.asUint8List(), width, height));

    final dir = Directory(p.join(AppPaths.cacheDir, 'player_maps'));
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, '${sha1.convert(jpg)}.jpg'));
    await file.writeAsBytes(jpg);
    await _trim(dir);
    return file.path;
  }

  Future<ui.Image?> _load(String ref) async {
    try {
      final file = await resolve(ref);
      return file == null ? null : await _decode(await file.readAsBytes());
    } catch (e) {
      debugPrint('PlayerMapComposer: $ref okunamadı: $e');
      return null;
    }
  }

  static Future<ui.Image> _decode(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }

  static Future<void> _trim(Directory dir) async {
    final files = [
      await for (final f in dir.list())
        if (f is File) (f, (await f.stat()).modified),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    for (final (f, _) in files.skip(_keep)) {
      await f.delete();
    }
  }
}

Uint8List _encodeJpg((Uint8List, int, int) rgba) => img.encodeJpg(
      img.Image.fromBytes(
        width: rgba.$2,
        height: rgba.$3,
        bytes: rgba.$1.buffer,
        numChannels: 4,
      ),
      quality: 85,
    );
