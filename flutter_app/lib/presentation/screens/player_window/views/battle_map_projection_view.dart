import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../application/providers/turn_control_provider.dart';
import '../../../../application/services/asset_ref_resolver.dart';
import '../../../../domain/entities/projection/battle_map_snapshot.dart';
import '../../battle_map/render/map_image_render.dart';
import '../../../../domain/entities/projection/projection_item.dart';
import '../../../../domain/value_objects/asset_ref.dart';
import '../../../../domain/value_objects/grid_distance.dart';
import '../../../../domain/value_objects/map_shape.dart';
import '../../../l10n/app_localizations.dart';
import '../../../utils/stroke_path.dart';
import '../../../widgets/asset_ref_image.dart';
import '../../../widgets/battle_map/grid_coordinates.dart';
import '../../battle_map/render/aoe_render.dart';
import '../../../../application/providers/content_translator_provider.dart';
import '../../../../domain/services/content_translator.dart';
import '../../../theme/dm_tool_colors.dart';

/// Player-window view of a battle map. Receives a [BattleMapSnapshot] over
/// IPC, decodes the background and fog images on demand, and renders them
/// with a custom painter. Read-only — no interaction.
///
/// Performance:
/// - `AutomaticKeepAliveClientMixin` keeps the decoded background image
///   alive across tab switches.
/// - Background and fog are decoded only when their source paths/data
///   change (memoized via `_lastMapPath` / `_lastFog`); the fog's feather
///   is baked once per change (`blurFog`).
/// - Token rendering is a single CustomPaint pass — no per-token widgets.
class BattleMapProjectionView extends ConsumerStatefulWidget {
  final BattleMapProjection item;

  /// Online viewer mode — wraps the map canvas in an InteractiveViewer so
  /// the remote player can pan/zoom locally. The initiative side panel
  /// stays fixed (it lives outside the transformed subtree).
  final bool interactive;

  const BattleMapProjectionView({
    required this.item,
    this.interactive = false,
    super.key,
  });

  @override
  ConsumerState<BattleMapProjectionView> createState() =>
      _BattleMapProjectionViewState();
}

/// Fog feather in canvas units.
const double _fogSigma = 12;

/// Ring around the canvas the baked fog extends into, in canvas units: the
/// blur fades to transparent at the image edge, and that fade must land
/// outside the canvas or the map peeks through full-cover fog.
const double _fogPad = _fogSigma * 3;

/// Bakes the fog's feather once per fog change. Blurring a map-sized image
/// in every paint (each token move, trail tick, resize) was the player
/// phone's heaviest frame. The result covers the canvas plus [_fogPad] on
/// every side, and since it is blurred it can be stored at a fraction of the
/// resolution.
@visibleForTesting
ui.Image blurFog(ui.Image fog, Size canvas) {
  final src = Rect.fromLTWH(0, 0, fog.width.toDouble(), fog.height.toDouble());
  if (canvas.isEmpty) canvas = src.size;
  // Output px per canvas unit: the feather keeps 3 px of blur, which
  // upscales smooth. ponytail: raise the 3 if edges look stepped on big
  // displays.
  const sigma = 3.0, unit = sigma / _fogSigma, pad = _fogPad * unit;
  final inner = const Offset(pad, pad) & canvas * unit;
  final full = inner.inflate(pad); // starts at (0, 0)
  final recorder = ui.PictureRecorder();
  final paint = Paint()..filterQuality = FilterQuality.medium;
  // Stretched copy under the pad ring carries the edge cells outwards; the
  // exact copy replaces it over the canvas so the fog stays aligned.
  Canvas(recorder)
    ..saveLayer(full,
        Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma))
    ..drawImageRect(fog, src, full, paint)
    ..drawImageRect(fog, src, inner, paint..blendMode = BlendMode.src)
    ..restore();
  return recorder
      .endRecording()
      .toImageSync(full.width.ceil(), full.height.ceil());
}

