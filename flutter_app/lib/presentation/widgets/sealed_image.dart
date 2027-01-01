import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../../application/services/media_seal.dart';

/// Mühürlü görsel dosyası için [FileImage] karşılığı: baytlar yalnız bellekte
/// açılır.
@immutable
class SealedFileImage extends ImageProvider<SealedFileImage> {
  const SealedFileImage(this.file);

  final File file;

  @override
  Future<SealedFileImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
          SealedFileImage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1);

  Future<ui.Codec> _load(ImageDecoderCallback decode) async => decode(
      await ui.ImmutableBuffer.fromUint8List(await MediaSeal.readBytes(file)));

  @override
  bool operator ==(Object other) =>
      other is SealedFileImage && other.file.path == file.path;

  @override
  int get hashCode => file.path.hashCode;
}
