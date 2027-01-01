import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Bir şikâyete en çok bu kadar resim eklenir (migration 135 ile aynı).
const int kReportMaxImages = 3;

/// `report-attachments` bucket'ının dosya tavanı.
const int kReportImageMaxBytes = 5 * 1024 * 1024;

/// Resmi en uzun kenarı 1600 px olan PNG'ye yeniden çizer. Yeniden çizmek
/// telefon fotoğrafındaki konum gibi EXIF bilgisini de atar. Resim değilse
/// null.
Future<Uint8List?> shrinkReportImage(Uint8List bytes) async {
  try {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    final longest = math.max(descriptor.width, descriptor.height);
    for (var side = math.min(longest, 1600); side >= 1; side ~/= 2) {
      final codec = await descriptor.instantiateCodec(
        targetWidth: math.max(1, descriptor.width * side ~/ longest),
        targetHeight: math.max(1, descriptor.height * side ~/ longest),
      );
      final image = (await codec.getNextFrame()).image;
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      codec.dispose();
      if (data == null) return null;
      if (data.lengthInBytes <= kReportImageMaxBytes) {
        return data.buffer.asUint8List();
      }
    }
  } catch (_) {}
  return null;
}
