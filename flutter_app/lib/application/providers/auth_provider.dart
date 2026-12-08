import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase_flutter;
import 'package:supabase_flutter/supabase_flutter.dart'
    show
        AuthChangeEvent,
        AuthException,
        OAuthProvider,
        OAuthResponse,
        Supabase,
        User,
        UserIdentity;
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/supabase_config.dart';
import '../../core/constants.dart';
import '../../core/utils/cached_provider.dart';
import '../../core/utils/error_format.dart';
import 'connectivity_provider.dart';

/// Base64-encoded app icon, lazily loaded from assets.
String? _cachedIconBase64;

/// Lightweight auth state exposed to the UI.
class AuthState {
  final String uid;
  final String email;
  final String provider; // 'email', 'google', etc.
  final DateTime? createdAt;

  const AuthState({
    required this.uid,
    required this.email,
    this.provider = 'email',
    this.createdAt,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AuthState && uid == other.uid && email == other.email;

  @override
  int get hashCode => Object.hash(uid, email);
}

/// Sentinel returned by [AuthNotifier.signInWithOAuth] when the mobile
/// deep-link callback never arrives after the user returns from the browser.
/// The UI layer should replace this with a localised message.
const oauthDeepLinkTimeout = '__OAUTH_DEEP_LINK_TIMEOUT__';

/// Manages Supabase auth state. When Supabase is not configured the notifier
/// stays inert (state is always null) and the app runs fully offline.
class AuthNotifier extends StateNotifier<AuthState?> {
  AuthNotifier(this._ref) : super(null) {
    _init();
  }

  final Ref _ref;
  StreamSubscription<AuthState?>? _sub;

  /// Deep-link scheme the OS routes back into the app. Used for both OAuth
  /// callbacks and email-confirmation redirects. Registered on Android/iOS
  /// (manifest / Info.plist) and desktop (per-OS scheme registration).
  static const String _authRedirect =
      'com.elymsyr.dungeonmastertool://auth-callback';

  void _init() {
    if (!SupabaseConfig.isConfigured) return;

    final client = Supabase.instance.client;

    // Restore session from persistent storage (supabase_flutter handles this).
    final session = client.auth.currentSession;
    if (session != null) {
      _setFromUser(session.user);
      // Startup ban check — eğer kullanıcı oturumu restore edildiyse ve bu
      // arada banlandıysa oturumu hemen kapat.
      unawaited(_enforceBanCheck());
    }

    // React to future auth changes (sign-in, sign-out, token refresh).
    // The onError handler is critical: without it, any error on the stream
    // (e.g. from a failed deep-link exchange) cancels the subscription and
    // the app can never detect sign-in / sign-out events again.
    _sub = client.auth.onAuthStateChange
        .map((data) {
          final user = data.session?.user;
          if (user == null) return null;
          final provider =
              user.appMetadata['provider'] as String? ?? 'email';
          return AuthState(
            uid: user.id,
            email: user.email ?? '',
            provider: provider,
            createdAt: DateTime.tryParse(user.createdAt),
          );
        })
        .listen(
          (authState) {
            state = authState;
            if (authState != null) {
              // Her sign-in / token refresh sonrası ban kontrolü.
              unawaited(_enforceBanCheck());
            }
          },
          onError: (Object error, StackTrace stackTrace) {
            debugPrint('Auth stream error: $error');
          },
        );
  }

  /// Oturum banlandığı anda set edilen mesaj. UI (landing_screen) bunu dinler
  /// ve dialog olarak gösterip `null`'a çeker. `_enforceBanCheck()` tarafından
  /// doldurulur — hem startup restore, hem mid-session (admin bir kullanıcıyı
  /// banladığında token refresh üzerinden) hem de login sonrası aynı yoldan
  /// geçer, böylece tek bir UX noktası var.
  final ValueNotifier<String?> banMessageNotifier = ValueNotifier<String?>(null);

  /// Mevcut oturumun banlı olup olmadığını RPC ile doğrular. Banlıysa mesajı
  /// döner; değilse null. Sign-out YAPMAZ — çağıran taraf karar verir.
  Future<String?> checkBanStatus() async {
    if (!SupabaseConfig.isConfigured) return null;
    if (Supabase.instance.client.auth.currentUser == null) return null;
    try {
      final res = await guardedNetwork(
          _ref, () => Supabase.instance.client.rpc('am_i_banned'));
      final rows = (res as List?) ?? const [];
      if (rows.isEmpty) return null;
      final row = rows.first as Map<String, dynamic>;
      if (row['is_banned'] == true) {
        final reason = (row['reason'] as String?)?.trim();
        return reason == null || reason.isEmpty
            ? 'Your account has been banned.'
            : 'Your account has been banned: $reason';
      }
      return null;
    } catch (e, st) {
      if (isOfflineError(e)) {
        debugPrint('ban check skipped: offline');
      } else {
        debugPrint('am_i_banned RPC error: $e\n$st');
      }
      return null;
    }
  }

  /// Ban varsa oturumu kapatır ve `banMessageNotifier`'ı doldurur.
  Future<void> _enforceBanCheck() async {
    final msg = await checkBanStatus();
    if (msg == null) return;
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (e) {
      debugPrint('Forced sign-out after ban check failed: $e');
    }
    clearCache();
    // signOut sonrası set et — landing_screen listener'ı unauth state'e
    // geçtikten sonra çağrılacak dialog için mesajı bulsun.
    banMessageNotifier.value = msg;
  }

  void _setFromUser(User user) {
    final provider = user.appMetadata['provider'] as String? ?? 'email';
    state = AuthState(
      uid: user.id,
      email: user.email ?? '',
      provider: provider,
      createdAt: DateTime.tryParse(user.createdAt),
    );
  }

  /// Register a new account. Returns `null` on success, an error message on
  /// failure. When Supabase email confirmation is enabled the user will need
  /// to verify their email before a session is established.
  Future<String?> signUp(String email, String password) async {
    try {
      // Email confirmation is handled by a hosted web page (token_hash +
      // verifyOtp), not a deep link — so no emailRedirectTo here. After
      // confirming in the browser the user returns and signs in. See
      // docs/email_confirmation_setup.md.
      await Supabase.instance.client.auth.signUp(
        email: email,
        password: password,
      );
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (e) {
      return e.toString();
    }
  }

  /// Sign in with an existing account. Returns `null` on success.
  Future<String?> signIn(String email, String password) async {
    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: email,
        password: password,
      );
      return null;
    } on AuthException catch (e) {
      debugPrint('Auth signIn failed (AuthException): ${e.message}');
      return e.message;
    } catch (e, st) {
      debugPrint('Auth signIn failed (${e.runtimeType}): $e\n$st');
      return e.toString();
    }
  }

  /// Şifre sıfırlama maili gönderir. Başarıda null döner.
  /// Sıfırlama, e-posta doğrulamayla aynı hosted sayfada tamamlanır
  /// (token_hash + verifyOtp) — deep link kullanılmaz. Link hedefi mail
  /// şablonundan gelir, o yüzden redirectTo yok.
  Future<String?> resetPassword(String email) async {
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(email);
      return null;
    } on AuthException catch (e) {
      debugPrint('Auth resetPassword failed (AuthException): ${e.message}');
      return e.message;
    } catch (e, st) {
      debugPrint('Auth resetPassword failed (${e.runtimeType}): $e\n$st');
      return e.toString();
    }
  }

