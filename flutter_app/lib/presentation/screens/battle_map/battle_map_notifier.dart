import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/providers/character_provider.dart';
import '../../../application/providers/combat_provider.dart';
import '../../../application/providers/entity_provider.dart';
import '../../../application/providers/projection_provider.dart';
import '../../../application/services/asset_ref_resolver.dart';
import '../../../application/services/media_seal.dart';
import '../../../application/services/map_image_upload.dart';
import '../../../application/services/pending_write_buffer.dart';
import '../../../application/services/uvtt_import.dart';
import '../../../domain/entities/entity.dart';
import '../../../domain/entities/projection/battle_map_snapshot.dart';
import '../../../domain/entities/projection/projection_item.dart';
import '../../../domain/entities/session.dart';
import '../../../domain/value_objects/asset_ref.dart';
import '../../../domain/value_objects/creature_size.dart';
import '../../../domain/value_objects/grid_distance.dart';
import '../../../domain/value_objects/grid_geometry.dart';
import '../../../domain/value_objects/map_image.dart';
import '../../../domain/value_objects/map_shape.dart';
import '../../widgets/battle_map/map_compose_dialog.dart';
import '../../utils/stroke_path.dart';
import '../../widgets/pen_color_picker.dart';

// ---------------------------------------------------------------------------
// Tool enum
// ---------------------------------------------------------------------------

enum BattleMapTool {
  navigate,
  ruler,
  circle,
  draw,
  fogAdd,
  fogErase,
  // AoE templates — share the measurement lifecycle (origin→far point).
  aoeCone,
  aoeLine,
  aoeCircle,
  aoeSquare,
  // Sector ("kesik daire") — two-stage: drag radius, then drag angle.
  aoeSector,
  // Drag-eraser for measurements/AoE — delete marks the pointer crosses.
  eraseMark,
  // Vector shape tools (Phase 6) — geometric annotations stored in the
  // encounter's scene blob on background/object/GM layers. rect/line are
  // single-drag; text is tap→dialog.
  rect,
  line,
  text,
  // Drag a square over the map's printed squares to line the grid up.
  gridAlign,
}

/// How the fog brush (reveal or cover) is drawn.
enum FogShape { free, rect, circle }

/// True for the geometric vector-shape tools (Phase 6). These do NOT use the
/// measurement pipeline or the `battleMapToolToTypeString` maps — they own a
/// separate `_shapeDraft` + `shapes` list.
bool isShapeTool(BattleMapTool t) =>
    t == BattleMapTool.rect ||
    t == BattleMapTool.line ||
    t == BattleMapTool.text;

/// True for the AoE template tools (filled shapes that ride the measurement
/// pipeline). Used to branch origin-snap + fill-color stamping.
bool isAoeTool(BattleMapTool t) =>
    t == BattleMapTool.aoeCone ||
    t == BattleMapTool.aoeLine ||
    t == BattleMapTool.aoeCircle ||
    t == BattleMapTool.aoeSquare ||
    t == BattleMapTool.aoeSector;

/// Default sector sweep (degrees) shown after the radius is set, before the
/// DM adjusts the angle in stage 2.
const double kDefaultSectorSweepDeg = 90;

/// Default fill/stroke color (hex) for each AoE shape. Returns null for the
/// plain ruler/circle measurement tools, which keep their hardcoded colors.
String? defaultAoeColorHex(BattleMapTool t) {
  switch (t) {
    case BattleMapTool.aoeCone:
      return '#ff7043'; // deep orange
    case BattleMapTool.aoeLine:
      return '#ffca28'; // amber
    case BattleMapTool.aoeCircle:
      return '#42a5f5'; // blue
    case BattleMapTool.aoeSquare:
      return '#ab47bc'; // purple
    case BattleMapTool.aoeSector:
      return '#26c6da'; // teal
    default:
      return null;
  }
}

/// Total, lossless mapping `BattleMapTool → persisted type string`. Replaces
/// the old binary `circle?'circle':'ruler'` ternary so AoE subtypes survive
/// the JSON / snapshot round-trip instead of degrading to ruler.
String battleMapToolToTypeString(BattleMapTool t) {
  switch (t) {
    case BattleMapTool.circle:
      return 'circle';
    case BattleMapTool.aoeCone:
      return 'cone';
    case BattleMapTool.aoeLine:
      return 'line';
    case BattleMapTool.aoeCircle:
      return 'aoeCircle';
    case BattleMapTool.aoeSquare:
      return 'square';
    case BattleMapTool.aoeSector:
      return 'sector';
    default:
      return 'ruler';
  }
}

/// Inverse of [battleMapToolToTypeString]. Unknown strings → ruler.
BattleMapTool battleMapToolFromTypeString(String? s) {
  switch (s) {
    case 'circle':
      return BattleMapTool.circle;
    case 'cone':
      return BattleMapTool.aoeCone;
    case 'line':
      return BattleMapTool.aoeLine;
    case 'aoeCircle':
      return BattleMapTool.aoeCircle;
    case 'square':
      return BattleMapTool.aoeSquare;
    case 'sector':
      return BattleMapTool.aoeSector;
    default:
      return BattleMapTool.ruler;
  }
}

// ---------------------------------------------------------------------------
// Supporting data classes
// ---------------------------------------------------------------------------

class DrawStroke {
  final Path path;
  final Color color;
  final double width;
  final bool isErase;
  final ShapeLayer layer;

  /// Raw point list captured alongside `path` so the stroke can be serialized
  /// for cross-isolate projection (Path is not JSON-serializable).
  final List<Offset> rawPoints;

  DrawStroke({
    required this.path,
    required this.color,
    required this.width,
    this.rawPoints = const [],
    this.isErase = false,
    this.layer = ShapeLayer.object,
  });
}

class MeasurementMark {
  final BattleMapTool type; // ruler, circle, or an AoE template tool
  final Offset start;
  final Offset end;
  final bool isPersistent;
  final ShapeLayer layer;

  /// Fill/stroke color (hex) for AoE templates. Null for plain ruler/circle
  /// measurements, which paint with their fixed yellow/cyan.
  final String? colorHex;

  /// Sector sweep angle in degrees (aoeSector only). Null while the radius is
  /// still being set in stage 1, or for non-sector marks.
  final double? sweepDeg;

  const MeasurementMark({
    required this.type,
    required this.start,
    required this.end,
    this.isPersistent = false,
    this.layer = ShapeLayer.object,
    this.colorHex,
    this.sweepDeg,
  });
}

// ---------------------------------------------------------------------------
// View transform (lightweight — bypasses Riverpod for 60fps updates)
// ---------------------------------------------------------------------------

class ViewTransform {
  final double scale;
  final Offset panOffset;
  const ViewTransform({this.scale = 1.0, this.panOffset = Offset.zero});
}

// ---------------------------------------------------------------------------
// State
// ---------------------------------------------------------------------------

class BattleMapState {
  // Tool
  final BattleMapTool activeTool;

  // Background
  final ui.Image? backgroundImage;
  final String? mapPath;

  // Fog (pre-rendered bitmap)
  final ui.Image? fogImage;

  // Annotation
  final List<DrawStroke> strokes; // committed strokes (displayed via painter)
  final ui.Image? annotationImage; // flattened on save

  // Fog draft (polygon being drawn, in canvas-space)
  final List<Offset> fogDraftPoints;

  // Measurements
  final MeasurementMark? activeMeasurement;
  final List<MeasurementMark> persistentMeasurements;

  // Vector shapes (Phase 6) — committed geometric annotations. The in-progress
  // draft lives on the notifier (mutable, like the current stroke), not here.
  final List<MapShape> shapes;

  /// Layer that newly drawn shapes are placed on (background / object / GM).
  final ShapeLayer activeLayer;

  // Token positions (combatantId → canvas-space Offset)
  final Map<String, Offset> tokenPositions;

  // Placed pictures, bottom to top, and the one the DM has selected.
  final List<MapImage> images;
  final String? selectedImageId;

  final FogShape fogShape;

  // Grid alignment: the square being dragged / last applied, and how many of
  // the map's printed squares it spans.
  final Rect? alignBox;
  final int alignSquares;

  // Grid & sizing
  final int gridSize;

  /// Exact cell size from alignment; 0 = [gridSize].
  final double gridCell;
  final Offset gridOffset;
  final bool gridVisible;
  final bool gridSnap;
  final bool showAllHp;
  final bool hideTokenHud;
  final bool gridCoordinates;
  final int feetPerCell;
  final int tokenSize;
  final Map<String, double> tokenSizeMultipliers;

  /// 5e diagonal counting rule for distance labels. Index into
  /// `DiagonalRule.values` (0 = euclidean, the default).
  final int diagonalRule;

  // Canvas dimensions (from background image or default)
  final int canvasWidth;
  final int canvasHeight;

  const BattleMapState({
    this.activeTool = BattleMapTool.navigate,
    this.backgroundImage,
    this.mapPath,
    this.fogImage,
    this.strokes = const [],
    this.annotationImage,
    this.fogDraftPoints = const [],
    this.activeMeasurement,
    this.persistentMeasurements = const [],
    this.shapes = const [],
    this.activeLayer = ShapeLayer.object,
    this.tokenPositions = const {},
    this.images = const [],
    this.selectedImageId,
    this.fogShape = FogShape.free,
    this.alignBox,
    this.alignSquares = 1,
    this.gridSize = 50,
    this.gridCell = 0,
    this.gridOffset = Offset.zero,
    this.gridVisible = false,
    this.gridSnap = false,
    this.showAllHp = false,
    this.hideTokenHud = false,
    this.gridCoordinates = false,
    this.feetPerCell = 5,
    this.tokenSize = 50,
    this.tokenSizeMultipliers = const {},
    this.diagonalRule = 0,
    this.canvasWidth = 2048,
    this.canvasHeight = 2048,
  });

  /// Cell size + offset everything on the map measures and snaps with.
  GridGeometry get grid =>
      GridGeometry(gridCell > 0 ? gridCell : gridSize.toDouble(), gridOffset);
  double get cellSize => grid.cell;

  /// Nothing to look at: no map, no marks, no grid. The DM's view then shows
  /// the theme's canvas colour instead of the dark stand-in map.
  bool get isBare =>
      activeTool == BattleMapTool.navigate &&
      mapPath == null &&
      backgroundImage == null &&
      fogImage == null &&
      annotationImage == null &&
      images.isEmpty &&
      strokes.isEmpty &&
      shapes.isEmpty &&
      !gridVisible;

  MapImage? get selectedImage =>
      images.where((i) => i.id == selectedImageId).firstOrNull;

  BattleMapState copyWith({
    BattleMapTool? activeTool,
    ui.Image? backgroundImage,
    String? mapPath,
    ui.Image? fogImage,
    List<DrawStroke>? strokes,
    ui.Image? annotationImage,
    List<Offset>? fogDraftPoints,
    MeasurementMark? activeMeasurement,
    List<MeasurementMark>? persistentMeasurements,
    List<MapShape>? shapes,
    ShapeLayer? activeLayer,
    Map<String, Offset>? tokenPositions,
    int? gridSize,
    double? gridCell,
    Offset? gridOffset,
    List<MapImage>? images,
    String? selectedImageId,
    FogShape? fogShape,
    Rect? alignBox,
    int? alignSquares,
    bool clearSelectedImage = false,
    bool clearAlignBox = false,
    bool? gridVisible,
    bool? gridSnap,
    bool? showAllHp,
    bool? hideTokenHud,
    bool? gridCoordinates,
    int? feetPerCell,
    int? tokenSize,
    Map<String, double>? tokenSizeMultipliers,
    int? diagonalRule,
    int? canvasWidth,
    int? canvasHeight,
    // Sentinel for nullable clears
    bool clearFogImage = false,
    bool clearAnnotationImage = false,
    bool clearActiveMeasurement = false,
    bool clearMapPath = false,
    bool clearBackgroundImage = false,
  }) {
    return BattleMapState(
      activeTool: activeTool ?? this.activeTool,
      backgroundImage: clearBackgroundImage ? null : (backgroundImage ?? this.backgroundImage),
      mapPath: clearMapPath ? null : (mapPath ?? this.mapPath),
      fogImage: clearFogImage ? null : (fogImage ?? this.fogImage),
      strokes: strokes ?? this.strokes,
      annotationImage: clearAnnotationImage ? null : (annotationImage ?? this.annotationImage),
      fogDraftPoints: fogDraftPoints ?? this.fogDraftPoints,
      activeMeasurement: clearActiveMeasurement ? null : (activeMeasurement ?? this.activeMeasurement),
      persistentMeasurements: persistentMeasurements ?? this.persistentMeasurements,
      shapes: shapes ?? this.shapes,
      activeLayer: activeLayer ?? this.activeLayer,
      tokenPositions: tokenPositions ?? this.tokenPositions,
      gridSize: gridSize ?? this.gridSize,
      gridCell: gridCell ?? this.gridCell,
      gridOffset: gridOffset ?? this.gridOffset,
      images: images ?? this.images,
      selectedImageId:
          clearSelectedImage ? null : (selectedImageId ?? this.selectedImageId),
      fogShape: fogShape ?? this.fogShape,
      alignBox: clearAlignBox ? null : (alignBox ?? this.alignBox),
      alignSquares: alignSquares ?? this.alignSquares,
      gridVisible: gridVisible ?? this.gridVisible,
      gridSnap: gridSnap ?? this.gridSnap,
      showAllHp: showAllHp ?? this.showAllHp,
      hideTokenHud: hideTokenHud ?? this.hideTokenHud,
      gridCoordinates: gridCoordinates ?? this.gridCoordinates,
      feetPerCell: feetPerCell ?? this.feetPerCell,
      tokenSize: tokenSize ?? this.tokenSize,
      tokenSizeMultipliers: tokenSizeMultipliers ?? this.tokenSizeMultipliers,
      diagonalRule: diagonalRule ?? this.diagonalRule,
      canvasWidth: canvasWidth ?? this.canvasWidth,
      canvasHeight: canvasHeight ?? this.canvasHeight,
    );
  }
}

// ---------------------------------------------------------------------------
// Notifier
// ---------------------------------------------------------------------------

class BattleMapNotifier extends StateNotifier<BattleMapState> {
  final String encounterId;
  final Ref _ref;

  /// Per-encounter cache of the last `ViewTransform` (scale + pan), so that
  /// switching tabs / closing the battle map and reopening it lands on the
  /// same view instead of resetting to the top-left identity transform.
  /// The notifier itself is `autoDispose.family`, so this static map is the
  /// only thing that survives across recreations.
  static final Map<String, ViewTransform> _viewMemory = {};

