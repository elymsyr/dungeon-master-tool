import 'dart:ui' show Offset;

import '../../value_objects/grid_geometry.dart';
import '../../value_objects/map_image.dart';

/// A serializable snapshot of a battle map state, sized for IPC transport
/// to the player sub-window. Excludes ui.Image/Path objects — only file
/// paths, base64 fog bitmap, and primitive token data.
///
/// The DM side rebuilds this snapshot whenever the active battle map
/// projection's underlying combat/battle-map state changes; the player side
/// decodes it once per push and renders.
class BattleMapSnapshot {
  /// Background map image path (loaded from disk in the sub-isolate).
  final String? mapPath;

  /// Pre-rendered fog of war PNG, base64-encoded. Same format the encounter
  /// stores in `Encounter.fogData`. Decoded once on receipt.
  final String? fogDataBase64;

  /// Logical canvas dimensions (used by the player view to scale fog/tokens).
  final int canvasWidth;
  final int canvasHeight;

  /// Grid settings.
  final int gridSize;

  /// Aligned grid: exact cell size (0 = [gridSize]) and first-line offset.
  final double gridCell;
  final double gridOffsetX;
  final double gridOffsetY;

  /// Pictures on the map, bottom to top. Hidden ones are filtered out on the
  /// DM send side, so this list never carries a DM-only image.
  final List<MapImage> images;
  final bool gridVisible;
  final bool gridCoordinates;
  final int feetPerCell;

  /// 5e diagonal counting rule (index into `DiagonalRule.values`, 0 =
  /// euclidean). Mirrored so player distance labels match the DM's.
  final int diagonalRule;

  /// Versioned vector scene blob (walls / lights / AoE / shapes / text —
  /// VTT Phases 3/4/6). Empty = no scene. Carried from `Encounter` so the
  /// player can render the scene client-side. Phase 0 only transports it;
  /// nothing reads it yet.
  final String sceneVectorJson;

  /// When true, monster/NPC HP is revealed to players (HP bar on the map +
  /// numeric in the initiative sidebar). Default false → only `isPlayer`
  /// tokens show HP. Set by the DM's "Show all HP" toggle.
  final bool showAllHp;

  /// When true, the HP bar + condition badge under each token are not drawn
  /// (name stays). Set by the DM's "Clean tokens" toggle.
  final bool hideTokenHud;

  /// Token sizing.
  final int tokenSize;
  final Map<String, double> tokenSizeMultipliers;

  /// All combatants with their canvas-space positions and visual data.
  final List<TokenSnapshot> tokens;

  /// Index of the active turn (-1 if none).
  final int turnIndex;

  /// Committed annotation strokes (the Draw tool). Each stroke is a polyline
  /// in canvas-space coordinates. Erase strokes are NOT projected — the
  /// player only sees what the DM has chosen to reveal.
  final List<StrokeSnapshot> strokes;

  /// Persistent measurement marks (ruler + circle). Active in-progress
  /// measurements are NOT projected — only commit-time state.
  final List<MeasurementSnapshot> measurements;

  /// Committed vector shapes (Phase 6 — rect/line/polygon/text on the
  /// background/object layers). GM-layer shapes are filtered out on the DM
  /// send side, so this list never carries a DM-only shape.
  final List<ShapeSnapshot> shapes;

  /// Movement trails of every token moved this round (the DM's dashed paths
  /// with their distances), least recent first. Hidden tokens' trails are
  /// left out.
  final List<TrailSnapshot> trails;

  /// The last move of a player's own token the DM has applied (migration
  /// 108). The player shows its own optimistic position/trail only until its
  /// latest move is acknowledged here; from then on the DM's state — undos
  /// included — is what it sees.
  final MoveAck? moveAck;

  /// What part of the canvas the player should display, expressed as a
  /// rect in **normalized** 0..1 canvas coordinates `(left, top, w, h)`.
  /// `null` means "fit the entire canvas to the player viewport".
  ///
  /// The player view uses this rect to compute its own scale + offset
  /// (via BoxFit.contain semantics) — so DM and player can have completely
  /// different physical viewport aspect ratios and still mirror in proportion.
  final NormalizedRect? viewportNormalized;