  static const patreon = OAuthProvider('custom:patreon');

  /// Bağlı kimlik ([OAuthProvider.name] ile, ör. 'custom:patreon', 'github');
  /// rozet otomasyonları (migration 120–122) buna bakar.
  UserIdentity? linkedIdentity(OAuthProvider provider) =>
      Supabase.instance.client.auth.currentUser?.identities
          ?.where((i) => i.provider == provider.name)
          .firstOrNull;

  /// Sağlayıcı bağlantısını kaldırır; trigger o kaynaktan gelen rozetleri
  /// siler (Patreon email eşleşiyorsa geri verir). Oturum yenilenir ki
  /// identities güncellensin. Tek kimlik kaldırılamaz, Supabase hata döner.
  Future<String?> unlinkProvider(OAuthProvider provider) async {
    final identity = linkedIdentity(provider);
    if (identity == null) return null;
    try {
      final auth = Supabase.instance.client.auth;
      await auth.unlinkIdentity(identity);
      await auth.refreshSession();
      return null;
    } on AuthException catch (e) {
      return e.message;
    }
  }

  /// Sign in with an OAuth provider (Google, GitHub, etc.) via PKCE flow.
  /// Uses deep links on mobile and a local HTTP server on desktop.
  /// [link] = true: oturum açık kullanıcıya sağlayıcıyı kimlik olarak bağlar
  /// (Patreon gibi) — aynı yönlendirme akışı, sadece URL farklı.
  Future<String?> signInWithOAuth(OAuthProvider provider,
      {bool link = false}) async {
    if (Platform.isAndroid || Platform.isIOS) {
      return _signInWithOAuthMobile(provider, link);
    }
    return _signInWithOAuthDesktop(provider, link);
  }

