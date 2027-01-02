import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../domain/entities/mind_map.dart';
import '../../theme/dm_tool_colors.dart';
import '../../utils/stroke_path.dart';
import 'mind_map_notifier.dart';

export '../../utils/stroke_path.dart';

/// Paints the mind map background grid, workspaces, connection edges,
/// and LOD template rectangles at extreme zoom-out.
///
/// Repaint is triggered by [edgeTick] ValueNotifier — avoids Riverpod rebuilds
/// during node drag or edge creation.
class MindMapPainter extends CustomPainter {
  final MindMapState mapState;
  final double scale;
  final Rect viewportRect;
  final DmToolColors palette;
  final String? connectingFromId;
  final Offset? connectingToCanvas;
  final int lodZone;
  final Map<String, Offset> dragOverrides;

  // -----------------------------------------------------------------------
  // Static caches — survive painter reconstruction across frames
  // -----------------------------------------------------------------------
  static final _colorCache = <String, Color>{};
  static final _wsLabelCache = <String, TextPainter>{};
  static final _dashedRectCache = <(Rect, double), ui.Vertices>{};
  static final _nodeLabelCache = <String, TextPainter>{};
  static List<MindMapNode>? _lastNodes;

  /// M3: node-list identity aynı kalsa bile zoom (fontSize/maxW key'leri)
  /// cache'leri sınırsız şişirebilir.
  /// Tavan aşılınca düz clear — re-layout ucuz, LRU defteri tutmaya değmez.
  static const int _cacheCap = 600;

  // F6: nodeMap identity cache. Rebuilds only when node list reference
  // changes (CRUD/undo). During drag, only entries for dragged ids get
  // overridden — no O(N) rebuild per paint at 60fps.
  static List<MindMapNode>? _nmNodesRef;
  static Map<String, (double, double, double, double)>? _nmCache;

  MindMapPainter({
    required this.mapState,
    required this.scale,
    required this.viewportRect,
    required this.palette,
    this.connectingFromId,
    this.connectingToCanvas,
    this.lodZone = 0,
    this.dragOverrides = const {},
    super.repaint,
  });

  /// Clear label and path caches when the node list changes structurally.
  void _checkCacheValidity() {
    if (!identical(_lastNodes, mapState.nodes)) {
      _lastNodes = mapState.nodes;
      _wsLabelCache.clear();
      _dashedRectCache.clear();
      _nodeLabelCache.clear();
      // F6: nodeMap cache shares the same invalidation point.
      _nmNodesRef = null;
      _nmCache = null;
      return;
    }
    // M3: identity değişmeden zoom/drag varyasyonu cache'leri şişirebilir —
    // tavan aşılınca temizle (uzun oturumda bellek sızıntısı önlemi).
    if (_nodeLabelCache.length > _cacheCap ||
        _wsLabelCache.length > _cacheCap ||
        _dashedRectCache.length > _cacheCap) {
      _wsLabelCache.clear();
      _dashedRectCache.clear();
      _nodeLabelCache.clear();
    }
  }

  /// F6: lazily build the (id → x,y,w,h) snapshot once per node-list
  /// identity, then apply drag overrides on top. Avoids the O(N) loop
  /// inside [_paintEdges] on every 60fps drag tick.
  Map<String, (double, double, double, double)> _buildEdgeNodeMap() {
    var base = _nmCache;
    if (!identical(_nmNodesRef, mapState.nodes) || base == null) {
      _nmNodesRef = mapState.nodes;
      base = {
        for (final n in mapState.nodes) n.id: (n.x, n.y, n.width, n.height),
      };
      _nmCache = base;
    }
    if (dragOverrides.isEmpty) return base;
    // Apply overrides on top — only dragged ids deviate.
    final merged = Map<String, (double, double, double, double)>.of(base);
    for (final entry in dragOverrides.entries) {
      final prev = base[entry.key];
      if (prev == null) continue;
      merged[entry.key] = (entry.value.dx, entry.value.dy, prev.$3, prev.$4);
    }
    return merged;
  }

  @override
  void paint(Canvas canvas, Size size) {
    _checkCacheValidity();
    _paintGrid(canvas);
    _paintWorkspaces(canvas);
    _paintEdges(canvas);
    _paintConnectingDraft(canvas);
    if (lodZone == 2) _paintLodTemplates(canvas);
  }

  // -------------------------------------------------------------------------
  // Grid
  // -------------------------------------------------------------------------

