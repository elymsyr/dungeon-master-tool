import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/providers/character_provider.dart';
import '../../../application/providers/combat_provider.dart';
import '../../../application/providers/entity_provider.dart';
import '../../../domain/entities/entity.dart';
import '../../../domain/entities/session.dart';
import '../../../domain/services/free_template.dart' show isFreeTemplate;
import '../../../domain/value_objects/creature_size.dart';
import '../../../domain/value_objects/grid_distance.dart';
import '../../../domain/value_objects/map_image.dart';
import '../../../domain/value_objects/map_shape.dart';
import '../../dialogs/add_condition_dialog.dart';
import '../../theme/dm_tool_colors.dart';
import '../../../core/utils/screen_type.dart';
import '../../widgets/battle_map/battle_map_controls.dart';
import '../../widgets/battle_map/battle_map_style.dart';
import '../../widgets/battle_map/battlemap_picker_flow.dart';
import '../../widgets/battle_map/map_image_library.dart';
import '../../widgets/battle_map/saved_battles_dialog.dart';
import '../../utils/stroke_path.dart';
import '../../widgets/battle_map/token_widget.dart';
import '../../widgets/pen_color_picker.dart';
import 'battle_map_notifier.dart';
import 'battle_map_painter.dart';
import '../../l10n/app_localizations.dart';
import '../../widgets/srd_text.dart';

/// Battle map tab content — Python ui/windows/battle_map_window.py karşılığı.
/// Session screen'deki "Battle Map" bottom tab'ına gömülür.
class BattleMapScreen extends ConsumerStatefulWidget {
  final String encounterId;

  const BattleMapScreen({required this.encounterId, super.key});

  @override
  ConsumerState<BattleMapScreen> createState() => _BattleMapScreenState();
}

class _BattleMapScreenState extends ConsumerState<BattleMapScreen> {
  // Suppress canvas gestures while a token is being dragged
  bool _tokenDragActive = false;
  late final BattleMapNotifier _notifier;