  // Lightweight view transform — updated at 60fps without Riverpod overhead.
  // CustomPainter and tokens listen to this directly via repaint / ValueListenableBuilder.
  final ValueNotifier<ViewTransform> viewTransform =
      ValueNotifier<ViewTransform>(const ViewTransform());

  // Lightweight repaint signal for in-progress annotation strokes.
  final ValueNotifier<int> strokeTick = ValueNotifier<int>(0);

  /// Color for new pen strokes, AoE templates and rect/line/text shapes.
  final ValueNotifier<Color> drawColor = ValueNotifier<Color>(kPenColors.first);

  /// Colour of the next free map.
  final ValueNotifier<Color> freeMapColor =
      ValueNotifier<Color>(const Color(0xFF8D6E63));

  /// Movement trails by token, least recently moved first (not persisted;
  /// broadcast to the players as `BattleMapSnapshot.trails`). Moving a token
  /// again continues its trail; the screen clears them all on a new round.
  final ValueNotifier<Map<String, TokenMove>> tokenMoves =
      ValueNotifier<Map<String, TokenMove>>(const {});

  /// The most recently moved token's trail — what the undo button takes back.
  TokenMove? get lastMove => tokenMoves.value.values.lastOrNull;

  /// Drops every trail — the clear-trails button, Clear All, a new round.
  void clearTokenMoves() => tokenMoves.value = const {};

  /// Stores [m] as the most recent trail; null drops [id]'s trail.
  void _setMove(String id, TokenMove? m) {
    tokenMoves.value = {
      for (final e in tokenMoves.value.entries)
        if (e.key != id) e.key: e.value,
      id: ?m,
    };
  }

  /// Trail radius and colour by combatant id — set by the screen, which knows
  /// the entities. Lets a move that arrives from elsewhere (a player moving
  /// their own token on their turn) leave a trail too.
  ({double radius, Color color})? Function(String id)? trailStyle;

  // Lightweight repaint signal for in-progress / committed vector shapes
  // (Phase 6). Both painters listen so a draft updates without a Riverpod
  // rebuild, exactly like `strokeTick`.
  final ValueNotifier<int> shapeTick = ValueNotifier<int>(0);

  // In-progress vector shape (rect/line drag, or a growing polygon) — mutable,
  // NOT in state. Painted live from the notifier; committed into `state.shapes`.
  MapShape? _shapeDraft;
  MapShape? get currentShapeDraft => _shapeDraft;
  static int _shapeIdSeq = 0;
  String _newShapeId() =>
      's${DateTime.now().microsecondsSinceEpoch}_${_shapeIdSeq++}';

  // In-progress annotation stroke — mutable, NOT in state
  Path? _currentPath;
  // Pen: low-pass filtered samples (see [_penFollow]); erase: raw samples.
  final List<Offset> _currentRawPoints = [];
  // Raw pen position — the drawn line still ends exactly under the nib while
  // the filtered points trail slightly behind.
  Offset? _strokeTail;
  Color _currentColor = Colors.red;
  double _currentWidth = 4.0;
  bool _currentIsErase = false;
  ShapeLayer _currentLayer = ShapeLayer.object;
  // Set by eraseMarksAt on every pan sample that deletes a mark/stroke; flushed
  // once (sync + autosave) at pan-end in commitEraseStroke instead of per sample.
  bool _eraseDirty = false;

  // Scale gesture tracking
  double _scaleBase = 1.0;
  Offset _focalBase = Offset.zero;
  Offset _panBase = Offset.zero;

  // Viewport size (updated from LayoutBuilder — not part of state)
  Size _viewportSize = Size.zero;

  // Projection viewport sync — leading-edge throttle so high-frequency
  // pan/zoom updates land on the player window at ~30Hz max.
  Timer? _projectionSyncThrottle;

  // Projection drawings sync — leading-edge throttle for stroke/measurement
  // /token-size/grid/fog updates. Slower than viewport (80ms) since they're
  // not driven by 60fps gestures.
  Timer? _projectionDrawingsThrottle;

  // Projection trail sync — leading-edge throttle; a player's move arrives
  // ~8×/s and each one extends the trail.
  Timer? _projectionTrailThrottle;

  // Cached fog→base64 encoding so we don't re-encode the PNG on every
  // throttled push when the underlying image hasn't changed.
  ui.Image? _lastFogImage;
  String? _lastFogB64;
  // True when the fog has changed since the last drawings push reached
  // the player. Until this flips, the patch payload won't include
  // `fogDataBase64` at all — saving 100s of KB of JSON serialization on
  // every stroke / measurement edit.
  bool _fogDirtyForProjection = false;

  /// True between a sector's stage-1 (radius) commit and its stage-2 (angle)
  /// commit, so the lifecycle methods adjust the sweep instead of the radius.
  bool _awaitingSectorAngle = false;

  // -------------------------------------------------------------------------
  // Undo history
  // -------------------------------------------------------------------------

  static const int _historyLimit = 40;
  final List<_HistoryEntry> _history = [];

  /// Entries the Undo button can still take back — repaints the button.
  final ValueNotifier<int> undoCount = ValueNotifier<int>(0);

  /// Remember the drawings / fog / pictures as they are *now*, before a change.
  /// Lists in the state are never mutated in place, so holding them is free.
  /// A bitmap is kept as PNG bytes: a fog bitmap is megabytes raw.
  void _record({bool fog = false, bool annotation = false}) {
    _push(_HistoryEntry(
      strokes: state.strokes,
      measurements: state.persistentMeasurements,
      shapes: state.shapes,
      images: state.images,
      fog: fog ? _Bitmap(_pngOf(state.fogImage)) : null,
      annotation: annotation ? _Bitmap(_pngOf(state.annotationImage)) : null,
    ));
  }

  void _push(_HistoryEntry e) {
    _history.add(e);
    if (_history.length > _historyLimit) _history.removeAt(0);
    undoCount.value = _history.length;
  }

  void _clearHistory() {
    _history.clear();
    undoCount.value = 0;
  }

  /// `toByteData` copies the pixels when it is called, so the caller may replace
  /// or dispose [img] right after.
  static Future<Uint8List?> _pngOf(ui.Image? img) async {
    if (img == null) return null;
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  }

  static Future<ui.Image?> _imageOf(Uint8List? bytes) async {
    if (bytes == null) return null;
    final completer = Completer<ui.Image>();
    ui.decodeImageFromList(bytes, completer.complete);
    return completer.future;
  }

  /// The state, for gesture code that must not rebuild on it.
  BattleMapState get current => state;

  bool get canUndo => _history.isNotEmpty || lastMove != null;

  bool _undoing = false;

  /// Takes back the last change: a token move, a fog / drawing / mark / shape /
  /// picture edit, or a clear.
  Future<void> undo() async {
    if (_undoing) return;
    _undoing = true;
    try {
      while (_history.isNotEmpty) {
        final e = _history.removeLast();
        undoCount.value = _history.length;
        final tokenId = e.tokenId;
        if (tokenId != null) {
          // A trail the round change (or "clear trails") dropped is gone —
          // step over it.
          if (!tokenMoves.value.containsKey(tokenId)) continue;
          undoTokenMove(tokenId);
          return;
        }
        await _restore(e);
        return;
      }
      undoTokenMove();
    } finally {
      _undoing = false;
    }
  }

  Future<void> _restore(_HistoryEntry e) async {
    final fog = e.fog == null ? null : await _imageOf(await e.fog!.png);
    final annot =
        e.annotation == null ? null : await _imageOf(await e.annotation!.png);
    if (!mounted) return;
    _shapeDraft = null;
    _awaitingSectorAngle = false;
    state = state.copyWith(
      strokes: e.strokes,
      persistentMeasurements: e.measurements,
      shapes: e.shapes,
      images: e.images,
      clearSelectedImage:
          !(e.images ?? const []).any((i) => i.id == state.selectedImageId),
      fogImage: fog,
      clearFogImage: e.fog != null && fog == null,
      annotationImage: annot,
      clearAnnotationImage: e.annotation != null && annot == null,
      clearActiveMeasurement: true,
    );
    shapeTick.value++;
    if (e.fog != null) _fogDirtyForProjection = true;
    _persistImages();
    unawaited(_loadPlacedImages());
    _scheduleDrawingsSync();
    _debouncedAutoSave();
  }

  BattleMapNotifier(this.encounterId, this._ref)
      : super(const BattleMapState()) {
    // Restore the cached view (scale + pan) for this encounter, if any —
    // so reopening the battle map tab lands on the last position the DM
    // was looking at instead of resetting to the top-left.
    final remembered = _viewMemory[encounterId];
    if (remembered != null) {
      viewTransform.value = remembered;
    }
    viewTransform.addListener(_scheduleProjectionSync);
    viewTransform.addListener(_persistView);
    tokenMoves.addListener(_scheduleTrailSync);
    // Harita açıkken yansıtılınca mevcut çizimler de gitsin: ilk snapshot
    // (`BattleMapSnapshotBuilder`) yalnız vektör şekilleri taşıyor; kalem,
    // ölçü ve sis ancak bir sonraki düzenlemede ya da harita yeniden
    // yüklenince gidiyordu.
    _ref.listen<String?>(
      projectionControllerProvider.select((s) => s.items
          .whereType<BattleMapProjection>()
          .where((p) => p.encounterId == encounterId)
          .firstOrNull
          ?.id),
      (prev, next) {
        if (next == null || next == prev) return;
        _fogDirtyForProjection = true;
        _scheduleDrawingsSync();
      },
    );
  }

  void _persistView() {
    _viewMemory[encounterId] = viewTransform.value;
  }

  @override
  void dispose() {
    // Final view snapshot before the notifier goes away — guarantees the
    // memory is always up to date even if the last update was during a
    // gesture that hadn't finished firing listeners.
    _viewMemory[encounterId] = viewTransform.value;
    _projectionSyncThrottle?.cancel();
    _projectionDrawingsThrottle?.cancel();
    _projectionTrailThrottle?.cancel();
    tokenMoves.removeListener(_scheduleTrailSync);
    viewTransform.removeListener(_scheduleProjectionSync);
    viewTransform.removeListener(_persistView);
    viewTransform.dispose();
    strokeTick.dispose();
    shapeTick.dispose();
    drawColor.dispose();
    freeMapColor.dispose();
    tokenMoves.dispose();
    undoCount.dispose();
    imageTick.dispose();
    super.dispose();
  }

  // -------------------------------------------------------------------------
  // Projection viewport sync
  // -------------------------------------------------------------------------

  /// Called whenever `viewTransform` changes. Throttles the actual push to
  /// ~30Hz to avoid spamming IPC during a pinch-zoom gesture.
  void _scheduleProjectionSync() {
    if (_projectionSyncThrottle != null) return;
    _projectionSyncThrottle = Timer(const Duration(milliseconds: 33), () {
      _projectionSyncThrottle = null;
      _pushViewportToProjection();
    });
  }

  /// Computes the visible canvas rect in **normalized** coordinates and
  /// pushes it to any unlocked `BattleMapProjection` for this encounter.
  ///
  /// Clips the rect to actual canvas bounds before normalizing — DM's
  /// letterbox padding is NOT content the player should see. When the DM
  /// is fit-to-screen (or wider) the rect collapses to "full canvas" via
  /// a null override, so the player paints fit-to-its-own-viewport for an
  /// edge-to-edge full-screen result.
  void _pushViewportToProjection() {
    final vp = _viewportSize;
    if (vp == Size.zero) return;
    final canvasW = state.canvasWidth.toDouble();
    final canvasH = state.canvasHeight.toDouble();
    if (canvasW <= 0 || canvasH <= 0) return;
    final vt = viewTransform.value;
    if (vt.scale <= 0) return;

    // Find the matching projection — bail if none or locked.
    final pState = _ref.read(projectionControllerProvider);
    final proj = pState.items
        .whereType<BattleMapProjection>()
        .where((p) => p.encounterId == encounterId && !p.viewportLocked)
        .firstOrNull;
    if (proj == null) return;

    // visibleRect (canvas-space) = (-pan/scale, vp/scale)
    final left = -vt.panOffset.dx / vt.scale;
    final top = -vt.panOffset.dy / vt.scale;
    final right = left + vp.width / vt.scale;
    final bottom = top + vp.height / vt.scale;

    // Clip to actual canvas bounds.
    final clipL = left.clamp(0.0, canvasW);
    final clipT = top.clamp(0.0, canvasH);
    final clipR = right.clamp(0.0, canvasW);
    final clipB = bottom.clamp(0.0, canvasH);
    final clipW = clipR - clipL;
    final clipH = clipB - clipT;
    if (clipW <= 0 || clipH <= 0) return;

    // If the DM is essentially viewing the entire canvas, push null so the
    // player just fits-to-its-own-viewport (no aspect-ratio letterbox issues).
    final isFullView = clipL <= 1 &&
        clipT <= 1 &&
        clipR >= canvasW - 1 &&
        clipB >= canvasH - 1;

    final norm = isFullView
        ? null
        : NormalizedRect(
            left: clipL / canvasW,
            top: clipT / canvasH,
            width: clipW / canvasW,
            height: clipH / canvasH,
          );

    _ref
        .read(projectionControllerProvider.notifier)
        .updateBattleMapViewport(proj.id, norm);
  }

  // -------------------------------------------------------------------------
  // Projection drawings sync (strokes, measurements, fog, token size, grid)
  // -------------------------------------------------------------------------

  /// Schedule a leading-edge throttled push of all "static" battle map state
  /// (everything except viewport + tokens, which have their own paths).
  void _scheduleDrawingsSync() {
    if (_projectionDrawingsThrottle != null) return;
    _projectionDrawingsThrottle = Timer(const Duration(milliseconds: 80), () {
      _projectionDrawingsThrottle = null;
      _pushDrawingsToProjection();
    });
  }