  const BattleMapSnapshot({
    this.mapPath,
    this.fogDataBase64,
    this.canvasWidth = 2048,
    this.canvasHeight = 2048,
    this.gridSize = 50,
    this.gridCell = 0,
    this.gridOffsetX = 0,
    this.gridOffsetY = 0,
    this.images = const [],
    this.gridVisible = false,
    this.gridCoordinates = false,
    this.feetPerCell = 5,
    this.diagonalRule = 0,
    this.sceneVectorJson = '',
    this.showAllHp = false,
    this.hideTokenHud = false,
    this.tokenSize = 50,
    this.tokenSizeMultipliers = const {},
    this.tokens = const [],
    this.turnIndex = -1,
    this.strokes = const [],
    this.measurements = const [],
    this.shapes = const [],
    this.trails = const [],
    this.moveAck,
    this.viewportNormalized,
  });

  /// The grid the player draws and snaps to.
  GridGeometry get grid => GridGeometry(
        gridCell > 0 ? gridCell : gridSize.toDouble(),
        Offset(gridOffsetX, gridOffsetY),
      );

  BattleMapSnapshot copyWith({
    String? mapPath,
    String? fogDataBase64,
    int? canvasWidth,
    int? canvasHeight,
    int? gridSize,
    double? gridCell,
    double? gridOffsetX,
    double? gridOffsetY,
    List<MapImage>? images,
    bool? gridVisible,
    bool? gridCoordinates,
    int? feetPerCell,
    int? diagonalRule,
    String? sceneVectorJson,
    bool? showAllHp,
    bool? hideTokenHud,
    int? tokenSize,
    Map<String, double>? tokenSizeMultipliers,
    List<TokenSnapshot>? tokens,
    int? turnIndex,
    List<StrokeSnapshot>? strokes,
    List<MeasurementSnapshot>? measurements,
    List<ShapeSnapshot>? shapes,
    List<TrailSnapshot>? trails,
    MoveAck? moveAck,
    NormalizedRect? viewportNormalized,
    bool clearViewport = false,
    bool clearFog = false,
    bool clearMapPath = false,
  }) {
    return BattleMapSnapshot(
      mapPath: clearMapPath ? null : (mapPath ?? this.mapPath),
      fogDataBase64: clearFog ? null : (fogDataBase64 ?? this.fogDataBase64),
      canvasWidth: canvasWidth ?? this.canvasWidth,
      canvasHeight: canvasHeight ?? this.canvasHeight,
      gridSize: gridSize ?? this.gridSize,
      gridCell: gridCell ?? this.gridCell,
      gridOffsetX: gridOffsetX ?? this.gridOffsetX,
      gridOffsetY: gridOffsetY ?? this.gridOffsetY,
      images: images ?? this.images,
      gridVisible: gridVisible ?? this.gridVisible,
      gridCoordinates: gridCoordinates ?? this.gridCoordinates,
      feetPerCell: feetPerCell ?? this.feetPerCell,
      diagonalRule: diagonalRule ?? this.diagonalRule,
      sceneVectorJson: sceneVectorJson ?? this.sceneVectorJson,
      showAllHp: showAllHp ?? this.showAllHp,
      hideTokenHud: hideTokenHud ?? this.hideTokenHud,
      tokenSize: tokenSize ?? this.tokenSize,
      tokenSizeMultipliers: tokenSizeMultipliers ?? this.tokenSizeMultipliers,
      tokens: tokens ?? this.tokens,
      turnIndex: turnIndex ?? this.turnIndex,
      strokes: strokes ?? this.strokes,
      measurements: measurements ?? this.measurements,
      shapes: shapes ?? this.shapes,
      trails: trails ?? this.trails,
      moveAck: moveAck ?? this.moveAck,
      viewportNormalized: clearViewport
          ? null
          : (viewportNormalized ?? this.viewportNormalized),
    );
  }

  /// Schema version — F7+ schema_version'lama:
  /// - v1: ham filesystem path veya AssetRef (mixed).
  /// - v2: yalnız AssetRef. Player tarafı v1'i okur ve resolver fallback
  ///   yapar, ama yeni write'lar v2 hedefler.
  /// - v3: additive `sceneVectorJson` (vector scene blob). Tolerant — older
  ///   rows/clients omit it and `fromJson` defaults to ''.
  /// - v4: additive `shapes` (typed vector shapes — Phase 6). Tolerant —
  ///   older rows/clients omit it and `fromJson` defaults to `[]`.
  /// - v5: additive `trail` (token movement trail) and `moveAck`. Tolerant —
  ///   older clients ignore them, missing means none.
  /// - v6: `trails` (every token moved this round) replaces `trail`. A v5
  ///   client shows no trails.
  /// - v7: additive `gridCell` / `gridOffsetX` / `gridOffsetY` (aligned grid)
  ///   and `images`. Older clients draw the rounded `gridSize` grid from the
  ///   corner and show no images.
  static const int schemaVersion = 7;

