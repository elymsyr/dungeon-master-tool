import 'dart:math' as math;
import 'dart:ui';

/// A picture placed on the battle map (token art, a trap, a boat, a map
/// piece). Lives in `Encounter.mapImages`; list order is paint order.
class MapImage {
  final String id;

  /// Local file path or media ref — resolved like the background map.
  final String path;

  /// Centre and size in canvas px.
  final Offset center;
  final double width;
  final double height;

  /// Clockwise rotation in radians, around [center].
  final double rotation;

  /// Players never receive a hidden image; the DM sees it ghosted.
  final bool hidden;

  /// A locked image can be selected but not moved, resized or rotated.
  final bool locked;

  const MapImage({
    required this.id,
    required this.path,
    required this.center,
    required this.width,
    required this.height,
    this.rotation = 0,
    this.hidden = false,
    this.locked = false,
  });

  MapImage copyWith({
    String? id,
    String? path,
    Offset? center,
    double? width,
    double? height,
    double? rotation,
    bool? hidden,
    bool? locked,
  }) =>
      MapImage(
        id: id ?? this.id,
        path: path ?? this.path,
        center: center ?? this.center,
        width: width ?? this.width,
        height: height ?? this.height,
        rotation: rotation ?? this.rotation,
        hidden: hidden ?? this.hidden,
        locked: locked ?? this.locked,
      );

  /// Unrotated rect around [center].
  Rect get rect =>
      Rect.fromCenter(center: center, width: width, height: height);

  /// [p] in the image's own (unrotated) frame, relative to [center].
  Offset toLocal(Offset p) {
    final d = p - center;
    final c = math.cos(-rotation), s = math.sin(-rotation);
    return Offset(d.dx * c - d.dy * s, d.dx * s + d.dy * c);
  }

  /// Canvas position of a point given in the image's own frame.
  Offset toCanvas(Offset local) {
    final c = math.cos(rotation), s = math.sin(rotation);
    return center +
        Offset(local.dx * c - local.dy * s, local.dx * s + local.dy * c);
  }

  bool contains(Offset p) {
    final l = toLocal(p);
    return l.dx.abs() <= width / 2 && l.dy.abs() <= height / 2;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'path': path,
        'x': center.dx,
        'y': center.dy,
        'w': width,
        'h': height,
        if (rotation != 0) 'r': rotation,
        if (hidden) 'hidden': true,
        if (locked) 'locked': true,
      };

  /// Null for anything malformed — a bad entry is dropped, never fatal.
  static MapImage? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['id'], path = json['path'];
    final x = json['x'], y = json['y'], w = json['w'], h = json['h'];
    if (id is! String || path is! String || path.isEmpty) return null;
    if (x is! num || y is! num || w is! num || h is! num) return null;
    if (w <= 0 || h <= 0) return null;
    return MapImage(
      id: id,
      path: path,
      center: Offset(x.toDouble(), y.toDouble()),
      width: w.toDouble(),
      height: h.toDouble(),
      rotation: (json['r'] as num?)?.toDouble() ?? 0,
      hidden: json['hidden'] == true,
      locked: json['locked'] == true,
    );
  }

  static List<MapImage> parseList(Object? json) => [
        if (json is List)
          for (final e in json) ?tryParse(e),
      ];

  @override
  bool operator ==(Object other) =>
      other is MapImage &&
      other.id == id &&
      other.path == path &&
      other.center == center &&
      other.width == width &&
      other.height == height &&
      other.rotation == rotation &&
      other.hidden == hidden &&
      other.locked == locked;

  @override
  int get hashCode => Object.hash(
      id, path, center, width, height, rotation, hidden, locked);
}

/// Codex category of the reusable picture cards ("Map images").
const kMapImageCategorySlug = 'map-image';