  Future<OAuthResponse> _oauthUrl(
      OAuthProvider provider, String redirectTo, bool link) {
    final auth = Supabase.instance.client.auth;
    return link
        ? auth.getLinkIdentityUrl(provider, redirectTo: redirectTo)
        : auth.getOAuthSignInUrl(provider: provider, redirectTo: redirectTo);
  }

  /// Mobile: open browser with deep-link redirect.
  /// supabase_flutter intercepts the callback and exchanges the code
  /// for a session automatically via its built-in deep link handler.
  ///
  /// Unlike the desktop flow (which blocks on a local HTTP server), the mobile
  /// flow must wait for the deep-link round-trip.  We subscribe to
  /// [onAuthStateChange] and wait for a [signedIn] event or an error
  /// (e.g. PKCE exchange failure).  When the app resumes from the browser, a
  /// short grace period is given for supabase_flutter to process the deep link.
  /// If the deep link never arrives (e.g. redirect URL not configured in
  /// the Supabase dashboard), the user gets a clear error message.
  Future<String?> _signInWithOAuthMobile(
      OAuthProvider provider, bool link) async {
    try {
      final res = await _oauthUrl(provider, _authRedirect, link);

      // Listen for the auth result BEFORE launching the browser so we never
      // miss the event.
      final completer = Completer<String?>();

      late final StreamSubscription<supabase_flutter.AuthState> authSub;
      authSub = Supabase.instance.client.auth.onAuthStateChange.listen(
        (data) {
          if (data.event == AuthChangeEvent.signedIn &&
              !completer.isCompleted) {
            authSub.cancel();
            completer.complete(null);
          }
        },
        onError: (Object error) {
          if (!completer.isCompleted) {
            authSub.cancel();
            completer.complete(
              error is AuthException ? error.message : error.toString(),
            );
          }
        },
      );

      // When the app resumes from the browser, give supabase_flutter a
      // few seconds to receive and process the deep-link callback.
      // If nothing arrives, surface an actionable error.
      AppLifecycleListener? lifecycleListener;
      lifecycleListener = AppLifecycleListener(
        onResume: () {
          lifecycleListener?.dispose();
          lifecycleListener = null;
          Future<void>.delayed(const Duration(seconds: 8), () {
            if (!completer.isCompleted) {
              authSub.cancel();
              completer.complete(oauthDeepLinkTimeout);
            }
          });
        },
      );

      await launchUrl(
          Uri.parse(res.url), mode: LaunchMode.externalApplication);

      final result = await completer.future;

      // Clean up in case auth succeeded before resume.
      lifecycleListener?.dispose();

      return result;
    } on AuthException catch (e) {
      return e.message;
    } catch (e) {
      return e.toString();
    }
  }

  /// Desktop: start a temporary local HTTP server to catch the callback,
  /// then exchange the auth code for a session.
  Future<String?> _signInWithOAuthDesktop(
      OAuthProvider provider, bool link) async {
    HttpServer? server;
    try {
      server = await HttpServer.bind('localhost', 0);
      final redirectUrl = 'http://localhost:${server.port}/auth/callback';

      final res = await _oauthUrl(provider, redirectUrl, link);

      await launchUrl(Uri.parse(res.url), mode: LaunchMode.externalApplication);

      // Closing the browser tab never calls back; the timeout frees the buttons.
      final request = await server.first.timeout(const Duration(minutes: 5));
      final code = request.uri.queryParameters['code'];

      if (code != null) {
        final iconBase64 = await _loadIconBase64();
        request.response
          ..headers.contentType = ContentType.html
          ..write(_buildSuccessHtml(iconBase64));
      } else {
        request.response.write(
            'Sign-in was not completed. You can close this tab and return to the app.');
      }
      await request.response.close();
      await server.close();
      server = null;

      if (code == null) {
        final q = request.uri.queryParameters;
        return q['error_description'] ?? q['error'] ?? 'OAuth callback without code';
      }
      await Supabase.instance.client.auth.exchangeCodeForSession(code);

      return null;
    } on AuthException catch (e) {
      await server?.close();
      return e.message;
    } catch (e) {
      await server?.close();
      return e.toString();
    }
  }

  // ── Success page helpers ──────────────────────────────────────────

  Future<String> _loadIconBase64() async {
    if (_cachedIconBase64 != null) return _cachedIconBase64!;
    final bytes = await rootBundle.load('assets/app_icon_transparent.png');
    _cachedIconBase64 = base64Encode(bytes.buffer.asUint8List());
    return _cachedIconBase64!;
  }

