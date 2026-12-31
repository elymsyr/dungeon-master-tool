import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui show instantiateImageCodec;

import '../../domain/value_objects/grid_geometry.dart';
import '../../domain/value_objects/map_image.dart';
import '../../domain/entities/character.dart';
import '../../domain/entities/entity.dart';
import '../../domain/entities/projection/battle_map_snapshot.dart';
import '../../domain/entities/schema/world_schema.dart';
import '../../domain/entities/session.dart';
import '../../domain/services/content_translator.dart';
import '../../domain/value_objects/creature_size.dart';
import '../../domain/value_objects/map_shape.dart';
import '../providers/character_provider.dart' show kPlayerCategorySlugs;

/// Builds a [BattleMapSnapshot] from a live [Encounter] + the entity map.
/// Pure function (no Riverpod, no state) so it can be unit-tested and reused
/// from anywhere.
///
/// The snapshot is built once per push — the canvas dimensions are derived
/// from the background image when available, otherwise default 2048x2048.
class BattleMapSnapshotBuilder {
  /// Builds a snapshot synchronously. Canvas dimensions default to 2048x2048
  /// if the background hasn't been measured yet — call [measureCanvas] first
  /// for accurate dimensions.
  ///
  /// [schema] is used to mirror the DM-side category color on the player
  /// view (the DM token border is the entity's category color from the
  /// world schema). Pass `null` only from contexts where no schema is
  /// available — colors will fall back to a neutral gray.
  static BattleMapSnapshot build({
    required Encounter encounter,
    required Map<String, Entity> entities,
    WorldSchema? schema,
    Iterable<Character> characters = const [],
    int canvasWidth = 2048,
    int canvasHeight = 2048,
  }) {
    // Characters' entities aren't always present in [entities] (the
    // EntityNotifier only injects chars matching the active world). Build a
    // local fallback so combatants whose `entityId` points at a character
    // still resolve to a PC entity (→ correct image, isPlayer=true, HP shown).
    final charEntities = <String, Entity>{
      for (final c in characters) c.entity.id: c.entity,
    };
    // Index categories by slug for O(1) color lookup.
    final categoryColors = <String, String>{};
    if (schema != null) {
      for (final cat in schema.categories) {
        categoryColors[cat.slug] = cat.color;
      }
    }

    final cell = encounter.gridCell > 0
        ? encounter.gridCell
        : encounter.gridSize.toDouble();
    final tokens = <TokenSnapshot>[];
    // Per-token size multiplier sent to players. A manual resize wins; else the
    // creature's 5e size drives a grid-anchored footprint (`cells × gridSize /
    // tokenSize`), so the player renders the same whole-cell footprint as the
    // DM with no painter change and no size data leaked (just a number).
    final tokenSizeMultsDouble = <String, double>{};
    var col = 0;
    var row = 0;
    for (final c in encounter.combatants) {
      // Hidden tokens are DM-only — never enter the player projection. Filter
      // on the send side (not the player renderer) so a hidden token's
      // position/HP/name never reaches the player at all.
      if (encounter.hiddenTokenIds.contains(c.id)) continue;
      // Resolve position from encounter.tokenPositions or default grid
      double x;
      double y;
      final raw = encounter.tokenPositions[c.id];
      if (raw is Map) {
        x = (raw['x'] as num?)?.toDouble() ?? 0;
        y = (raw['y'] as num?)?.toDouble() ?? 0;
      } else {
        final gs = cell;
        x = encounter.gridOffsetX + (col + 1.5) * gs;
        y = encounter.gridOffsetY + (row + 1.5) * gs;
        col++;
        if (col > 4) {
          col = 0;
          row++;
        }
      }

      // Entity-derived visuals. Fall back to the characters lookup so PCs
      // not yet injected into the entity provider still resolve.
      final entity = c.entityId != null
          ? (entities[c.entityId!] ?? charEntities[c.entityId!])
          : null;
      String? imagePath;
      if (entity != null) {
        if (entity.imagePath.isNotEmpty) {
          imagePath = entity.imagePath;
        } else if (entity.images.isNotEmpty) {
          imagePath = entity.images.first;
        }
      }
      final colorHex = _resolveColor(entity, c, categoryColors);
      final isPlayer = entity != null &&
          kPlayerCategorySlugs.contains(entity.categorySlug);
      // A monster/NPC's HP is DM-only unless "show all HP" is on: filtered
      // send-side like the hidden tokens — the player view's `???` is only
      // cosmetic, the numbers would still sit in `world_projection`.
      final showHp = isPlayer || encounter.showAllHp;

      final manualMult = encounter.tokenSizeMultipliers[c.id];
      final cells = tokenCellSpan(entity, entities);
      tokenSizeMultsDouble[c.id] = manualMult ??
          GridGeometry(cell).autoTokenMultiplier(cells, encounter.tokenSize);

      tokens.add(TokenSnapshot(
        id: c.id,
        name: c.name,
        nameScope: entity != null &&
                isSrdCard(entity.source) &&
                entity.name == c.name
            ? entity.categorySlug
            : null,
        x: x,
        y: y,
        imagePath: imagePath,
        colorHex: colorHex,
        isPlayer: isPlayer,
        hp: showHp ? c.hp : 0,
        maxHp: showHp ? c.maxHp : 0,
        init: c.init,
        conditions: c.conditions.map((cond) {
          // Resolve the condition entity's first image so the player-side
          // initiative panel can show condition art instead of plain text.
          String? condImage;
          if (cond.entityId != null) {
            final ce = entities[cond.entityId!] ?? charEntities[cond.entityId!];
            if (ce != null) {
              if (ce.imagePath.isNotEmpty) {
                condImage = ce.imagePath;
              } else if (ce.images.isNotEmpty) {
                condImage = ce.images.first;
              }
            }
          }
          return ConditionSnapshot(
            name: cond.name,
            turns: cond.duration,
            imagePath: condImage,
          );
        }).toList(),
      ));
    }

    return BattleMapSnapshot(
      mapPath: encounter.mapPath,
      fogDataBase64: encounter.fogData,
      canvasWidth: canvasWidth,
      canvasHeight: canvasHeight,
      gridSize: encounter.gridSize,
      gridCell: encounter.gridCell,
      gridOffsetX: encounter.gridOffsetX,
      gridOffsetY: encounter.gridOffsetY,
      images: [
        for (final i in MapImage.parseList(encounter.mapImages))
          if (!i.hidden) i,
      ],
      gridVisible: encounter.gridVisible,
      gridCoordinates: encounter.gridCoordinates,
      feetPerCell: encounter.feetPerCell,
      diagonalRule: encounter.diagonalRule,
      // Not `sceneVectorJson`: the raw scene blob carries the GM layer (secret
      // notes), and nothing on the player side renders it — only the filtered
      // `shapes` go out.
      shapes: _parseShapes(encounter.sceneVectorJson),
      showAllHp: encounter.showAllHp,
      hideTokenHud: encounter.hideTokenHud,
      tokenSize: encounter.tokenSize,
      tokenSizeMultipliers: tokenSizeMultsDouble,
      tokens: tokens,
      turnIndex: encounter.turnIndex,
    );
  }

