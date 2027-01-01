import 'dart:convert';
import 'dart:typed_data';

/// Universal VTT — one JSON format under three extensions (Dungeondraft,
/// DungeonFog, Arkenforge…).
const kUvttExtensions = ['dd2vtt', 'uvtt', 'df2vtt'];

bool isUvttPath(String path) =>
    kUvttExtensions.contains(path.split('.').last.toLowerCase());

/// What we take from a Universal VTT file: the picture and where its squares
/// are. Walls, doors and lights are left in the file.
class UvttMap {
  const UvttMap({
    required this.image,
    required this.imageExtension,
    required this.columns,
    required this.originX,
    required this.originY,
    required this.pixelsPerGrid,
  });

  final Uint8List image;
  final String imageExtension;

  /// Map width in squares; 0 when the file does not say.
  final double columns;

  /// World square at the picture's top-left corner.
  final double originX;
  final double originY;
  final double pixelsPerGrid;

  /// Square size in pixels of the picture at [width] — the picture may have
  /// been redrawn smaller since it was exported.
  double cellFor(int width) => columns > 0 ? width / columns : pixelsPerGrid;

  /// Where the first grid line falls: 0 unless the export started mid-square.
  double offsetX(double cell) => (-originX % 1) * cell;
  double offsetY(double cell) => (-originY % 1) * cell;

  /// Throws [FormatException] when [source] is not a Universal VTT map.
  static UvttMap parse(String source) {
    final root = jsonDecode(source);
    if (root is! Map) throw const FormatException('not a JSON object');
    final resolution = root['resolution'];
    final encoded = root['image'];
    if (resolution is! Map || encoded is! String || encoded.isEmpty) {
      throw const FormatException('no resolution or image');
    }
    double read(Object? point, String key) {
      final v = point is Map ? point[key] : null;
      return v is num && v.isFinite ? v.toDouble() : 0;
    }

    final columns = read(resolution['map_size'], 'x');
    final ppg = resolution['pixels_per_grid'];
    if (ppg is! num || !(ppg > 0)) {
      throw const FormatException('no pixels_per_grid');
    }
    final image = base64.decode(
        base64.normalize(encoded.substring(encoded.indexOf(',') + 1)
            .replaceAll(RegExp(r'\s'), '')));
    return UvttMap(
      image: image,
      imageExtension: _extensionOf(image),
      columns: columns,
      originX: read(resolution['map_origin'], 'x'),
      originY: read(resolution['map_origin'], 'y'),
      pixelsPerGrid: ppg.toDouble(),
    );
  }

  static String _extensionOf(Uint8List b) {
    if (b.length > 12 && b[0] == 0x89 && b[1] == 0x50) return 'png';
    if (b.length > 12 && b[0] == 0xFF && b[1] == 0xD8) return 'jpg';
    if (b.length > 12 && b[0] == 0x52 && b[8] == 0x57) return 'webp';
    throw const FormatException('unknown picture type');
  }
}