  Future<void> _pushDrawingsToProjection() async {
    final pState = _ref.read(projectionControllerProvider);
    final proj = pState.items
        .whereType<BattleMapProjection>()
        .where((p) => p.encounterId == encounterId)
        .firstOrNull;
    if (proj == null) return;

    // Re-encode + ship fog only when it's actually dirty since the last
    // push. The fog PNG is by far the heaviest field in the patch — most
    // pushes (drawing a stroke, moving a ruler) don't touch it, so we
    // skip it entirely most of the time.
    final fog = state.fogImage;
    String? fogB64;
    var includeFog = false;
    if (_fogDirtyForProjection) {
      _fogDirtyForProjection = false;
      includeFog = true;
      if (fog == null) {
        fogB64 = null;
        _lastFogImage = null;
        _lastFogB64 = null;
      } else if (identical(fog, _lastFogImage)) {
        fogB64 = _lastFogB64;
      } else {
        fogB64 = await _toBase64(state.fogImage?.clone());
        _lastFogImage = fog;
        _lastFogB64 = fogB64;
      }
    }

    // Map DrawStrokes to JSON-clean snapshots — skip erase strokes (DM-only)
    // and GM-layer strokes (must never reach a player).
    final strokeSnaps = <StrokeSnapshot>[];
    for (final s in state.strokes) {
      if (s.isErase) continue;
      if (s.rawPoints.length < 2) continue;
      if (s.layer == ShapeLayer.gm) continue;
      final flat = <double>[];
      for (final p in s.rawPoints) {
        flat
          ..add(p.dx)
          ..add(p.dy);
      }
      strokeSnaps.add(StrokeSnapshot(
        points: flat,
        colorHex: _colorToHex(s.color),
        width: s.width,
        layer: s.layer.index,
      ));
    }

    // Measurements — skip GM-layer (must never reach a player).
    final measurementSnaps = [
      for (final m in state.persistentMeasurements)
        if (m.layer != ShapeLayer.gm)
          MeasurementSnapshot(
            type: battleMapToolToTypeString(m.type),
            x1: m.start.dx,
            y1: m.start.dy,
            x2: m.end.dx,
            y2: m.end.dy,
            colorHex: m.colorHex,
            layer: m.layer.index,
            sweepDeg: m.sweepDeg,
          ),
    ];

    // Vector shapes — filter the GM layer out send-side (it must NEVER reach a
    // player), mirroring the erase-stroke skip above.
    final shapeSnaps = <ShapeSnapshot>[];
    for (final s in state.shapes) {
      if (s.layer == ShapeLayer.gm) continue;
      shapeSnaps.add(_toShapeSnapshot(s));
    }

    // Compute full token-size multipliers (auto creature-size + manual
    // overrides), mirroring BattleMapSnapshotBuilder.build() exactly.
    // state.tokenSizeMultipliers only holds manual resizes; without this
    // recomputation, all tokens appear the same size on the player view
    // after the DM reopens the battle map screen.
    final encounter = _ref
        .read(combatProvider)
        .encounters
        .where((e) => e.id == encounterId)
        .firstOrNull;
    final entityMap = _ref.read(entityProvider);
    final charEntityMap = <String, Entity>{
      for (final ch in _ref.read(combatCharactersProvider))
        ch.entity.id: ch.entity,
    };
    final fullMultipliers = <String, double>{};
    if (encounter != null) {
      for (final c in encounter.combatants) {
        // A hidden token is DM-only: not even its id / size goes out.
        if (encounter.hiddenTokenIds.contains(c.id)) continue;
        final manualMult = encounter.tokenSizeMultipliers[c.id];
        final entity = c.entityId != null
            ? (entityMap[c.entityId!] ?? charEntityMap[c.entityId!])
            : null;
        final cells = tokenCellSpan(entity, entityMap);
        fullMultipliers[c.id] = manualMult ??
            state.grid.autoTokenMultiplier(cells, state.tokenSize);
      }
    }

    _ref.read(projectionControllerProvider.notifier).updateBattleMapDrawings(
          itemId: proj.id,
          strokes: strokeSnaps,
          measurements: measurementSnaps,
          shapes: shapeSnaps,
          tokenSize: state.tokenSize,
          tokenSizeMultipliers: fullMultipliers,
          gridVisible: state.gridVisible,
          gridSize: state.gridSize,
          gridCell: state.gridCell,
          gridOffsetX: state.gridOffset.dx,
          gridOffsetY: state.gridOffset.dy,
          images: [
            for (final i in state.images)
              if (!i.hidden) i,
          ],
          feetPerCell: state.feetPerCell,
          diagonalRule: state.diagonalRule,
          showAllHp: state.showAllHp,
          hideTokenHud: state.hideTokenHud,
          gridCoordinates: state.gridCoordinates,
          fogDataBase64: fogB64,
          includeFog: includeFog,
        );
  }

  void _scheduleTrailSync() {
    if (_projectionTrailThrottle != null) return;
    _projectionTrailThrottle = Timer(const Duration(milliseconds: 50), () {
      _projectionTrailThrottle = null;
      _pushTrailToProjection();
    });
  }

  /// The owner's latest applied move, sent with the next trail push — after
  /// the position patch it acknowledges, never before.
  MoveAck? _pendingAck;

  /// Sends the trails to the players. Nothing changes while a drag is in
  /// progress — the players' token only moves when it is dropped, so its
  /// trail goes with it (an ack still goes out).
  void _pushTrailToProjection() {
    if (!mounted) return;
    final moves = tokenMoves.value.values;
    final ack = _pendingAck;
    _pendingAck = null;
    final dragging = moves.any((m) => m.dragging);
    if (dragging && ack == null) return;
    final proj = _ref
        .read(projectionControllerProvider)
        .items
        .whereType<BattleMapProjection>()
        .where((p) => p.encounterId == encounterId)
        .firstOrNull;
    if (proj == null) return;
    _ref.read(projectionControllerProvider.notifier).updateBattleMapTrails(
          proj.id,
          dragging
              ? null
              : [
                  for (final m in moves)
                    trailSnapshotOf(m, gridSize: state.cellSize),
                ],
          ack: ack,
        );
  }

  static String _colorToHex(Color c) {
    final r = (c.r * 255).round() & 0xff;
    final g = (c.g * 255).round() & 0xff;
    final b = (c.b * 255).round() & 0xff;
    return '#${r.toRadixString(16).padLeft(2, '0')}'
        '${g.toRadixString(16).padLeft(2, '0')}'
        '${b.toRadixString(16).padLeft(2, '0')}';
  }

  static Color _colorFromHex(String hex) {
    var clean = hex.replaceFirst('#', '');
    if (clean.length == 6) clean = 'FF$clean';
    return Color(int.parse(clean, radix: 16));
  }

  // -------------------------------------------------------------------------
  // Init
  // -------------------------------------------------------------------------

  /// Last applied cloud-side encounter fingerprint. Compared in
  /// [syncFromEncounter] to decide whether incoming activeEncounter update is
  /// a fresh cloud snapshot worth re-hydrating from. Local saves bump it via
  /// [_stampFingerprint] so the notifier's own writes don't trigger a
  /// re-init loop.
  String? _appliedFingerprint;

  static String _fingerprintOf(Encounter e) {
    return jsonEncode({
      'm': e.mapPath ?? '',
      'ts': e.tokenSize,
      'tm': e.tokenSizeMultipliers,
      'f': e.fogData?.length ?? 0,
      'a': e.annotationData?.length ?? 0,
      'ms': e.measurementsData ?? '',
      'st': e.strokesData ?? '',
      'sv': e.sceneVectorJson,
      'im': e.mapImages,
      'ga': '${e.gridCell}/${e.gridOffsetX}/${e.gridOffsetY}',
      'g': '${e.gridSize}/${e.gridVisible}/${e.gridSnap}/${e.feetPerCell}/${e.diagonalRule}',
      'hp': e.showAllHp,
      'hud': e.hideTokenHud,
      'coords': e.gridCoordinates,
    });
  }

  void _stampFingerprint(Encounter e) {
    _appliedFingerprint = _fingerprintOf(e);
    _appliedTp = e.tokenPositions;
  }

  /// Token positions of the last applied encounter. Positions are kept out of
  /// the fingerprint: a player moving their own token sends ~8 updates/s, and
  /// re-running [init] for each would re-decode every image. Only the tokens
  /// that actually moved are applied, so a token the DM is dragging right now
  /// is left alone.
  Map<String, dynamic> _appliedTp = const {};

  void _applyTokenDelta(Map<String, dynamic> tp) {
    final moved = <String, Offset>{};
    for (final e in tp.entries) {
      final v = e.value;
      if (v is! Map) continue;
      final old = _appliedTp[e.key];
      if (old is Map && old['x'] == v['x'] && old['y'] == v['y']) continue;
      moved[e.key] = Offset(
        (v['x'] as num?)?.toDouble() ?? 0,
        (v['y'] as num?)?.toDouble() ?? 0,
      );
    }
    _appliedTp = tp;
    if (moved.isEmpty || !mounted) return;
    // Our own persisted drags echo back here already in place; only a token
    // that lands somewhere new was moved by someone else.
    for (final e in moved.entries) {
      final was = state.tokenPositions[e.key];
      if (was != null && was != e.value) _extendTrail(e.key, was, e.value);
    }
    state = state.copyWith(tokenPositions: {...state.tokenPositions, ...moved});
  }

  /// Re-hydrate notifier from a fresh [encounter] snapshot (CDC catch-up,
  /// cross-device open). Idempotent — bails when the fingerprint matches the
  /// last applied snapshot, or when a local battlemap write is still pending
  /// (about to overwrite cloud anyway).
  Future<void> syncFromEncounter(Encounter encounter) async {
    if (encounter.id != encounterId || _writingSelf) return;
    final fp = _fingerprintOf(encounter);
    if (fp == _appliedFingerprint) {
      _applyTokenDelta(encounter.tokenPositions);
      return;
    }
    if (_ref
        .read(pendingWriteBufferProvider)
        .isPending('battlemap:$encounterId:save')) {
      return;
    }
    await init(encounter);
  }