class _BattleMapProjectionViewState
    extends ConsumerState<BattleMapProjectionView>
    with AutomaticKeepAliveClientMixin {
  ui.Image? _bgImage;
  ui.Image? _fogImage;
  String? _lastMapPath;
  String? _lastFog;
  final Map<String, ui.Image> _tokenImageCache = {};

  /// The viewer's token while they move it in their turn. Held after release
  /// until the DM's broadcast catches up (or [_ownHold] runs out), so the
  /// token doesn't jump back to a position the broadcast hasn't moved yet.
  Offset? _ownPos;
  int? _ownPointer;
  Offset _grabDelta = Offset.zero;
  Timer? _ownHold;

  /// The viewer's own trail while they move (and until the broadcast catches
  /// up) — the same model as the DM's `TokenMove`: [_ownPath] ends before the
  /// token, [_ownStops] are the path indexes where each drag began (the undo
  /// targets). Seeded from the broadcast trail, so a drag continues the trail
  /// the DM shows. Only meaningful while [_ownPos] is set; otherwise the
  /// broadcast trail is shown.
  List<Offset> _ownPath = const [];
  List<int> _ownStops = const [];

  /// True once the current drag has moved — it then has its stop.
  bool _legOpen = false;

  /// Number of our last call to the DM (`TurnMoveSender`); null when nothing
  /// is waiting for the DM's ack.
  int? _sentSeq;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _maybeReloadBackground();
    _maybeReloadFog();
    _preloadTokenImages();
    _preloadMapImages();
  }

  @override
  void didUpdateWidget(covariant BattleMapProjectionView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _maybeReloadBackground();
    _maybeReloadFog();
    _preloadTokenImages();
    _preloadMapImages();
    _releaseOwnIfCaughtUp();
  }

  /// Drops the held position once the DM has it. A DM that acknowledges
  /// moves (`moveAck`, migration 108) says so exactly: everything up to our
  /// last call is applied, so its state — its own undos and moves included —
  /// is the truth from here. Without acks: once the broadcast is within reach
  /// of our position (the DM may snap it to the grid — up to ~0.7 cell on a
  /// diagonal).
  void _releaseOwnIfCaughtUp() {
    final own = _ownPos;
    final grant = ref.read(myTurnGrantProvider);
    if (own == null || _ownPointer != null || grant == null) return;
    final snap = widget.item.snapshot;
    final bool caughtUp;
    final ack = snap.moveAck;
    if (ack != null) {
      final sent = _sentSeq;
      caughtUp = sent == null ||
          (ack.id == grant.combatantId && ack.seq >= sent);
    } else {
      final t =
          snap.tokens.where((t) => t.id == grant.combatantId).firstOrNull;
      caughtUp = t == null ||
          (Offset(t.x, t.y) - own).distance <= snap.grid.cell * 0.75;
    }
    if (caughtUp) {
      _dropOwn();
      _ownHold?.cancel();
    }
  }

  /// Back to the broadcast: token and trail as the DM has them.
  void _dropOwn() {
    _ownPos = null;
    _ownPath = const [];
    _ownStops = const [];
    _sentSeq = null;
  }

  /// Safety net when no ack comes (a lost call, an old DM app).
  void _holdOwn() {
    _ownHold?.cancel();
    _ownHold = Timer(const Duration(seconds: 4), () {
      if (mounted && _ownPointer == null) setState(_dropOwn);
    });
  }

  /// The broadcast trail of the viewer's token as (path, stops) — path ends
  /// before the token, like [_ownPath].
  (List<Offset>, List<int>) _broadcastTrail(
      BattleMapSnapshot snap, TurnGrant grant) {
    final t = snap.trails.where((t) => t.id == grant.combatantId).firstOrNull;
    if (t == null) return (const [], const []);
    final pts = [
      for (var i = 0; i + 1 < t.points.length; i += 2)
        Offset(t.points[i], t.points[i + 1]),
    ];
    final path = pts.sublist(0, pts.length - 1);
    return (path, [for (final k in t.stops) if (k < path.length) k]);
  }

  /// Trail samples are kept at least a quarter cell apart — the DM's rule,
  /// so both sides build the same path from the same points.
  static double _trailStep(BattleMapSnapshot snap) => snap.grid.cell / 4;

  /// The viewer's grant when it is their turn on this map, else null.
  TurnGrant? _grantOn(BattleMapSnapshot snap) {
    if (!widget.interactive) return null;
    final g = ref.watch(myTurnGrantProvider);
    if (g == null || g.encounterId != widget.item.encounterId) return null;
    return snap.tokens.any((t) => t.id == g.combatantId) ? g : null;
  }

  void _ownDown(PointerDownEvent e, Size size, TurnGrant grant) {
    if (_ownPointer != null) return;
    final snap = widget.item.snapshot;
    final tf = _canvasTransform(snap, size);
    if (tf == null) return;
    final t = snap.tokens.firstWhere((t) => t.id == grant.combatantId);
    final at = _ownPos ?? Offset(t.x, t.y);
    final center = at * tf.scale + Offset(tf.dx, tf.dy);
    final radius = snap.tokenSize *
        (snap.tokenSizeMultipliers[t.id] ?? 1) *
        tf.scale /
        2;
    // At least a 48 px touch target.
    if ((e.localPosition - center).distance > math.max(radius, 24)) return;
    _ownHold?.cancel();
    _grabDelta = at - (e.localPosition - Offset(tf.dx, tf.dy)) / tf.scale;
    // Still holding our own (unechoed) trail → keep it, even when an undo
    // emptied it; else start from the trail the DM broadcasts.
    if (_ownPos == null) {
      final (path, stops) = _broadcastTrail(snap, grant);
      _ownPath = path;
      _ownStops = stops;
    }
    setState(() {
      _ownPointer = e.pointer;
      _ownPos = at;
      _legOpen = false;
    });
  }

  void _ownMove(PointerMoveEvent e, Size size, TurnGrant grant) {
    if (e.pointer != _ownPointer) return;
    final snap = widget.item.snapshot;
    final tf = _canvasTransform(snap, size);
    if (tf == null) return;
    final p = (e.localPosition - Offset(tf.dx, tf.dy)) / tf.scale + _grabDelta;
    final pos = Offset(
      p.dx.clamp(0, snap.canvasWidth.toDouble()),
      p.dy.clamp(0, snap.canvasHeight.toDouble()),
    );
    var path = _ownPath;
    var stops = _ownStops;
    final newLeg = !_legOpen;
    if (newLeg) {
      // The drag's first move: it starts a stop where the token stood.
      final from = _ownPos!;
      if ((pos - from).distance < 1) return;
      path = [...path, from];
      stops = [...stops, path.length - 1];
    }
    final via = (pos - path.last).distance >= _trailStep(snap)
        ? [pos]
        : const <Offset>[];
    setState(() {
      _legOpen = true;
      _ownPos = pos;
      _ownPath = [...path, ...via];
      _ownStops = stops;
    });
    final seq = ref
        .read(turnMoveSenderProvider)
        ?.send(grant, pos, via: via, newLeg: newLeg);
    if (seq != null) _sentSeq = seq;
  }

  void _ownUp(PointerEvent e) {
    if (e.pointer != _ownPointer) return;
    setState(() {
      _ownPointer = null;
      _legOpen = false;
      // The ack may already be in (a drag that stood still before release).
      _releaseOwnIfCaughtUp();
    });
    if (_ownPos != null) _holdOwn();
  }

  /// Takes back the last drag — the same step as the DM's undo button, which
  /// the DM applies to its own copy of the trail.
  void _undoOwn(TurnGrant grant) {
    if (_ownPointer != null) return;
    final snap = widget.item.snapshot;
    final (path, stops) = _ownPos != null
        ? (_ownPath, _ownStops)
        : _broadcastTrail(snap, grant);
    final Offset target;
    if (stops.isEmpty) {
      target = grant.origin;
    } else {
      target = path[stops.last];
    }
    setState(() {
      _ownPos = target;
      // Mirrors `BattleMapNotifier._dropLastStop`.
      _ownPath = stops.length <= 1 ? const [] : path.sublist(0, stops.last + 1);
      _ownStops = stops.isEmpty ? const [] : stops.sublist(0, stops.length - 1);
    });
    _holdOwn();
    final seq = ref.read(turnMoveSenderProvider)?.undo(grant, target);
    if (seq != null) _sentSeq = seq;
  }

  @override
  void dispose() {
    _ownHold?.cancel();
    _bgImage?.dispose();
    _fogImage?.dispose();
    for (final img in _tokenImageCache.values) {
      img.dispose();
    }
    for (final img in _mapImageCache.values) {
      img.dispose();
    }
    super.dispose();
  }

  Future<void> _maybeReloadBackground() async {
    final path = widget.item.snapshot.mapPath;
    if (path == _lastMapPath) return;
    _lastMapPath = path;
    if (path == null || path.isEmpty) {
      debugPrint('SCREENCAST: battlemap mapPath is null/empty');
      setState(() => _bgImage = null);
      return;
    }
    try {
      // Resolve through the shared resolver: local path (offline window) or
      // `dmt-asset://` / `dmt-public://` ref (remote player).
      final file =
          await ref.read(assetRefResolverProvider).resolve(AssetRef(path));
      if (file == null) {
        debugPrint('SCREENCAST: map image unresolved path=$path');
        if (mounted) setState(() => _bgImage = null);
        return;
      }
      final bytes = await file.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      debugPrint('SCREENCAST: map image decoded ${frame.image.width}x${frame.image.height}');
      setState(() {
        _bgImage?.dispose();
        _bgImage = frame.image;
      });
    } catch (e) {
      debugPrint('SCREENCAST: map image load FAILED: $e');
      if (mounted) setState(() => _bgImage = null);
    }
  }

  Future<void> _maybeReloadFog() async {
    final snap = widget.item.snapshot;
    final fogB64 = snap.fogDataBase64;
    // The whole string, not its length: a fog edit that compresses to the
    // same size used to be skipped.
    if (fogB64 == _lastFog) return;
    _lastFog = fogB64;
    if (fogB64 == null || fogB64.isEmpty) {
      setState(() {
        _fogImage?.dispose();
        _fogImage = null;
      });
      return;
    }
    try {
      final codec = await ui.instantiateImageCodec(base64Decode(fogB64));
      final raw = (await codec.getNextFrame()).image;
      final blurred = blurFog(raw,
          Size(snap.canvasWidth.toDouble(), snap.canvasHeight.toDouble()));
      raw.dispose();
      // A newer fog arrived while this one decoded.
      if (!mounted || _lastFog != fogB64) {
        blurred.dispose();
        return;
      }
      setState(() {
        _fogImage?.dispose();
        _fogImage = blurred;
      });
    } catch (_) {
      if (mounted) setState(() => _fogImage = null);
    }
  }

  /// Bitmaps of the pictures placed on the map, by path.
  final Map<String, ui.Image> _mapImageCache = {};
  int _mapImageRevision = 0;

  Future<void> _preloadMapImages() async {
    final paths = {for (final i in widget.item.snapshot.images) i.path};
    final stale =
        _mapImageCache.keys.where((p) => !paths.contains(p)).toList();
    for (final p in stale) {
      _mapImageCache.remove(p)?.dispose();
    }
    for (final p in paths) {
      if (_mapImageCache.containsKey(p)) continue;
      try {
        final file =
            await ref.read(assetRefResolverProvider).resolve(AssetRef(p));
        if (file == null) continue;
        final codec = await ui.instantiateImageCodec(await file.readAsBytes());
        final frame = await codec.getNextFrame();
        if (!mounted || _mapImageCache.containsKey(p)) {
          frame.image.dispose();
          continue;
        }
        setState(() {
          _mapImageCache[p] = frame.image;
          _mapImageRevision++;
        });
      } catch (_) {
        // Skip — the map stays usable without it.
      }
    }
  }

  Future<void> _preloadTokenImages() async {
    final paths = <String>{};
    for (final t in widget.item.snapshot.tokens) {
      if (t.imagePath != null && t.imagePath!.isNotEmpty) {
        paths.add(t.imagePath!);
      }
    }
    // Drop cached images that are no longer referenced
    final stale = _tokenImageCache.keys.where((p) => !paths.contains(p)).toList();
    for (final p in stale) {
      _tokenImageCache.remove(p)?.dispose();
    }
    for (final p in paths) {
      if (_tokenImageCache.containsKey(p)) continue;
      try {
        final file =
            await ref.read(assetRefResolverProvider).resolve(AssetRef(p));
        if (file == null) continue;
        final bytes = await file.readAsBytes();
        final codec = await ui.instantiateImageCodec(bytes, targetWidth: 256);
        final frame = await codec.getNextFrame();
        if (!mounted) {
          frame.image.dispose();
          return;
        }
        setState(() => _tokenImageCache[p] = frame.image);
      } catch (_) {
        // Skip — fallback to colored circle
      }
    }
  }

  // SRD içerik çevirisi: token ve durum adları bu cihazın dilinde çizilir —
  // DM adları İngilizce gönderir, her oyuncu kendi diliyle görür. Aynı girdiye
  // aynı nesne döner ki painter boşuna yeniden çizmesin.
  BattleMapSnapshot? _locSrc;
  ContentTranslator? _locTx;
  BattleMapSnapshot? _loc;

  BattleMapSnapshot _localized(BattleMapSnapshot s, ContentTranslator tx) {
    if (tx.isIdentity) return s;
    if (identical(s, _locSrc) && identical(tx, _locTx)) return _loc!;
    _locSrc = s;
    _locTx = tx;
    return _loc = s.copyWith(
        tokens: [for (final t in s.tokens) t.localized(tx.tr)]);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final snap = _localized(
        widget.item.snapshot, ref.watch(contentTranslatorProvider));
    // Drop initiative side panel on narrow viewports (mobile) — the map
    // canvas is too small to share. Threshold matches Flutter's compact
    // breakpoint.
    final isCompact = MediaQuery.of(context).size.width < 600;
    // A new turn (or the end of one) starts from the broadcast position.
    ref.listen(myTurnGrantProvider, (_, _) {
      _ownHold?.cancel();
      setState(() {
        _ownPointer = null;
        _legOpen = false;
        _dropOwn();
      });
    });
    final grant = _grantOn(snap);
    final own = grant == null ? null : _ownPos;
    final shown = own == null
        ? snap
        : snap.copyWith(tokens: [
            for (final t in snap.tokens)
              t.id == grant!.combatantId ? t.movedTo(own.dx, own.dy) : t,
          ]);
    final dragging = grant != null && _ownPointer != null;
    // Every trail the DM broadcasts this round (the DM's moves and every
    // player's turn) — ours replaced by our own while we move.
    final trails = [
      for (final t in snap.trails)
        if ((own == null || t.id != grant!.combatantId) &&
            shown.tokens.any((tok) => tok.id == t.id))
          (
            id: t.id,
            points: [
              for (var i = 0; i + 1 < t.points.length; i += 2)
                Offset(t.points[i], t.points[i + 1]),
            ],
            color: hexToColor(t.colorHex),
          ),
      if (own != null && _ownPath.isNotEmpty)
        (
          id: grant!.combatantId,
          points: [..._ownPath, own],
          color: _ownTurnColor,
        ),
    ];
    final canvas = LayoutBuilder(builder: (context, constraints) {
      final size = Size(constraints.maxWidth, constraints.maxHeight);
      Widget c = CustomPaint(
        size: size,
        painter: _BattleMapProjectionPainter(
          snapshot: shown,
          bgImage: _bgImage,
          fogImage: _fogImage,
          tokenImages: _tokenImageCache,
          mapImages: _mapImageCache,
          mapImageRevision: _mapImageRevision,
          compact: isCompact,
          ownTokenId: grant?.combatantId,
          trails: trails,
        ),
      );
      if (grant != null) {
        // Raw pointer events stay out of the gesture arena, so this sees the
        // touch before InteractiveViewer; pan/zoom is switched off while the
        // token is held.
        c = Listener(
          onPointerDown: (e) => _ownDown(e, size, grant),
          onPointerMove: (e) => _ownMove(e, size, grant),
          onPointerUp: _ownUp,
          onPointerCancel: _ownUp,
          child: c,
        );
      }
      if (widget.interactive) {
        c = InteractiveViewer(
          minScale: 0.5,
          maxScale: 8,
          clipBehavior: Clip.hardEdge,
          panEnabled: !dragging,
          scaleEnabled: !dragging,
          child: c,
        );
      }
      if (grant != null) {
        c = Stack(
          children: [
            Positioned.fill(child: c),
            Positioned(
              top: 12,
              left: 0,
              right: 0,
              child: Center(
                child: _OwnTurnBanner(onUndo: () => _undoOwn(grant)),
              ),
            ),
          ],
        );
      }
      return c;
    });
    return RepaintBoundary(
      child: ColoredBox(
        color: Colors.black,
        // Sidebar shows only when "Clean tokens" is on — info lives in the
        // sidebar OR under tokens, never both. Narrow viewports never show it.
        child: (isCompact || !snap.hideTokenHud)
            ? canvas
            : Row(
                children: [
                  Expanded(child: canvas),
                  // Initiative side panel — outside the transformed subtree so
                  // pan/zoom doesn't drag the text. Reserves its own width so
                  // the map canvas isn't squished underneath an opaque overlay.
                  SizedBox(
                    width: 280,
                    child: _InitiativeSidePanel(snapshot: snap),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Canvas → widget transform the painter draws with: the focus rect (the
/// DM's pushed viewport, else the whole canvas) fitted BoxFit.contain and
/// centred. `screen = canvas * scale + (dx, dy)`. Null until the canvas
/// dimensions are known.
({double scale, double dx, double dy})? _canvasTransform(
    BattleMapSnapshot snapshot, Size size) {
  final canvasW = snapshot.canvasWidth.toDouble();
  final canvasH = snapshot.canvasHeight.toDouble();
  if (canvasW <= 0 || canvasH <= 0) return null;

  // Determine the canvas-space focus rect to display. If the DM has pushed
  // a normalized viewport (live mirror mode), we display exactly that
  // sub-rect. Otherwise we fit the entire canvas.
  final viewportN = snapshot.viewportNormalized;
  final double focusLeft;
  final double focusTop;
  final double focusW;
  final double focusH;
  if (viewportN != null && viewportN.width > 0 && viewportN.height > 0) {
    focusLeft = viewportN.left * canvasW;
    focusTop = viewportN.top * canvasH;
    focusW = viewportN.width * canvasW;
    focusH = viewportN.height * canvasH;
  } else {
    focusLeft = 0;
    focusTop = 0;
    focusW = canvasW;
    focusH = canvasH;
  }

  // BoxFit.contain: scale so the focus rect fits inside the player viewport,
  // then center it. This is a uniform scale — same factor in x and y — so
  // aspect mismatches between DM and player monitors leave black bars
  // rather than distorting the map.
  final scale = (size.width / focusW < size.height / focusH)
      ? size.width / focusW
      : size.height / focusH;

  // Translation: maps canvas-space (cx, cy) → screen-space.
  //   screen = (canvas - focusOrigin) * scale + screenOrigin
  // where screenOrigin centers the focus rect inside `size`.
  final dx = (size.width - focusW * scale) / 2 - focusLeft * scale;
  final dy = (size.height - focusH * scale) / 2 - focusTop * scale;
  return (scale: scale, dx: dx, dy: dy);
}

const _ownTurnColor = Color(0xFF4CAF50);

/// Canvas-space curve per received stroke (strokes are immutable).
final _strokePaths = Expando<Path>();

/// "Your turn" pill over the map, with the undo-last-move button.
class _OwnTurnBanner extends StatelessWidget {
  final VoidCallback onUndo;

  const _OwnTurnBanner({required this.onUndo});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return Material(
      color: _ownTurnColor,
      elevation: 4,
      shape: const StadiumBorder(),
      child: Padding(
        padding: const EdgeInsets.only(left: 16, right: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.bmYourTurn,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
            IconButton(
              icon: const Icon(Icons.undo, color: Colors.white),
              tooltip: l10n.bmMoveUndo,
              onPressed: onUndo,
            ),
          ],
        ),
      ),
    );
  }
}

/// Standalone painter — does NOT depend on the DM-side BattleMapPainter so
/// the player isolate stays decoupled from gameplay state. Renders 4 layers:
///   1. background image (BoxFit.contain)
///   2. grid (if visible)
///   3. fog (with BlendMode.srcATop on background)
///   4. tokens (circle + image + name + condition badges)
class _BattleMapProjectionPainter extends CustomPainter {
  final BattleMapSnapshot snapshot;
  final ui.Image? bgImage;
  final ui.Image? fogImage;
  final Map<String, ui.Image> tokenImages;
  final Map<String, ui.Image> mapImages;

  /// Bumped when a picture finishes decoding ([mapImages] is mutated in place).
  final int mapImageRevision;

  /// When true, render strokes thinner and labels smaller for narrow
  /// viewports (mobile second-screen).
  final bool compact;

  /// The viewer's token while it is their turn — drawn with a ring.
  final String? ownTokenId;

  /// Movement trails to draw: canvas-space paths ending at token [id].
  final List<({String id, List<Offset> points, Color color})> trails;

  _BattleMapProjectionPainter({
    required this.snapshot,
    required this.bgImage,
    required this.fogImage,
    required this.tokenImages,
    this.mapImages = const {},
    this.mapImageRevision = 0,
    this.compact = false,
    this.ownTokenId,
    this.trails = const [],
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Always paint the full background dark first — guarantees we never see
    // the bare scaffold even if canvas dims are degenerate.
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF101010),
    );

    final canvasW = snapshot.canvasWidth.toDouble();
    final canvasH = snapshot.canvasHeight.toDouble();
    final tf = _canvasTransform(snapshot, size);
    // Safety: if dims weren't measured yet, just leave the dark fill above.
    if (tf == null) return;
    final (:scale, :dx, :dy) = tf;

    // Whole-canvas dest rect (still drawn — fog/grid/tokens use the same
    // transform). Parts that fall outside `size` get clipped by the canvas.
    final destRect = Rect.fromLTWH(dx, dy, canvasW * scale, canvasH * scale);

    canvas.save();
    canvas.clipRect(Offset.zero & size);

    // 1. Background
    if (bgImage != null) {
      final src = Rect.fromLTWH(
        0,
        0,
        bgImage!.width.toDouble(),
        bgImage!.height.toDouble(),
      );
      canvas.drawImageRect(bgImage!, src, destRect, Paint());
    } else {
      canvas.drawRect(destRect, Paint()..color = const Color(0xFF1a1a1a));
    }

    // 1.5. Placed pictures — part of the map, under grid and tokens.
    if (snapshot.images.isNotEmpty) {
      canvas.save();
      canvas.clipRect(destRect);
      canvas.translate(dx, dy);
      canvas.scale(scale);
      for (final image in snapshot.images) {
        final bitmap = mapImages[image.path];
        if (bitmap != null) paintMapImage(canvas, image, bitmap);
      }
      canvas.restore();
    }

    // 2. Grid — uses the same destRect (full canvas in screen space).
    // Matches DM grid style (dim 55/255 alpha, cosmetic 1px pen).
    if (snapshot.gridVisible && snapshot.grid.cell > 0) {
      final gridPaint = Paint()
        ..color = const Color(0x37ffffff)
        ..strokeWidth = 1;
      final step = snapshot.grid.cell * scale;
      final gx0 = destRect.left + snapshot.gridOffsetX * scale;
      final gy0 = destRect.top + snapshot.gridOffsetY * scale;
      final gx1 = destRect.right;
      final gy1 = destRect.bottom;
      for (double x = gx0; x <= gx1; x += step) {
        canvas.drawLine(
            Offset(x, destRect.top), Offset(x, gy1), gridPaint);
      }
      for (double y = gy0; y <= gy1; y += step) {
        canvas.drawLine(
            Offset(destRect.left, y), Offset(gx1, y), gridPaint);
      }
      if (snapshot.gridCoordinates) {
        paintGridCoordinates(
          canvas,
          origin: Offset(gx0, gy0),
          size: Size(gx1 - gx0, gy1 - gy0),
          cell: step,
          visible: Offset.zero & size,
        );
      }
    }

    // Vector shapes (Phase 6). Background-layer shapes draw here (under tokens
    // + fog); object-layer shapes draw after the measurements (over both). GM
    // shapes never reach the player. Points are baked to screen-space like
    // strokes; stroke/font sizes are scaled to match the DM.
    final shapeFill = Paint()..style = PaintingStyle.fill;
    final shapeStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = compact ? 1.2 : 2;
    void drawShapesLayer(bool background) {
      for (final s in snapshot.shapes) {
        if ((s.layer == 0) != background) continue; // 0 = background
        final pts = <Offset>[];
        for (var i = 0; i + 1 < s.points.length; i += 2) {
          pts.add(
              Offset(dx + s.points[i] * scale, dy + s.points[i + 1] * scale));
        }
        drawVectorShape(
          canvas,
          kind: shapeKindFromInt(s.kind),
          pts: pts,
          color: _hexColor(s.colorHex),
          filled: s.filled,
          strokeWidth: s.strokeWidth * scale,
          text: s.text,
          fontSize: (s.fontSize ?? 14) * scale,
          fill: shapeFill,
          stroke: shapeStroke,
        );
      }
    }

    drawShapesLayer(true); // background — under tokens

    // 2.5. Background-layer strokes — under tokens so they don't occlude them.
    final strokeMult = compact ? 0.5 : 1.0;
    void drawStrokesLayer(bool background) {
      for (final s in snapshot.strokes) {
        if ((s.layer == 0) != background) continue; // 0 = background
        _drawStroke(canvas, s, scale, dx, dy, strokeMult);
      }
    }

    drawStrokesLayer(true); // background strokes — under tokens

    // Shared helpers for measurements (used by both bg and object sections).
    final rule = diagonalRuleFromInt(snapshot.diagonalRule);

    /// [chip]: on a dark rounded box, like the DM's trail distance.
    void drawFeetLabel(Offset at, String text, Color color,
        {bool chip = false}) {
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: color,
            fontSize: compact ? 9 : (chip ? 12 : 13),
            fontWeight: FontWeight.bold,
            shadows:
                chip ? null : const [Shadow(color: Colors.black, blurRadius: 3)],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      if (chip) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(at.dx, at.dy, tp.width + 12, tp.height + 4),
            const Radius.circular(4),
          ),
          Paint()..color = Colors.black.withValues(alpha: 0.7),
        );
        at += const Offset(6, 2);
      }
      tp.paint(canvas, at);
    }

    double geoFeet(double cx1, double cy1, double cx2, double cy2) {
      if (snapshot.grid.cell <= 0) return 0;
      final d = math.sqrt(
          (cx2 - cx1) * (cx2 - cx1) + (cy2 - cy1) * (cy2 - cy1));
      return d / snapshot.grid.cell * snapshot.feetPerCell;
    }

    // 2.6. Background-layer measurements — under tokens.
    {
      final bgMeasureFill = Paint()..style = PaintingStyle.fill;
      final bgMeasureStroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = compact ? 1.2 : 2;

      void drawBgAoe(
          Path path, String? colorHex, Offset labelAt, String label) {
        final color = _hexColor(colorHex ?? '#ff9800');
        drawAoeShape(canvas, path, color, bgMeasureFill, bgMeasureStroke);
        drawFeetLabel(labelAt, label, color);
      }

      for (final m in snapshot.measurements) {
        if (m.layer != 0) continue; // background only
        final p1 = Offset(dx + m.x1 * scale, dy + m.y1 * scale);
        final p2 = Offset(dx + m.x2 * scale, dy + m.y2 * scale);
        switch (m.type) {
          case 'ruler':
            canvas.drawLine(
              p1,
              p2,
              Paint()
                ..color = const Color(0xFFFFD54F)
                ..strokeWidth = compact ? 1.2 : 2.5
                ..strokeCap = StrokeCap.round,
            );
            canvas.drawCircle(p1, compact ? 2 : 4,
                Paint()..color = const Color(0xFFFFD54F));
            canvas.drawCircle(p2, compact ? 2 : 4,
                Paint()..color = const Color(0xFFFFD54F));
            final feet = geoFeet(m.x1, m.y1, m.x2, m.y2);
            final squares =
                snapshot.grid.cell > 0 ? feet / snapshot.feetPerCell : 0.0;
            drawFeetLabel(
                (p1 + p2) / 2 - const Offset(0, 14),
                '${feet.toStringAsFixed(0)} ft (${squares.toStringAsFixed(1)} sq)',
                const Color(0xFFFFD54F));
          case 'circle':
            final r = (p2 - p1).distance;
            canvas.drawCircle(
              p1,
              r,
              Paint()
                ..color = const Color(0xFF50C8FF)
                ..strokeWidth = compact ? 1.2 : 2.5
                ..style = PaintingStyle.stroke,
            );
            canvas.drawCircle(
                p1, compact ? 2 : 4, Paint()..color = const Color(0xFF50C8FF));
            final rFeet = geoFeet(m.x1, m.y1, m.x2, m.y2);
            drawFeetLabel(
                p1 - Offset(0, r + 16), 'r = $rFeet ft', const Color(0xFF50C8FF));
          case 'aoeCone':
            drawBgAoe(aoeConePath(p1, p2), m.colorHex, p2,
                '${geoFeet(m.x1, m.y1, m.x2, m.y2).toStringAsFixed(0)} ft');
          case 'aoeLine':
            drawBgAoe(
                aoeLinePath(p1, p2, snapshot.grid.cell * scale),
                m.colorHex,
                p2,
                '${geoFeet(m.x1, m.y1, m.x2, m.y2).toStringAsFixed(0)} ft');
          case 'aoeCircle':
            final r = (p2 - p1).distance;
            final feet = geoFeet(m.x1, m.y1, m.x2, m.y2);
            drawBgAoe(
                Path()..addOval(Rect.fromCircle(center: p1, radius: r)),
                m.colorHex,
                p1 - Offset(0, r + 16),
                'r = ${feet.toStringAsFixed(0)} ft');
          case 'aoeSquare':
            final feet = geoFeet(m.x1, m.y1, m.x2, m.y2);
            final sw = feet * snapshot.grid.cell / snapshot.feetPerCell * scale;
            drawBgAoe(
                Path()
                  ..addRect(Rect.fromCenter(
                      center: p1,
                      width: sw * math.sqrt2,
                      height: sw * math.sqrt2)),
                m.colorHex,
                p1 - Offset(0, sw * math.sqrt2 / 2 + 16),
                '${(feet * 2).toStringAsFixed(0)} ft');
          case 'aoeSector':
            final rFeet = geoFeet(m.x1, m.y1, m.x2, m.y2);
            if (m.sweepDeg == null) {
              drawBgAoe(aoeSectorPath(p1, p2, 90), m.colorHex, p2,
                  'r = $rFeet ft');
            } else {
              final sweep = m.sweepDeg!;
              drawBgAoe(aoeSectorPath(p1, p2, sweep), m.colorHex, p2,
                  'r = $rFeet ft, ${sweep.round()}°');
            }
        }
      }
    }

    // 2.7. This round's moves — dashed, under the tokens, like the DM's.
    for (final trail in trails) {
      if (trail.points.length < 2) continue;
      final pts = [
        for (final p in trail.points)
          Offset(dx + p.dx * scale, dy + p.dy * scale),
      ];
      final dashed = Path();
      for (final metric in buildStrokePath(pts).computeMetrics()) {
        for (var d = 0.0; d < metric.length; d += 20) {
          dashed.addPath(metric.extractPath(d, d + 12), Offset.zero);
        }
      }
      canvas.drawPath(
        dashed,
        Paint()
          ..color = trail.color
          ..strokeWidth = 4
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round,
      );
      final feet = gridPathFeet(
        trail.points,
        gridSize: snapshot.grid.cell,
        feetPerCell: snapshot.feetPerCell.toDouble(),
        rule: rule,
      );
      final meters = feet * 0.3; // 5e convention: 5 ft = 1.5 m
      final r = snapshot.tokenSize *
          (snapshot.tokenSizeMultipliers[trail.id] ?? 1) *
          scale /
          2;
      drawFeetLabel(
        pts.last + Offset(r + 6, -r),
        '${feet.toStringAsFixed(0)} ft · '
        '${meters.toStringAsFixed(meters % 1 == 0 ? 0 : 1)} m',
        Colors.white,
        chip: true,
      );
    }

    // 3. Tokens — drawn BEFORE fog so the fog actually hides hidden tokens.
    final activeIdx = snapshot.turnIndex;
    for (var i = 0; i < snapshot.tokens.length; i++) {
      final t = snapshot.tokens[i];
      final mult = snapshot.tokenSizeMultipliers[t.id] ?? 1.0;
      final tokenRadius = (snapshot.tokenSize * mult * scale) / 2;
      final cx = dx + t.x * scale;
      final cy = dy + t.y * scale;
      final tokenColor = _hexColor(t.colorHex);
      final isActive = i == activeIdx;

      // Border — DM TokenWidget border kalınlıkları canvas-space (3.2/7.0).
      // Scale ile çarp ki map zoom seviyesi DM ile aynıyken görünen kalınlık
      // da eşleşsin. Border, çekirdek tokenRadius'un dışına eklenir.
      final borderPx = (isActive ? 7.0 : 3.2) * scale;
      canvas.drawCircle(
        Offset(cx, cy),
        tokenRadius + borderPx * 0.5,
        Paint()..color = tokenColor,
      );
      if (t.id == ownTokenId) {
        canvas.drawCircle(
          Offset(cx, cy),
          tokenRadius + borderPx + 4 * scale,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3 * scale
            ..color = _ownTurnColor,
        );
      }

      // Image clipped to circle, or fallback fill
      final img = t.imagePath != null ? tokenImages[t.imagePath!] : null;
      if (img != null) {
        canvas.save();
        canvas.clipPath(
          Path()
            ..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: tokenRadius)),
        );
        // Centered square crop of the source image so non-square portraits
        // don't get squashed when drawn into the circular dst rect.
        final iw = img.width.toDouble();
        final ih = img.height.toDouble();
        final s = iw < ih ? iw : ih;
        final src = Rect.fromLTWH((iw - s) / 2, (ih - s) / 2, s, s);
        final dst = Rect.fromCircle(center: Offset(cx, cy), radius: tokenRadius);
        canvas.drawImageRect(img, src, dst, Paint());
        canvas.restore();
      } else {
        // No-image fallback: DM `_tokenColor()` parity — name-hashed HSL,
        // full opacity (NOT border-color * alpha).
        final hash = t.name.hashCode;
        final hue = (hash.abs() % 360).toDouble();
        final initialsBg = HSLColor.fromAHSL(1.0, hue, 0.6, 0.4).toColor();
        canvas.drawCircle(
          Offset(cx, cy),
          tokenRadius,
          Paint()..color = initialsBg,
        );
        // 2-char initials split-by-space (DM `_buildInitials` parity).
        if (t.name.isNotEmpty) {
          final initials = t.name
              .split(' ')
              .map((w) => w.isNotEmpty ? w[0] : '')
              .take(2)
              .join()
              .toUpperCase();
          final dmSize = tokenRadius * 2;
          final fontSize = (dmSize * 0.35).clamp(8.0, 24.0);
          final tp = TextPainter(
            text: TextSpan(
              text: initials,
              style: TextStyle(
                color: Colors.white,
                fontSize: fontSize,
                fontWeight: FontWeight.bold,
                shadows: const [
                  Shadow(blurRadius: 2, color: Colors.black54),
                ],
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          tp.paint(
            canvas,
            Offset(cx - tp.width / 2, cy - tp.height / 2),
          );
        }
      }

      // Combat HUD — name + HP bar below, condition count above. HP bar is
      // drawn for player-controlled tokens, plus monster/NPC tokens when the
      // DM's "Show all HP" toggle (snapshot.showAllHp) is on — mirroring the
      // `???`-vs-numeric rule in the initiative sidebar. Drawn inside the
      // token loop (before fog) so hidden tokens' HUD is masked too.
      if (!compact) {
        final hudGap = tokenRadius * 0.18 + 2;
        var below = cy + tokenRadius + hudGap;

        if ((t.isPlayer || snapshot.showAllHp) && t.maxHp > 0 && !snapshot.hideTokenHud) {
          final ratio = (t.hp / t.maxHp).clamp(0.0, 1.0);
          final barW = tokenRadius * 1.8;
          final barH = (tokenRadius * 0.18).clamp(2.0, 7.0);
          final barRect =
              Rect.fromCenter(center: Offset(cx, below + barH / 2), width: barW, height: barH);
          final rr = RRect.fromRectAndRadius(barRect, Radius.circular(barH));
          canvas.drawRRect(rr, Paint()..color = Colors.black.withValues(alpha: 0.6));
          final fillW = barW * ratio;
          final fillRect = Rect.fromLTWH(barRect.left, barRect.top, fillW, barH);
          canvas.save();
          canvas.clipRRect(rr);
          canvas.drawRect(
            fillRect,
            Paint()
              ..color = ratio > 0.66
                  ? const Color(0xFF66BB6A)
                  : ratio > 0.33
                      ? const Color(0xFFFFCA28)
                      : const Color(0xFFE53935),
          );
          canvas.restore();
          below += barH + 2;
        }

        // Name label
        if (t.name.isNotEmpty) {
          final fontSize = (tokenRadius * 0.4).clamp(7.0, 18.0);
          final tp = TextPainter(
            text: TextSpan(
              text: t.name,
              style: TextStyle(
                color: Colors.white,
                fontSize: fontSize,
                fontWeight: FontWeight.w700,
                shadows: const [Shadow(blurRadius: 3, color: Colors.black)],
              ),
            ),
            textDirection: TextDirection.ltr,
            maxLines: 1,
            ellipsis: '…',
          )..layout(maxWidth: tokenRadius * 4);
          tp.paint(canvas, Offset(cx - tp.width / 2, below));
        }

        // Condition chip strip — centered above the token, mirroring the DM
        // view (3-letter abbrev + ·duration, max 5, then a +N overflow chip).
        if (t.conditions.isNotEmpty && !snapshot.hideTokenHud) {
          _drawConditionChips(canvas, t, cx, cy, tokenRadius);
        }
      }
    }

    // 4. Fog — drawn after tokens so hidden tokens actually disappear
    // behind the dark mask. The fog image's alpha channel encodes
    // hidden=opaque, revealed=transparent.
    if (fogImage != null) {
      final src = Rect.fromLTWH(
        0,
        0,
        fogImage!.width.toDouble(),
        fogImage!.height.toDouble(),
      );
      // Already feathered (blurFog) and padded by _fogPad; the clip drops
      // the fading ring outside the canvas.
      canvas.save();
      canvas.clipRect(destRect);
      canvas.drawImageRect(
        fogImage!,
        src,
        destRect.inflate(_fogPad * scale),
        Paint()
          ..isAntiAlias = true
          ..filterQuality = FilterQuality.medium
          ..colorFilter = const ColorFilter.mode(
            Color(0xFF000000),
            BlendMode.srcIn,
          ),
      );
      canvas.restore();
    }

    // 5. Object-layer strokes — drawn ABOVE the fog so the DM's drawings
    // remain visible even where players are looking through fog.
    for (final s in snapshot.strokes) {
      if (s.layer == 0) continue; // background already drawn; object+GM only
      _drawStroke(canvas, s, scale, dx, dy, strokeMult);
    }

    // 6. Object-layer measurements + AoE templates — also above fog.
    {
      final aoeFill = Paint()..style = PaintingStyle.fill;
      final aoeStroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = compact ? 1.2 : 2;

      void drawAoe(
          Path path, String? colorHex, Offset labelAt, String label) {
        final color = _hexColor(colorHex ?? '#ff9800');
        drawAoeShape(canvas, path, color, aoeFill, aoeStroke);
        drawFeetLabel(labelAt, label, color);
      }

      for (final m in snapshot.measurements) {
        if (m.layer == 0) continue; // background already drawn; object only
        final p1 = Offset(dx + m.x1 * scale, dy + m.y1 * scale);
        final p2 = Offset(dx + m.x2 * scale, dy + m.y2 * scale);
        switch (m.type) {
          case 'ruler':
            canvas.drawLine(
              p1,
              p2,
              Paint()
                ..color = const Color(0xFFFFD54F)
                ..strokeWidth = compact ? 1.2 : 2,
            );
            final dotR = compact ? 2.5 : 4.0;
            canvas.drawCircle(
                p1, dotR, Paint()..color = const Color(0xFFFFD54F));
            canvas.drawCircle(
                p2, dotR, Paint()..color = const Color(0xFFFFD54F));
            final feet = gridDistanceFeet(
              Offset(m.x1, m.y1),
              Offset(m.x2, m.y2),
              gridSize: snapshot.grid.cell,
              feetPerCell: snapshot.feetPerCell.toDouble(),
              rule: rule,
            ).round();
            final mid = (p1 + p2) / 2;
            drawFeetLabel(
                Offset(mid.dx + 6, mid.dy - 7), '$feet ft', Colors.yellow);
          case 'circle':
            final r = (p2 - p1).distance;
            canvas.drawCircle(
              p1,
              r,
              Paint()
                ..color = const Color(0xFF00BCD4)
                ..strokeWidth = compact ? 1.2 : 2
                ..style = PaintingStyle.stroke,
            );
            canvas.drawCircle(p1, compact ? 2 : 3,
                Paint()..color = const Color(0xFF00BCD4));
            final feet = gridDistanceFeet(
              Offset(m.x1, m.y1),
              Offset(m.x2, m.y2),
              gridSize: snapshot.grid.cell,
              feetPerCell: snapshot.feetPerCell.toDouble(),
              rule: rule,
            ).round();
            drawFeetLabel(Offset(p1.dx + 6, p1.dy - r - 16), '$feet ft',
                const Color(0xFF00BCD4));
          case 'cone':
            drawAoe(aoeConePath(p1, p2), m.colorHex, p2,
                '${geoFeet(m.x1, m.y1, m.x2, m.y2).round()} ft');
          case 'line':
            drawAoe(aoeLinePath(p1, p2, snapshot.grid.cell * scale), m.colorHex,
                p2, '${geoFeet(m.x1, m.y1, m.x2, m.y2).round()} ft');
          case 'aoeCircle':
            final r = (p2 - p1).distance;
            drawAoe(
                Path()..addOval(Rect.fromCircle(center: p1, radius: r)),
                m.colorHex,
                Offset(p1.dx, p1.dy - r - 12),
                'r = ${geoFeet(m.x1, m.y1, m.x2, m.y2).round()} ft');
          case 'square':
            final rect = aoeSquareRect(p1, p2);
            final side = math.max((m.x2 - m.x1).abs(), (m.y2 - m.y1).abs());
            final feet = snapshot.grid.cell > 0
                ? (side / snapshot.grid.cell * snapshot.feetPerCell).round()
                : 0;
            drawAoe(
                Path()..addRect(rect), m.colorHex, rect.topCenter, '$feet ft');
          case 'sector':
            final rFeet = geoFeet(m.x1, m.y1, m.x2, m.y2).round();
            if (m.sweepDeg == null) {
              final color = _hexColor(m.colorHex ?? '#ff9800');
              final r = (p2 - p1).distance;
              aoeStroke
                ..color = color.withValues(alpha: 0.5)
                ..strokeWidth = compact ? 1.0 : 1.5;
              canvas.drawCircle(p1, r, aoeStroke);
              aoeStroke
                ..color = color
                ..strokeWidth = compact ? 1.2 : 2;
              canvas.drawLine(p1, p2, aoeStroke);
              drawFeetLabel(
                  p2 - const Offset(0, 12), 'r = $rFeet ft', color);
            } else {
              final sweep = m.sweepDeg!;
              drawAoe(aoeSectorPath(p1, p2, sweep), m.colorHex, p2,
                  'r = $rFeet ft, ${sweep.round()}°');
            }
        }
      }
    }

    drawShapesLayer(false); // object — over tokens + fog + measurements

    canvas.restore(); // matches the save() + clipRect at the start
  }

  Color _hexColor(String hex) => hexToColor(hex);

  /// A pen stroke as the same smoothed curve the DM draws. The curve is
  /// built once per stroke in canvas space and drawn through the canvas
  /// transform, so token moves and zooms don't rebuild every stroke.
  void _drawStroke(Canvas canvas, StrokeSnapshot s, double scale, double dx,
      double dy, double strokeMult) {
    if (s.points.length < 4) return;
    final path = _strokePaths[s] ??= buildStrokePath([
      for (var i = 0; i + 1 < s.points.length; i += 2)
        Offset(s.points[i], s.points[i + 1]),
    ]);
    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(scale);
    canvas.drawPath(
      path,
      Paint()
        ..color = _hexColor(s.colorHex)
        ..strokeWidth = s.width * strokeMult
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
  }

  /// 3-letter condition abbreviation, matching the DM view's `_ConditionStrip`.
  static String _abbrev(String name) {
    if (name.isEmpty) return '?';
    return name.length <= 3
        ? name.toUpperCase()
        : name.substring(0, 3).toUpperCase();
  }

  /// Draws the condition chips centered just above the token, mirroring the
  /// DM `_ConditionStrip` (abbrev + ·duration, max 5, +N overflow). Single
  /// horizontal row — the canvas has no Wrap, so we measure + center manually.
  void _drawConditionChips(
      Canvas canvas, TokenSnapshot t, double cx, double cy, double tokenRadius) {
    const maxChips = 5;
    final shown = t.conditions.take(maxChips).toList();
    final overflow = t.conditions.length - shown.length;
    final fontSize = (tokenRadius * 0.32).clamp(6.0, 14.0);
    final padH = fontSize * 0.35;
    final padV = fontSize * 0.15;
    final gap = (tokenRadius * 0.08).clamp(1.0, 4.0);

    // Build label TextPainters for each chip first to measure total width.
    final labels = <String>[
      for (final c in shown)
        c.turns != null ? '${_abbrev(c.name)}·${c.turns}' : _abbrev(c.name),
      if (overflow > 0) '+$overflow',
    ];
    final painters = <TextPainter>[];
    for (final label in labels) {
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            fontSize: fontSize,
            height: 1.0,
            fontWeight: FontWeight.w700,
            color: Colors.white, // conditionText
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painters.add(tp);
    }

    final chipH = painters.first.height + padV * 2;
    var totalW = 0.0;
    for (final tp in painters) {
      totalW += tp.width + padH * 2;
    }
    totalW += gap * (painters.length - 1);

    // Baseline: sit just above the token circle.
    final top = cy - tokenRadius - gap - chipH;
    var x = cx - totalW / 2;
    final bgPaint = Paint()..color = const Color(0xFF5C6BC0).withValues(alpha: 0.92);
    final borderPaint = Paint()
      ..color = Colors.black54
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;

    for (final tp in painters) {
      final chipW = tp.width + padH * 2;
      final rect = Rect.fromLTWH(x, top, chipW, chipH);
      final rr = RRect.fromRectAndRadius(rect, Radius.circular(fontSize * 0.5));
      canvas.drawRRect(rr, bgPaint);
      canvas.drawRRect(rr, borderPaint);
      tp.paint(canvas, Offset(x + padH, top + padV));
      x += chipW + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _BattleMapProjectionPainter old) {
    return old.snapshot != snapshot ||
        old.bgImage != bgImage ||
        old.fogImage != fogImage ||
        old.tokenImages.length != tokenImages.length ||
        old.mapImageRevision != mapImageRevision ||
        old.compact != compact ||
        old.ownTokenId != ownTokenId ||
        old.trails != trails;
  }
}

/// Right-side overlay that lists every combatant in initiative order with
/// HP, conditions, and a highlight on whose turn it is. Player-only —
/// the DM has its own combat tracker in the session screen.
///
/// HP visibility rule (per the user spec): only `isPlayer` tokens show
/// numeric HP. Everything else displays "???" so the players don't see
/// the monster sheet.
// ---------------------------------------------------------------------------
// Initiative side panel — subtle D&D feel, parchment text, soft brass accents
// ---------------------------------------------------------------------------
//
// Toned down from the previous "iron + heavy brass" look — the user said it
// was too sharp/angular. Now: soft slate background, a single thin brass
// left rule, no diamond accents, gentle 3px row rounding, and a subtle
// brass underline on the active row instead of a thick rim.

const _ddBgDark = Color(0xFF18140e);      // soft dark slate
const _ddBgRow = Color(0xFF221b12);       // row fill
const _ddBgRowActive = Color(0xFF2c2412); // active row tint (brass-ish)
const _ddBrass = Color(0xFFc8a14a);       // brass accent
const _ddBrassDim = Color(0xFF5a4622);    // dim brass divider
const _ddParchment = Color(0xFFece2c5);   // parchment text
const _ddParchmentDim = Color(0xFF8a7c5a);// dim parchment for secondary
const _ddBlood = Color(0xFFb13838);       // wounded HP
const _ddCrimson = Color(0xFFd14b4b);     // ??? HP (NPCs)
const _ddSage = Color(0xFF77b04a);        // healthy HP

class _InitiativeSidePanel extends StatelessWidget {
  final BattleMapSnapshot snapshot;
  const _InitiativeSidePanel({required this.snapshot});

  @override
  Widget build(BuildContext context) {
    final tokens = snapshot.tokens;
    final activeIdx = snapshot.turnIndex;

    return Container(
      decoration: const BoxDecoration(
        color: _ddBgDark,
        // Single thin brass rule — no rounded corners, no double border.
        border: Border(
          left: BorderSide(color: _ddBrassDim, width: 1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PanelHeader(
            activeName: activeIdx >= 0 && activeIdx < tokens.length
                ? tokens[activeIdx].name
                : null,
          ),
          Expanded(
            child: tokens.isEmpty
                ? const Center(
                    child: Text(
                      'No combatants',
                      style: TextStyle(
                        color: _ddParchmentDim,
                        fontSize: 12,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
                    itemCount: tokens.length,
                    itemBuilder: (context, i) {
                      return _InitiativeRow(
                        key: ValueKey(tokens[i].id),
                        token: tokens[i],
                        isActive: i == activeIdx,
                        showAllHp: snapshot.showAllHp,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _PanelHeader extends StatelessWidget {
  final String? activeName;
  const _PanelHeader({required this.activeName});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: const BoxDecoration(
        // Subtle separator only — no heavy brass underline.
        border: Border(
          bottom: BorderSide(color: _ddBrassDim, width: 1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Initiative',
            style: TextStyle(
              color: _ddBrass,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            activeName ?? '— Awaiting combat —',
            style: const TextStyle(
              color: _ddParchment,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _InitiativeRow extends StatelessWidget {
  final TokenSnapshot token;
  final bool isActive;
  final bool showAllHp;
  const _InitiativeRow({
    super.key,
    required this.token,
    required this.isActive,
    this.showAllHp = false,
  });

  @override
  Widget build(BuildContext context) {
    final showHp = token.isPlayer || showAllHp;
    final hpText = showHp ? '${token.hp} / ${token.maxHp}' : '???';
    final hpRatio = showHp && token.maxHp > 0
        ? (token.hp / token.maxHp).clamp(0.0, 1.0)
        : null;

    final tokenColor = _hexColor(token.colorHex);
    final bg = isActive ? _ddBgRowActive : _ddBgRow;

    return Container(
      margin: const EdgeInsets.only(bottom: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: context.dmRadius(3),
        // Subtle brass underline marks the active row instead of a heavy rim.
        border: isActive
            ? const Border(
                left: BorderSide(color: _ddBrass, width: 2),
              )
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 7, 10, 7),
            child: Row(
              children: [
                // Init badge — soft circle with category color fill.
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: tokenColor.withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                    border: Border.all(color: tokenColor, width: 1.2),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '${token.init}',
                    style: const TextStyle(
                      color: _ddParchment,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    token.name,
                    style: TextStyle(
                      color: isActive ? _ddBrass : _ddParchment,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  hpText,
                  style: TextStyle(
                    color: showHp
                        ? (hpRatio != null && hpRatio < 0.34
                            ? _ddBlood
                            : _ddSage)
                        : _ddCrimson,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          // Slim HP bar — only for player characters.
          if (hpRatio != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 10, 6),
              child: ClipRRect(
                borderRadius: context.dmRadius(2),
                child: SizedBox(
                  height: 3,
                  child: Stack(
                    children: [
                      Container(color: const Color(0xFF1a120a)),
                      FractionallySizedBox(
                        widthFactor: hpRatio,
                        child: Container(
                          color: hpRatio > 0.66
                              ? _ddSage
                              : hpRatio > 0.33
                                  ? _ddBrass
                                  : _ddBlood,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          // Conditions strip — image badges with turn count overlay.
          if (token.conditions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Wrap(
                spacing: 5,
                runSpacing: 5,
                children: [
                  for (final c in token.conditions) _ConditionBadge(condition: c),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static Color _hexColor(String hex) {
    var clean = hex.replaceFirst('#', '');
    if (clean.length == 6) clean = 'FF$clean';
    return Color(int.parse(clean, radix: 16));
  }
}

/// Single condition badge — soft rounded art tile with the turn count in
/// the bottom-right corner. Falls back to text-only when no image is given.
class _ConditionBadge extends StatelessWidget {
  final ConditionSnapshot condition;
  const _ConditionBadge({required this.condition});

  @override
  Widget build(BuildContext context) {
    final hasImage =
        condition.imagePath != null && condition.imagePath!.isNotEmpty;
    return Tooltip(
      message: condition.turns != null
          ? '${condition.name} (${condition.turns} rounds)'
          : condition.name,
      child: ClipRRect(
        borderRadius: context.dmRadius(4),
        child: Container(
          width: 30,
          height: 30,
          color: const Color(0xFF14100a),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (hasImage)
                AssetRefImage(
                  ref: AssetRef(condition.imagePath!),
                  fit: BoxFit.cover,
                  cacheWidth: 80,
                  placeholder: _conditionFallback(),
                  errorWidget: _conditionFallback(),
                )
              else
                _conditionFallback(),
              if (condition.turns != null)
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 3, vertical: 1),
                    decoration: const BoxDecoration(
                      color: _ddBrass,
                      borderRadius:
                          BorderRadius.only(topLeft: Radius.circular(3)),
                    ),
                    child: Text(
                      '${condition.turns}',
                      style: const TextStyle(
                        color: Color(0xFF15110b),
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        height: 1,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _conditionFallback() {
    final initial =
        condition.name.isNotEmpty ? condition.name[0].toUpperCase() : '?';
    return Container(
      color: const Color(0xFF2a1f10),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: const TextStyle(
          color: _ddParchment,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
