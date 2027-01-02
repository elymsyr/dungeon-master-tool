import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../domain/value_objects/grid_distance.dart';
import '../../../domain/value_objects/map_image.dart';
import '../../../domain/value_objects/map_shape.dart';
import '../../theme/dm_tool_colors.dart';
import '../../widgets/battle_map/grid_coordinates.dart';
import 'battle_map_notifier.dart';
import '../../widgets/perf/text_outline.dart';
import 'render/aoe_render.dart';
import 'render/map_image_render.dart';

/// Screen positions of a selected image's handles.
({List<Offset> corners, Offset rotate, Offset top}) imageHandles(
    MapImage image, ViewTransform vt) {
  Offset screen(Offset local) =>
      image.toCanvas(local) * vt.scale + vt.panOffset;
  final w = image.width / 2, h = image.height / 2;
  final top = screen(Offset(0, -h));
  return (
    corners: [
      screen(Offset(-w, -h)),
      screen(Offset(w, -h)),
      screen(Offset(w, h)),
      screen(Offset(-w, h)),
    ],
    top: top,
    rotate: top +
        Offset(math.sin(image.rotation), -math.cos(image.rotation)) * 32,
  );
}

/// CustomPainter rendering all battle map layers:
/// 1. Background (map image or dark fill)
/// 2. Grid
/// 3. Annotation (committed image + in-progress strokes)
/// 4. Fog (pre-rendered ui.Image with BlendMode.clear for revealed areas)
/// 5. Fog draft (polygon outline preview)
/// 6. Measurements (ruler/circle — drawn in screen-space after canvas.restore)
///
/// Repaint is driven by [viewTransform] and [strokeTick] Listenables
/// so that pan/zoom and in-progress strokes bypass widget rebuilds entirely.
///
/// **In-progress strokes are read from [notifier] at paint-time** (not
/// captured at construction). The painter is built once per Consumer
/// rebuild — if we captured the path at construction, the very first
/// stroke after the painter was built would be invisible (because the
/// notifier creates the Path from a mouseDown that doesn't trigger a
/// state change). Reading dynamically guarantees the live stroke shows
/// up the moment `strokeTick` ticks.
class BattleMapPainter extends CustomPainter {
  final BattleMapState mapState;
  final ValueNotifier<ViewTransform> viewTransform;
  final DmToolColors palette;
  final bool isDmView;
  final BattleMapNotifier notifier;

  // Reusable Paints for AoE shapes — fill + stroke keep distinct styles, mutated
  // per shape to avoid two fresh Paint() allocations per AoE mark per frame in
  // the measurement loop (mirrors the strokePaint reuse in _paintAnnotation).
  final Paint _aoeFill = Paint()..style = PaintingStyle.fill;
  final Paint _aoeStroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;

  BattleMapPainter({
    required this.mapState,
    required this.viewTransform,
    required this.palette,
    required this.isDmView,
    required this.notifier,
    required ValueNotifier<int> strokeTick,
    required ValueNotifier<int> shapeTick,
  }) : super(
            repaint: Listenable.merge(
                [viewTransform, strokeTick, shapeTick, notifier.imageTick]));

  @override
  void paint(Canvas canvas, Size size) {
    final vt = viewTransform.value;

    // ---- Apply view transform ----
    canvas.save();
    canvas.translate(vt.panOffset.dx, vt.panOffset.dy);
    canvas.scale(vt.scale);

    // Layer 1: Background
    _paintBackground(canvas);

    // Layer 1.5: placed pictures — part of the map, under grid and tokens.
    for (final image in mapState.images) {
      final bitmap = notifier.imageCache[image.path];
      if (bitmap != null) paintMapImage(canvas, image, bitmap);
    }

    // Layer 2: Grid (viewport-clipped)
    if (mapState.gridVisible) _paintGrid(canvas, size, vt);

    // Layer 2.5: Background-layer vector shapes (canvas-space, under
    // annotation/fog/tokens). Object + GM shapes draw in the foreground painter.
    _paintBackgroundShapes(canvas);

    // Layer 3: Annotation
    _paintAnnotation(canvas);

    // Layer 4: Fog
    _paintFog(canvas);

    // Layer 5: Fog draft
    if (mapState.fogDraftPoints.length > 1) _paintFogDraft(canvas, vt);

    canvas.restore();

    // Layer 6: Measurements (screen-space — not affected by pan/zoom)
    _paintMeasurements(canvas, vt);
  }