  Future<void> init(Encounter encounter) async {
    // Grid settings
    var s = state.copyWith(
      gridSize: encounter.gridSize,
      gridCell: encounter.gridCell,
      gridOffset: Offset(encounter.gridOffsetX, encounter.gridOffsetY),
      images: MapImage.parseList(encounter.mapImages),
      gridVisible: encounter.gridVisible,
      gridSnap: encounter.gridSnap,
      showAllHp: encounter.showAllHp,
      hideTokenHud: encounter.hideTokenHud,
      gridCoordinates: encounter.gridCoordinates,
      feetPerCell: encounter.feetPerCell,
      tokenSize: encounter.tokenSize,
      tokenSizeMultipliers: Map<String, double>.from(encounter.tokenSizeMultipliers),
      diagonalRule: encounter.diagonalRule,
      mapPath: encounter.mapPath,
    );

    // Token positions
    final positions = <String, Offset>{};
    for (final entry in encounter.tokenPositions.entries) {
      final v = entry.value;
      if (v is Map) {
        positions[entry.key] = Offset(
          (v['x'] as num?)?.toDouble() ?? 0,
          (v['y'] as num?)?.toDouble() ?? 0,
        );
      }
    }

    // Persistent measurements (circles + rulers). Vector JSON — not flattened
    // into annotationData PNG so individual marks remain deletable.
    final measurements = <MeasurementMark>[];
    final rawMeasurements = encounter.measurementsData;
    if (rawMeasurements != null && rawMeasurements.isNotEmpty) {
      try {
        final list = jsonDecode(rawMeasurements);
        if (list is List) {
          for (final m in list) {
            if (m is! Map) continue;
            measurements.add(MeasurementMark(
              type: battleMapToolFromTypeString(m['type'] as String?),
              start: Offset(
                (m['x1'] as num?)?.toDouble() ?? 0,
                (m['y1'] as num?)?.toDouble() ?? 0,
              ),
              end: Offset(
                (m['x2'] as num?)?.toDouble() ?? 0,
                (m['y2'] as num?)?.toDouble() ?? 0,
              ),
              isPersistent: true,
              layer: shapeLayerFromInt((m['l'] as num?)?.toInt() ?? 1),
              colorHex: m['c'] as String?,
              sweepDeg: (m['s'] as num?)?.toDouble(),
            ));
          }
        }
      } catch (_) {}
    }
    // Pen strokes — vector JSON (array of StrokeSnapshot). Reload as individual
    // DrawStrokes so each stays deletable; NOT baked into annotationData.
    final strokes = <DrawStroke>[];
    final rawStrokes = encounter.strokesData;
    if (rawStrokes != null && rawStrokes.isNotEmpty) {
      try {
        final list = jsonDecode(rawStrokes);
        if (list is List) {
          for (final e in list) {
            if (e is! Map) continue;
            final snap = StrokeSnapshot.fromJson(e.cast<String, dynamic>());
            if (snap.points.length < 4) continue;
            final pts = <Offset>[];
            for (var i = 0; i + 1 < snap.points.length; i += 2) {
              pts.add(Offset(snap.points[i], snap.points[i + 1]));
            }
            strokes.add(DrawStroke(
              path: buildStrokePath(pts),
              color: _colorFromHex(snap.colorHex),
              width: snap.width,
              rawPoints: pts,
              layer: shapeLayerFromInt(snap.layer),
            ));
          }
        }
      } catch (_) {}
    }
    // Vector shapes (Phase 6) — parsed from the versioned scene blob.
    final shapes = _parseSceneShapes(encounter.sceneVectorJson);
    // Assign default positions for combatants without saved positions
    var col = 0;
    var row = 0;
    for (final c in encounter.combatants) {
      if (!positions.containsKey(c.id)) {
        final gs = s.cellSize;
        positions[c.id] =
            s.gridOffset + Offset((col + 1.5) * gs, (row + 1.5) * gs);
        col++;
        if (col > 4) { col = 0; row++; }
      }
    }
    s = s.copyWith(
      tokenPositions: positions,
      persistentMeasurements: measurements,
      strokes: strokes,
      shapes: shapes,
    );

    if (!mounted) return;
    // Another source replaced the encounter: the old history no longer fits.
    _clearHistory();
    state = s.copyWith(
      clearSelectedImage:
          !s.images.any((i) => i.id == s.selectedImageId),
    );
    unawaited(_loadPlacedImages());

    // Load assets asynchronously
    final bgFuture = encounter.mapPath != null ? _loadImageFromFile(encounter.mapPath!) : Future<ui.Image?>.value(null);
    final fogFuture = _base64ToImage(encounter.fogData);
    final annotFuture = _base64ToImage(encounter.annotationData);

    final results = await Future.wait([bgFuture, fogFuture, annotFuture]);
    final bg = results[0];
    final fog = results[1];
    final annot = results[2];

    if (!mounted) return;

    state = state.copyWith(
      backgroundImage: bg,
      fogImage: fog,
      annotationImage: annot,
      canvasWidth: bg?.width ?? 2048,
      canvasHeight: bg?.height ?? 2048,
    );
    _stampFingerprint(encounter);
    if (bg == null && encounter.mapPath != null) {
      unawaited(_retryBackground(encounter.mapPath!));
    }

    // Push rehydrated drawings (strokes/measurements/fog) to any live
    // projection so a reopen mirrors them to players even without a fresh edit.
    _fogDirtyForProjection = true;
    _scheduleDrawingsSync();

    // First time we open this encounter's battle map — auto-fit the
    // background to the viewport so the user doesn't see the top-left
    // letterbox. Subsequent reopens use the remembered view (handled in
    // the constructor).
    if (!_viewMemory.containsKey(encounterId) && bg != null) {
      // The viewport may not be measured yet (LayoutBuilder hasn't run);
      // schedule for after the first frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_viewportSize == Size.zero) return;
        resetView();
      });
    }
  }

  // -------------------------------------------------------------------------
  // View transform (updates viewTransform ValueNotifier — no Riverpod state)
  // -------------------------------------------------------------------------

  // NOTE: focal points are the widget's LOCAL coordinates, matching
  // `panOffset` / `screenToCanvas` / `zoomAtPoint`. Using the GLOBAL
  // `focalPoint` here cancelled out of the single-finger pan delta but threw
  // pinch-zoom off by the app-bar + toolbar + sidebar offset — the map zoomed
  // toward a point above and left of the fingers. Only mobile felt it; desktop
  // zooms through the wheel path instead.
  void onScaleStart(ScaleStartDetails details) {
    final vt = viewTransform.value;
    _scaleBase = vt.scale;
    _focalBase = details.localFocalPoint;
    _panBase = vt.panOffset;
  }

  void onScaleUpdate(ScaleUpdateDetails details) {
    final scaleFactor = (details.scale * _scaleBase).clamp(0.08, 10.0);
    // Pan delta from focal point movement
    // Zoom around focal point
    final focalCanvas = (_focalBase - _panBase) / _scaleBase;
    final newPan = details.localFocalPoint - focalCanvas * scaleFactor;
    final panDelta = details.localFocalPoint - _focalBase;

    viewTransform.value = ViewTransform(
      scale: scaleFactor,
      panOffset: details.pointerCount >= 2 ? newPan : _panBase + panDelta,
    );
  }

  /// Call at gesture end to sync viewTransform back to a debounced auto-save.
  void onScaleEnd() {
    _debouncedAutoSave();
  }

  void updateViewportSize(Size size) {
    if (_viewportSize == size) return;
    _viewportSize = size;
    // First time we know our viewport — push initial projection sync.
    _scheduleProjectionSync();
  }

  /// Zoom in/out centred on [focalPoint] (screen coords). [scrollDelta] > 0 = zoom out.
  void zoomAtPoint(Offset focalPoint, double scrollDelta) {
    const factor = 1.12;
    final scaleFactor = scrollDelta < 0 ? factor : 1.0 / factor;
    final vt = viewTransform.value;
    final newScale = (vt.scale * scaleFactor).clamp(0.08, 10.0);
    final focalCanvas = (focalPoint - vt.panOffset) / vt.scale;
    final newPan = focalPoint - focalCanvas * newScale;
    viewTransform.value = ViewTransform(scale: newScale, panOffset: newPan);
    _debouncedAutoSave();
  }

  /// Fit the canvas inside the viewport. With no background image the canvas
  /// is the 2048×2048 virtual map ([_canvasWidth]) — same as the fog, the
  /// marks and the player's snapshot — so "no map" still fits to something
  /// concrete instead of dropping to an unanchored 1×.
  void resetView() {
    if (_viewportSize == Size.zero) {
      viewTransform.value = const ViewTransform();
      return;
    }
    final w = _canvasWidth.toDouble();
    final h = _canvasHeight.toDouble();
    final scale = ((_viewportSize.width / w) < (_viewportSize.height / h)
            ? _viewportSize.width / w
            : _viewportSize.height / h)
        .clamp(0.08, 10.0);
    final panX = (_viewportSize.width - w * scale) / 2;
    final panY = (_viewportSize.height - h * scale) / 2;
    viewTransform.value = ViewTransform(scale: scale, panOffset: Offset(panX, panY));
  }

  // -------------------------------------------------------------------------
  // Tool
  // -------------------------------------------------------------------------

  /// The tool each toolbar group comes back to.
  BattleMapTool lastMeasureTool = BattleMapTool.ruler;
  BattleMapTool lastDrawTool = BattleMapTool.draw;
  BattleMapTool lastFogTool = BattleMapTool.fogErase;

  void setTool(BattleMapTool tool) {
    if (tool == BattleMapTool.fogAdd || tool == BattleMapTool.fogErase) {
      lastFogTool = tool;
    } else if (tool == BattleMapTool.ruler ||
        tool == BattleMapTool.circle ||
        isAoeTool(tool)) {
      lastMeasureTool = tool;
    } else if (tool == BattleMapTool.draw ||
        tool == BattleMapTool.eraseMark ||
        isShapeTool(tool)) {
      lastDrawTool = tool;
    }
    // Selection and the alignment box belong to the tool that made them.
    if (tool != BattleMapTool.navigate && state.selectedImageId != null) {
      state = state.copyWith(clearSelectedImage: true);
    }
    if (tool != BattleMapTool.gridAlign && state.alignBox != null) {
      state = state.copyWith(clearAlignBox: true);
    }
    // Abandon a half-placed sector (radius set, angle pending) when switching
    // tools so it doesn't linger as a ghost wedge.
    if (_awaitingSectorAngle) {
      _awaitingSectorAngle = false;
      state = state.copyWith(activeTool: tool, clearActiveMeasurement: true);
      return;
    }
    // Drop an in-progress shape draft so it doesn't linger when switching tools.
    if (_shapeDraft != null) {
      _shapeDraft = null;
      shapeTick.value++;
    }
    state = state.copyWith(activeTool: tool);
  }

  // -------------------------------------------------------------------------
  // Map image
  // -------------------------------------------------------------------------

  /// Applies a map image from any source — a freshly picked local path or an
  /// already-stored ref (e.g. a location's `battlemaps` entry).
  /// `localizeMapImage` is a no-op for non-local refs, so reused refs skip the
  /// copy but still flow through the same decode/state pipeline.
  Future<void> applyMapImage(BuildContext context, String pathOrRef) async {
    final oldRef = state.mapPath;
    final stored = await localizeMapImage(_ref.read, pathOrRef);
    final img = await _loadImageFromFile(stored);
    if (!mounted) return;
    _clearHistory();
    state = state.copyWith(
      backgroundImage: img,
      mapPath: stored,
      canvasWidth: img?.width ?? 2048,
      canvasHeight: img?.height ?? 2048,
    );
    // Show the whole new map, not a corner of it.
    if (img != null) resetView();
    _selfWrite(() => _ref.read(combatProvider.notifier).saveMapData(
      encounterId: encounterId,
      mapPath: stored,
    ));
    unawaited(cleanupMapImageRef(
      _ref.read,
      removedRef: oldRef,
      flushPrefix: 'settings:',
    ));
  }

  /// A map that is one flat colour. Baked into a picture like any other map,
  /// so players, sync and export need nothing new.
  Future<void> applyFreeMap(BuildContext context) async {
    const side = 2048;
    final color = freeMapColor.value;
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawColor(color, BlendMode.src);
    final image = await recorder.endRecording().toImage(side, side);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (png == null || !context.mounted) return;
    final dir = await Directory.systemTemp.createTemp('dmt_map_');
    // Named by colour: a file of the same name is taken to be the same one.
    final tmp = File(
        '${dir.path}/free_map_${color.toARGB32().toRadixString(16)}.png');
    await tmp.writeAsBytes(png.buffer.asUint8List());
    if (!context.mounted) return;
    await applyMapImage(context, tmp.path);
    if (!mounted) return;
    // An empty area has nothing to measure by without the squares.
    setGridVisible(true);
    if (state.mapPath != tmp.path) {
      unawaited(dir.delete(recursive: true));
    }
  }

  /// Opens a Universal VTT file: its picture becomes the map and the grid is
  /// laid on its squares. With [add] only the picture is combined with the
  /// current map. Throws when the file cannot be read.
  Future<void> openUvttMap(BuildContext context, String path,
      {bool add = false}) async {
    final uvtt = await importUvtt(path);
    final dir = File(uvtt.imagePath).parent;
    if (!context.mounted) return;
    if (add && state.backgroundImage != null) {
      await addMapImage(context, uvtt.imagePath);
    } else {
      await applyMapImage(context, uvtt.imagePath);
      if (!mounted) return;
      _applyGrid(uvtt.cell, Offset(uvtt.offsetX, uvtt.offsetY));
      setGridVisible(true);
    }
    // Outside a world the map keeps pointing at the temp file.
    if (mounted && state.mapPath != uvtt.imagePath) {
      unawaited(dir.delete(recursive: true));
    }
  }

  /// Combines another map with the current one: the DM places it in
  /// [showMapComposeDialog], then both are baked into one new background
  /// image so the projection / player / cloud pipelines keep seeing a single
  /// `mapPath`. When the new map reaches above or left of the old one the
  /// canvas origin moves, so every canvas-space layer is shifted to stay on
  /// the same spot of the old map.
  Future<void> addMapImage(BuildContext context, String pathOrRef) async {
    final base = state.backgroundImage;
    if (base == null) return applyMapImage(context, pathOrRef);
    final overlay = await _loadImageFromFile(pathOrRef);
    if (overlay == null || !context.mounted) return;
    final placement =
        await showMapComposeDialog(context, base: base, overlay: overlay);
    if (placement == null || !mounted) {
      overlay.dispose();
      return;
    }

    final baseRect =
        Offset.zero & Size(base.width.toDouble(), base.height.toDouble());
    final union = baseRect.expandToInclude(placement.rect);
    final shift = -union.topLeft;
    final w = union.width.ceil();
    final h = union.height.ceil();

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..filterQuality = FilterQuality.high;
    void drawOverlay() => canvas.drawImageRect(
          overlay,
          Offset.zero &
              Size(overlay.width.toDouble(), overlay.height.toDouble()),
          placement.rect.shift(shift),
          paint,
        );
    if (placement.below) drawOverlay();
    canvas.drawImage(base, shift, paint);
    if (!placement.below) drawOverlay();
    final composite = await recorder.endRecording().toImage(w, h);
    overlay.dispose();
    final png = await composite.toByteData(format: ui.ImageByteFormat.png);
    composite.dispose();
    if (png == null || !mounted) return;

    final tmpDir = await Directory.systemTemp.createTemp('dmt_map_');
    final tmp = File('${tmpDir.path}/combined_map.png');
    await tmp.writeAsBytes(png.buffer.asUint8List());
    final stored = await localizeMapImage(_ref.read, tmp.path);
    if (stored != tmp.path) unawaited(tmpDir.delete(recursive: true));
    final img = await _loadImageFromFile(stored);
    if (img == null || !mounted) return;

    // Fog / legacy annotation bitmaps must match the canvas size (players
    // stretch the fog over the whole map), so they are always re-rendered.
    Future<ui.Image?> reframe(ui.Image? src) async {
      if (src == null) return null;
      final r = ui.PictureRecorder();
      Canvas(r).drawImage(src, shift, Paint());
      return r.endRecording().toImage(w, h);
    }

    final fog = await reframe(state.fogImage);
    final annot = await reframe(state.annotationImage);
    if (!mounted) return;
    final oldRef = state.mapPath;
    _clearHistory();
    state = state.copyWith(
      images: [
        for (final i in state.images) i.copyWith(center: i.center + shift),
      ],
      gridOffset: GridGeometry.wrapOffset(
          state.gridOffset + shift, state.cellSize),
      backgroundImage: img,
      mapPath: stored,
      canvasWidth: w,
      canvasHeight: h,
      fogImage: fog,
      annotationImage: annot,
      tokenPositions: {
        for (final e in state.tokenPositions.entries) e.key: e.value + shift,
      },
      strokes: [
        for (final s in state.strokes)
          DrawStroke(
            path: s.path.shift(shift),
            color: s.color,
            width: s.width,
            rawPoints: [for (final p in s.rawPoints) p + shift],
            isErase: s.isErase,
            layer: s.layer,
          ),
      ],
      persistentMeasurements: [
        for (final m in state.persistentMeasurements)
          MeasurementMark(
            type: m.type,
            start: m.start + shift,
            end: m.end + shift,
            isPersistent: m.isPersistent,
            layer: m.layer,
            colorHex: m.colorHex,
            sweepDeg: m.sweepDeg,
          ),
      ],
      shapes: [
        for (final s in state.shapes)
          s.copyWith(points: [for (final p in s.points) p + shift]),
      ],
    );
    // Keep the old map where it was on screen.
    final vt = viewTransform.value;
    viewTransform.value = ViewTransform(
      scale: vt.scale,
      panOffset: vt.panOffset - shift * vt.scale,
    );

    _selfWrite(() => _ref.read(combatProvider.notifier).saveMapData(
      encounterId: encounterId,
      mapPath: stored,
    ));
    _persistGridSettings();
    _persistImages();
    _fogDirtyForProjection = true;
    _scheduleDrawingsSync();
    await save();
    unawaited(cleanupMapImageRef(
      _ref.read,
      removedRef: oldRef,
      flushPrefix: 'settings:',
    ));
  }

  // -------------------------------------------------------------------------
  // Fog
  // -------------------------------------------------------------------------

  void setFogShape(FogShape shape) {
    state = state.copyWith(fogShape: shape, fogDraftPoints: []);
  }

  Offset? _fogAnchor;

  /// Rectangle / circle fog snaps to half cells, so it can follow both the
  /// lines and the middles of the squares.
  Offset _snapFog(Offset p) => state.gridSnap
      ? GridGeometry(state.cellSize / 2, state.gridOffset).snapPoint(p)
      : p;

  void startFogDraft(Offset canvasPoint) {
    final shaped = state.fogShape != FogShape.free;
    final at = shaped ? _snapFog(canvasPoint) : canvasPoint;
    _fogAnchor = at;
    state = state.copyWith(fogDraftPoints: [at]);
  }

  void continueFogDraft(Offset canvasPoint) {
    final anchor = _fogAnchor;
    if (state.fogShape != FogShape.free && anchor != null) {
      if (state.fogDraftPoints.isEmpty) return;
      final p = _snapFog(canvasPoint);
      final List<Offset> points;
      if (state.fogShape == FogShape.rect) {
        final r = Rect.fromPoints(anchor, p);
        points = r.width < 2 || r.height < 2
            ? [anchor]
            : [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft];
      } else {
        final radius = (p - anchor).distance;
        points = radius < 2
            ? [anchor]
            : [
                for (var i = 0; i < 72; i++)
                  anchor +
                      Offset(math.cos(i * math.pi / 36),
                              math.sin(i * math.pi / 36)) *
                          radius,
              ];
      }
      state = state.copyWith(fogDraftPoints: points);
      return;
    }
    final pts = state.fogDraftPoints;
    if (pts.isEmpty) return;
    final last = pts.last;
    // Skip tiny movements (< 3px) to keep polygon clean
    if ((canvasPoint - last).distanceSquared < 9) return;
    state = state.copyWith(fogDraftPoints: [...pts, canvasPoint]);
  }

  Future<void> commitFogDraft() async {
    final pts = state.fogDraftPoints;
    if (pts.length < 3) {
      state = state.copyWith(fogDraftPoints: []);
      return;
    }

    final isAdding = state.activeTool == BattleMapTool.fogAdd;
    final w = _canvasWidth;
    final h = _canvasHeight;

    _record(fog: true);
    final existing = state.fogImage ?? await _createBlankFog(w, h, filled: false);
    final newFog = await _paintFogPolygon(existing, pts, isAdding, w, h);

    if (!mounted) return;
    state = state.copyWith(fogImage: newFog, fogDraftPoints: []);
    _fogDirtyForProjection = true;
    _scheduleDrawingsSync();
    _debouncedAutoSave();
  }

  Future<void> fillFog({bool record = true}) async {
    final w = _canvasWidth;
    final h = _canvasHeight;
    final fog = await _createBlankFog(w, h, filled: true);
    if (!mounted) return;
    if (record) _record(fog: true);
    state.fogImage?.dispose();
    state = state.copyWith(fogImage: fog, fogDraftPoints: []);
    _fogDirtyForProjection = true;
    _scheduleDrawingsSync();
    _debouncedAutoSave();
  }

  Future<void> clearFog({bool record = true}) async {
    final w = _canvasWidth;
    final h = _canvasHeight;
    final fog = await _createBlankFog(w, h, filled: false);
    if (!mounted) return;
    if (record) _record(fog: true);
    state.fogImage?.dispose();
    state = state.copyWith(fogImage: fog, fogDraftPoints: []);
    _fogDirtyForProjection = true;
    _scheduleDrawingsSync();
    _debouncedAutoSave();
  }

  int get _canvasWidth {
    final img = state.backgroundImage;
    return img != null ? img.width : 2048;
  }

  int get _canvasHeight {
    final img = state.backgroundImage;
    return img != null ? img.height : 2048;
  }

  Future<ui.Image> _createBlankFog(int w, int h, {required bool filled}) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    if (filled) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
        Paint()..color = Colors.black,
      );
    }
    final picture = recorder.endRecording();
    return picture.toImage(w, h);
  }

  Future<ui.Image> _paintFogPolygon(
    ui.Image existing,
    List<Offset> points,
    bool isAdding,
    int w,
    int h,
  ) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final bounds = Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());

    canvas.saveLayer(bounds, Paint());
    canvas.drawImage(existing, Offset.zero, Paint());

    final path = Path()..addPolygon(points, true);

    if (isAdding) {
      canvas.drawPath(path, Paint()..color = Colors.black);
    } else {
      canvas.drawPath(path, Paint()..blendMode = ui.BlendMode.clear);
    }

    canvas.restore();
    final newImg = await recorder.endRecording().toImage(w, h);
    existing.dispose();
    return newImg;
  }

  // -------------------------------------------------------------------------
  // Annotation
  // -------------------------------------------------------------------------

  /// Share of the distance to a raw pen sample that a kept point covers —
  /// the mind map pen's filter (`LiveStroke.follow`): sensor jitter never
  /// reaches the line.
  static const double _penFollow = 0.45;

  /// Filtered pen points plus the raw end — what is drawn and saved.
  List<Offset> get _penPoints {
    final t = _strokeTail;
    if (t == null || t == _currentRawPoints.last) return _currentRawPoints;
    return [..._currentRawPoints, t];
  }

  void startAnnotationStroke(Offset pt, {bool erase = false}) {
    _currentPath = Path()..moveTo(pt.dx, pt.dy);
    _strokeTail = pt;
    _currentRawPoints
      ..clear()
      ..add(pt);
    _currentIsErase = erase;
    _currentColor = erase ? Colors.transparent : drawColor.value;
    _currentWidth = erase ? 20.0 : 4.0;
    _currentLayer = state.activeLayer;
    // Force the painter to repaint immediately. Without this the live
    // stroke wouldn't appear until the first `continueAnnotationStroke`
    // call ticks the notifier — leaving a tiny but visible "dead zone"
    // where the user can see no feedback after pressing down.
    strokeTick.value++;
  }

  void continueAnnotationStroke(Offset pt) {
    if (_currentPath == null) return;
    if (_currentIsErase) {
      _currentPath!.lineTo(pt.dx, pt.dy);
      _currentRawPoints.add(pt);
    } else {
      // Samples closer than 1.5 screen px only move the tail.
      _strokeTail = pt;
      final last = _currentRawPoints.last;
      if ((pt - last).distance >= 1.5 / viewTransform.value.scale) {
        _currentRawPoints.add(last + (pt - last) * _penFollow);
      }
      _currentPath = buildStrokePath(_penPoints);
    }
    strokeTick.value++; // lightweight repaint — no Riverpod rebuild
  }

  void endAnnotationStroke() {
    if (_currentPath == null) return;
    // Simplified (RDP) like the mind map pen: shape kept to a third of a
    // screen px, the saved + broadcast stroke several times smaller.
    final pts = _currentIsErase
        ? List<Offset>.from(_currentRawPoints)
        : simplifyStroke(_penPoints, 0.3 / viewTransform.value.scale);
    if (pts.length < 2) {
      // A tap: nothing drawn, nothing saved.
      _currentPath = null;
      _currentRawPoints.clear();
      strokeTick.value++;
      return;
    }
    final stroke = DrawStroke(
      path: _currentIsErase ? _currentPath! : buildStrokePath(pts),
      color: _currentColor,
      width: _currentWidth,
      rawPoints: pts,
      isErase: _currentIsErase,
      layer: _currentLayer,
    );
    _currentPath = null;
    _currentRawPoints.clear();
    _record();
    state = state.copyWith(strokes: [...state.strokes, stroke]);
    _scheduleDrawingsSync();
    _debouncedAutoSave();
  }

  /// Commits an in-progress ERASE drag (the mark-eraser tool). Vector strokes
  /// crossed during the drag are already whole-deleted live via [eraseMarksAt],
  /// and THOSE deletes propagate to players (the projection ships vector
  /// strokes). This additionally bakes the erase path into the legacy
  /// annotation BITMAP, which clears pre-vector-migration flattened art on the
  /// DM canvas only — that bitmap is never sent to the player projection (the
  /// snapshot ships strokes/measurements/fog, not annotationImage), so this
  /// step is DM-cosmetic. The in-progress stroke is discarded, not kept.
  Future<void> commitEraseStroke() async {
    // Flush the coalesced eraseMarksAt dirty state exactly once. Runs in BOTH
    // exit paths so a vector-only erase (no annotation bitmap to bake) still
    // syncs + persists its deletions.
    void flush() {
      if (_eraseDirty) {
        _eraseDirty = false;
        _scheduleDrawingsSync();
        _debouncedAutoSave();
      }
    }

    final pts = List<Offset>.from(_currentRawPoints);
    _currentPath = null;
    _currentRawPoints.clear();
    if (pts.isEmpty || state.annotationImage == null) {
      // Nothing baked to clear — vector deletes already happened live.
      strokeTick.value++;
      flush();
      return;
    }
    final w = _canvasWidth;
    final h = _canvasHeight;
    final old = state.annotationImage!;
    // One undo step per drag: add the bitmap to the step the vector deletes
    // already opened, or open one.
    if (_eraseDirty && _history.isNotEmpty) {
      _history.last.annotation ??= _Bitmap(_pngOf(old));
    } else {
      _record(annotation: true);
    }
    final recorder = ui.PictureRecorder();
    final bounds = Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
    final canvas = Canvas(recorder, bounds);
    // saveLayer wraps BOTH the base image and the clear path, so the clear
    // actually subtracts from the baked pixels (the old flatten drew the image
    // OUTSIDE the layer — that was the bug that made erases reappear).
    canvas.saveLayer(bounds, Paint());
    canvas.drawImage(old, Offset.zero, Paint());
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final p in pts.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..blendMode = ui.BlendMode.clear
        ..style = PaintingStyle.stroke
        ..strokeWidth = _currentWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
    final pic = recorder.endRecording();
    final newImg = await pic.toImage(w, h);
    pic.dispose();
    if (!mounted) {
      newImg.dispose();
      return;
    }
    // Bail if the annotation image was replaced during the await (e.g. a CDC
    // catch-up ran init()/syncFromEncounter and set a fresh annotationImage).
    // Disposing/clobbering it now would leak the new image and revert the erase
    // to stale baked content ("erase comes back").
    if (!identical(state.annotationImage, old)) {
      newImg.dispose();
      return;
    }
    old.dispose();
    state = state.copyWith(annotationImage: newImg);
    flush();
  }

  void clearAnnotation({ShapeLayer? layer}) {
    _currentPath = null;
    _currentRawPoints.clear();
    final changes = layer != null
        ? state.strokes.any((s) => s.layer == layer)
        : state.strokes.isNotEmpty || state.annotationImage != null;
    if (changes) _record(annotation: layer == null);
    if (layer != null) {
      state = state.copyWith(
        strokes: [for (final s in state.strokes) if (s.layer != layer) s],
      );
    } else {
      state = state.copyWith(strokes: [], clearAnnotationImage: true);
    }
    _scheduleDrawingsSync();
    _debouncedAutoSave(); // persist the cleared state (else it survives reload)
  }

  /// A second finger turned a one-finger tool drag into a pinch: drops what
  /// that drag started. An erase keeps what it already erased.
  Future<void> cancelToolDrag() async {
    if (_currentPath != null && _currentIsErase) {
      await commitEraseStroke();
      return;
    }
    if (_currentPath != null) {
      _currentPath = null;
      _currentRawPoints.clear();
      strokeTick.value++;
    }
    if (_shapeDraft != null) {
      _shapeDraft = null;
      shapeTick.value++;
    }
    if (!mounted) return;
    if (state.fogDraftPoints.isNotEmpty) {
      state = state.copyWith(fogDraftPoints: []);
    }
    if (state.activeMeasurement != null && !_awaitingSectorAngle) {
      state = state.copyWith(clearActiveMeasurement: true);
    }
  }

  /// Expose in-progress path for painter
  Path? get currentPath => _currentPath;
  Color get currentColor => _currentColor;
  double get currentWidth => _currentWidth;
  bool get currentIsErase => _currentIsErase;
  ShapeLayer get currentLayer => _currentLayer;

  // -------------------------------------------------------------------------
  // Measurements
  // -------------------------------------------------------------------------

  void startMeasurement(Offset pt) {
    final tool = state.activeTool;
    // Stage 2 of a sector: the radius is locked; the second drag only sets the
    // angle, so keep the pending mark and let updateMeasurement adjust sweep.
    if (tool == BattleMapTool.aoeSector && _awaitingSectorAngle) return;
    // AoE origins snap to the nearest grid intersection (when Snap is on) so
    // templates sit cleanly on the grid; rulers stay freeform.
    final origin =
        (isAoeTool(tool) && state.gridSnap) ? state.grid.snapPoint(pt) : pt;
    state = state.copyWith(
      activeMeasurement: MeasurementMark(
        type: tool,
        start: origin,
        end: origin,
        layer: state.activeLayer,
        colorHex: isAoeTool(tool) ? _colorToHex(drawColor.value) : null,
      ),
    );
  }

  void updateMeasurement(Offset pt) {
    final m = state.activeMeasurement;
    if (m == null) return;
    // Sector stage 2: center + radius fixed; the cursor's angular offset from
    // the radius direction sets the (symmetric) sweep.
    if (m.type == BattleMapTool.aoeSector && _awaitingSectorAngle) {
      final base = m.end - m.start;
      final cur = pt - m.start;
      if (base.distance < 0.01 || cur.distance < 0.01) return;
      final baseAng = math.atan2(base.dy, base.dx);
      final curAng = math.atan2(cur.dy, cur.dx);
      var diff = (curAng - baseAng).abs() % (2 * math.pi);
      if (diff > math.pi) diff = 2 * math.pi - diff;
      final sweep = (diff * 180 / math.pi * 2).clamp(1.0, 360.0);
      state = state.copyWith(
        activeMeasurement: MeasurementMark(
          type: m.type,
          start: m.start,
          end: m.end,
          layer: m.layer,
          colorHex: m.colorHex,
          sweepDeg: sweep,
        ),
      );
      return;
    }
    state = state.copyWith(
      activeMeasurement: MeasurementMark(
        type: m.type,
        start: m.start,
        end: pt,
        layer: m.layer,
        colorHex: m.colorHex,
        sweepDeg: m.sweepDeg,
      ),
    );
  }

  void commitMeasurement() {
    final m = state.activeMeasurement;
    if (m == null) return;
    // Sector stage 1 → don't persist yet; lock the radius, show a default
    // wedge, and wait for the angle drag (stage 2).
    if (m.type == BattleMapTool.aoeSector && !_awaitingSectorAngle) {
      // Ignore a zero-radius tap (no drag happened).
      if ((m.end - m.start).distance < 1) {
        state = state.copyWith(clearActiveMeasurement: true);
        return;
      }
      _awaitingSectorAngle = true;
      state = state.copyWith(
        activeMeasurement: MeasurementMark(
          type: m.type,
          start: m.start,
          end: m.end,
          layer: m.layer,
          colorHex: m.colorHex,
          sweepDeg: kDefaultSectorSweepDeg,
        ),
      );
      return;
    }
    // A tap (the pen starts on pointer-down now, not after a drag slop)
    // leaves no zero-length mark.
    if (!_awaitingSectorAngle && (m.end - m.start).distance < 1) {
      state = state.copyWith(clearActiveMeasurement: true);
      return;
    }
    if (m.type == BattleMapTool.aoeSector) {
      _awaitingSectorAngle = false;
    }
    final persistent = MeasurementMark(
      type: m.type,
      start: m.start,
      end: m.end,
      isPersistent: true,
      layer: m.layer,
      colorHex: m.colorHex,
      sweepDeg: m.sweepDeg,
    );
    _record();
    state = state.copyWith(
      persistentMeasurements: [...state.persistentMeasurements, persistent],
      clearActiveMeasurement: true,
    );
    _scheduleDrawingsSync();
    _debouncedAutoSave();
  }

  void clearMeasurements({ShapeLayer? layer}) {
    if (state.persistentMeasurements
        .any((m) => layer == null || m.layer == layer)) {
      _record();
    }
    if (layer != null) {
      state = state.copyWith(
        persistentMeasurements: [
          for (final m in state.persistentMeasurements)
            if (m.layer != layer) m,
        ],
        clearActiveMeasurement: state.activeMeasurement?.layer == layer,
      );
    } else {
      state = state.copyWith(
        persistentMeasurements: [],
        clearActiveMeasurement: true,
      );
    }
    _scheduleDrawingsSync();
    _debouncedAutoSave();
  }

  /// Delete measurement closest to the tap in canvas-space (within 30px)
  void deleteMeasurementAt(Offset canvasPoint) {
    const threshold = 30.0;
    final marks = state.persistentMeasurements;
    int? closest;
    double closestDist = double.infinity;

    for (var i = 0; i < marks.length; i++) {
      final m = marks[i];
      final mid = (m.start + m.end) / 2;
      final dist = (mid - canvasPoint).distance;
      if (dist < closestDist) {
        closestDist = dist;
        closest = i;
      }
    }

    if (closest != null && closestDist < threshold) {
      final updated = List<MeasurementMark>.from(marks)..removeAt(closest);
      _record();
      state = state.copyWith(persistentMeasurements: updated);
      _scheduleDrawingsSync();
      _debouncedAutoSave();
    }
  }

  /// Drag-eraser: removes every persistent measurement / AoE template whose
  /// geometry the pointer [canvasPoint] crosses. Called continuously while the
  /// erase tool is dragged, so passing over a shape deletes it on contact.
  void eraseMarksAt(Offset canvasPoint) {
    final marks = state.persistentMeasurements;
    final strokes = state.strokes;
    final shapes = state.shapes;
    if (marks.isEmpty && strokes.isEmpty && shapes.isEmpty) return;
    final keptMarks = [
      for (final m in marks)
        if (!_markHit(m, canvasPoint)) m,
    ];
    // Also drop any committed pen stroke the pointer crosses. Whole-stroke
    // delete (not pixel erase) so the change propagates to players via the
    // shrunken `strokes` list. (Strokes already flattened into the annotation
    // bitmap on a prior reload aren't vector anymore — can't be removed here.)
    final keptStrokes = [
      for (final s in strokes)
        if (!_strokeHit(s, canvasPoint)) s,
    ];
    final keptShapes = [
      for (final s in shapes)
        if (!_shapeHit(s, canvasPoint)) s,
    ];
    final changed = keptMarks.length != marks.length ||
        keptStrokes.length != strokes.length ||
        keptShapes.length != shapes.length;
    if (!changed) return;
    if (!_eraseDirty) _record();
    state = state.copyWith(
      persistentMeasurements: keptMarks,
      strokes: keptStrokes,
      shapes: keptShapes,
    );
    // Coalesce: mark dirty and flush sync+autosave once at pan-end
    // (commitEraseStroke) rather than re-arming the timers on every pan sample.
    _eraseDirty = true;
  }

  /// True when [p] (canvas-space) is within the stroke's polyline (proximity
  /// band scaled by the pen width).
  bool _strokeHit(DrawStroke s, Offset p) {
    final pts = s.rawPoints;
    if (pts.isEmpty) return false;
    final th = 12.0 + s.width / 2;
    if (pts.length == 1) return (p - pts.first).distance <= th;
    for (var i = 0; i + 1 < pts.length; i++) {
      if (_distToSegment(p, pts[i], pts[i + 1]) <= th) return true;
    }
    return false;
  }

  /// True when [p] (canvas-space) touches mark [m]'s geometry. Lines use a
  /// proximity band; filled AoE shapes use path containment; the circle ruler
  /// uses its ring, the filled sphere its interior.
  bool _markHit(MeasurementMark m, Offset p) {
    const th = 12.0;
    switch (m.type) {
      case BattleMapTool.ruler:
        return _distToSegment(p, m.start, m.end) <= th;
      case BattleMapTool.circle:
        final r = (m.end - m.start).distance;
        return ((p - m.start).distance - r).abs() <= th;
      case BattleMapTool.aoeCircle:
        return (p - m.start).distance <= (m.end - m.start).distance;
      case BattleMapTool.aoeCone:
        return aoeConePath(m.start, m.end).contains(p);
      case BattleMapTool.aoeLine:
        return aoeLinePath(m.start, m.end, state.cellSize).contains(p);
      case BattleMapTool.aoeSquare:
        return aoeSquareRect(m.start, m.end).contains(p);
      case BattleMapTool.aoeSector:
        return aoeSectorPath(m.start, m.end, m.sweepDeg ?? kDefaultSectorSweepDeg)
            .contains(p);
      default:
        return false;
    }
  }

  static double _distToSegment(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
    if (len2 == 0) return (p - a).distance;
    var t = ((p.dx - a.dx) * ab.dx + (p.dy - a.dy) * ab.dy) / len2;
    t = t.clamp(0.0, 1.0);
    return (p - Offset(a.dx + ab.dx * t, a.dy + ab.dy * t)).distance;
  }

  // -------------------------------------------------------------------------
  // Vector shapes (Phase 6) — rect/line (drag) + polygon (multi-tap) + text
  // (tap→dialog). Stored in `state.shapes`, persisted into the encounter's
  // `sceneVectorJson` blob, projected to players via `ShapeSnapshot`.
  // -------------------------------------------------------------------------

  /// Layer that newly drawn shapes land on.
  void setActiveLayer(ShapeLayer layer) {
    if (layer == state.activeLayer) return;
    state = state.copyWith(activeLayer: layer);
  }

  /// rect/line — begin a single-drag draft. Origin snaps to grid when Snap is on.
  void startShapeDraft(Offset pt, ShapeKind kind) {
    final origin = state.gridSnap ? state.grid.snapPoint(pt) : pt;
    _shapeDraft = MapShape(
      id: _newShapeId(),
      kind: kind,
      layer: state.activeLayer,
      points: [origin, origin],
      colorHex: _colorToHex(drawColor.value),
    );
    shapeTick.value++;
  }

  /// rect/line — drag the far point.
  void updateShapeDraft(Offset pt) {
    final d = _shapeDraft;
    if (d == null) return;
    final p = state.gridSnap ? state.grid.snapPoint(pt) : pt;
    _shapeDraft = d.copyWith(points: [d.points.first, p]);
    shapeTick.value++;
  }

  /// rect/line — commit the draft (drops a zero-size tap).
  void commitShapeDraft() {
    final d = _shapeDraft;
    _shapeDraft = null;
    if (d == null) return;
    if (d.points.length < 2 || (d.points[1] - d.points.first).distance < 2) {
      shapeTick.value++;
      return;
    }
    _addShape(d);
  }

  /// text — place a label at [pt] from a dialog's [text] entry.
  void addTextShape(Offset pt, String text, {double? fontSize}) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final p = state.gridSnap ? state.grid.snapPoint(pt) : pt;
    _addShape(MapShape(
      id: _newShapeId(),
      kind: ShapeKind.text,
      layer: state.activeLayer,
      points: [p],
      colorHex: _colorToHex(drawColor.value),
      text: trimmed,
      fontSize: fontSize ?? (state.cellSize * 0.4),
    ));
  }

  void _addShape(MapShape shape) {
    _record();
    state = state.copyWith(shapes: [...state.shapes, shape]);
    shapeTick.value++;
    _scheduleDrawingsSync();
    _debouncedAutoSave();
  }

  /// Clear all committed shapes (toolbar "Clear Marks" extends to shapes too).
  void clearShapes({ShapeLayer? layer}) {
    if (state.shapes.isEmpty && _shapeDraft == null) return;
    _shapeDraft = null;
    if (state.shapes.any((s) => layer == null || s.layer == layer)) _record();
    if (layer != null) {
      state = state.copyWith(
        shapes: [for (final s in state.shapes) if (s.layer != layer) s],
      );
    } else {
      state = state.copyWith(shapes: const []);
    }
    shapeTick.value++;
    _scheduleDrawingsSync();
    _debouncedAutoSave();
  }

  /// Clear everything: all strokes, measurements, shapes, and fog.
  Future<void> clearAll() async {
    _currentPath = null;
    _currentRawPoints.clear();
    _shapeDraft = null;
    _record(fog: true, annotation: true);
    state = state.copyWith(
      strokes: [],
      clearAnnotationImage: true,
      persistentMeasurements: [],
      clearActiveMeasurement: true,
      shapes: const [],
    );
    shapeTick.value++;
    clearTokenMoves();
    await clearFog(record: false);
    _scheduleDrawingsSync();
    _debouncedAutoSave();
  }

  /// Topmost text label whose box contains [canvasPoint] — drives drag-to-move
  /// in the navigate tool. Only text labels are movable (so dragging anywhere
  /// else still pans the map).
  String? hitTextLabel(Offset canvasPoint) {
    for (var i = state.shapes.length - 1; i >= 0; i--) {
      final s = state.shapes[i];
      if (s.kind == ShapeKind.text && _shapeHit(s, canvasPoint)) return s.id;
    }
    return null;
  }

  bool _shapeMoving = false;

  /// Live-translate every vertex of shape [id] by [delta] (canvas-space) while
  /// dragging. Repaints via `shapeTick`; persist/project on [commitShapeMove].
  void moveShapeBy(String id, Offset delta) {
    if (delta == Offset.zero) return;
    if (!_shapeMoving) {
      _shapeMoving = true;
      _record();
    }
    final updated = [
      for (final s in state.shapes)
        if (s.id == id)
          s.copyWith(points: [for (final p in s.points) p + delta])
        else
          s,
    ];
    state = state.copyWith(shapes: updated);
    shapeTick.value++;
  }

  /// Flush a finished label drag to persistence + the projection.
  void commitShapeMove() {
    _shapeMoving = false;
    _scheduleDrawingsSync();
    _debouncedAutoSave();
  }

  /// True when [p] (canvas-space) touches shape [s]'s geometry — drives the
  /// drag-eraser. Filled shapes use containment; stroked shapes a proximity
  /// band; text a bounding box around the anchor.
  bool _shapeHit(MapShape s, Offset p) {
    const th = 12.0;
    switch (s.kind) {
      case ShapeKind.rect:
        if (s.points.length < 2) return false;
        final r = Rect.fromPoints(s.points[0], s.points[1]);
        if (s.filled) return r.contains(p);
        return r.inflate(th).contains(p) && !r.deflate(th).contains(p);
      case ShapeKind.line:
        if (s.points.length < 2) return false;
        return _distToSegment(p, s.points[0], s.points[1]) <=
            th + s.strokeWidth / 2;
      case ShapeKind.polygon:
        if (s.points.length < 2) return false;
        if (s.filled && s.points.length >= 3) {
          return polygonPath(s.points, closed: true).contains(p);
        }
        for (var i = 0; i + 1 < s.points.length; i++) {
          if (_distToSegment(p, s.points[i], s.points[i + 1]) <= th) return true;
        }
        if (s.points.length >= 3 &&
            _distToSegment(p, s.points.last, s.points.first) <= th) {
          return true;
        }
        return false;
      case ShapeKind.text:
        if (s.points.isEmpty) return false;
        final fs = s.fontSize ?? 16;
        final w = ((s.text?.length ?? 1) * fs * 0.6).clamp(fs, 4000.0);
        final anchor = s.points.first; // top-left, matches drawShapeLabel
        // Pad a little so small labels are easy to grab.
        return Rect.fromLTWH(anchor.dx, anchor.dy, w, fs * 1.4)
            .inflate(6)
            .contains(p);
    }
  }

  /// Parses the encounter scene blob `{"v":1,"shapes":[...]}` into shapes.
  static List<MapShape> _parseSceneShapes(String sceneVectorJson) {
    if (sceneVectorJson.isEmpty) return const [];
    try {
      final decoded = jsonDecode(sceneVectorJson);
      if (decoded is! Map) return const [];
      final list = decoded['shapes'];
      if (list is! List) return const [];
      return [
        for (final e in list)
          if (e is Map) MapShape.fromJson(e.cast<String, dynamic>()),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Serializes committed shapes to the versioned scene blob (`''` when empty).
  String _sceneVectorJson() {
    if (state.shapes.isEmpty) return '';
    return jsonEncode({
      'v': 1,
      'shapes': [for (final s in state.shapes) s.toJson()],
    });
  }

  /// Maps a committed [MapShape] to its projected [ShapeSnapshot] (GM shapes
  /// are filtered out before this is called).
  static ShapeSnapshot _toShapeSnapshot(MapShape s) {
    final flat = <double>[];
    for (final p in s.points) {
      flat
        ..add(p.dx)
        ..add(p.dy);
    }
    return ShapeSnapshot(
      kind: s.kind.index,
      layer: s.layer.index,
      points: flat,
      colorHex: s.colorHex,
      strokeWidth: s.strokeWidth,
      filled: s.filled,
      text: s.text,
      fontSize: s.fontSize,
    );
  }

  // -------------------------------------------------------------------------
  // Tokens
  // -------------------------------------------------------------------------

  /// Assign default positions to combatants that don't have one yet.
  void ensureTokenPositions(List<Combatant> combatants) {
    if (!mounted) return;
    final positions = Map<String, Offset>.from(state.tokenPositions);
    var changed = false;
    var idx = 0;
    for (final c in combatants) {
      if (!positions.containsKey(c.id)) {
        final gs = state.cellSize;
        positions[c.id] = state.gridOffset +
            Offset((idx % 5 + 1.5) * gs, (idx ~/ 5 + 1.5) * gs);
        changed = true;
      }
      idx++;
    }
    if (changed) {
      state = state.copyWith(tokenPositions: positions);
      persistTokenPositions();
    }
  }

  void moveToken(String combatantId, Offset canvasPos) {
    final updated = Map<String, Offset>.from(state.tokenPositions);
    updated[combatantId] = canvasPos;
    state = state.copyWith(tokenPositions: updated);
  }

  /// Trail samples are kept at least this far apart (canvas px): a quarter
  /// cell, so a quick circle still comes out round.
  double get _trailStep => state.cellSize / 4;

  /// Extends the trail while a token is dragged. [from] is where this drag
  /// started; the first update of a drag opens the token's trail, or
  /// continues it from where it landed.
  void dragTokenMove(
    String id,
    Offset p, {
    required Offset from,
    required double radius,
    required Color color,
  }) {
    var m = tokenMoves.value[id];
    if (m == null) {
      m = TokenMove(
        id: id,
        path: [from],
        stops: const [0],
        current: from,
        radius: radius,
        color: color,
      );
    } else if (!m.dragging) {
      m = m.copy(path: [...m.path, from], stops: [...m.stops, m.path.length]);
    }
    final path = (p - m.path.last).distance >= _trailStep
        ? [...m.path, p]
        : m.path;
    _setMove(id, m.copy(path: path, current: p, dragging: true));
  }

  /// Ends a drag at the token's committed position. A drag that landed where
  /// it started (a tap) leaves no stop behind.
  void endTokenMove(String id, Offset landed) {
    final m = tokenMoves.value[id];
    if (m == null || !m.dragging) return;
    if ((landed - m.path[m.stops.last]).distance < 1) {
      _dropLastStop(m);
    } else {
      _setMove(id, m.copy(current: landed, dragging: false));
      _push(_HistoryEntry(tokenId: id));
    }
  }

  /// A player moving their own token on their turn (`move_turn_token`, see
  /// `turn_control_provider.dart`). [via] is every point they walked since
  /// their previous call, so the trail follows the real path instead of
  /// cutting corners between calls; [newLeg] marks the start of a drag — an
  /// undo stop, exactly like the DM's own drags.
  ///
  /// [ack] goes to the players with the resulting trail: the owner stops
  /// showing its own guess once it sees it.
  void applyRemoteMove(
    String id,
    Offset to, {
    List<Offset> via = const [],
    bool newLeg = false,
    MoveAck? ack,
  }) {
    if (!mounted) return;
    final at = state.gridSnap ? _snapToken(id, to) : to;
    final from = state.tokenPositions[id];
    final legs = tokenMoves.value[id]?.stops.length ?? 0;
    if (from != null) _extendTrail(id, from, at, via: via, newLeg: newLeg);
    if ((tokenMoves.value[id]?.stops.length ?? 0) > legs) {
      _push(_HistoryEntry(tokenId: id));
    }
    moveToken(id, at);
    persistTokenPositions();
    _ack(ack);
  }

  void _ack(MoveAck? ack) {
    if (ack == null) return;
    _pendingAck = ack;
    _scheduleTrailSync();
  }

  /// A player's undo: takes back their last drag — the same step the DM's
  /// undo button takes. Without a trail of that token, [fallback] (where the
  /// player thinks that drag began) is used.
  void undoRemoteMove(String id, Offset fallback, {MoveAck? ack}) {
    if (!mounted) return;
    final m = tokenMoves.value[id];
    if (m != null && !m.dragging) {
      undoTokenMove(id);
      // Their undo used up the DM's newest step for this token.
      final i = _history.lastIndexWhere((e) => e.tokenId == id);
      if (i >= 0) {
        _history.removeAt(i);
        undoCount.value = _history.length;
      }
    } else {
      moveToken(id, state.gridSnap ? _snapToken(id, fallback) : fallback);
      persistTokenPositions();
    }
    _ack(ack);
  }

  /// A move from elsewhere has no drag to bracket it: it extends the trail
  /// from [from] to [to] through the points walked on the way ([via]). With
  /// no [via] (an older client, a position-only change) the trail goes
  /// through [to] itself. While the DM is dragging that token its trail is
  /// left alone.
  void _extendTrail(
    String id,
    Offset from,
    Offset to, {
    List<Offset> via = const [],
    bool newLeg = false,
  }) {
    var m = tokenMoves.value[id];
    // The DM is dragging it right now — that trail is the one on screen.
    if (m != null && m.dragging) return;
    if (m == null) {
      final style = trailStyle?.call(id);
      if (style == null) return;
      m = TokenMove(
        id: id,
        path: [from],
        stops: const [0],
        current: from,
        radius: style.radius,
        color: style.color,
      );
    } else if (newLeg) {
      m = m.copy(path: [...m.path, from], stops: [...m.stops, m.path.length]);
    }
    final path = [...m.path];
    // Via points, not the (grid-snapped) positions in between — those would
    // turn a smooth drag into a staircase.
    for (final p in via.isEmpty ? [to] : via) {
      if ((p - path.last).distance >= _trailStep) path.add(p);
    }
    _setMove(id, m.copy(path: path, current: to));
  }

  /// Puts a token back where its last drag started — [id], else the most
  /// recently moved one.
  void undoTokenMove([String? id]) {
    final m = id == null ? lastMove : tokenMoves.value[id];
    if (m == null) return;
    moveToken(m.id, m.path[m.stops.last]);
    persistTokenPositions();
    _dropLastStop(m);
  }

  void _dropLastStop(TokenMove m) {
    final k = m.stops.last;
    _setMove(
      m.id,
      m.stops.length == 1
          ? null
          : m.copy(
              path: m.path.sublist(0, k + 1),
              stops: m.stops.sublist(0, m.stops.length - 1),
              current: m.path[k],
              dragging: false,
            ),
    );
  }

  /// Whole cells combatant [id]'s token covers.
  int tokenSpan(String id) {
    final manual = state.tokenSizeMultipliers[id];
    if (manual != null) return state.grid.spanOf(manual * state.tokenSize);
    final enc = _ref
        .read(combatProvider)
        .encounters
        .where((e) => e.id == encounterId)
        .firstOrNull;
    final c = enc?.combatants.where((c) => c.id == id).firstOrNull;
    if (c?.entityId == null) return 1;
    final entities = _ref.read(entityProvider);
    final entity = entities[c!.entityId!] ??
        _ref
            .read(combatCharactersProvider)
            .where((ch) => ch.entity.id == c.entityId)
            .firstOrNull
            ?.entity;
    return math.max(1, tokenCellSpan(entity, entities).round());
  }

  Offset _snapToken(String id, Offset p) =>
      state.grid.snapToken(p, tokenSpan(id));

  void snapTokenToGrid(String combatantId) {
    final pos = state.tokenPositions[combatantId];
    if (pos == null) return;
    final snapped = _snapToken(combatantId, pos);
    moveToken(combatantId, snapped);
  }

  void setGlobalTokenSize(int size) {
    state = state.copyWith(tokenSize: size.clamp(20, 300));
    _scheduleDrawingsSync();
  }

  void setTokenSizeMultiplier(String combatantId, double multiplier) {
    final updated = Map<String, double>.from(state.tokenSizeMultipliers);
    updated[combatantId] = multiplier.clamp(0.25, 8.0);
    state = state.copyWith(tokenSizeMultipliers: updated);
    _scheduleDrawingsSync();
  }

  /// Persist current token positions to campaign data.
  void persistTokenPositions() {
    if (!mounted) return;
    final tokenPosMap = <String, dynamic>{};
    for (final entry in state.tokenPositions.entries) {
      tokenPosMap[entry.key] = {'x': entry.value.dx, 'y': entry.value.dy};
    }
    _selfWrite(() => _ref.read(combatProvider.notifier).saveMapData(
      encounterId: encounterId,
      tokenPositions: tokenPosMap,
      tokenSizeMultipliers: state.tokenSizeMultipliers,
      tokenSize: state.tokenSize,
    ));
  }

  // -------------------------------------------------------------------------
  // Grid
  // -------------------------------------------------------------------------

  void setGridVisible(bool v) {
    state = state.copyWith(gridVisible: v);
    _persistGridSettings();
    _scheduleDrawingsSync();
  }

  void setGridSnap(bool v) {
    state = state.copyWith(gridSnap: v);
    _persistGridSettings();
  }

  /// Reveal monster/NPC HP to players (bar on map + numeric in sidebar) on
  /// every projection output. Persisted on the encounter; default off.
  void setShowAllHp(bool v) {
    state = state.copyWith(showAllHp: v);
    _persistGridSettings();
    _scheduleDrawingsSync();
  }

  /// Hide the HP bar + condition badge under tokens on the player projection
  /// (name stays). Persisted on the encounter; default off.
  void setHideTokenHud(bool v) {
    state = state.copyWith(hideTokenHud: v);
    _persistGridSettings();
    _scheduleDrawingsSync();
  }

  void setGridCoordinates(bool v) {
    state = state.copyWith(gridCoordinates: v);
    _persistGridSettings();
    _scheduleDrawingsSync();
  }

  void setGridSize(int size) => _applyGrid(size.clamp(10, 300).toDouble());

  /// Exactly [columns] squares across the map — fractional cell and all, so the
  /// grid does not drift off the printed one towards the far edge.
  void setGridColumns(double columns) {
    if (columns <= 0) return;
    _applyGrid((state.canvasWidth / columns).clamp(10.0, 300.0));
  }

  /// [cell] may be fractional; [offset] defaults to the current one.
  void _applyGrid(double cell, [Offset? offset]) {
    _resizeTokensWithGrid(state.cellSize, cell);
    final whole = cell.roundToDouble();
    state = state.copyWith(
      gridSize: whole.toInt(),
      gridCell: (cell - whole).abs() < 0.001 ? 0 : cell,
      gridOffset:
          GridGeometry.wrapOffset(offset ?? state.gridOffset, cell),
    );
    _persistGridSettings();
    _scheduleDrawingsSync();
  }

  /// Tokens keep their size in squares when the square changes. The DM's
  /// screen sizes them from `tokenSize`, the players' from the cell, so the
  /// two only agree while this holds.
  void _resizeTokensWithGrid(double from, double to) {
    if (from <= 0 || (from - to).abs() < 0.001) return;
    final following = (state.tokenSize - from.clamp(20, 300)).abs() <= 1;
    final size = (following ? to : state.tokenSize * to / from)
        .round()
        .clamp(20, 300);
    if (size == state.tokenSize) return;
    state = state.copyWith(tokenSize: size);
    _selfWrite(() => _ref.read(combatProvider.notifier).saveMapData(
          encounterId: encounterId,
          tokenSize: size,
        ));
  }

  // -------------------------------------------------------------------------
  // Grid alignment (draw a square over the map's printed squares)
  // -------------------------------------------------------------------------

  Offset? _alignAnchor;

  void startAlign(Offset p) {
    _alignAnchor = p;
    state = state.copyWith(alignBox: Rect.fromPoints(p, p));
  }

  void updateAlign(Offset p) {
    final a = _alignAnchor;
    if (a == null) return;
    state = state.copyWith(alignBox: Rect.fromPoints(a, p));
  }

  void endAlign() {
    _alignAnchor = null;
    final box = state.alignBox;
    if (box == null) return;
    // A tap or a stray twitch is not a square.
    if (box.width < 8 || box.height < 8) {
      state = state.copyWith(clearAlignBox: true);
      return;
    }
    _alignTo(box);
  }

  void setAlignSquares(int n) {
    state = state.copyWith(alignSquares: n.clamp(1, 40));
    final box = state.alignBox;
    if (box != null) _alignTo(box);
  }

  void _alignTo(Rect box) {
    final g = GridGeometry.fromDrawnSquare(box, state.alignSquares);
    if (g.cell < 10 || g.cell > 300) return;
    if (!state.gridVisible) state = state.copyWith(gridVisible: true);
    _applyGrid(g.cell, g.offset);
  }

  /// Fine tuning: shift the lines by [delta] canvas px.
  void nudgeGrid(Offset delta) =>
      _applyGrid(state.cellSize, state.gridOffset + delta);

  /// Fine tuning: grow / shrink the squares.
  void nudgeCell(double delta) =>
      _applyGrid((state.cellSize + delta).clamp(10.0, 300.0));

  /// Back to whole-pixel squares starting at the map's corner.
  void resetAlignment() {
    state = state.copyWith(clearAlignBox: true);
    _applyGrid(state.cellSize.roundToDouble(), Offset.zero);
  }

  // -------------------------------------------------------------------------
  // Placed pictures
  // -------------------------------------------------------------------------

  /// Decoded bitmaps by path, for the painter. [imageTick] repaints it.
  final Map<String, ui.Image> imageCache = {};
  final ValueNotifier<int> imageTick = ValueNotifier<int>(0);
  final Set<String> _loadingImages = {};

  Future<void> _loadPlacedImages() async {
    for (final path in {for (final i in state.images) i.path}) {
      if (imageCache.containsKey(path) || !_loadingImages.add(path)) continue;
      final img = await _loadImageFromFile(path);
      _loadingImages.remove(path);
      if (!mounted) {
        img?.dispose();
        return;
      }
      if (img == null) continue;
      imageCache[path] = img;
      imageTick.value++;
    }
  }

  static int _imageIdSeq = 0;
  String _newImageId() =>
      'i${DateTime.now().microsecondsSinceEpoch}_${_imageIdSeq++}';

  /// Places the picture at [pathOrRef] in the middle of what the DM is looking
  /// at, about two cells wide, and selects it. False when it cannot be read.
  /// [at] places it there instead (a card dropped on the map).
  Future<bool> addImage(String pathOrRef, {Offset? at}) async {
    final stored = await localizeMapImage(_ref.read, pathOrRef);
    final img = imageCache[stored] ?? await _loadImageFromFile(stored);
    if (img == null || !mounted) return false;
    imageCache[stored] = img;
    final long = state.cellSize * 2;
    final scale = long / math.max(img.width, img.height);
    final w = img.width * scale;
    final h = img.height * scale;
    final canvas =
        Size(state.canvasWidth.toDouble(), state.canvasHeight.toDouble());
    var center = at ??
        (_viewportSize == Size.zero
            ? canvas.center(Offset.zero)
            : screenToCanvas(_viewportSize.center(Offset.zero)));
    center = Offset(center.dx.clamp(0, canvas.width),
        center.dy.clamp(0, canvas.height));
    var image = MapImage(
        id: _newImageId(), path: stored, center: center, width: w, height: h);
    if (state.gridSnap) image = _snapImage(image);
    _record();
    setTool(BattleMapTool.navigate);
    state = state.copyWith(
        images: [...state.images, image], selectedImageId: image.id);
    imageTick.value++;
    _commitImages();
    return true;
  }

  /// Topmost picture under [p]; hidden ones count too (the DM still sees them).
  MapImage? hitImage(Offset p) {
    for (var i = state.images.length - 1; i >= 0; i--) {
      if (state.images[i].contains(p)) return state.images[i];
    }
    return null;
  }

  void selectImage(String? id) {
    if (id == state.selectedImageId) return;
    state = id == null
        ? state.copyWith(clearSelectedImage: true)
        : state.copyWith(selectedImageId: id);
  }

  MapImage _snapImage(MapImage i) {
    final corner = state.grid.snapPoint(i.rect.topLeft);
    return i.copyWith(center: corner + Offset(i.width / 2, i.height / 2));
  }

  /// Opens a drag (move / resize / rotate): one undo step for the whole drag.
  void beginImageEdit() => _record();

  /// Live update while dragging — no persist, no broadcast.
  void updateImage(MapImage next) {
    state = state.copyWith(images: [
      for (final i in state.images) i.id == next.id ? next : i,
    ]);
  }

  /// Ends a drag. [snap] puts a moved picture on the grid when Snap is on. A
  /// drag that changed nothing leaves no undo step behind.
  void endImageEdit({bool snap = false}) {
    if (snap && state.gridSnap) {
      final sel = state.selectedImage;
      if (sel != null) updateImage(_snapImage(sel));
    }
    final before = _history.lastOrNull?.images;
    if (before != null && listEquals(before, state.images)) {
      _history.removeLast();
      undoCount.value = _history.length;
      return;
    }
    _commitImages();
  }

  void _editImage(String id, MapImage Function(MapImage) change) {
    final image = state.images.where((i) => i.id == id).firstOrNull;
    if (image == null) return;
    _record();
    updateImage(change(image));
    _commitImages();
  }

  void toggleImageHidden(String id) =>
      _editImage(id, (i) => i.copyWith(hidden: !i.hidden));

  void toggleImageLocked(String id) =>
      _editImage(id, (i) => i.copyWith(locked: !i.locked));

  /// Draw [id] over the other pictures.
  void bringImageToFront(String id) {
    final image = state.images.where((i) => i.id == id).firstOrNull;
    if (image == null || state.images.last.id == id) return;
    _record();
    state = state.copyWith(images: [
      for (final i in state.images)
        if (i.id != id) i,
      image,
    ]);
    _commitImages();
  }

  void duplicateImage(String id) {
    final image = state.images.where((i) => i.id == id).firstOrNull;
    if (image == null) return;
    final copy = image.copyWith(
      id: _newImageId(),
      center: image.center + Offset(state.cellSize, state.cellSize),
      locked: false,
    );
    _record();
    state = state.copyWith(
        images: [...state.images, copy], selectedImageId: copy.id);
    _commitImages();
  }

  /// The file stays: Undo brings the picture back, and unused media is swept
  /// later.
  void deleteImage(String id) {
    if (!state.images.any((i) => i.id == id)) return;
    _record();
    state = state.copyWith(
      images: [for (final i in state.images) if (i.id != id) i],
      clearSelectedImage: state.selectedImageId == id,
    );
    _commitImages();
  }

  void _commitImages() {
    _persistImages();
    _scheduleDrawingsSync();
  }

  void _persistImages() {
    if (!mounted) return;
    _selfWrite(() => _ref.read(combatProvider.notifier).saveMapImages(
      encounterId: encounterId,
      images: [for (final i in state.images) i.toJson()],
    ));
  }

  void setFeetPerCell(int feet) {
    state = state.copyWith(feetPerCell: feet.clamp(1, 100));
    _persistGridSettings();
    _scheduleDrawingsSync();
  }

  /// 5e diagonal counting rule (index into `DiagonalRule.values`). Drives the
  /// distance labels on rulers/circles DM-side and projects to players.
  void setDiagonalRule(int rule) {
    state = state.copyWith(diagonalRule: rule);
    _persistGridSettings();
    _scheduleDrawingsSync();
  }

  void _persistGridSettings() {
    if (!mounted) return;
    _selfWrite(() => _ref.read(combatProvider.notifier).updateGridSettings(
      encounterId: encounterId,
      gridSize: state.gridSize,
      gridCell: state.gridCell,
      gridOffsetX: state.gridOffset.dx,
      gridOffsetY: state.gridOffset.dy,
      gridVisible: state.gridVisible,
      gridSnap: state.gridSnap,
      showAllHp: state.showAllHp,
      hideTokenHud: state.hideTokenHud,
      gridCoordinates: state.gridCoordinates,
      feetPerCell: state.feetPerCell,
      diagonalRule: state.diagonalRule,
    ));
  }

  bool _writingSelf = false;

  /// Runs one of our own writes to the encounter and marks it as applied, so
  /// neither the synchronous listener nor a later echo re-runs [init] (which
  /// would re-decode every bitmap and drop the undo history).
  void _selfWrite(void Function() write) {
    final was = _writingSelf;
    _writingSelf = true;
    try {
      write();
      _restampFingerprint();
    } finally {
      _writingSelf = was;
    }
  }

  /// Marks the encounter as it is now as applied.
  void _restampFingerprint() {
    final enc = _ref.read(combatProvider).activeEncounter;
    if (enc != null && enc.id == encounterId) _stampFingerprint(enc);
  }

  // -------------------------------------------------------------------------
  // Persistence
  // -------------------------------------------------------------------------

  /// Edit burst'lerini PendingWriteBuffer ile coalesce et. Fog paint
  /// stroke'ları, token drag, grid setting tek tek instant fire ederse
  /// her biri combat_state outbox push'una çıkıyor → mobilde "ard arda
  /// save" görüntüsü. combatTick (500ms) tier'ı multiplayer fog güncellemesi
  /// için snappy kalır.
  void _debouncedAutoSave() {
    if (!mounted) return;
    _ref.read(pendingWriteBufferProvider).schedule(
          key: 'battlemap:$encounterId:save',
          kind: WriteKind.combatTick,
          action: () async {
            if (!mounted) return;
            await save();
          },
        );
  }

  Future<void> save() async {
    if (!mounted) return;
    // Everything is read before the first await: encoding the bitmaps takes a
    // while, and the DM may leave the map in the meantime.
    final combat = _ref.read(combatProvider.notifier);
    final fog = state.fogImage?.clone();
    final annotation = state.annotationImage?.clone();
    final tokenSizeMultipliers = state.tokenSizeMultipliers;
    final tokenSize = state.tokenSize;
    final measurementsJson = state.persistentMeasurements.isEmpty
        ? null
        : jsonEncode(state.persistentMeasurements
            .map((m) => {
                  'type': battleMapToolToTypeString(m.type),
                  'x1': m.start.dx,
                  'y1': m.start.dy,
                  'x2': m.end.dx,
                  'y2': m.end.dy,
                  if (m.colorHex != null) 'c': m.colorHex,
                  'l': m.layer.index,
                  if (m.sweepDeg != null) 's': m.sweepDeg,
                })
            .toList());
    // Pen strokes as vector JSON (reuse StrokeSnapshot's p/c/w/l encoding — the
    // same shape the projection sends). Skip erase + degenerate strokes.
    final keepStrokes =
        state.strokes.where((s) => !s.isErase && s.rawPoints.length >= 2);
    final strokesJson = keepStrokes.isEmpty
        ? null
        : jsonEncode([
            for (final s in keepStrokes)
              StrokeSnapshot(
                points: [for (final p in s.rawPoints) ...[p.dx, p.dy]],
                colorHex: _colorToHex(s.color),
                width: s.width,
                layer: s.layer.index,
              ).toJson(),
          ]);
    // Vector shapes → versioned scene blob `{"v":1,"shapes":[...]}`. Empty
    // string when there are no shapes. (Shapes are the only scene content in
    // Phase 6; walls/lights will add sibling keys later.)
    final sceneVectorJson = _sceneVectorJson();
    final tokenPosMap = <String, dynamic>{};
    for (final entry in state.tokenPositions.entries) {
      tokenPosMap[entry.key] = {'x': entry.value.dx, 'y': entry.value.dy};
    }

    final fogB64 = await _toBase64(fog);
    final annotB64 = await _toBase64(annotation);
    if (!combat.mounted) return;

    void write() {
      combat.saveFogAndAnnotation(
        encounterId: encounterId,
        fogData: fogB64,
        annotationData: annotB64,
        measurementsData: measurementsJson,
        strokesData: strokesJson,
        sceneVectorJson: sceneVectorJson,
      );
      combat.saveMapData(
        encounterId: encounterId,
        tokenPositions: tokenPosMap,
        tokenSizeMultipliers: tokenSizeMultipliers,
        tokenSize: tokenSize,
      );
    }

    mounted ? _selfWrite(write) : write();
  }

  /// PNG of the fog or of the legacy/imported annotation bitmap; disposes
  /// [img] (a clone). Pen strokes are not baked here — they persist as vector
  /// JSON via `strokesData` so each stays individually deletable across reload.
  static Future<String?> _toBase64(ui.Image? img) async {
    if (img == null) return null;
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    if (byteData == null) return null;
    return base64Encode(byteData.buffer.asUint8List());
  }

  // -------------------------------------------------------------------------
  // Coordinate conversion (reads viewTransform directly)
  // -------------------------------------------------------------------------

  Offset screenToCanvas(Offset screenPt) {
    final vt = viewTransform.value;
    return (screenPt - vt.panOffset) / vt.scale;
  }

  Offset canvasToScreen(Offset canvasPt) {
    final vt = viewTransform.value;
    return canvasPt * vt.scale + vt.panOffset;
  }

  // -------------------------------------------------------------------------
  // Helpers
  // -------------------------------------------------------------------------

  static Future<ui.Image?> _base64ToImage(String? b64) async {
    if (b64 == null || b64.isEmpty) return null;
    final completer = Completer<ui.Image>();
    ui.decodeImageFromList(
      Uint8List.fromList(base64Decode(b64)),
      completer.complete,
    );
    return completer.future;
  }

  /// Decodes the background map image. [pathOrRef] may be a local path or a
  /// `dmt-asset://` cloud ref — resolved through [AssetRefResolver] (cloud
  /// refs download + cache on first use) before decoding.
  /// Harita bulutta henüz yoksa (DM'in öbür cihazı yüklemeyi bitirmedi) arka
  /// plan [mediaRetryDelay] aralıklarıyla yeniden denenir; ekran açık kaldıkça
  /// kendiliğinden gelir. Harita o arada değiştiyse bırakılır.
  Future<void> _retryBackground(String mapRef) async {
    if (!AssetRef(mapRef).isContent) return;
    for (var attempt = 0;; attempt++) {
      await Future<void>.delayed(mediaRetryDelay(attempt));
      if (!mounted || state.mapPath != mapRef || state.backgroundImage != null) {
        return;
      }
      final img = await _loadImageFromFile(mapRef);
      if (!mounted || state.mapPath != mapRef) return;
      if (img != null) {
        state = state.copyWith(
          backgroundImage: img,
          canvasWidth: img.width,
          canvasHeight: img.height,
        );
        return;
      }
    }
  }

  Future<ui.Image?> _loadImageFromFile(String pathOrRef) async {
    try {
      final file = await _ref
          .read(assetRefResolverProvider)
          .resolve(AssetRef(pathOrRef));
      if (file == null) return null;
      final bytes = await MediaSeal.readBytes(file);
      final completer = Completer<ui.Image>();
      ui.decodeImageFromList(bytes, completer.complete);
      return await completer.future;
    } catch (_) {
      return null;
    }
  }
}

// ---------------------------------------------------------------------------
// Provider
// ---------------------------------------------------------------------------

final battleMapProvider = StateNotifierProvider.autoDispose
    .family<BattleMapNotifier, BattleMapState, String>((ref, encounterId) {
  return BattleMapNotifier(encounterId, ref);
});

/// [m] as sent to the players: each drag simplified on its own (RDP within
/// 1/50 cell, so the stops — the undo targets — stay exact points),
/// coordinates to 0.1 px. Every push re-sends the whole trail, so this keeps
/// a long turn's payload small; nothing visible is lost.
@visibleForTesting
TrailSnapshot trailSnapshotOf(TokenMove m, {required double gridSize}) {
  final eps = gridSize / 50;
  final path = <Offset>[];
  final stops = <int>[];
  final ends = [...m.stops.skip(1), m.path.length - 1];
  var start = 0;
  for (final end in ends) {
    final leg = simplifyStroke(m.path.sublist(start, end + 1), eps);
    // Every leg starts at a stop; after the first, that stop is the joint
    // already in [path].
    if (path.isEmpty) {
      stops.add(0);
    } else {
      stops.add(path.length - 1);
      leg.removeAt(0);
    }
    path.addAll(leg);
    start = end;
  }
  double r(double v) => (v * 10).roundToDouble() / 10;
  return TrailSnapshot(
    id: m.id,
    points: [
      for (final p in [...path, m.current]) ...[r(p.dx), r(p.dy)],
    ],
    stops: stops,
    colorHex: BattleMapNotifier._colorToHex(m.color),
  );
}

/// One undo step: what the drawings looked like before a change, or (with
/// [tokenId]) "a token was moved".
class _HistoryEntry {
  final List<DrawStroke>? strokes;
  final List<MeasurementMark>? measurements;
  final List<MapShape>? shapes;
  final List<MapImage>? images;
  final _Bitmap? fog;
  _Bitmap? annotation;
  final String? tokenId;

  _HistoryEntry({
    this.strokes,
    this.measurements,
    this.shapes,
    this.images,
    this.fog,
    this.annotation,
    this.tokenId,
  });
}

/// A bitmap being encoded; `png` completes with null when there was none.
class _Bitmap {
  final Future<Uint8List?> png;
  const _Bitmap(this.png);
}

/// A token's movement trail. All positions are canvas-space.
class TokenMove {
  final String id;
  final List<Offset> path; // freehand trail, sampled every half cell
  final List<int> stops; // path index where each drag started — undo targets
  final Offset current; // token's live position
  final double radius;
  final Color color;
  final bool dragging;

  const TokenMove({
    required this.id,
    required this.path,
    required this.stops,
    required this.current,
    required this.radius,
    required this.color,
    this.dragging = false,
  });

  /// Trail as drawn and measured.
  List<Offset> get points => [...path, current];

  TokenMove copy({
    List<Offset>? path,
    List<int>? stops,
    Offset? current,
    bool? dragging,
  }) =>
      TokenMove(
        id: id,
        path: path ?? this.path,
        stops: stops ?? this.stops,
        current: current ?? this.current,
        radius: radius,
        color: color,
        dragging: dragging ?? this.dragging,
      );
}
