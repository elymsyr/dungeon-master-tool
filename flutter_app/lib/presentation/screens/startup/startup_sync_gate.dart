import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import '../../../application/providers/auth_provider.dart';
import '../../../application/providers/campaign_provider.dart';
import '../../../application/providers/character_provider.dart';
import '../../../application/providers/cloud_push_provider.dart';
import '../../../application/providers/package_provider.dart';
import '../../../application/providers/user_session_provider.dart';
import '../../../application/providers/world_mirror_provider.dart';
import '../../../application/services/content_store.dart';
import '../../../application/services/pending_write_buffer.dart';
import '../../../application/services/seal_joined_content.dart';
import '../../../core/config/supabase_config.dart';
import '../../../data/database/database_provider.dart';
import '../../l10n/app_localizations.dart';
import '../../widgets/app_icon_image.dart';

/// Cold-start gate. Splash card with progress message stays on top until:
///   1. Pending local writes flushed (drain any debounce timers carried over
///      from previous run).
///   2. Active world (if any) subscribed to the DM's share channel.
///
/// Bulut sync kaldırıldı: artık buluttan çekilen bir dünya/karakter/paket
/// yok, yerel Drift kaynak-doğru. Geriye kalan tek ağ adımı, online bir
/// dünyadaysa paylaşım kanalına bağlanmak.
///
/// Whole sequence is best-effort with an 8s ceiling — offline / slow networks
/// don't block the user. Once done, `child` (the actual app shell) renders.
class StartupSyncGate extends ConsumerStatefulWidget {
  const StartupSyncGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<StartupSyncGate> createState() => _StartupSyncGateState();
}

class _StartupSyncGateState extends ConsumerState<StartupSyncGate> {
  bool _ready = false;
  /// Splash satırı: önce yerel yazımlar, sonra dünya bağlantısı.
  bool _connecting = false;
  static const Duration _ceiling = Duration(seconds: 8);

  /// Initial `_runSequence` auth-null guard'ında çıktıysa veya kullanıcı
  /// uygulama içinde sign-in yaptıysa, bu listener bir kez hub listelerini
  /// tazeler. `null → non-null` geçişinde
  /// fire eder; aynı session'da tekrar fire etmez.
  bool _retryFired = false;

  /// Online dünyaların arka plan uzlaştırması oturumda bir kez başlatıldı mı
  /// (açılış ve geç gelen oturum aynı anda tetikleyebilir).
  bool _reconcileFired = false;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _runDeferredCatchup() async {
    if (_retryFired) return;
    _retryFired = true;
    if (!SupabaseConfig.isConfigured) return;
    if (ref.read(authProvider) == null) return;
    if (!mounted) return;
    ref.invalidate(campaignInfoListProvider);
    ref.invalidate(packageListProvider);
    try {
      await ref.read(characterListProvider.notifier).refresh();
    } catch (e) {
      debugPrint('deferred char list refresh error: $e');
    }
    _reconcile();
  }

  /// Faz 5f — yarıda kalan yükleme ve çevrimdışı birikmiş düzenleme dünyayı
  /// açmayı beklemesin. Arka planda; açılışı bekletmez.
  void _reconcile() {
    if (_reconcileFired || !mounted) return;
    if (!SupabaseConfig.isConfigured || ref.read(authProvider) == null) return;
    _reconcileFired = true;
    unawaited(ref.read(cloudPushPumpProvider).reconcileAll());
    unawaited(sealJoinedContent(
        ref.read(appDatabaseProvider), ref.read(contentStoreProvider)));
  }

  void _setConnecting() {
    if (mounted) setState(() => _connecting = true);
  }

  Future<void> _run() async {
    try {
      await _runSequence().timeout(_ceiling, onTimeout: () {
        debugPrint('StartupSyncGate: ceiling reached, opening app');
      });
    } catch (e, st) {
      debugPrint('StartupSyncGate error: $e\n$st');
    }
    if (mounted) setState(() => _ready = true);
    _reconcile();
  }

