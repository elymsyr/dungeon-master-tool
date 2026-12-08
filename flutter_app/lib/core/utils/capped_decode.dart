import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Belleğe açılan tek bir içeriğin (marketplace payload'ı, .dmtz JSON girdisi)
/// açılmış boyut tavanı. Bundan büyüğü sıkıştırma bombası sayılır: 10 MB'lık
/// bir gzip gigabaytlara açılıp uygulamayı bellekten çökertebilir. Gerçek
/// içerik buna yaklaşmaz — marketplace bucket'ı sıkıştırılmış 10 MB'la sınırlı,
/// görseller payload'da değil R2'den ayrı iner.
const int kMaxInflatedBytes = 256 * 1024 * 1024;

class InflateLimitException implements Exception {
  const InflateLimitException(this.maxBytes);
  final int maxBytes;
  @override
  String toString() =>
      'InflateLimitException: açılmış içerik ${maxBytes ~/ (1024 * 1024)} MB '
      'sınırını aşıyor';
}

/// gzip'i parça parça açar; açılan bayt [maxBytes]'ı geçince durur ve
/// [InflateLimitException] fırlatır — bomba belleği doldurmadan kesilir.
Uint8List gunzipCapped(List<int> gz, {int maxBytes = kMaxInflatedBytes}) {
  final sink = _CapSink(maxBytes);
  final decoder = gzip.decoder.startChunkedConversion(sink);
  const step = 64 * 1024;
  for (var i = 0; i < gz.length; i += step) {
    final end = i + step < gz.length ? i + step : gz.length;
    decoder.addSlice(gz, i, end, false);
    if (sink.over) throw InflateLimitException(maxBytes);
  }
  decoder.close();
  if (sink.over) throw InflateLimitException(maxBytes);
  return sink.bytes.takeBytes();
}

class _CapSink extends ByteConversionSink {
  _CapSink(this.max);
  final int max;
  final bytes = BytesBuilder(copy: false);
  bool over = false;

  @override
  void add(List<int> chunk) {
    if (over) return;
    if (bytes.length + chunk.length > max) {
      over = true;
      bytes.clear();
      return;
    }
    bytes.add(chunk);
  }

  @override
  void close() {}
}

/// Zip girdisini belleğe açarken [maxBytes]'ı geçince [InflateLimitException]
/// fırlatan çıktı. `entry.writeContent(CappedOutputStream())` girdiyi parça
/// parça açar; `readBytes()` ise tamamını sınırsız açardı.
class CappedOutputStream extends OutputMemoryStream {
  CappedOutputStream({this.maxBytes = kMaxInflatedBytes});
  final int maxBytes;

  void _check(int n) {
    if (length + n > maxBytes) throw InflateLimitException(maxBytes);
  }

  @override
  void writeByte(int value) {
    _check(1);
    super.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, {int? length}) {
    _check(length ?? bytes.length);
    super.writeBytes(bytes, length: length);
  }

  @override
  void writeStream(InputStream stream) {
    _check(stream.length);
    super.writeStream(stream);
  }
}
