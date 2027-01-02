import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Decodes [source] no larger than it takes to cover a [pixels] × [pixels]
/// square. [ResizeImage] needs to know the picture's shape to do this; here the
/// decoder tells it. Card art is 922 px wide and a list shows it at 52, so the
/// difference is 3.4 MB against 90 KB for every row.
class CoverImage extends ImageProvider<CoverImageKey> {
  const CoverImage(this.source, this.pixels);

  final ImageProvider source;
  final int pixels;

  /// For a box whose longest side is [extent] logical pixels. Sizes are rounded
  /// up in steps, so that neighbouring sizes share one decoded picture.
  static ImageProvider fit(
    BuildContext context,
    ImageProvider source,
    double extent,
  ) {
    // Past 2x nobody sees the difference on a picture this large.
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final px = extent * (extent > 160 ? math.min(dpr, 2) : dpr);
    return CoverImage(source, (px / 32).ceil() * 32);
  }

  @override
  Future<CoverImageKey> obtainKey(ImageConfiguration configuration) {
    // Stays synchronous when the source's key is, so a picture already in the
    // cache shows on the first frame.
    final key = source.obtainKey(configuration);
    return key is SynchronousFuture<Object>
        ? SynchronousFuture(_sync(key))
        : key.then((k) => CoverImageKey(k, pixels));
  }

  CoverImageKey _sync(SynchronousFuture<Object> f) {
    late CoverImageKey out;
    f.then((k) => out = CoverImageKey(k, pixels));
    return out;
  }

  @override
  ImageStreamCompleter loadImage(
    CoverImageKey key,
    ImageDecoderCallback decode,
  ) {
    final completer = source.loadImage(
      key.source,
      (buffer, {ui.TargetImageSizeCallback? getTargetSize}) => decode(
        buffer,
        getTargetSize: (w, h) {
          final short = math.min(w, h);
          if (short <= pixels) return const ui.TargetImageSize();
          // One axis: the decoder keeps the shape.
          return w <= h
              ? ui.TargetImageSize(width: pixels)
              : ui.TargetImageSize(height: pixels);
        },
      ),
    );
    return completer;
  }

  @override
  bool operator ==(Object other) =>
      other is CoverImage && other.source == source && other.pixels == pixels;

  @override
  int get hashCode => Object.hash(source, pixels);
}

@immutable
class CoverImageKey {
  const CoverImageKey(this.source, this.pixels);
  final Object source;
  final int pixels;

  @override
  bool operator ==(Object other) =>
      other is CoverImageKey &&
      other.source == source &&
      other.pixels == pixels;

  @override
  int get hashCode => Object.hash(source, pixels);
}
