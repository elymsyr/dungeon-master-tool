import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/services/asset_ref_resolver.dart';
import '../../application/services/media_seal.dart';
import '../../domain/value_objects/asset_ref.dart';
import '../../data/services/first_party_art_service.dart';
import '../l10n/app_localizations.dart';
import 'perf/cover_image.dart';
import 'perf/image_cache_size.dart';
import 'styled/reading_text.dart';
import 'sealed_image.dart';

/// Displays an image from an [AssetRef] — local path or `dmt-asset://` cloud
/// URI. Cloud refs download + cache on first render; subsequent renders hit
/// the SHA-keyed disk cache (see [AssetService.downloadAsset]).
///
/// While resolving, shows [placeholder]; on failure, shows [errorWidget] with
/// the reason as its tooltip (Faz 9).
class AssetRefImage extends ConsumerStatefulWidget {
  const AssetRefImage({
    super.key,
    required this.ref,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.cacheWidth,
    this.cacheHeight,
    this.extent,
    this.alignment = Alignment.center,
    this.placeholder,
    this.errorWidget,
  });

  final AssetRef ref;
  final BoxFit fit;
  final double? width;
  final double? height;
  final int? cacheWidth;
  final int? cacheHeight;

  /// The longest side of the box it covers, in logical pixels: the picture is
  /// decoded to that and no larger. See [CoverImage].
  final double? extent;
  final Alignment alignment;
  final Widget? placeholder;
  final Widget? errorWidget;

  @override
  ConsumerState<AssetRefImage> createState() => _AssetRefImageState();
}

class _AssetRefImageState extends ConsumerState<AssetRefImage> {
  late Future<File?> _future;
  Timer? _retry;
  int _attempt = 0;
  bool _sealed = false;

  @override
  void initState() {
    super.initState();
    _future = _resolve();
  }

  @override
  void didUpdateWidget(AssetRefImage old) {
    super.didUpdateWidget(old);
    if (old.ref != widget.ref) {
      _retry?.cancel();
      _attempt = 0;
      _future = _resolve();
    }
  }

  @override
  void dispose() {
    _retry?.cancel();
    super.dispose();
  }

  /// Bulut medyası bulunamazsa [mediaRetryDelay] aralıklarıyla yeniden
  /// denenir. Deneme sırasında spinner'a dönülmez: kırık ikon, görsel gelince
  /// yerini bırakır.
  Future<File?> _resolve() async {
    final target = widget.ref;
    if (target.isArt && FirstPartyArtService.bundledAsset(target.artName!) == null) {
      await FirstPartyArtService.loadBundledList();
      if (!mounted) return null;
    }
    if (_bundled != null) return null;
    final file = await ref.read(assetRefResolverProvider).resolve(target);
    if (file != null) _sealed = MediaSeal.isSealedSync(file);
    if (file == null && target.isContent && mounted && widget.ref == target) {
      _retry?.cancel();
      _retry = Timer(mediaRetryDelay(_attempt++), () async {
        final next = _resolve();
        if (await next != null && mounted && widget.ref == target) {
          setState(() {
            _future = next;
          });
        }
      });
    }
    return file;
  }

  /// The picture ships with the app: no file, no wait.
  String? get _bundled => widget.ref.isArt
      ? FirstPartyArtService.bundledAsset(widget.ref.artName!)
      : null;

  @override
  Widget build(BuildContext context) {
    final asset = _bundled;
    if (asset != null) return _image(context, AssetImage(asset));
    return FutureBuilder<File?>(
      future: _future,
      builder: (ctx, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return widget.placeholder ??
              const Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              );
        }
        final asset = _bundled;
        if (asset != null) return _image(context, AssetImage(asset));
        final file = snap.data;
        if (file == null) {
          final error =
              widget.errorWidget ?? const Icon(Icons.broken_image_outlined);
          final miss = ref.read(assetRefResolverProvider).missOf(widget.ref);
          final l10n = L10n.of(context);
          if (miss == null || l10n == null) return error;
          return Tooltip(
            message: switch (miss) {
              AssetMiss.notOnDevice => l10n.assetMissNotOnDevice,
              AssetMiss.notInCloud => l10n.assetMissNotInCloud,
              AssetMiss.downloadFailed => l10n.assetMissDownloadFailed,
            },
            child: error,
          );
        }
        return _image(context, _sealed ? SealedFileImage(file) : FileImage(file));
      },
    );
  }

  Widget _image(BuildContext context, ImageProvider source) {
    final extent = widget.extent;
    var autoW = widget.width != null
        ? cachePxFromLogical(context, widget.width!)
        : null;
    var autoH = widget.height != null
        ? cachePxFromLogical(context, widget.height!)
        : null;
    // Decode on one axis only. Setting both cacheWidth and cacheHeight
    // makes ResizeImage stretch the bitmap to those exact dims, distorting
    // the image before `fit` ever applies. Keep the larger axis so the
    // decoded resolution stays generous.
    if (autoW != null && autoH != null) {
      if (autoW >= autoH) {
        autoH = null;
      } else {
        autoW = null;
      }
    }
    return Image(
      image: extent != null
          ? CoverImage.fit(context, source, extent)
          : ResizeImage.resizeIfNeeded(
              widget.cacheWidth ?? autoW,
              widget.cacheHeight ?? autoH,
              source,
            ),
      fit: widget.fit,
      width: widget.width,
      height: widget.height,
      alignment: widget.alignment,
      // Decoded to the size it is shown at: there is nothing to scale down.
      filterQuality: extent != null ? FilterQuality.low : FilterQuality.medium,
      errorBuilder: (_, _, _) =>
          widget.errorWidget ?? const Icon(Icons.broken_image_outlined),
    );
  }
}

/// Fullscreen, pan/zoom preview of a single image ref.
void showAssetRefFullScreen(BuildContext context, String imagePath) {
  showDialog(
    context: context,
    builder: (ctx) => ReadingText(child: Dialog(
      insetPadding: EdgeInsets.zero,
      backgroundColor: Colors.black87,
      clipBehavior: Clip.hardEdge,
      shape: const RoundedRectangleBorder(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          InteractiveViewer(
            minScale: 0.5,
            maxScale: 4.0,
            // Ekran genişliğinin 2x'i kadar decode — 4x zoom'da makul
            // keskinlik, full-res photo'nun unbounded RGBA RAM'i olmadan.
            child: AssetRefImage(
              ref: AssetRef(imagePath),
              fit: BoxFit.contain,
              cacheWidth:
                  cachePxFromLogical(ctx, MediaQuery.sizeOf(ctx).width * 2),
            ),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: IconButton(
              icon: const Icon(Icons.close, color: Colors.white),
              onPressed: () => Navigator.pop(ctx),
            ),
          ),
        ],
      ),
    )),
  );
}