  // ---------------------------------------------------------------------------
  // Layer 1 — Background
  // ---------------------------------------------------------------------------

  /// Canvas extent in canvas-space. With no background image this is the
  /// 2048×2048 virtual map from [BattleMapState.canvasWidth] — the same extent
  /// the fog, the marks, `resetView` and the player's snapshot already use.
  ///
  /// It used to be `screenSize / vt.scale`: a rect pinned to canvas origin but
  /// *sized in screen pixels*, so on a mapless encounter the dark area and the
  /// grid kept their on-screen size while the tokens scaled with the zoom —
  /// the map appeared to grow and shrink independently of its contents, and
  /// panning slid the dark patch away from under them.
  Rect get _canvasRect => Rect.fromLTWH(
        0,
        0,
        mapState.canvasWidth.toDouble(),
        mapState.canvasHeight.toDouble(),
      );

  void _paintBackground(Canvas canvas) {
    final img = mapState.backgroundImage;
    if (img != null) {
      canvas.drawImage(img, Offset.zero, Paint()..filterQuality = FilterQuality.medium);
    } else if (!isDmView || !mapState.isBare) {
      // Dark fallback over the whole virtual canvas — a stand-in "map".
      canvas.drawRect(
        _canvasRect,
        Paint()..color = const Color(0xFF111111),
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Layer 2 — Grid (viewport-clipped for performance)
  // ---------------------------------------------------------------------------

  void _paintGrid(Canvas canvas, Size screenSize, ViewTransform vt) {
    final gs = mapState.cellSize;
    if (gs <= 0) return;
    // Cosmetic pen: 1px regardless of zoom level
    final paint = Paint()
      ..color = const Color(0x37FFFFFF) // 55/255 alpha — matches Python
      ..strokeWidth = 1.0 / vt.scale
      ..style = PaintingStyle.stroke;

    final canvasW = _canvasRect.width;
    final canvasH = _canvasRect.height;

    // Visible viewport in canvas-space
    final visibleLeft = -vt.panOffset.dx / vt.scale;
    final visibleTop = -vt.panOffset.dy / vt.scale;
    final visibleRight = visibleLeft + screenSize.width / vt.scale;
    final visibleBottom = visibleTop + screenSize.height / vt.scale;

    // Lines start at the aligned grid's offset, not at the map's corner.
    final off = mapState.gridOffset;
    double first(double visible, double o) =>
        o + math.max(0.0, ((visible - o) / gs).floorToDouble()) * gs;

    final startX = first(visibleLeft, off.dx);
    final startY = first(visibleTop, off.dy);
    final endX = math.min(canvasW, (visibleRight / gs).ceil() * gs + 2 * gs);
    final endY = math.min(canvasH, (visibleBottom / gs).ceil() * gs + 2 * gs);
    final yTop = math.max(0.0, visibleTop - gs);
    final yBot = math.min(canvasH, visibleBottom + gs);
    final xLeft = math.max(0.0, visibleLeft - gs);
    final xRight = math.min(canvasW, visibleRight + gs);

    // One path, not a draw for every line.
    final lines = Path();
    for (double x = startX; x <= endX; x += gs) {
      lines
        ..moveTo(x, yTop)
        ..lineTo(x, yBot);
    }
    for (double y = startY; y <= endY; y += gs) {
      lines
        ..moveTo(xLeft, y)
        ..lineTo(xRight, y);
    }
    canvas.drawPath(lines, paint);

    if (mapState.gridCoordinates) {
      paintGridCoordinates(
        canvas,
        origin: off,
        size: Size(canvasW - off.dx, canvasH - off.dy),
        cell: gs,
        visible: Rect.fromLTRB(
            visibleLeft, visibleTop, visibleRight, visibleBottom),
        scale: vt.scale,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Layer 3 — Annotation
  // ---------------------------------------------------------------------------

  void _paintAnnotation(Canvas canvas) {
    final bounds = _canvasRect;

    // Read in-progress stroke state from the notifier at paint-time so a
    // mouseDown that doesn't trigger a Riverpod rebuild still becomes
    // visible the moment `strokeTick` ticks.
    final liveCurrentPath = notifier.currentPath;
    final liveCurrentColor = notifier.currentColor;
    final liveCurrentWidth = notifier.currentWidth;
    final liveCurrentIsErase = notifier.currentIsErase;
    final liveCurrentLayer = notifier.currentLayer;

    // Only paint background-layer strokes here; object+GM are in foreground.
    final bgStrokes = [
      for (final s in mapState.strokes)
        if (s.layer == ShapeLayer.background) s,
    ];
    final showLiveStroke = liveCurrentPath != null &&
        liveCurrentLayer == ShapeLayer.background;

    // Only need saveLayer when erase strokes are present (BlendMode.clear
    // requires compositing within an offscreen layer).
    final hasErase =
        bgStrokes.any((s) => s.isErase) || (showLiveStroke && liveCurrentIsErase);

    if (hasErase) {
      canvas.saveLayer(bounds, Paint());
    }

    // Committed annotation image (flattened on save)
    if (mapState.annotationImage != null) {
      canvas.drawImage(mapState.annotationImage!, Offset.zero, Paint());
    }

    // Reuse a single mutable Paint across all strokes to avoid per-stroke
    // allocation (can be 100+ strokes on a busy map).
    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Committed background-layer strokes
    for (final stroke in bgStrokes) {
      strokePaint
        ..color = stroke.isErase ? Colors.transparent : stroke.color
        ..blendMode = stroke.isErase ? ui.BlendMode.clear : ui.BlendMode.srcOver
        ..strokeWidth = stroke.width;
      canvas.drawPath(stroke.path, strokePaint);
    }

    // In-progress stroke (only if on background layer)
    if (showLiveStroke) {
      strokePaint
        ..color = liveCurrentIsErase ? Colors.transparent : liveCurrentColor
        ..blendMode =
            liveCurrentIsErase ? ui.BlendMode.clear : ui.BlendMode.srcOver
        ..strokeWidth = liveCurrentWidth;
      canvas.drawPath(liveCurrentPath, strokePaint);
    }

    if (hasErase) {
      canvas.restore();
    }
  }

  // ---------------------------------------------------------------------------
  // Layer 4 — Fog
  // ---------------------------------------------------------------------------

  void _paintFog(Canvas canvas) {
    final fogImg = mapState.fogImage;
    if (fogImg == null) return;

    final opacity = isDmView ? 0.5 : 1.0;
    // Draw fog directly with opacity paint — no need for saveLayer
    canvas.drawImage(
      fogImg,
      Offset.zero,
      Paint()..color = Colors.white.withValues(alpha: opacity),
    );
  }

  // ---------------------------------------------------------------------------
  // Layer 5 — Fog draft preview
  // ---------------------------------------------------------------------------

  void _paintFogDraft(Canvas canvas, ViewTransform vt) {
    final pts = mapState.fogDraftPoints;
    if (pts.length < 2) return;

    final isErase = mapState.activeTool == BattleMapTool.fogErase;
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final p in pts.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = isErase
            ? const Color(0xFF00FF88).withValues(alpha: 0.7)
            : const Color(0xFFFF3333).withValues(alpha: 0.7)
        ..strokeWidth = 2.0 / vt.scale
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  // ---------------------------------------------------------------------------
  // Layer 6 — Measurements (screen-space)
  // ---------------------------------------------------------------------------

  void _paintMeasurements(Canvas canvas, ViewTransform vt) {
    final rule = diagonalRuleFromInt(mapState.diagonalRule);
    // Only paint background-layer measurements here; object+GM are in foreground.
    final all = [
      for (final m in mapState.persistentMeasurements)
        if (m.layer == ShapeLayer.background) m,
      if (mapState.activeMeasurement != null &&
          mapState.activeMeasurement!.layer == ShapeLayer.background)
        mapState.activeMeasurement!,
    ];

    for (final m in all) {
      final sStart = _toScreen(m.start, vt);
      final sEnd = _toScreen(m.end, vt);
      switch (m.type) {
        case BattleMapTool.ruler:
          _drawRuler(canvas, sStart, sEnd, m, rule);
        case BattleMapTool.circle:
          _drawCircle(canvas, sStart, sEnd, m, rule);
        case BattleMapTool.aoeCone:
          _drawAoeShape(canvas, aoeConePath(sStart, sEnd), m,
              labelAt: sEnd, feet: _geoFeet(m.start, m.end));
        case BattleMapTool.aoeLine:
          _drawAoeShape(
              canvas, aoeLinePath(sStart, sEnd, mapState.cellSize * vt.scale), m,
              labelAt: sEnd, feet: _geoFeet(m.start, m.end));
        case BattleMapTool.aoeCircle:
          final r = (sEnd - sStart).distance;
          _drawAoeShape(canvas, Path()..addOval(Rect.fromCircle(center: sStart, radius: r)), m,
              labelAt: Offset(sStart.dx, sStart.dy - r - 12),
              feet: _geoFeet(m.start, m.end),
              radiusLabel: true);
        case BattleMapTool.aoeSquare:
          final rect = aoeSquareRect(sStart, sEnd);
          _drawAoeShape(canvas, Path()..addRect(rect), m,
              labelAt: rect.topCenter, feet: _geoSideFeet(m.start, m.end));
        case BattleMapTool.aoeSector:
          final rFeet = _geoFeet(m.start, m.end);
          if (m.sweepDeg == null) {
            // Stage 1 preview — radius guide line + full-circle outline.
            final color = _aoeColor(m);
            final r = (sEnd - sStart).distance;
            _aoeStroke
              ..color = color.withValues(alpha: 0.5)
              ..strokeWidth = 1.5;
            canvas.drawCircle(sStart, r, _aoeStroke);
            _aoeStroke
              ..color = color
              ..strokeWidth = 2;
            canvas.drawLine(sStart, sEnd, _aoeStroke);
            _drawLabel(canvas, sEnd - const Offset(0, 12),
                'r = ${rFeet.toStringAsFixed(0)} ft');
          } else {
            _drawAoeShape(canvas, aoeSectorPath(sStart, sEnd, m.sweepDeg!), m,
                labelAt: sEnd,
                feet: rFeet,
                labelOverride:
                    'r = ${rFeet.toStringAsFixed(0)} ft, ${m.sweepDeg!.toStringAsFixed(0)}°');
          }
        default:
          break;
      }
    }
  }

  Offset _toScreen(Offset canvasPt, ViewTransform vt) =>
      canvasPt * vt.scale + vt.panOffset;

  /// Euclidean size of a canvas-space segment in feet — used for AoE template
  /// labels (5e measures templates by geometry, not grid movement).
  double _geoFeet(Offset a, Offset b) {
    if (mapState.cellSize <= 0) return 0;
    return (b - a).distance / mapState.cellSize * mapState.feetPerCell;
  }

  /// Axis-aligned side length of a canvas-space drag in feet (cube/square).
  double _geoSideFeet(Offset a, Offset b) {
    if (mapState.cellSize <= 0) return 0;
    final side = math.max((b.dx - a.dx).abs(), (b.dy - a.dy).abs());
    return side / mapState.cellSize * mapState.feetPerCell;
  }

  // Per-tool default color resolved caller-side, then shared memoized parse.
  // Keep the default here (NOT in hexToColor) so DM/player null-colorHex AoEs
  // stay intentionally distinct (player uses a literal '#ff9800').
  Color _aoeColor(MeasurementMark m) =>
      hexToColor(m.colorHex ?? defaultAoeColorHex(m.type) ?? '#ff9800');

  void _drawAoeShape(
    Canvas canvas,
    Path path,
    MeasurementMark m, {
    required Offset labelAt,
    required double feet,
    bool radiusLabel = false,
    String? labelOverride,
  }) {
    // Restore stroke width 2 — the sector stage-1 preview mutates it to 1.5.
    _aoeStroke.strokeWidth = 2;
    drawAoeShape(canvas, path, _aoeColor(m), _aoeFill, _aoeStroke);
    final label = labelOverride ??
        (radiusLabel
            ? 'r = ${feet.toStringAsFixed(0)} ft'
            : '${feet.toStringAsFixed(0)} ft');
    _drawLabel(canvas, labelAt - const Offset(0, 8), label);
  }

  void _drawRuler(
      Canvas canvas, Offset s, Offset e, MeasurementMark m, DiagonalRule rule) {
    final linePaint = Paint()
      ..color = const Color(0xFFFFDC32)
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(s, e, linePaint);
    canvas.drawCircle(s, 4, Paint()..color = const Color(0xFFFFDC32));
    canvas.drawCircle(e, 4, Paint()..color = const Color(0xFFFFDC32));

    final feet = gridDistanceFeet(m.start, m.end,
        gridSize: mapState.cellSize,
        feetPerCell: mapState.feetPerCell.toDouble(),
        rule: rule);
    final squares =
        mapState.feetPerCell > 0 ? feet / mapState.feetPerCell : 0.0;
    final label = '${feet.toStringAsFixed(0)} ft (${squares.toStringAsFixed(1)} sq)';
    _drawLabel(canvas, (s + e) / 2 - const Offset(0, 14), label);
  }

  void _drawCircle(
      Canvas canvas, Offset center, Offset edge, MeasurementMark m, DiagonalRule rule) {
    final r = (edge - center).distance;
    final paint = Paint()
      ..color = const Color(0xFF50C8FF)
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;

    canvas.drawCircle(center, r, paint);
    canvas.drawCircle(center, 4, Paint()..color = const Color(0xFF50C8FF));

    final feet = gridDistanceFeet(m.start, m.end,
        gridSize: mapState.cellSize,
        feetPerCell: mapState.feetPerCell.toDouble(),
        rule: rule);
    _drawLabel(canvas, center - Offset(0, r + 16), 'r = ${feet.toStringAsFixed(0)} ft');
  }

  void _drawLabel(Canvas canvas, Offset pos, String text) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: Colors.white,
          shadows: mapTextOutline,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, pos - Offset(tp.width / 2, tp.height / 2));
  }

  // ---------------------------------------------------------------------------
  // Vector shapes (Phase 6) — background layer only. Drawn INSIDE the view
  // transform (canvas-space), so the transform scales stroke/font for free
  // (scaleFactor = 1). Object + GM layers are drawn screen-space by
  // [BattleMapForegroundPainter], above the token widgets.
  // ---------------------------------------------------------------------------

  void _paintBackgroundShapes(Canvas canvas) {
    final bg = [
      for (final s in mapState.shapes)
        if (s.layer == ShapeLayer.background) s,
    ];
    if (bg.isEmpty) return;
    paintShapeList(canvas, bg, (p) => p, 1.0, _aoeFill, _aoeStroke);
  }

  @override
  bool shouldRepaint(BattleMapPainter old) {
    // View transform and stroke tick are handled by the repaint Listenable,
    // so we only check state changes that require a full repaint.
    return old.mapState != mapState || old.isDmView != isDmView;
  }
}

/// Draws a list of vector shapes. [project] maps each canvas-space vertex to
/// the target space (identity inside the DM transform; `_toScreen` /
/// `dx+x*scale` screen-space); [scaleFactor] scales stroke width + font size
/// (1 when a canvas transform already scales, else the view scale). Reuses the
/// caller's [fill]/[stroke] Paints.
void paintShapeList(
  Canvas canvas,
  Iterable<MapShape> shapes,
  Offset Function(Offset) project,
  double scaleFactor,
  Paint fill,
  Paint stroke,
) {
  for (final s in shapes) {
    drawVectorShape(
      canvas,
      kind: s.kind,
      pts: [for (final p in s.points) project(p)],
      color: hexToColor(s.colorHex),
      filled: s.filled,
      strokeWidth: s.strokeWidth * scaleFactor,
      text: s.text,
      fontSize: (s.fontSize ?? 14) * scaleFactor,
      fill: fill,
      stroke: stroke,
    );
  }
}

/// DM-only foreground painter: object + GM vector shapes, strokes, measurements,
/// and the live shape/stroke draft, drawn in screen-space ABOVE the token widget
/// layer (so object content sits over tokens, matching the player's single-canvas
/// z-order). GM content is never sent to a player, so showing it here is
/// DM-only by construction.
class BattleMapForegroundPainter extends CustomPainter {
  final BattleMapState mapState;
  final ValueNotifier<ViewTransform> viewTransform;
  final BattleMapNotifier notifier;
  final DmToolColors palette;

  final Paint _fill = Paint()..style = PaintingStyle.fill;
  final Paint _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;

  BattleMapForegroundPainter({
    required this.palette,
    required this.mapState,
    required this.viewTransform,
    required this.notifier,
    required ValueNotifier<int> shapeTick,
    required ValueNotifier<int> strokeTick,
  }) : super(repaint: Listenable.merge([viewTransform, shapeTick, strokeTick]));

  @override
  void paint(Canvas canvas, Size size) {
    final vt = viewTransform.value;
    Offset project(Offset p) => p * vt.scale + vt.panOffset;

    // Object + GM vector shapes
    final fg = [
      for (final s in mapState.shapes)
        if (s.layer != ShapeLayer.background) s,
    ];
    if (fg.isNotEmpty) {
      paintShapeList(canvas, fg, project, vt.scale, _fill, _stroke);
    }
    // Live draft on top (read at paint-time, like in-progress strokes).
    final draft = notifier.currentShapeDraft;
    if (draft != null) {
      paintShapeList(canvas, [draft], project, vt.scale, _fill, _stroke);
    }

    // Object + GM freehand strokes — paths are in canvas-space, so apply
    // the view transform for the stroke drawing pass, matching how shapes
    // are projected via project().
    final fgStrokes = [
      for (final s in mapState.strokes)
        if (s.layer != ShapeLayer.background) s,
    ];
    final liveCurrentPath = notifier.currentPath;
    final liveCurrentLayer = notifier.currentLayer;
    // A live erase drag is not painted here: without an offscreen layer its
    // BlendMode.clear punches through the map, leaving a trail until release.
    // Crossed strokes/marks are already deleted live by eraseMarksAt.
    final showLiveStroke = liveCurrentPath != null &&
        liveCurrentLayer != ShapeLayer.background &&
        !notifier.currentIsErase;

    if (fgStrokes.isNotEmpty || showLiveStroke) {
      final strokePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      canvas.save();
      canvas.translate(vt.panOffset.dx, vt.panOffset.dy);
      canvas.scale(vt.scale);

      for (final stroke in fgStrokes) {
        strokePaint
          ..color = stroke.isErase ? Colors.transparent : stroke.color
          ..blendMode =
              stroke.isErase ? ui.BlendMode.clear : ui.BlendMode.srcOver
          ..strokeWidth = stroke.width;
        canvas.drawPath(stroke.path, strokePaint);
      }

      if (showLiveStroke) {
        strokePaint
          ..color = notifier.currentIsErase
              ? Colors.transparent
              : notifier.currentColor
          ..blendMode = notifier.currentIsErase
              ? ui.BlendMode.clear
              : ui.BlendMode.srcOver
          ..strokeWidth = notifier.currentWidth;
        canvas.drawPath(liveCurrentPath, strokePaint);
      }

      canvas.restore();
    }

    _paintImageMarks(canvas, vt);
    _paintAlignBox(canvas, vt);

    // Object + GM measurements (screen-space)
    final rule = diagonalRuleFromInt(mapState.diagonalRule);
    final fgMeasurements = [
      for (final m in mapState.persistentMeasurements)
        if (m.layer != ShapeLayer.background) m,
      if (mapState.activeMeasurement != null &&
          mapState.activeMeasurement!.layer != ShapeLayer.background)
        mapState.activeMeasurement!,
    ];
    if (fgMeasurements.isNotEmpty) {
      _paintFgMeasurements(canvas, vt, fgMeasurements, rule);
    }
  }

  /// Above the fog, so the DM never loses a picture: an eye badge on hidden
  /// ones, and the outline + handles of the selected one.
  void _paintImageMarks(Canvas canvas, ViewTransform vt) {
    for (final image in mapState.images) {
      if (!image.hidden) continue;
      final at = image.center * vt.scale + vt.panOffset;
      canvas.drawCircle(at, 12, Paint()..color = palette.uiFloatingBg);
      canvas.drawCircle(
          at,
          12,
          Paint()
            ..style = PaintingStyle.stroke
            ..color = palette.uiFloatingBorder);
      final icon = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(Icons.visibility_off.codePoint),
          style: TextStyle(
            fontFamily: Icons.visibility_off.fontFamily,
            fontSize: 15,
            color: palette.uiFloatingText,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      icon.paint(canvas, at - Offset(icon.width / 2, icon.height / 2));
    }

    final sel = mapState.selectedImage;
    if (sel == null) return;
    final h = imageHandles(sel, vt);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = palette.tabIndicator;
    canvas.drawPath(Path()..addPolygon(h.corners, true), line);
    if (sel.locked) return;
    canvas.drawLine(h.top, h.rotate, line);
    final dot = Paint()..color = Colors.white;
    for (final p in [...h.corners, h.rotate]) {
      canvas.drawCircle(p, 7, dot);
      canvas.drawCircle(p, 7, line);
    }
  }

  void _paintAlignBox(Canvas canvas, ViewTransform vt) {
    final box = mapState.alignBox;
    if (box == null) return;
    final screen = Rect.fromPoints(box.topLeft * vt.scale + vt.panOffset,
        box.bottomRight * vt.scale + vt.panOffset);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = const Color(0xFFFFEA00);
    canvas.drawRect(screen, paint);
    // The squares the box is split into.
    final n = mapState.alignSquares;
    for (var i = 1; i < n; i++) {
      final x = screen.left + screen.width * i / n;
      final y = screen.top + screen.height * i / n;
      canvas.drawLine(Offset(x, screen.top), Offset(x, screen.bottom),
          paint..strokeWidth = 1);
      canvas.drawLine(Offset(screen.left, y), Offset(screen.right, y), paint);
    }
  }

  void _paintFgMeasurements(
    Canvas canvas,
    ViewTransform vt,
    List<MeasurementMark> measurements,
    DiagonalRule rule,
  ) {
    final aoeFill = Paint()..style = PaintingStyle.fill;
    final aoeStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    for (final m in measurements) {
      final sStart = m.start * vt.scale + vt.panOffset;
      final sEnd = m.end * vt.scale + vt.panOffset;
      switch (m.type) {
        case BattleMapTool.ruler:
          _drawFgRuler(canvas, sStart, sEnd, m, rule);
        case BattleMapTool.circle:
          _drawFgCircle(canvas, sStart, sEnd, m, rule);
        case BattleMapTool.aoeCone:
          _drawFgAoeShape(
              canvas, aoeConePath(sStart, sEnd), m, aoeFill, aoeStroke,
              labelAt: sEnd, feet: _geoFeet(m.start, m.end));
        case BattleMapTool.aoeLine:
          _drawFgAoeShape(
              canvas,
              aoeLinePath(sStart, sEnd, mapState.cellSize * vt.scale),
              m, aoeFill, aoeStroke,
              labelAt: sEnd, feet: _geoFeet(m.start, m.end));
        case BattleMapTool.aoeCircle:
          final r = (sEnd - sStart).distance;
          _drawFgAoeShape(
              canvas,
              Path()..addOval(Rect.fromCircle(center: sStart, radius: r)),
              m, aoeFill, aoeStroke,
              labelAt: Offset(sStart.dx, sStart.dy - r - 12),
              feet: _geoFeet(m.start, m.end),
              radiusLabel: true);
        case BattleMapTool.aoeSquare:
          final rect = aoeSquareRect(sStart, sEnd);
          _drawFgAoeShape(canvas, Path()..addRect(rect), m, aoeFill, aoeStroke,
              labelAt: rect.topCenter, feet: _geoSideFeet(m.start, m.end));
        case BattleMapTool.aoeSector:
          final rFeet = _geoFeet(m.start, m.end);
          if (m.sweepDeg == null) {
            final color = _aoeColor(m);
            final r = (sEnd - sStart).distance;
            aoeStroke
              ..color = color.withValues(alpha: 0.5)
              ..strokeWidth = 1.5;
            canvas.drawCircle(sStart, r, aoeStroke);
            aoeStroke
              ..color = color
              ..strokeWidth = 2;
            canvas.drawLine(sStart, sEnd, aoeStroke);
            _drawFgLabel(canvas, sStart, sEnd - const Offset(0, 12),
                'r = ${rFeet.toStringAsFixed(0)} ft');
          } else {
            _drawFgAoeShape(
                canvas,
                aoeSectorPath(sStart, sEnd, m.sweepDeg!),
                m, aoeFill, aoeStroke,
                labelAt: sEnd,
                feet: rFeet,
                labelOverride:
                    'r = ${rFeet.toStringAsFixed(0)} ft, ${m.sweepDeg!.toStringAsFixed(0)}°');
          }
        default:
          break;
      }
    }
  }

  void _drawFgRuler(
      Canvas canvas, Offset sStart, Offset sEnd, MeasurementMark m, DiagonalRule rule) {
    final paint = Paint()
      ..color = const Color(0xFFFFFF00)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    canvas.drawLine(sStart, sEnd, paint);
    final feet = _geoFeet(m.start, m.end);
    _drawFgLabel(canvas, sStart, sEnd, '${feet.toStringAsFixed(0)} ft');
  }

  void _drawFgCircle(
      Canvas canvas, Offset sStart, Offset sEnd, MeasurementMark m, DiagonalRule rule) {
    final r = (sEnd - sStart).distance;
    final paint = Paint()
      ..color = const Color(0xFF00FFFF)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(sStart, r, paint);
    final feet = _geoFeet(m.start, m.end);
    _drawFgLabel(canvas, sStart, Offset(sStart.dx, sStart.dy - r - 12),
        'r = ${feet.toStringAsFixed(0)} ft');
  }

  void _drawFgAoeShape(
    Canvas canvas,
    Path path,
    MeasurementMark m,
    Paint fill,
    Paint stroke, {
    required Offset labelAt,
    required double feet,
    bool radiusLabel = false,
    String? labelOverride,
  }) {
    stroke.strokeWidth = 2;
    final color = _aoeColor(m);
    drawAoeShape(canvas, path, color, fill, stroke);
    final label = labelOverride ??
        (radiusLabel
            ? 'r = ${feet.toStringAsFixed(0)} ft'
            : '${feet.toStringAsFixed(0)} ft');
    _drawFgLabel(canvas, labelAt, labelAt, label);
  }

  void _drawFgLabel(Canvas canvas, Offset origin, Offset pos, String text) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          shadows: mapTextOutline,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, pos + const Offset(4, -16));
  }

  Color _aoeColor(MeasurementMark m) =>
      hexToColor(m.colorHex ?? defaultAoeColorHex(m.type) ?? '#ff9800');

  double _geoFeet(Offset a, Offset b) {
    if (mapState.cellSize <= 0) return 0;
    return (b - a).distance / mapState.cellSize * mapState.feetPerCell;
  }

  double _geoSideFeet(Offset a, Offset b) {
    if (mapState.cellSize <= 0) return 0;
    final side = math.max((b.dx - a.dx).abs(), (b.dy - a.dy).abs());
    return side / mapState.cellSize * mapState.feetPerCell;
  }

  @override
  bool shouldRepaint(BattleMapForegroundPainter old) =>
      old.mapState != mapState;
}
