import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/providers/marketplace_listing_provider.dart';
import '../../core/config/share_link.dart';
import '../../core/config/supabase_config.dart';
import '../../core/config/url_scheme_registration.dart';
import '../../core/utils/error_format.dart';
import '../dialogs/marketplace_preview_dialog.dart';
import '../l10n/app_localizations.dart';
import '../router/app_router.dart';

/// Paylaşım linkiyle açılınca listing'in önizlemesini gösterir.
///
/// Link açılış ekranındayken gelirse bekler: oturum (ve kullanıcının
/// veritabanı) `/`'den çıkılırken kurulur, dünya oraya inmeli.
class ShareLinkListener extends ConsumerStatefulWidget {
  final Widget child;
  const ShareLinkListener({super.key, required this.child});

  @override
  ConsumerState<ShareLinkListener> createState() => _ShareLinkListenerState();
}

class _ShareLinkListenerState extends ConsumerState<ShareLinkListener> {
  StreamSubscription<Uri>? _sub;
  String? _pending;
  String? _lastCode;
  DateTime? _lastAt;

  @override
  void initState() {
    super.initState();
    if (!SupabaseConfig.isConfigured) return;
    unawaited(registerUrlScheme());
    appRouter.routerDelegate.addListener(_open);
    final links = AppLinks();
    _sub = links.uriLinkStream.listen(_receive);
    // Uygulamayı açan linki akış yalnız ilk dinleyiciye verir, o da
    // supabase_flutter (OAuth dönüşü için). Ayrıca sormak gerekiyor.
    unawaited(
      links.getInitialLink().then((uri) {
        if (uri != null) _receive(uri);
      }),
    );
  }

  void _receive(Uri uri) {
    final code = shareCodeFromUri(uri);
    if (code == null || !mounted) return;
    // İkisi birden verirse aynı önizleme iki kez açılmasın.
    final now = DateTime.now();
    if (code == _lastCode &&
        now.difference(_lastAt!) < const Duration(seconds: 3)) {
      return;
    }
    _lastCode = code;
    _lastAt = now;
    _pending = code;
    _open();
  }

  @override
  void dispose() {
    _sub?.cancel();
    appRouter.routerDelegate.removeListener(_open);
    super.dispose();
  }

  void _open() {
    if (_pending == null) return;
    // Router bildirimi build ortasında gelebilir; bir frame sonra bak.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final code = _pending;
      if (code == null || !mounted) return;
      final config = appRouter.routerDelegate.currentConfiguration;
      if (config.isEmpty || config.uri.path == '/') return;
      final context = appRouter.routerDelegate.navigatorKey.currentContext;
      if (context == null || !context.mounted) return;
      _pending = null;
      final l10n = L10n.of(context)!;
      final messenger = ScaffoldMessenger.of(context);
      try {
        final remote = ref.read(marketplaceListingsRemoteDsProvider);
        final id = await remote.resolveShareLink(code);
        final listing = id == null ? null : await remote.fetchListing(id);
        if (!context.mounted) return;
        if (listing == null) {
          messenger.showSnackBar(SnackBar(content: Text(l10n.shareLinkGone)));
          return;
        }
        await MarketplacePreviewDialog.show(context, listing: listing);
      } catch (e) {
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.marketplaceErrorPrefix(formatError(e)))),
        );
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