  String _buildSuccessHtml(String iconBase64) {
    return '<!DOCTYPE html>'
        '<html lang="en"><head>'
        '<meta charset="utf-8">'
        '<meta name="viewport" content="width=device-width,initial-scale=1">'
        '<title>Authentication Successful - Dungeon Master Tool</title>'
        '<link rel="preconnect" href="https://fonts.googleapis.com">'
        '<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>'
        '<link href="https://fonts.googleapis.com/css2?family=Marcellus&family=Lora:wght@400;500&display=swap" rel="stylesheet">'
        '<style>'
        // ── Reset & base
        '*{margin:0;padding:0;box-sizing:border-box}'
        'body{font-family:"Lora",serif;min-height:100vh;'
        'display:flex;align-items:center;justify-content:center;'
        'background:#16110b;color:#ecdfc9;overflow:hidden}'
        // ── Paper grain overlay
        '.grain{position:fixed;inset:0;z-index:0;pointer-events:none;'
        'background-image:url("data:image/svg+xml,%3Csvg xmlns=\'http://www.w3.org/2000/svg\' width=\'160\' height=\'160\'%3E%3Cfilter id=\'n\'%3E%3CfeTurbulence type=\'fractalNoise\' baseFrequency=\'0.9\' numOctaves=\'2\' stitchTiles=\'stitch\'/%3E%3C/filter%3E%3Crect width=\'160\' height=\'160\' filter=\'url(%23n)\'/%3E%3C/svg%3E");'
        'opacity:0.05;mix-blend-mode:overlay}'
        // ── Candle glow
        '.candle-glow{position:fixed;top:-25%;left:50%;transform:translateX(-50%);'
        'width:130vw;height:90vh;z-index:0;pointer-events:none;'
        'background:radial-gradient(ellipse at 50% 0%,rgba(217,169,107,0.09) 0%,transparent 60%)}'
        // ── Card
        '.card{position:relative;z-index:2;'
        'background:linear-gradient(145deg,#221a12,#1a140e);'
        'border:1px solid #34281b;border-top:2px solid #d9a96b;'
        'padding:48px 44px 40px;text-align:center;max-width:440px;width:92%;'
        'box-shadow:0 1px 0 rgba(0,0,0,0.4),0 20px 60px rgba(0,0,0,0.45);'
        'animation:cardIn .7s cubic-bezier(.16,1,.3,1) both}'
        '@keyframes cardIn{from{opacity:0;transform:translateY(30px) scale(.96)}'
        'to{opacity:1;transform:translateY(0) scale(1)}}'
        // ── Icon container
        '.icon-wrap{position:relative;width:100px;height:100px;margin:0 auto 20px;'
        'animation:iconIn .6s cubic-bezier(.16,1,.3,1) .2s both}'
        '@keyframes iconIn{from{opacity:0;transform:scale(.5)}to{opacity:1;transform:scale(1)}}'
        '.icon-glow{position:absolute;inset:-12px;border-radius:50%;'
        'background:radial-gradient(circle,rgba(217,169,107,0.12) 0%,transparent 70%);'
        'animation:pulse 3s ease-in-out infinite}'
        '@keyframes pulse{0%,100%{opacity:.6;transform:scale(1)}50%{opacity:1;transform:scale(1.08)}}'
        '.icon-ring{position:absolute;inset:-4px;border-radius:50%;'
        'border:2px solid transparent;'
        'background:linear-gradient(135deg,rgba(217,169,107,0.4),rgba(217,169,107,0.1)) border-box;'
        '-webkit-mask:linear-gradient(#fff 0 0) padding-box,linear-gradient(#fff 0 0);'
        '-webkit-mask-composite:xor;mask-composite:exclude}'
        '.icon-img{width:100px;height:100px;object-fit:contain;'
        'filter:drop-shadow(0 4px 12px rgba(217,169,107,0.3))}'
        // ── Check badge
        '.badge{position:absolute;bottom:-2px;right:-2px;width:32px;height:32px;'
        'background:linear-gradient(135deg,#4ade80,#22c55e);border-radius:50%;'
        'display:flex;align-items:center;justify-content:center;'
        'box-shadow:0 2px 8px rgba(34,197,94,0.4),0 0 0 3px #16110b;'
        'animation:badgeIn .5s cubic-bezier(.16,1,.3,1) .5s both}'
        '@keyframes badgeIn{from{opacity:0;transform:scale(0)}to{opacity:1;transform:scale(1)}}'
        '.badge svg{width:18px;height:18px}'
        // ── Divider diamond
        '.divider{display:flex;align-items:center;gap:12px;margin:20px 0 16px;'
        'animation:fadeIn .5s ease .6s both}'
        '@keyframes fadeIn{from{opacity:0}to{opacity:1}}'
        '.divider-line{flex:1;height:1px;'
        'background:linear-gradient(90deg,transparent,#34281b,transparent)}'
        '.diamond{width:8px;height:8px;background:linear-gradient(135deg,#d9a96b,#8b7332);'
        'transform:rotate(45deg);border-radius:1px}'
        // ── Text
        'h1{font-family:"Marcellus",serif;font-size:24px;font-weight:400;'
        'color:#ecdfc9;letter-spacing:.5px;margin-bottom:8px;'
        'animation:textIn .5s ease .4s both}'
        '@keyframes textIn{from{opacity:0;transform:translateY(10px)}to{opacity:1;transform:none}}'
        '.subtitle{font-size:14px;color:#b3a184;line-height:1.6;'
        'animation:textIn .5s ease .5s both}'
        '.hint{font-size:13px;color:#8b7332;margin-top:12px;'
        'animation:textIn .5s ease .7s both}'
        // ── Brand footer
        '.brand{display:flex;align-items:center;justify-content:center;gap:8px;'
        'margin-top:24px;animation:textIn .5s ease .8s both}'
        '.brand-text{font-family:"Marcellus",serif;font-size:11px;color:#55432c;'
        'letter-spacing:1.5px;text-transform:uppercase}'
        '.brand-dot{width:3px;height:3px;border-radius:50%;background:#55432c}'
        '.brand-ver{font-size:11px;color:#34281b}'
        // ── Floating particles
        '.particles{position:fixed;inset:0;z-index:1;pointer-events:none}'
        '.p{position:absolute;border-radius:50%;animation:float linear infinite;opacity:0}'
        '@keyframes float{0%{transform:translateY(100vh) scale(0);opacity:0}'
        '10%{opacity:1}90%{opacity:1}100%{transform:translateY(-20vh) scale(1);opacity:0}}'
        '</style></head><body>'
        // ── Background layers
        '<div class="grain"></div>'
        '<div class="candle-glow"></div>'
        // ── Particles
        '<div class="particles">'
        '<div class="p" style="left:10%;width:2px;height:2px;background:#d9a96b;animation-duration:8s;animation-delay:0s"></div>'
        '<div class="p" style="left:25%;width:1px;height:1px;background:#edc78a;animation-duration:12s;animation-delay:2s"></div>'
        '<div class="p" style="left:40%;width:2px;height:2px;background:#d9a96b;animation-duration:10s;animation-delay:4s"></div>'
        '<div class="p" style="left:55%;width:1px;height:1px;background:#ecdfc9;animation-duration:9s;animation-delay:1s"></div>'
        '<div class="p" style="left:70%;width:2px;height:2px;background:#edc78a;animation-duration:11s;animation-delay:3s"></div>'
        '<div class="p" style="left:85%;width:1px;height:1px;background:#d9a96b;animation-duration:7s;animation-delay:5s"></div>'
        '<div class="p" style="left:95%;width:2px;height:2px;background:#ecdfc9;animation-duration:13s;animation-delay:0s"></div>'
        '</div>'
        // ── Card
        '<div class="card">'
        // ── Icon
        '<div class="icon-wrap">'
        '<div class="icon-glow"></div>'
        '<div class="icon-ring"></div>'
        '<img class="icon-img" src="data:image/png;base64,$iconBase64" alt="Dungeon Master Tool">'
        '<div class="badge"><svg viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12l5 5L19 7"/></svg></div>'
        '</div>'
        // ── Divider
        '<div class="divider"><div class="divider-line"></div><div class="diamond"></div><div class="divider-line"></div></div>'
        // ── Text
        '<h1>Authentication Successful</h1>'
        '<p class="subtitle">You have been authenticated. Return to the app to continue your quest.</p>'
        '<p class="hint">You can safely close this tab</p>'
        // ── Brand
        '<div class="brand">'
        '<span class="brand-text">Dungeon Master Tool</span>'
        '<span class="brand-dot"></span>'
        '<span class="brand-ver">v$appVersion</span>'
        '</div>'
        '</div>'
        '</body></html>';
  }

  /// Sign out and clear local session.
  Future<void> signOut() async {
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (_) {}
    clearCache();
    state = null;
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState?>(
  (ref) => AuthNotifier(ref),
);