  bool _hasPersistedSession() {
    try {
      return Supabase.instance.client.auth.currentSession != null;
    } catch (_) {
      return false; // Supabase.initialize başarısız / zaman aşımı
    }
  }

  Future<void> _runSequence() async {
    await ref.read(pendingWriteBufferProvider).flush();

    // Built-in SRD pack must be present locally before world joins/CDC try
    // to link it; gate idempotent per session.
    try {
      await ref.read(srdCorePackageBootstrapProvider.future);
    } catch (e) {
      debugPrint('startup SRD pack bootstrap error: $e');
    }

    if (!SupabaseConfig.isConfigured) return;
    // Cold-start race: Supabase session restore senkron olsa da provider build
    // sırası bazen authProvider'ı henüz set etmemiş oluyor. `_ceiling` içinde
    // sinyali bekle; gelirse devam, gelmezse offline gibi davran. Bağlanma
    // sonraki sign-in event'inde retry edilecek.
    if (ref.read(authProvider) == null) {
      // Kayıtlı oturum yoksa (misafir) gelecek sinyal de yok: 4 s beklemek
      // her soğuk açılışı uzatıyordu. Geç giriş build()'deki listener'da.
      if (!_hasPersistedSession()) return;
      try {
        await ref
            .read(authProvider.notifier)
            .stream
            .firstWhere((s) => s != null)
            .timeout(const Duration(seconds: 4));
      } catch (_) {
        // timeout veya provider tear-down — sessiz; retry hook devreye girer.
      }
      if (ref.read(authProvider) == null) {
        debugPrint(
            'StartupSyncGate: auth still null after wait — skipping connect, '
            'will retry on next sign-in event');
        return;
      }
    }

    _setConnecting();
    try {
      await ref.read(worldMirrorApplierProvider.future);
    } catch (e) {
      debugPrint('startup world subscribe error: $e');
    }

    // Hub liste provider'ları tamamen yerel Drift'i okuyor; splash sırasında
    // çözüldülerse stale snapshot tutarlar. Splash kapanmadan invalidate
    // edelim ki hub açılışında taze veri okunsun.
    if (mounted) {
      ref.invalidate(campaignInfoListProvider);
      ref.invalidate(packageListProvider);
      // characterListProvider StateNotifier — refresh() metoduyla _load yenile.
      try {
        await ref.read(characterListProvider.notifier).refresh();
      } catch (e) {
        debugPrint('startup char list refresh error: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Auth `null → non-null` transition'unda bir kez catchup+reconcile fire et.
    // Initial `_runSequence` auth henüz null iken çıktıysa veya kullanıcı
    // landing → sign-in → hub akışında geldiyse, manuel "Refresh" gerek
    // kalmadan worlds listesinin dolması için.
    ref.listen<AuthState?>(authProvider, (prev, next) {
      if (prev == null && next != null) {
        unawaited(_runDeferredCatchup());
      }
    });
    // Faz 9 — misafir verisi hesaba taşındı mı; giriş ekranı bunu beklerken
    // hiçbir şey söylemiyordu.
    ref.listen<bool?>(guestPromotionOutcomeProvider, (_, ok) {
      if (ok == null) return;
      final l10n = L10n.of(context)!;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: Text(ok ? l10n.guestPromotionDone : l10n.guestPromotionFailed),
        duration: const Duration(seconds: 8),
      ));
    });
    // Faz 5f — arka plan yüklemesi kotaya takıldı; hangi ekranda olunursa.
    ref.listen<bool?>(worldMediaQuotaProvider, (_, full) {
      if (full == null) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: Text(L10n.of(context)!.worldMediaQuotaFull),
        duration: const Duration(seconds: 8),
      ));
    });
    if (_ready) return widget.child;

    const bg = Color(0xFF1A1814);
    const gold = Color(0xFFC8A24B);
    return Material(
      color: bg,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppIconImage(size: 140),
            const SizedBox(height: 24),
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                valueColor: AlwaysStoppedAnimation<Color>(gold),
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                _connecting
                    ? L10n.of(context)!.startupConnecting
                    : L10n.of(context)!.startupSavingLocal,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 14,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