  /// Parses the encounter's versioned scene blob into projected shapes,
  /// filtering the GM layer out send-side (it must never reach a player) —
  /// the same discipline as the hidden-token filter above.
  static List<ShapeSnapshot> _parseShapes(String sceneVectorJson) {
    if (sceneVectorJson.isEmpty) return const [];
    try {
      final decoded = jsonDecode(sceneVectorJson);
      if (decoded is! Map) return const [];
      final list = decoded['shapes'];
      if (list is! List) return const [];
      final out = <ShapeSnapshot>[];
      for (final e in list) {
        if (e is! Map) continue;
        final s = MapShape.fromJson(e.cast<String, dynamic>());
        if (s.layer == ShapeLayer.gm) continue;
        final flat = <double>[];
        for (final p in s.points) {
          flat
            ..add(p.dx)
            ..add(p.dy);
        }
        out.add(ShapeSnapshot(
          kind: s.kind.index,
          layer: s.layer.index,
          points: flat,
          colorHex: s.colorHex,
          strokeWidth: s.strokeWidth,
          filled: s.filled,
          text: s.text,
          fontSize: s.fontSize,
        ));
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  /// Reads the background image at [mapPath] and returns its pixel
  /// dimensions. Used once per map change to set the snapshot's canvas
  /// dimensions accurately.
  static Future<(int, int)> measureCanvas(String? mapPath) async {
    if (mapPath == null || mapPath.isEmpty) return (2048, 2048);
    try {
      final bytes = await File(mapPath).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final w = frame.image.width;
      final h = frame.image.height;
      frame.image.dispose();
      return (w, h);
    } catch (_) {
      return (2048, 2048);
    }
  }

  /// Mirrors the DM-side `_categoryColor` lookup in `battle_map_screen.dart`
  /// — the token border on the DM is the **entity category color** from
  /// the world schema, not a hash. We resolve to the same value here so the
  /// player view paints identical colors. Per-entity overrides via
  /// `fields['color']` take precedence (matching nothing in the DM today,
  /// but preserved for forward-compat).
  static String _resolveColor(
    Entity? entity,
    Combatant c,
    Map<String, String> categoryColors,
  ) {
    if (entity != null) {
      // Per-entity field override (forward-compat — not used by DM today).
      for (final key in ['color', 'token_color', 'tokenColor']) {
        final v = entity.fields[key];
        if (v is String && v.isNotEmpty) {
          return v.startsWith('#') ? v : '#$v';
        }
      }
      // Category color from the world schema (the DM's actual source).
      final cat = categoryColors[entity.categorySlug];
      if (cat != null && cat.isNotEmpty) {
        return cat.startsWith('#') ? cat : '#$cat';
      }
    }
    // Neutral fallback — matches `palette.tokenBorderNeutral` semantically.
    return '#808080';
  }
}