  Map<String, dynamic> toJson() => {
        '_v': schemaVersion,
        if (mapPath != null) 'mapPath': mapPath,
        if (fogDataBase64 != null) 'fogDataBase64': fogDataBase64,
        'canvasWidth': canvasWidth,
        'canvasHeight': canvasHeight,
        'gridSize': gridSize,
        if (gridCell > 0) 'gridCell': gridCell,
        if (gridOffsetX != 0) 'gridOffsetX': gridOffsetX,
        if (gridOffsetY != 0) 'gridOffsetY': gridOffsetY,
        if (images.isNotEmpty)
          'images': [for (final i in images) i.toJson()],
        'gridVisible': gridVisible,
        if (gridCoordinates) 'gridCoordinates': gridCoordinates,
        'feetPerCell': feetPerCell,
        if (diagonalRule != 0) 'diagonalRule': diagonalRule,
        if (sceneVectorJson.isNotEmpty) 'sceneVectorJson': sceneVectorJson,
        if (showAllHp) 'showAllHp': showAllHp,
        if (hideTokenHud) 'hideTokenHud': hideTokenHud,
        'tokenSize': tokenSize,
        'tokenSizeMultipliers': tokenSizeMultipliers,
        'tokens': tokens.map((t) => t.toJson()).toList(),
        'turnIndex': turnIndex,
        if (strokes.isNotEmpty)
          'strokes': strokes.map((s) => s.toJson()).toList(),
        if (measurements.isNotEmpty)
          'measurements': measurements.map((m) => m.toJson()).toList(),
        if (shapes.isNotEmpty) 'shapes': shapes.map((s) => s.toJson()).toList(),
        if (trails.isNotEmpty)
          'trails': [for (final t in trails) t.toJson()],
        if (moveAck != null) 'moveAck': moveAck!.toJson(),
        if (viewportNormalized != null)
          'viewportNormalized': viewportNormalized!.toJson(),
      };

  factory BattleMapSnapshot.fromJson(Map<String, dynamic> json) {
    return BattleMapSnapshot(
      mapPath: json['mapPath'] as String?,
      fogDataBase64: json['fogDataBase64'] as String?,
      canvasWidth: json['canvasWidth'] as int? ?? 2048,
      canvasHeight: json['canvasHeight'] as int? ?? 2048,
      gridSize: json['gridSize'] as int? ?? 50,
      gridCell: (json['gridCell'] as num?)?.toDouble() ?? 0,
      gridOffsetX: (json['gridOffsetX'] as num?)?.toDouble() ?? 0,
      gridOffsetY: (json['gridOffsetY'] as num?)?.toDouble() ?? 0,
      images: MapImage.parseList(json['images']),
      gridVisible: json['gridVisible'] as bool? ?? false,
      gridCoordinates: json['gridCoordinates'] as bool? ?? false,
      feetPerCell: json['feetPerCell'] as int? ?? 5,
      diagonalRule: json['diagonalRule'] as int? ?? 0,
      sceneVectorJson: json['sceneVectorJson'] as String? ?? '',
      showAllHp: json['showAllHp'] as bool? ?? false,
      hideTokenHud: json['hideTokenHud'] as bool? ?? false,
      tokenSize: json['tokenSize'] as int? ?? 50,
      tokenSizeMultipliers:
          (json['tokenSizeMultipliers'] as Map?)?.map(
                (k, v) => MapEntry(k as String, (v as num).toDouble()),
              ) ??
              const {},
      tokens: (json['tokens'] as List?)
              ?.map((e) => TokenSnapshot.fromJson((e as Map).cast<String, dynamic>()))
              .toList() ??
          const [],
      turnIndex: json['turnIndex'] as int? ?? -1,
      strokes: (json['strokes'] as List?)
              ?.map((e) => StrokeSnapshot.fromJson(
                  (e as Map).cast<String, dynamic>()))
              .toList() ??
          const [],
      measurements: (json['measurements'] as List?)
              ?.map((e) => MeasurementSnapshot.fromJson(
                  (e as Map).cast<String, dynamic>()))
              .toList() ??
          const [],
      shapes: (json['shapes'] as List?)
              ?.map((e) =>
                  ShapeSnapshot.fromJson((e as Map).cast<String, dynamic>()))
              .toList() ??
          const [],
      trails: TrailSnapshot.parseList(json['trails']),
      moveAck: MoveAck.tryParse(json['moveAck']),
      viewportNormalized: json['viewportNormalized'] != null
          ? NormalizedRect.fromJson(
              (json['viewportNormalized'] as Map).cast<String, dynamic>())
          : null,
    );
  }
}