  @override
  void initState() {
    super.initState();
    _notifier = ref.read(battleMapProvider(widget.encounterId).notifier)
      ..trailStyle = _trailStyle;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final encounter = ref.read(combatProvider).activeEncounter;
      if (encounter != null && encounter.id == widget.encounterId) {
        _notifier.init(encounter);
      }
    });
  }

  final _focus = FocusNode(debugLabel: 'battleMap');

  @override
  void dispose() {
    _focus.dispose();
    _notifier.trailStyle = null;
    // Auto-save on screen dispose (tab switch / session close)
    unawaited(_notifier.save());
    super.dispose();
  }

  // -------------------------------------------------------------------------
  // Build
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final notifier = _notifier;

    // Only watch activeTool for gesture routing — scale/panOffset live in viewTransform
    final activeTool = ref.watch(
      battleMapProvider(widget.encounterId).select((s) => s.activeTool),
    );

    // Cross-device / CDC catch-up: activeEncounter content fresher than what
    // the notifier was init'd with → re-hydrate. Idempotent + pending-write
    // guarded inside syncFromEncounter.
    ref.listen(
      combatProvider.select((s) => s.activeEncounter),
      (prev, next) {
        if (next == null || next.id != widget.encounterId) return;
        _notifier.syncFromEncounter(next);
      },
    );
    // Trails stay for the whole round: a new round, or combat starting or
    // ending, measures every token's movement from scratch.
    ref.listen(
      combatProvider.select((s) => (
            round: s.activeEncounter?.round,
            started: (s.activeEncounter?.turnIndex ?? -1) >= 0,
          )),
      (_, _) => _notifier.clearTokenMoves(),
    );

    final phone = isPhone(context);

    void escape() {
      if (notifier.current.selectedImageId != null) {
        notifier.selectImage(null);
      } else {
        notifier.setTool(BattleMapTool.navigate);
      }
    }

    void deleteSelected() {
      final id = notifier.current.selectedImageId;
      if (id != null) notifier.deleteImage(id);
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
            notifier.undo,
        const SingleActivator(LogicalKeyboardKey.keyZ, meta: true):
            notifier.undo,
        const SingleActivator(LogicalKeyboardKey.delete): deleteSelected,
        const SingleActivator(LogicalKeyboardKey.backspace): deleteSelected,
        const SingleActivator(LogicalKeyboardKey.escape): escape,
      },
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        child: Column(
      children: [
        // Tools and menus: a top bar on desktop, a bottom bar on a phone.
        if (!phone)
          BattleMapBar(encounterId: widget.encounterId, phone: false),

        // Canvas area
        Expanded(
          child: LayoutBuilder(builder: (context, constraints) {
            final canvasSize = Size(constraints.maxWidth, constraints.maxHeight);
            notifier.updateViewportSize(canvasSize);

            // Drag tools (pen, fog, rulers, AoE, shapes, eraser) run on raw
            // pointer events like the mind map pen: the stroke starts on the
            // first sample instead of after the gesture arena's pan slop, and
            // the scale gesture below stays live in every tool — a second
            // finger cancels the one-finger drag and pans/zooms instead.
            final dragTool = activeTool != BattleMapTool.navigate &&
                activeTool != BattleMapTool.text;
            // Pointer callbacks are off outside the drag tools, so pointers
            // tracked before the switch would never see their up event.
            if (!dragTool) _resetTool();
            final canvas = Listener(
              onPointerDown: (e) {
                if (!_focus.hasPrimaryFocus) _focus.requestFocus();
                _downAt = e.localPosition;
                if (dragTool) _toolDown(e, notifier, activeTool);
              },
              onPointerMove:
                  dragTool ? (e) => _toolMove(e, notifier, activeTool) : null,
              onPointerUp:
                  dragTool ? (e) => _toolUp(e, notifier, activeTool) : null,
              onPointerCancel: dragTool ? (e) => _toolCancel(e, notifier) : null,
              onPointerSignal: (event) {
                if (event is PointerScrollEvent) {
                  notifier.zoomAtPoint(event.localPosition, event.scrollDelta.dy);
                }
              },
              child: GestureDetector(
              // Exclude ONLY trackpad so touchpad two-finger scroll falls
              // through to the Listener's onPointerSignal for zoom instead of
              // being consumed as a pan/tool-drag gesture (GitHub #90).
              // Stylus stays in — an allow-list that forgot it silently killed
              // tablet pen drawing on all three canvases.
              supportedDevices: const {
                PointerDeviceKind.mouse,
                PointerDeviceKind.touch,
                PointerDeviceKind.stylus,
                PointerDeviceKind.invertedStylus,
              },
              // Pan + pinch-zoom in every tool. In navigate a single-finger
              // drag that starts on a text label moves it; in a drag tool the
              // pointer that is drawing owns the gesture until a second
              // finger turns it into a pinch.
              onScaleStart: _tokenDragActive
                  ? null
                  : (d) => _onNavScaleStart(d, notifier, activeTool),
              onScaleUpdate: _tokenDragActive
                  ? null
                  : (d) => _onNavScaleUpdate(d, notifier),
              onScaleEnd:
                  _tokenDragActive ? null : (_) => _onNavScaleEnd(notifier),

              // Tap-driven tools: navigate (delete mark), text (place label
              // via dialog).
              onTapUp: (activeTool == BattleMapTool.navigate ||
                      activeTool == BattleMapTool.text)
                  ? (details) =>
                      _handleTapUp(details.localPosition, notifier, activeTool)
                  : null,

              child: ClipRect(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Dark background
                    ColoredBox(color: palette.canvasBg),

                    // Layers 1-6 via CustomPaint (repaint driven by Listenable)
                    Consumer(builder: (context, ref, _) {
                      final mapState = ref.watch(battleMapProvider(widget.encounterId));
                      return RepaintBoundary(
                        child: CustomPaint(
                          size: canvasSize,
                          painter: BattleMapPainter(
                            mapState: mapState,
                            viewTransform: notifier.viewTransform,
                            strokeTick: notifier.strokeTick,
                            shapeTick: notifier.shapeTick,
                            palette: palette,
                            isDmView: true,
                            notifier: notifier,
                          ),
                        ),
                      );
                    }),

                    // Movement trail — under the tokens.
                    IgnorePointer(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          size: canvasSize,
                          painter: _MoveTrailPainter(notifier),
                        ),
                      ),
                    ),

                    // Token layer — Transform wrapper applies canvas→screen projection
                    _buildTokenLayer(palette, notifier),

                    // Distance label — above the tokens.
                    _buildMoveOverlay(notifier),

                    // Foreground vector shapes (object + GM layers + live draft),
                    // drawn ABOVE the tokens so object shapes sit over them
                    // (matches the player's z-order). IgnorePointer so it never
                    // steals token / canvas gestures.
                    Consumer(builder: (context, ref, _) {
                      final mapState =
                          ref.watch(battleMapProvider(widget.encounterId));
                      return IgnorePointer(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            size: canvasSize,
                            painter: BattleMapForegroundPainter(
                              palette: palette,
                              mapState: mapState,
                              viewTransform: notifier.viewTransform,
                              notifier: notifier,
                              shapeTick: notifier.shapeTick,
                              strokeTick: notifier.strokeTick,
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),  // GestureDetector
            );  // Listener

            final overlay = Stack(
              fit: StackFit.expand,
              children: [
                canvas,
                _buildEmptyMap(palette, notifier),
                Positioned(
                  left: 8,
                  right: phone ? 8 : 64,
                  top: 8,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: BattleMapOptions(encounterId: widget.encounterId),
                  ),
                ),
              ],
            );

            // Sidebar entity dropped on the map joins the encounter with its
            // token where it was dropped; a map image card is placed there.
            return DragTarget<String>(
              onWillAcceptWithDetails: (d) =>
                  ref.read(combatProvider.notifier).canAddToEncounter(d.data) ||
                  _droppedImage(d.data) != null,
              onAcceptWithDetails: (d) => _dropEntity(
                d.data,
                (context.findRenderObject()! as RenderBox).globalToLocal(d.offset),
              ),
              builder: (_, candidates, _) => DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  border: candidates.isEmpty
                      ? null
                      : Border.all(color: palette.tabIndicator, width: 2),
                ),
                child: overlay,
              ),
            );
          }),
        ),

        if (phone) BattleMapBar(encounterId: widget.encounterId, phone: true),
      ],
    ),
      ),
    );
  }

  /// A map with nothing on it says how to open one.
  Widget _buildEmptyMap(DmToolColors palette, BattleMapNotifier notifier) {
    return Consumer(builder: (context, ref, _) {
      final empty = ref.watch(battleMapProvider(widget.encounterId).select(
        (s) =>
            s.activeTool == BattleMapTool.navigate &&
            s.mapPath == null &&
            s.backgroundImage == null &&
            s.images.isEmpty &&
            s.strokes.isEmpty &&
            s.annotationImage == null &&
            s.shapes.isEmpty,
      ));
      final (mapPath, crowded) = ref.watch(combatProvider.select((s) => (
            s.activeEncounter?.mapPath,
            s.activeEncounter?.combatants.isNotEmpty ?? false,
          )));
      if (!empty || mapPath != null) return const SizedBox.shrink();
      final l = L10n.of(context)!;
      // The screen's context: the card is gone once the map is in.
      void pick(BattlemapSource source) => unawaited(openBattlemapPicker(
          this.context, this.ref, notifier,
          source: source));
      final shape = RoundedRectangleBorder(borderRadius: palette.br);
      return Align(
        // Out of the tokens' way once there are some.
        alignment: Alignment(0, crowded ? -0.85 : 0),
        child: SingleChildScrollView(
          child: BattleMapFloating(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: 232,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l.bmNoMapTitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: palette.uiFloatingText,
                    ),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: () => pick(BattlemapSource.device),
                    icon: const Icon(Icons.folder_open, size: 18),
                    label: Text(l.bmPickFromDevice),
                    style: FilledButton.styleFrom(
                      backgroundColor: palette.actionBtnBg,
                      foregroundColor: palette.actionBtnText,
                      shape: shape,
                    ),
                  ),
                  const SizedBox(height: 4),
                  OutlinedButton.icon(
                    onPressed: () => pick(BattlemapSource.location),
                    icon: const Icon(Icons.place_outlined, size: 18),
                    label: Text(
                      l.bmPickFromLocations,
                      textAlign: TextAlign.center,
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.uiFloatingText,
                      side: BorderSide(color: palette.uiFloatingBorder),
                      shape: shape,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => unawaited(
                              notifier.applyFreeMap(this.context)),
                          icon: const Icon(Icons.format_color_fill, size: 18),
                          label: Text(l.bmFreeMap),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: palette.uiFloatingText,
                            side: BorderSide(color: palette.uiFloatingBorder),
                            shape: shape,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border.all(color: palette.uiFloatingBorder),
                          borderRadius: palette.br,
                        ),
                        child: PenColorButton(
                          color: notifier.freeMapColor,
                          palette: palette,
                          tooltip: l.bmFreeMapColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  OutlinedButton.icon(
                    onPressed: () =>
                        unawaited(showLoadBattleDialog(this.context)),
                    icon: const Icon(Icons.bookmarks_outlined, size: 18),
                    label: Text(l.bmLoadBattle),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.uiFloatingText,
                      side: BorderSide(color: palette.uiFloatingBorder),
                      shape: shape,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l.bmImageFormats,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      color: palette.uiFloatingText.withValues(alpha: 0.65),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    });
  }

  // -------------------------------------------------------------------------
  // Token layer with Transform wrapper
  // -------------------------------------------------------------------------

  /// Looks up the combatant's source entity. Falls back to the characters
  /// list because [entityProvider] only injects chars whose `worldId` matches
  /// the active world — encounters can still reference orphan or
  /// other-world PCs.
  Entity? _entityFor(String? entityId) {
    if (entityId == null) return null;
    final entities = ref.read(entityProvider);
    final fromProvider = entities[entityId];
    if (fromProvider != null) return fromProvider;
    // Combined source: own chars + other-player chars from the world mirror.
    // The DM may add another player's PC to a combat (via the world chars
    // mirror) — that entity is in neither `entityProvider` nor `character
    // ListProvider`. `combatCharactersProvider` unions both.
    final chars = ref.read(combatCharactersProvider);
    for (final c in chars) {
      if (c.entity.id == entityId) return c.entity;
    }
    return null;
  }

  String? _entityImagePath(String? entityId) {
    final entity = _entityFor(entityId);
    if (entity == null) return null;
    if (entity.images.isNotEmpty) return entity.images.first;
    if (entity.imagePath.isNotEmpty) return entity.imagePath;
    return null;
  }

  Color _categoryColor(String? entityId, DmToolColors palette) {
    final entity = _entityFor(entityId);
    if (entity == null) return palette.tokenBorderNeutral;
    final schema = ref.read(worldSchemaProvider);
    for (final cat in schema.categories) {
      if (cat.slug == entity.categorySlug) {
        final hex = cat.color;
        if (hex.startsWith('#') && hex.length == 7) {
          return Color(int.parse('FF${hex.substring(1)}', radix: 16));
        }
        break;
      }
    }
    return palette.tokenBorderNeutral;
  }

  /// Token size multiplier for a combatant. A manual resize (an explicit entry
  /// in [BattleMapState.tokenSizeMultipliers]) always wins; otherwise the
  /// creature's 5e size drives a grid-anchored footprint — the multiplier is
  /// the creature's cell span, so the rendered px (`tokenSize × cells`) equals
  /// `cells × tokenSize`. The global token-size slider therefore scales all
  /// non-overridden tokens. Falls back to Medium (1 cell) when size is unknown.
  double _effectiveSizeMultiplier(
    String combatantId,
    String? entityId,
    BattleMapState s,
  ) {
    final manual = s.tokenSizeMultipliers[combatantId];
    if (manual != null) return manual;
    return tokenCellSpan(_entityFor(entityId), ref.read(entityProvider));
  }

  /// The picture of a map image card being dragged onto the map.
  String? _droppedImage(String entityId) {
    final e = ref.read(entityProvider)[entityId];
    return e != null && e.categorySlug == kMapImageCategorySlug
        ? mapImagePathOf(e)
        : null;
  }

  /// Adds [entityId] to the encounter and centres its new token on [local]
  /// (canvas-widget coordinates; the sidebar drags anchor on the pointer).
  void _dropEntity(String entityId, Offset local) {
    final picture = _droppedImage(entityId);
    if (picture != null) {
      unawaited(_notifier.addImage(picture,
          at: _notifier.screenToCanvas(local)));
      return;
    }
    ref.read(combatProvider.notifier).addCombatantFromEntity(entityId);
    final placed = ref.read(battleMapProvider(widget.encounterId)).tokenPositions;
    final added = ref
        .read(combatProvider)
        .activeEncounter
        ?.combatants
        .where((c) => c.entityId == entityId && !placed.containsKey(c.id))
        .lastOrNull;
    if (added == null) return;
    _notifier.moveToken(added.id, _notifier.screenToCanvas(local));
    if (ref.read(battleMapProvider(widget.encounterId)).gridSnap) {
      _notifier.snapTokenToGrid(added.id);
    }
    _notifier.persistTokenPositions();
  }

  Widget _buildTokenLayer(DmToolColors palette, BattleMapNotifier notifier) {
    final encounter = ref.watch(combatProvider.select((s) => s.activeEncounter));
    if (encounter == null) return const SizedBox.shrink();

    final mapState = ref.watch(battleMapProvider(widget.encounterId));
    // Tokens are only interactive in the navigate tool. With ruler/draw/fog
    // active, the user is operating on the canvas itself, so any pointer
    // event over a token should fall through to the gesture detector.
    final tokensInteractive = mapState.activeTool == BattleMapTool.navigate;

    // Assign default positions to newly added combatants
    final hasMissing = encounter.combatants.any(
      (c) => !mapState.tokenPositions.containsKey(c.id),
    );
    if (hasMissing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        notifier.ensureTokenPositions(encounter.combatants);
      });
    }

    // Canvas extent must be large enough so inverse-transformed screen
    // coordinates stay within the Stack's layout bounds for hit-testing.
    // Centred on canvas (0,0) so tokens left/above the map stay hittable.
    const canvasExtent = 20000.0;
    const canvasOrigin = canvasExtent / 2;

    return ValueListenableBuilder<ViewTransform>(
      valueListenable: notifier.viewTransform,
      builder: (context, vt, child) {
        return OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: 0,
          maxWidth: double.infinity,
          minHeight: 0,
          maxHeight: double.infinity,
          child: Transform(
            transform: Matrix4.identity()
              ..translateByDouble(vt.panOffset.dx, vt.panOffset.dy, 0, 1)
              ..scaleByDouble(vt.scale, vt.scale, 1, 1)
              ..translateByDouble(-canvasOrigin, -canvasOrigin, 0, 1),
            child: child,
          ),
        );
      },
      child: IgnorePointer(
        ignoring: !tokensInteractive,
        child: SizedBox(
        width: canvasExtent,
        height: canvasExtent,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            ...encounter.combatants.indexed.map((indexed) {
              final (index, c) = indexed;
              final pos = mapState.tokenPositions[c.id];
              if (pos == null) return const SizedBox.shrink();
              return TokenWidget(
                key: ValueKey('token_${c.id}'),
                combatant: c,
                tokenSize: (mapState.tokenSize *
                        _effectiveSizeMultiplier(c.id, c.entityId, mapState))
                    .round(),
                isActive: index == encounter.turnIndex,
                canvasPosition: pos,
                viewTransform: notifier.viewTransform,
                borderColor: _categoryColor(c.entityId, palette),
                imagePath: _entityImagePath(c.entityId),
                hidden: encounter.hiddenTokenIds.contains(c.id),
                palette: palette,
                onDragStart: () => setState(() => _tokenDragActive = true),
                onDragUpdate: (id, p) => notifier.dragTokenMove(
                  id,
                  p,
                  from: pos,
                  radius: mapState.tokenSize *
                      _effectiveSizeMultiplier(c.id, c.entityId, mapState) /
                      2,
                  color: _trailColor(c.entityId),
                ),
                onDragEnd: (id, finalCanvasPos) {
                  setState(() => _tokenDragActive = false);
                  // Commit final position to notifier
                  notifier.moveToken(id, finalCanvasPos);
                  if (mapState.gridSnap) notifier.snapTokenToGrid(id);
                  notifier.persistTokenPositions();
                  notifier.endTokenMove(
                      id,
                      ref
                          .read(battleMapProvider(widget.encounterId))
                          .tokenPositions[id]!);
                },
                onContextMenu: (id) => _showTokenMenu(id, mapState, notifier),
                canvasOrigin: canvasOrigin,
              );
            }),
          ],
        ),
      ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Token movement trail
  // -------------------------------------------------------------------------

  /// Fixed trail colour per kind: player green, NPC amber, monster red,
  /// anything else white. A free template (V20): the player card green,
  /// any other card its category's colour.
  Color _trailColor(String? entityId) {
    final slug = _entityFor(entityId)?.categorySlug;
    final schema = ref.read(worldSchemaProvider);
    if (isFreeTemplate(schema)) {
      final cat = schema.categories.where((c) => c.slug == slug).firstOrNull;
      if (cat == null) return Colors.white;
      if (cat.isPlayerCard == true) return const Color(0xFF4CAF50);
      return _categoryColor(entityId, Theme.of(context).extension<DmToolColors>()!);
    }
    if (kPlayerCategorySlugs.contains(slug)) return const Color(0xFF4CAF50);
    if (slug == 'npc') return const Color(0xFFFFC107);
    if (slug == 'monster') return const Color(0xFFE53935);
    return Colors.white;
  }

  ({double radius, Color color})? _trailStyle(String id) {
    final c = ref
        .read(combatProvider)
        .activeEncounter
        ?.combatants
        .where((c) => c.id == id)
        .firstOrNull;
    if (c == null) return null;
    final s = ref.read(battleMapProvider(widget.encounterId));
    return (
      radius: s.tokenSize * _effectiveSizeMultiplier(id, c.entityId, s) / 2,
      color: _trailColor(c.entityId),
    );
  }

  Widget _buildMoveOverlay(BattleMapNotifier notifier) {
    return ListenableBuilder(
      listenable:
          Listenable.merge([notifier.tokenMoves, notifier.viewTransform]),
      builder: (context, _) {
        final moves = notifier.tokenMoves.value.values;
        if (moves.isEmpty) return const SizedBox.shrink();
        final s = ref.read(battleMapProvider(widget.encounterId));
        return Stack(
          children: [
            for (final m in moves) _moveLabel(notifier, s, m),
          ],
        );
      },
    );
  }

  /// Distance [m]'s token has moved, next to the token.
  Widget _moveLabel(BattleMapNotifier notifier, BattleMapState s, TokenMove m) {
    final feet = gridPathFeet(
      m.points,
      gridSize: s.cellSize,
      feetPerCell: s.feetPerCell.toDouble(),
      rule: diagonalRuleFromInt(s.diagonalRule),
    );
    final meters = feet * 0.3; // 5e convention: 5 ft = 1.5 m
    final center = notifier.canvasToScreen(m.current);
    final r = m.radius * notifier.viewTransform.value.scale;
    return Positioned(
      left: center.dx + r + 6,
      top: center.dy - r,
      child: IgnorePointer(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            '${feet.toStringAsFixed(0)} ft · '
            '${meters.toStringAsFixed(meters % 1 == 0 ? 0 : 1)} m',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Gesture dispatch for drawing tools
  // -------------------------------------------------------------------------

  // Label drag (navigate tool): set while a single-finger drag that began on a
  // text label is repositioning it instead of panning the map.
  String? _draggingLabelId;
  Offset _lastDragCanvas = Offset.zero;

  // Dragging the selected / touched image (navigate tool): its body, its
  // resize corner or its rotate knob.
  _ImageDrag? _imageDrag;

  /// Where the last pointer went down. A scale gesture only starts once the
  /// pointer is past the touch slop — too far to tell which handle was grabbed.
  Offset? _downAt;

  /// The handle of the selected image under [screen], if any.
  _Handle? _handleAt(Offset screen, BattleMapNotifier notifier) {
    final image = notifier.current.selectedImage;
    if (image == null || image.locked) return null;
    final h = imageHandles(image, notifier.viewTransform.value);
    final reach = isPhone(context) ? 24.0 : 14.0;
    if ((screen - h.rotate).distance <= reach) return _Handle.rotate;
    // Inside the picture the handles shrink with it, so the middle of a small
    // one still moves it instead of resizing.
    final inside = image.contains(notifier.screenToCanvas(screen));
    final side = math.min(image.width, image.height) *
        notifier.viewTransform.value.scale;
    final corner = inside ? math.min(reach, side / 3) : reach;
    if (h.corners.any((c) => (screen - c).distance <= corner)) {
      return _Handle.resize;
    }
    return null;
  }

  bool _startImageDrag(
      ScaleStartDetails d, BattleMapNotifier notifier, BattleMapTool tool) {
    if (tool != BattleMapTool.navigate || d.pointerCount != 1) return false;
    final screen = _downAt ?? d.localFocalPoint;
    final canvas = notifier.screenToCanvas(screen);
    var handle = _handleAt(screen, notifier);
    var image = notifier.current.selectedImage;
    if (handle == null) {
      image = notifier.hitImage(canvas);
      if (image == null || image.locked) return false;
      notifier.selectImage(image.id);
      handle = _Handle.move;
    }
    notifier.beginImageEdit();
    _imageDrag = _ImageDrag(handle, image!, canvas);
    return true;
  }

  void _updateImageDrag(Offset screen, BattleMapNotifier notifier) {
    final drag = _imageDrag!;
    final canvas = notifier.screenToCanvas(screen);
    final start = drag.image;
    switch (drag.handle) {
      case _Handle.move:
        notifier.updateImage(
            start.copyWith(center: start.center + canvas - drag.from));
      case _Handle.resize:
        // Keeps the shape: the pointer's distance from the centre scales it.
        final was = (drag.from - start.center).distance;
        if (was < 1) return;
        final scale = ((canvas - start.center).distance / was)
            .clamp(12 / math.min(start.width, start.height), 50.0);
        notifier.updateImage(start.copyWith(
            width: start.width * scale, height: start.height * scale));
      case _Handle.rotate:
        final to = canvas - start.center;
        // The knob sits above the image, so "straight up" is no rotation.
        var angle = math.atan2(to.dx, -to.dy);
        const step = math.pi / 12; // 15°
        final nearest = (angle / step).roundToDouble() * step;
        if ((angle - nearest).abs() < 0.06) angle = nearest;
        notifier.updateImage(start.copyWith(rotation: angle));
    }
  }

  void _onNavScaleStart(
      ScaleStartDetails d, BattleMapNotifier notifier, BattleMapTool tool) {
    final canvas = notifier.screenToCanvas(d.localFocalPoint);
    if (_startImageDrag(d, notifier, tool)) return;
    final id = tool == BattleMapTool.navigate && d.pointerCount == 1
        ? notifier.hitTextLabel(canvas)
        : null;
    if (id != null) {
      _draggingLabelId = id;
      _lastDragCanvas = canvas;
      return;
    }
    notifier.onScaleStart(d);
  }

  void _onNavScaleUpdate(ScaleUpdateDetails d, BattleMapNotifier notifier) {
    // A live tool drag owns its pointer; pinch/pan resume once a second
    // finger cancels it.
    if (_toolPointer != null) return;
    if (_imageDrag != null) {
      _updateImageDrag(d.localFocalPoint, notifier);
      return;
    }
    if (_draggingLabelId != null) {
      final canvas = notifier.screenToCanvas(d.localFocalPoint);
      notifier.moveShapeBy(_draggingLabelId!, canvas - _lastDragCanvas);
      _lastDragCanvas = canvas;
      return;
    }
    notifier.onScaleUpdate(d);
  }

  void _onNavScaleEnd(BattleMapNotifier notifier) {
    final drag = _imageDrag;
    if (drag != null) {
      _imageDrag = null;
      notifier.endImageEdit(snap: drag.handle == _Handle.move);
      return;
    }
    if (_draggingLabelId != null) {
      _draggingLabelId = null;
      notifier.commitShapeMove();
      return;
    }
    notifier.onScaleEnd();
  }

  // -------------------------------------------------------------------------
  // Raw pointer input for the drag tools (mirrors the mind map pen)
  // -------------------------------------------------------------------------

  int? _toolPointer;
  PointerDeviceKind? _toolKind;
  final _downPointers = <int>{};
  // Once a stylus touches the canvas, fingers stop drawing (palm rejection)
  // and only pan/zoom.
  bool _stylusSeen = false;

  void _resetTool() {
    _downPointers.clear();
    _toolPointer = null;
    _toolKind = null;
  }

  void _toolDown(
      PointerDownEvent e, BattleMapNotifier notifier, BattleMapTool tool) {
    _downPointers.add(e.pointer);
    if (e.kind == PointerDeviceKind.stylus ||
        e.kind == PointerDeviceKind.invertedStylus) {
      _stylusSeen = true;
    }
    if (_toolPointer != null) {
      // Second finger on a finger drag → it's a pinch, drop the drag. A
      // stylus drag ignores the palm.
      if (_toolKind == PointerDeviceKind.touch) {
        _toolPointer = null;
        _toolKind = null;
        unawaited(notifier.cancelToolDrag());
      }
      return;
    }
    if (_downPointers.length > 1 || _tokenDragActive) return;
    final canDraw = switch (e.kind) {
      PointerDeviceKind.stylus || PointerDeviceKind.invertedStylus => true,
      PointerDeviceKind.touch => !_stylusSeen,
      PointerDeviceKind.mouse => e.buttons == kPrimaryMouseButton,
      _ => false,
    };
    if (!canDraw) return;
    _toolPointer = e.pointer;
    _toolKind = e.kind;
    _handlePanStart(e.localPosition, notifier, tool);
  }

  void _toolMove(
      PointerMoveEvent e, BattleMapNotifier notifier, BattleMapTool tool) {
    if (e.pointer != _toolPointer) return;
    _handlePanUpdate(e.localPosition, notifier, tool);
  }

  void _toolUp(
      PointerUpEvent e, BattleMapNotifier notifier, BattleMapTool tool) {
    _downPointers.remove(e.pointer);
    if (e.pointer != _toolPointer) return;
    _toolPointer = null;
    _toolKind = null;
    unawaited(_handlePanEnd(notifier, tool));
  }

  void _toolCancel(PointerCancelEvent e, BattleMapNotifier notifier) {
    _downPointers.remove(e.pointer);
    if (e.pointer != _toolPointer) return;
    _toolPointer = null;
    _toolKind = null;
    unawaited(notifier.cancelToolDrag());
  }

  void _handlePanStart(Offset localPos, BattleMapNotifier notifier, BattleMapTool activeTool) {
    final canvas = notifier.screenToCanvas(localPos);
    switch (activeTool) {
      case BattleMapTool.fogAdd:
      case BattleMapTool.fogErase:
        notifier.startFogDraft(canvas);
      case BattleMapTool.draw:
        notifier.startAnnotationStroke(canvas);
      case BattleMapTool.ruler:
      case BattleMapTool.circle:
      case BattleMapTool.aoeCone:
      case BattleMapTool.aoeLine:
      case BattleMapTool.aoeCircle:
      case BattleMapTool.aoeSquare:
      case BattleMapTool.aoeSector:
        notifier.startMeasurement(canvas);
      case BattleMapTool.eraseMark:
        // Whole-delete vector strokes/marks crossed + start an erase path that
        // pixel-clears the legacy annotation bitmap (baked-in old drawings).
        notifier.eraseMarksAt(canvas);
        notifier.startAnnotationStroke(canvas, erase: true);
      case BattleMapTool.rect:
        notifier.startShapeDraft(canvas, ShapeKind.rect);
      case BattleMapTool.line:
        notifier.startShapeDraft(canvas, ShapeKind.line);
      case BattleMapTool.text:
        break; // tap-driven (handled in onTapUp)
      case BattleMapTool.gridAlign:
        notifier.startAlign(canvas);
      case BattleMapTool.navigate:
        break;
    }
  }

  void _handlePanUpdate(Offset localPos, BattleMapNotifier notifier, BattleMapTool activeTool) {
    final canvas = notifier.screenToCanvas(localPos);
    switch (activeTool) {
      case BattleMapTool.fogAdd:
      case BattleMapTool.fogErase:
        notifier.continueFogDraft(canvas);
      case BattleMapTool.draw:
        notifier.continueAnnotationStroke(canvas);
      case BattleMapTool.ruler:
      case BattleMapTool.circle:
      case BattleMapTool.aoeCone:
      case BattleMapTool.aoeLine:
      case BattleMapTool.aoeCircle:
      case BattleMapTool.aoeSquare:
      case BattleMapTool.aoeSector:
        notifier.updateMeasurement(canvas);
      case BattleMapTool.eraseMark:
        notifier.eraseMarksAt(canvas);
        notifier.continueAnnotationStroke(canvas);
      case BattleMapTool.rect:
      case BattleMapTool.line:
        notifier.updateShapeDraft(canvas);
      case BattleMapTool.text:
        break; // tap-driven
      case BattleMapTool.gridAlign:
        notifier.updateAlign(canvas);
      case BattleMapTool.navigate:
        break;
    }
  }

  Future<void> _handlePanEnd(BattleMapNotifier notifier, BattleMapTool activeTool) async {
    switch (activeTool) {
      case BattleMapTool.fogAdd:
      case BattleMapTool.fogErase:
        await notifier.commitFogDraft();
      case BattleMapTool.draw:
        notifier.endAnnotationStroke();
      case BattleMapTool.ruler:
      case BattleMapTool.circle:
      case BattleMapTool.aoeCone:
      case BattleMapTool.aoeLine:
      case BattleMapTool.aoeCircle:
      case BattleMapTool.aoeSquare:
      case BattleMapTool.aoeSector:
        notifier.commitMeasurement();
      case BattleMapTool.eraseMark:
        await notifier
            .commitEraseStroke(); // DM-cosmetic bitmap clear; vector deletes already synced live
      case BattleMapTool.rect:
      case BattleMapTool.line:
        notifier.commitShapeDraft();
      case BattleMapTool.text:
        break; // tap-driven
      case BattleMapTool.gridAlign:
        notifier.endAlign();
      case BattleMapTool.navigate:
        break;
    }
  }

  /// Tap handler for the tap-driven tools. Navigate deletes the nearest mark;
  /// polygon appends a vertex (closing when tapping near the first); text opens
  /// a dialog and places a label at the tapped point.
  Future<void> _handleTapUp(
      Offset localPos, BattleMapNotifier notifier, BattleMapTool activeTool) async {
    final canvas = notifier.screenToCanvas(localPos);
    switch (activeTool) {
      case BattleMapTool.navigate:
        // A tap picks an image (locked ones too, to unlock them); elsewhere it
        // drops the selection and deletes the mark under it.
        final image = notifier.hitImage(canvas);
        notifier.selectImage(image?.id);
        if (image == null) notifier.deleteMeasurementAt(canvas);
      case BattleMapTool.text:
        final text = await _showTextShapeDialog();
        if (!mounted || text == null || text.trim().isEmpty) return;
        notifier.addTextShape(canvas, text);
      default:
        break;
    }
  }

  /// Single-field dialog for the text-label tool. Returns the entered string,
  /// or null if cancelled / empty.
  Future<String?> _showTextShapeDialog() {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(L10n.of(context)!.bmAddLabel),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 1,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(hintText: L10n.of(context)!.bmLabelText),
          onSubmitted: (v) => Navigator.of(ctx).pop(v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(L10n.of(context)!.btnCancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: Text(L10n.of(context)!.btnAdd),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Token context menu (damage / heal / hide / resize / condition / remove)
  // -------------------------------------------------------------------------

  void _showTokenMenu(
    String id,
    BattleMapState mapState,
    BattleMapNotifier notifier,
  ) {
    var amount = 5;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          // Read the notifier FRESH on every rebuild/press — never capture it.
          // combatProvider rebuilds on campaignRevisionProvider bumps (a CDC
          // echo from our own save fires one), disposing the old notifier; a
          // captured reference would throw "used after dispose".
          final enc = ref.read(combatProvider).activeEncounter;
          Combatant? c;
          if (enc != null) {
            for (final x in enc.combatants) {
              if (x.id == id) {
                c = x;
                break;
              }
            }
          }
          if (c == null) return const SizedBox.shrink();
          final hidden = enc!.hiddenTokenIds.contains(id);

          void quick(int delta) {
            ref.read(combatProvider.notifier).modifyHp(id, delta);
            setLocal(() {});
          }

          return AlertDialog(
            title: Text(srdCombatantName(context, c),
                overflow: TextOverflow.ellipsis),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  L10n.of(context)!.bmHpLine('${c.hp}', '${c.maxHp}'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: '$amount',
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: L10n.of(context)!.bmAmount,
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (v) => amount = int.tryParse(v)?.abs() ?? 0,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonal(
                        onPressed: () => quick(-amount),
                        child: Text(L10n.of(context)!.bmDamage),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.tonal(
                        onPressed: () => quick(amount),
                        child: Text(L10n.of(context)!.bmHeal),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          ref.read(combatProvider.notifier).toggleTokenHidden(id);
                          setLocal(() {});
                        },
                        icon: Icon(
                          hidden ? Icons.visibility : Icons.visibility_off,
                        ),
                        label: Text(hidden ? L10n.of(context)!.bmReveal : L10n.of(context)!.bmHide),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _showResizeDialog(id, mapState, notifier);
                        },
                        icon: const Icon(Icons.aspect_ratio),
                        label: Text(L10n.of(context)!.bmResize),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          showAddConditionDialog(context, ref, id);
                        },
                        icon: const Icon(Icons.healing),
                        label: Text(L10n.of(context)!.sessionAddConditionTitle),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          // Undoable via the combat tracker's undo stack.
                          ref.read(combatProvider.notifier).deleteCombatant(id);
                        },
                        icon: const Icon(Icons.person_remove),
                        label: Text(L10n.of(context)!.btnRemove),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(L10n.of(context)!.btnClose),
              ),
            ],
          );
        },
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Token resize dialog
  // -------------------------------------------------------------------------

  void _showResizeDialog(String id, BattleMapState mapState, BattleMapNotifier notifier) {
    // Seed from the effective multiplier so a Large creature opens showing its
    // auto ~2× footprint rather than 1×.
    String? entityId;
    final enc = ref.read(combatProvider).activeEncounter;
    if (enc != null) {
      for (final c in enc.combatants) {
        if (c.id == id) {
          entityId = c.entityId;
          break;
        }
      }
    }
    var multiplier = _effectiveSizeMultiplier(id, entityId, mapState);

    showDialog<void>(
      context: context,
      builder: (ctx) => Theme(
        data: battleMapDialogTheme(context),
        child: AlertDialog(
        title: Text(L10n.of(context)!.bmTokenSizeMultiplier),
        content: StatefulBuilder(
          builder: (ctx, setDialogState) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${multiplier.toStringAsFixed(2)}x'),
              Slider(
                value: multiplier.clamp(0.25, 4.0),
                min: 0.25,
                max: 4.0,
                divisions: 15,
                onChanged: (v) => setDialogState(() => multiplier = v),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              notifier.setTokenSizeMultiplier(id, multiplier);
              Navigator.pop(ctx);
            },
            child: Text(L10n.of(context)!.hubFilterApply),
          ),
        ],
        ),
      ),
    );
  }
}

enum _Handle { move, resize, rotate }

class _ImageDrag {
  final _Handle handle;

  /// The image as it was when the drag began.
  final MapImage image;

  /// Canvas position where it began.
  final Offset from;

  const _ImageDrag(this.handle, this.image, this.from);
}

/// Screen-space dashed curves of the tokens' movement trails.
class _MoveTrailPainter extends CustomPainter {
  final BattleMapNotifier notifier;

  _MoveTrailPainter(this.notifier)
      : super(
            repaint: Listenable.merge(
                [notifier.tokenMoves, notifier.viewTransform]));

  // Dashes are measured in screen px, so a dashed path depends on its trail
  // and the zoom but not on the pan: built once per (trail, scale) at the
  // origin and translated — a pan repaints without re-measuring it, and a
  // drag re-measures only the trail being dragged.
  final Map<String, (TokenMove, double, Path)> _cache = {};

  Path _dashes(TokenMove m, double scale) {
    final hit = _cache[m.id];
    if (hit != null && identical(hit.$1, m) && hit.$2 == scale) return hit.$3;
    const dash = 12.0, gap = 8.0;
    final dashed = Path();
    final curve = buildStrokePath([for (final p in m.points) p * scale]);
    for (final metric in curve.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += dash + gap) {
        dashed.addPath(metric.extractPath(d, d + dash), Offset.zero);
      }
    }
    _cache[m.id] = (m, scale, dashed);
    return dashed;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final moves = notifier.tokenMoves.value;
    _cache.removeWhere((id, _) => !moves.containsKey(id));
    if (moves.isEmpty) return;
    final vt = notifier.viewTransform.value;
    canvas.save();
    canvas.translate(vt.panOffset.dx, vt.panOffset.dy);
    final paint = Paint()
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final m in moves.values) {
      canvas.drawPath(_dashes(m, vt.scale), paint..color = m.color);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MoveTrailPainter old) => false;
}