  void _paintGrid(Canvas canvas) {
    if (scale < 0.12) return;

    final useMajorOnly = scale < 0.5;
    final cellSize = useMajorOnly ? 200.0 : 50.0;
    final alpha = (useMajorOnly ? 0.25 : 0.15) * math.min(1.0, (scale - 0.12) / 0.2);

    final paint = Paint()
      ..color = palette.sidebarDivider.withValues(alpha: alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5;

    final startX = (viewportRect.left / cellSize).floor() * cellSize;
    final startY = (viewportRect.top / cellSize).floor() * cellSize;
    final endX = (viewportRect.right / cellSize).ceil() * cellSize;
    final endY = (viewportRect.bottom / cellSize).ceil() * cellSize;

    // One path: a line of its own is a draw of its own, and there are dozens.
    final lines = Path();
    for (var x = startX; x <= endX; x += cellSize) {
      lines
        ..moveTo(x, viewportRect.top)
        ..lineTo(x, viewportRect.bottom);
    }
    for (var y = startY; y <= endY; y += cellSize) {
      lines
        ..moveTo(viewportRect.left, y)
        ..lineTo(viewportRect.right, y);
    }
    canvas.drawPath(lines, paint);
  }

  // -------------------------------------------------------------------------
  // Workspaces (dashed border + semi-transparent fill + label)
  // -------------------------------------------------------------------------

  void _paintWorkspaces(Canvas canvas) {
    for (final node in mapState.nodes.where((n) => n.nodeType == 'workspace')) {
      final rect = Rect.fromCenter(
        center: Offset(node.x, node.y),
        width: node.width,
        height: node.height,
      );

      // Viewport culling
      if (!viewportRect.overlaps(rect.inflate(50))) continue;

      final color = _parseHexColor(node.color);
      final isSelected = node.id == mapState.selectedNodeId;

      // Semi-transparent fill
      canvas.drawRect(
        rect,
        Paint()..color = color.withValues(alpha: 0.12),
      );

      // Dashed border
      final strokeWidth = isSelected ? 4.0 : 3.0;
      final borderColor = isSelected ? palette.lineSelected : color;
      _drawDashedRect(canvas, rect, borderColor, strokeWidth);

      // Label at top-left (cached TextPainter)
      final fontSize = (14 / scale).clamp(10.0, 60.0);
      final maxW = rect.width - 16 / scale;
      final cacheKey = '${node.label}_${fontSize.toStringAsFixed(1)}_${maxW.toStringAsFixed(0)}';
      final tp = _wsLabelCache.putIfAbsent(cacheKey, () => TextPainter(
        text: TextSpan(
          text: node.label,
          style: TextStyle(
            color: color,
            fontSize: fontSize,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: maxW));
      tp.paint(canvas, rect.topLeft + Offset(8 / scale, 6 / scale));
    }
  }

  /// The dashes as ready triangles: as a path, the raster thread worked out the
  /// outline of every dash again in every frame.
  void _drawDashedRect(Canvas canvas, Rect rect, Color color, double strokeWidth) {
    final dashes = _dashedRectCache.putIfAbsent((rect, strokeWidth), () {
      const dash = 10.0, gap = 6.0;
      final h = strokeWidth / 2;
      final points = <Offset>[];
      void box(Rect r) => points.addAll([
        r.topLeft, r.topRight, r.bottomLeft, //
        r.topRight, r.bottomRight, r.bottomLeft,
      ]);
      for (var x = rect.left; x < rect.right; x += dash + gap) {
        final end = math.min(x + dash, rect.right);
        box(Rect.fromLTRB(x, rect.top - h, end, rect.top + h));
        box(Rect.fromLTRB(x, rect.bottom - h, end, rect.bottom + h));
      }
      for (var y = rect.top; y < rect.bottom; y += dash + gap) {
        final end = math.min(y + dash, rect.bottom);
        box(Rect.fromLTRB(rect.left - h, y, rect.left + h, end));
        box(Rect.fromLTRB(rect.right - h, y, rect.right + h, end));
      }
      return ui.Vertices(ui.VertexMode.triangles, points);
    });
    canvas.drawVertices(dashes, BlendMode.dst, Paint()..color = color);
  }

  Path _createDashedPath(Path source, double dashLen, double gapLen) {
    final result = Path();
    for (final metric in source.computeMetrics()) {
      var distance = 0.0;
      var draw = true;
      while (distance < metric.length) {
        final segLen = math.min(draw ? dashLen : gapLen, metric.length - distance);
        if (draw) {
          result.addPath(
            metric.extractPath(distance, distance + segLen),
            Offset.zero,
          );
        }
        distance += segLen;
        draw = !draw;
      }
    }
    return result;
  }

  Color _parseHexColor(String hex) {
    return _colorCache.putIfAbsent(hex, () {
      var h = hex.replaceAll('#', '');
      if (h.length == 6) h = 'FF$h';
      return Color(int.parse(h, radix: 16));
    });
  }

  // -------------------------------------------------------------------------
  // Edges
  // -------------------------------------------------------------------------

  void _paintEdges(Canvas canvas) {
    if (mapState.edges.isEmpty) return;

    final nodeMap = _buildEdgeNodeMap();

    for (final edge in mapState.edges) {
      final src = nodeMap[edge.sourceId];
      final tgt = nodeMap[edge.targetId];
      if (src == null || tgt == null) continue;

      final srcCenter = Offset(src.$1, src.$2);
      final tgtCenter = Offset(tgt.$1, tgt.$2);

      // Skip edges fully outside viewport (inflate accounts for curve bulge)
      final edgeBounds = Rect.fromPoints(srcCenter, tgtCenter).inflate(60);
      if (!viewportRect.overlaps(edgeBounds)) continue;

      final isSelected = edge.id == mapState.selectedEdgeId;
      final paint = Paint()
        ..color = isSelected
            ? palette.tabIndicator
            : palette.tabText.withValues(alpha: 0.45)
        ..strokeWidth = isSelected ? 2.0 : 1.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;

      final path = _bezierPath(srcCenter, tgtCenter);
      canvas.drawPath(path, paint);
    }
  }

  Path _bezierPath(Offset src, Offset tgt) {
    // Smooth S-curve: control points offset along the dominant axis
    final dx = (tgt.dx - src.dx).abs();
    final dy = (tgt.dy - src.dy).abs();
    final spread = (math.max(dx, dy) * 0.4).clamp(30.0, 200.0);

    // Horizontal-dominant: offset control points horizontally
    // Vertical-dominant: offset control points vertically
    final horizontal = dx >= dy;

    return Path()
      ..moveTo(src.dx, src.dy)
      ..cubicTo(
        horizontal ? src.dx + spread : src.dx,
        horizontal ? src.dy : src.dy + spread,
        horizontal ? tgt.dx - spread : tgt.dx,
        horizontal ? tgt.dy : tgt.dy - spread,
        tgt.dx,
        tgt.dy,
      );
  }

  // -------------------------------------------------------------------------
  // Connecting draft (dashed line from source to cursor)
  // -------------------------------------------------------------------------

  void _paintConnectingDraft(Canvas canvas) {
    final fromId = connectingFromId;
    final toPos = connectingToCanvas;
    if (fromId == null || toPos == null) return;

    final src = mapState.nodes.where((n) => n.id == fromId).firstOrNull;
    if (src == null) return;

    final override = dragOverrides[fromId];
    final srcCenter = override ?? Offset(src.x, src.y);
    final paint = Paint()
      ..color = palette.tabIndicator.withValues(alpha: 0.75)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final total = (toPos - srcCenter).distance;
    if (total < 1) return;

    final linePath = Path()
      ..moveTo(srcCenter.dx, srcCenter.dy)
      ..lineTo(toPos.dx, toPos.dy);
    final dashedPath = _createDashedPath(linePath, 8.0, 4.0);
    canvas.drawPath(dashedPath, paint);
  }

  // -------------------------------------------------------------------------
  // LOD zone 2 — simplified template rectangles (no widgets)
  // -------------------------------------------------------------------------

  void _paintLodTemplates(Canvas canvas) {
    for (final node in mapState.nodes.where((n) => n.nodeType != 'workspace')) {
      final rect = Rect.fromCenter(
        center: Offset(node.x, node.y),
        width: node.width,
        height: node.height,
      );

      // Viewport culling
      if (!viewportRect.overlaps(rect.inflate(50))) continue;

      // Background
      final bgColor = switch (node.nodeType) {
        'note' => palette.nodeBgNote,
        'entity' => palette.nodeBgEntity,
        'image' => palette.canvasBg.withValues(alpha: 0.5),
        _ => palette.tabBg,
      };
      canvas.drawRect(rect, Paint()..color = bgColor);

      // Border
      final isSelected = node.id == mapState.selectedNodeId;
      if (isSelected) {
        canvas.drawRect(
          rect,
          Paint()
            ..color = palette.lineSelected
            ..strokeWidth = 2.0
            ..style = PaintingStyle.stroke,
        );
      }

      // Label — cached TextPainter
      final fontSize = (13 / scale).clamp(8.0, 60.0);
      final maxW = rect.width - 8 / scale;
      final textColor = palette.nodeTextOn(bgColor);
      final cacheKey = '${node.label}_${fontSize.toStringAsFixed(1)}_${maxW.toStringAsFixed(0)}_${textColor.toARGB32()}';
      final tp = _nodeLabelCache.putIfAbsent(cacheKey, () => TextPainter(
        text: TextSpan(
          text: node.label,
          style: TextStyle(
            color: textColor,
            fontSize: fontSize,
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '...',
      )..layout(maxWidth: maxW));
      tp.paint(
        canvas,
        rect.topLeft + Offset(4 / scale, 4 / scale),
      );
    }
  }

  // -------------------------------------------------------------------------
  // shouldRepaint
  // -------------------------------------------------------------------------

  @override
  bool shouldRepaint(covariant MindMapPainter old) {
    return old.mapState != mapState ||
        old.scale != scale ||
        old.viewportRect != viewportRect ||
        old.connectingFromId != connectingFromId ||
        old.connectingToCanvas != connectingToCanvas ||
        old.lodZone != lodZone ||
        old.dragOverrides != dragOverrides;
  }
}

// ---------------------------------------------------------------------------
// Pen strokes
// ---------------------------------------------------------------------------

// Strokes are immutable — build each path once, not on every repaint.
final _strokePaths = Expando<Path>();

void paintStroke(Canvas canvas, List<Offset> pts, Color color, double width,
    {Path? path}) {
  if (pts.isEmpty) return;
  if (pts.length == 1) {
    canvas.drawCircle(pts.first, width / 2, Paint()..color = color);
    return;
  }
  canvas.drawPath(
    path ?? buildStrokePath(pts),
    Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round,
  );
}

/// Committed strokes. Width depends on zoom ([MindMapStroke.canvasWidthAt]),
/// so a zoom repaints (paths stay cached); a pan reuses the recorded layer.
class MindMapStrokesPainter extends CustomPainter {
  final List<MindMapStroke> strokes;
  final double scale;
  const MindMapStrokesPainter(this.strokes, this.scale);

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in strokes) {
      final path = s.points.length > 1
          ? (_strokePaths[s] ??= buildStrokePath(s.points))
          : null;
      paintStroke(canvas, s.points, s.color, s.canvasWidthAt(scale),
          path: path);
    }
  }

  @override
  bool shouldRepaint(MindMapStrokesPainter old) =>
      old.strokes != strokes || old.scale != scale;
}

/// The stroke under the pen right now — repaints per pointer move via
/// [repaint], without rebuilding any widget.
///
/// Raw samples are low-pass filtered (each kept point moves only part of the
/// way toward the pen) so sensor jitter never reaches the line. The filter
/// trails the pen slightly; [tail] is the raw pen position, drawn as the last
/// segment so the line still ends exactly under the nib.
class LiveStroke extends ChangeNotifier {
  /// Share of the distance to the raw sample a filtered point covers.
  /// Lower = smoother but rounder corners.
  static const double follow = 0.45;

  final List<Offset> points = [];
  Offset? tail;
  Color color = const Color(0xFFEF5350);

  /// Screen px; [scale] is the zoom at stroke start (zoom is locked while
  /// a stroke is live).
  double width = 4;
  double scale = 1;

  void start(Offset p, Color c, double w, double s) {
    points
      ..clear()
      ..add(p);
    tail = p;
    color = c;
    width = w;
    scale = s;
    notifyListeners();
  }

  /// Samples closer than [minDist] to the last kept point only move [tail].
  void add(Offset raw, double minDist) {
    if (points.isEmpty) return;
    tail = raw;
    final last = points.last;
    if ((raw - last).distance >= minDist) {
      points.add(last + (raw - last) * follow);
    }
    notifyListeners();
  }

  /// Filtered points plus the raw end — what is drawn and what gets saved.
  List<Offset> get rendered {
    final t = tail;
    if (t == null || t == points.last) return points;
    return [...points, t];
  }

  void clear() {
    if (points.isEmpty) return;
    points.clear();
    tail = null;
    notifyListeners();
  }
}

class LiveStrokePainter extends CustomPainter {
  final LiveStroke live;
  LiveStrokePainter(this.live) : super(repaint: live);

  @override
  void paint(Canvas canvas, Size size) =>
      paintStroke(canvas, live.rendered, live.color, live.width / live.scale);

  @override
  bool shouldRepaint(LiveStrokePainter old) => old.live != live;
}