/// "The DM has applied the owner's moves of token [id] up to [seq]."
class MoveAck {
  final String id;
  final int seq;

  const MoveAck({required this.id, required this.seq});

  Map<String, dynamic> toJson() => {'i': id, 's': seq};

  static MoveAck? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['i'], seq = json['s'];
    if (id is! String || seq is! num) return null;
    return MoveAck(id: id, seq: seq.toInt());
  }

  @override
  bool operator ==(Object other) =>
      other is MoveAck && other.id == id && other.seq == seq;

  @override
  int get hashCode => Object.hash(id, seq);
}

/// A token's movement trail. [points] is a flat `[x0,y0,...]` canvas-space
/// path ending at the token; [stops] are the point indexes where each move
/// began — the undo targets, latest last.
class TrailSnapshot {
  final String id;
  final List<double> points;
  final List<int> stops;
  final String colorHex;

  const TrailSnapshot({
    required this.id,
    required this.points,
    this.stops = const [],
    this.colorHex = '#ffffff',
  });

  Map<String, dynamic> toJson() => {
        'i': id,
        'p': points,
        if (stops.isNotEmpty) 's': stops,
        'c': colorHex,
      };

  /// Every well-formed trail in [json]; the rest are dropped.
  static List<TrailSnapshot> parseList(Object? json) => [
        if (json is List)
          for (final e in json) ?tryParse(e),
      ];

  /// Null for anything malformed — a bad trail is dropped, never fatal.
  static TrailSnapshot? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['i'], p = json['p'], s = json['s'];
    if (id is! String || p is! List || p.any((e) => e is! num)) return null;
    final points = [for (final e in p) (e as num).toDouble()];
    if (points.length < 4 || points.length.isOdd) return null;
    final n = points.length ~/ 2;
    return TrailSnapshot(
      id: id,
      points: points,
      stops: [
        if (s is List)
          for (final e in s)
            if (e is num && e >= 0 && e < n) e.toInt(),
      ],
      colorHex: json['c'] as String? ?? '#ffffff',
    );
  }

  @override
  bool operator ==(Object other) =>
      other is TrailSnapshot &&
      other.id == id &&
      other.colorHex == colorHex &&
      _listEq(other.points, points) &&
      _listEq(other.stops, stops);

  @override
  int get hashCode => Object.hash(id, colorHex, points.length, stops.length);

  static bool _listEq<T>(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// JSON-clean polyline stroke. The DM rebuilds these from `DrawStroke.rawPoints`
/// when the user finishes a draw gesture.
class StrokeSnapshot {
  /// Flat point list — `[x0, y0, x1, y1, ...]` in canvas-space coordinates.
  /// Flat encoding keeps the JSON payload smaller than nested arrays.
  final List<double> points;
  final String colorHex;
  final double width;
  final int layer;

  const StrokeSnapshot({
    required this.points,
    this.colorHex = '#ff0000',
    this.width = 4,
    this.layer = 1, // ShapeLayer.object index
  });

  Map<String, dynamic> toJson() => {
        'p': points,
        'c': colorHex,
        'w': width,
        'l': layer,
      };

  factory StrokeSnapshot.fromJson(Map<String, dynamic> json) => StrokeSnapshot(
        points: (json['p'] as List).map((e) => (e as num).toDouble()).toList(),
        colorHex: json['c'] as String? ?? '#ff0000',
        width: (json['w'] as num?)?.toDouble() ?? 4,
        layer: (json['l'] as num?)?.toInt() ?? 1,
      );
}

/// JSON-clean measurement / AoE template. Two endpoints in canvas space
/// (origin → far point). [type] is `'ruler'`, `'circle'`, or an AoE shape
/// (`'cone'`/`'line'`/`'aoeCircle'`/`'square'`/`'sector'`). [colorHex] is the AoE fill
/// color — null for plain rulers/circles (painted with their fixed colors).
class MeasurementSnapshot {
  final String type;
  final double x1;
  final double y1;
  final double x2;
  final double y2;
  final String? colorHex;
  final int layer;

  /// Sector sweep angle in degrees (`'sector'` type only); null otherwise.
  final double? sweepDeg;

  const MeasurementSnapshot({
    required this.type,
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
    this.colorHex,
    this.layer = 1, // ShapeLayer.object index
    this.sweepDeg,
  });

  Map<String, dynamic> toJson() => {
        't': type,
        'a': [x1, y1],
        'b': [x2, y2],
        if (colorHex != null) 'c': colorHex,
        'l': layer,
        if (sweepDeg != null) 's': sweepDeg,
      };

  factory MeasurementSnapshot.fromJson(Map<String, dynamic> json) {
    final a = (json['a'] as List).map((e) => (e as num).toDouble()).toList();
    final b = (json['b'] as List).map((e) => (e as num).toDouble()).toList();
    return MeasurementSnapshot(
      type: json['t'] as String,
      x1: a[0],
      y1: a[1],
      x2: b[0],
      y2: b[1],
      colorHex: json['c'] as String?,
      layer: (json['l'] as num?)?.toInt() ?? 1,
      sweepDeg: (json['s'] as num?)?.toDouble(),
    );
  }
}

/// JSON-clean vector shape (Phase 6). Mirrors `MapShape` minus the GM layer
/// (filtered out before projection). [kind]/[layer] are stable enum indexes
/// (`ShapeKind` / `ShapeLayer`); [points] is a flat `[x0,y0,...]` canvas-space
/// list. [text]/[fontSize] are populated only for the text kind.
class ShapeSnapshot {
  final int kind;
  final int layer;
  final List<double> points;
  final String colorHex;
  final double strokeWidth;
  final bool filled;
  final String? text;
  final double? fontSize;

  const ShapeSnapshot({
    required this.kind,
    required this.layer,
    required this.points,
    this.colorHex = '#ffca28',
    this.strokeWidth = 2,
    this.filled = false,
    this.text,
    this.fontSize,
  });

  Map<String, dynamic> toJson() => {
        'k': kind,
        'l': layer,
        'p': points,
        'c': colorHex,
        'w': strokeWidth,
        if (filled) 'f': true,
        if (text != null) 't': text,
        if (fontSize != null) 'fs': fontSize,
      };

  factory ShapeSnapshot.fromJson(Map<String, dynamic> json) => ShapeSnapshot(
        kind: (json['k'] as num?)?.toInt() ?? 0,
        layer: (json['l'] as num?)?.toInt() ?? 1,
        points: (json['p'] as List?)
                ?.map((e) => (e as num).toDouble())
                .toList() ??
            const [],
        colorHex: json['c'] as String? ?? '#ffca28',
        strokeWidth: (json['w'] as num?)?.toDouble() ?? 2,
        filled: json['f'] as bool? ?? false,
        text: json['t'] as String?,
        fontSize: (json['fs'] as num?)?.toDouble(),
      );
}

/// JSON-clean rect in normalized 0..1 coordinates. Used for cross-isolate
/// viewport sync — `dart:ui` Rect isn't directly JSON-serializable in a
/// stable way across the isolate boundary, so we use a primitive struct.
class NormalizedRect {
  final double left;
  final double top;
  final double width;
  final double height;

  const NormalizedRect({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  Map<String, dynamic> toJson() => {
        'l': left,
        't': top,
        'w': width,
        'h': height,
      };

  factory NormalizedRect.fromJson(Map<String, dynamic> json) => NormalizedRect(
        left: (json['l'] as num).toDouble(),
        top: (json['t'] as num).toDouble(),
        width: (json['w'] as num).toDouble(),
        height: (json['h'] as num).toDouble(),
      );
}

class TokenSnapshot {
  final String id;
  final String name;
  final double x;
  final double y;
  final String? imagePath;

  /// Hex color (e.g. '#aabbcc') for the token border / fill fallback.
  final String colorHex;

  /// True for player-controlled tokens (rendered with HP visible).
  final bool isPlayer;

  /// Combat stats — used by the player-window initiative side panel.
  final int hp;
  final int maxHp;
  final int init;

  /// Active conditions with their remaining turn counts. `turns == null`
  /// means an indefinite/passive condition.
  final List<ConditionSnapshot> conditions;

  /// [name]'in SRD içerik çevirisi kapsamı (kartın kategori slug'ı) — ad
  /// hâlâ kaynak kartın adıysa dolu, DM'in verdiği adda null. Ad İngilizce
  /// gider; her alıcı kendi dilinde çevirir (docs/srd-tr ROADMAP Faz 6).
  final String? nameScope;

  const TokenSnapshot({
    required this.id,
    required this.name,
    required this.x,
    required this.y,
    this.imagePath,
    this.colorHex = '#888888',
    this.isPlayer = false,
    this.hp = 0,
    this.maxHp = 0,
    this.init = 0,
    this.conditions = const [],
    this.nameScope,
  });

  /// Backwards-compat helper used by older call sites that only need names.
  List<String> get conditionNames => [for (final c in conditions) c.name];

  /// Same token at another canvas position.
  TokenSnapshot movedTo(double x, double y) => TokenSnapshot(
        id: id,
        name: name,
        x: x,
        y: y,
        imagePath: imagePath,
        colorHex: colorHex,
        isPlayer: isPlayer,
        hp: hp,
        maxHp: maxHp,
        init: init,
        conditions: conditions,
        nameScope: nameScope,
      );

  /// Adı ve durum adları [tr] (scope, İngilizce → gösterilecek) ile çevrilmiş
  /// kopya — alıcı tarafta, yalnızca görüntü için. Durumların kapsamı
  /// `condition` kategorisidir.
  TokenSnapshot localized(String Function(String scope, String en) tr) =>
      TokenSnapshot(
        id: id,
        name: nameScope == null ? name : tr(nameScope!, name),
        x: x,
        y: y,
        imagePath: imagePath,
        colorHex: colorHex,
        isPlayer: isPlayer,
        hp: hp,
        maxHp: maxHp,
        init: init,
        conditions: [
          for (final c in conditions)
            ConditionSnapshot(
              name: tr('condition', c.name),
              turns: c.turns,
              imagePath: c.imagePath,
            ),
        ],
        nameScope: nameScope,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'x': x,
        'y': y,
        if (imagePath != null) 'imagePath': imagePath,
        'colorHex': colorHex,
        'isPlayer': isPlayer,
        'hp': hp,
        'maxHp': maxHp,
        'init': init,
        'conditions': conditions.map((c) => c.toJson()).toList(),
        if (nameScope != null) 'nameScope': nameScope,
      };

  factory TokenSnapshot.fromJson(Map<String, dynamic> json) => TokenSnapshot(
        id: json['id'] as String,
        name: json['name'] as String,
        x: (json['x'] as num).toDouble(),
        y: (json['y'] as num).toDouble(),
        imagePath: json['imagePath'] as String?,
        colorHex: json['colorHex'] as String? ?? '#888888',
        isPlayer: json['isPlayer'] as bool? ?? false,
        hp: (json['hp'] as num?)?.toInt() ?? 0,
        maxHp: (json['maxHp'] as num?)?.toInt() ?? 0,
        init: (json['init'] as num?)?.toInt() ?? 0,
        nameScope: json['nameScope'] as String?,
        conditions: (json['conditions'] as List?)
                ?.map((e) =>
                    ConditionSnapshot.fromJson((e as Map).cast<String, dynamic>()))
                .toList() ??
            // Legacy payload used a flat string list under `conditionNames`.
            ((json['conditionNames'] as List?)
                    ?.map((e) => ConditionSnapshot(name: e as String))
                    .toList() ??
                const []),
      );
}

/// One active combat condition projected to the player. `turns == null`
/// for indefinite conditions; otherwise it's the remaining round count.
class ConditionSnapshot {
  final String name;
  final int? turns;
  /// Absolute path to the condition entity's first image, if any. Loaded
  /// once on the player side and cached so condition badges show their
  /// art.
  final String? imagePath;

  const ConditionSnapshot({required this.name, this.turns, this.imagePath});

  Map<String, dynamic> toJson() => {
        'n': name,
        if (turns != null) 't': turns,
        if (imagePath != null) 'i': imagePath,
      };

  factory ConditionSnapshot.fromJson(Map<String, dynamic> json) =>
      ConditionSnapshot(
        name: json['n'] as String? ?? json['name'] as String? ?? '',
        turns: (json['t'] as num?)?.toInt(),
        imagePath: json['i'] as String?,
      );
}
