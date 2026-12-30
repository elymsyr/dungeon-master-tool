import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_soloud/flutter_soloud.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';
import 'application/providers/ui_state_provider.dart';
import 'application/services/builtin_srd_entities.dart';
import 'application/services/projection_ipc.dart';
import 'core/config/app_paths.dart';
import 'core/config/supabase_config.dart';
import 'core/constants.dart' show initAppVersion;
import 'core/services/log_buffer.dart';
import 'core/services/perf_probe.dart';
import 'data/services/heartbeat_service.dart';
import 'presentation/screens/player_window/player_window_main.dart';
import 'presentation/screens/player_window/screencast_main.dart'
    as screencast_entry;

/// Bumped by the DM-side reverse-IPC handler whenever the player sub-window
/// notifies us that it was closed externally. The `ProjectionController`
/// listens to this notifier and routes a `notifyPlayerClosed()` call so the
/// AppBar cast icon flips back to "closed" without waiting for the next
/// outbound IPC push to fail.
final ValueNotifier<int> playerWindowClosedSignal = ValueNotifier<int>(0);

void main(List<String> args) async {
  // Every font the app uses ships in assets/fonts/ (tool/fonts/bundle_fonts.py):
  // no download, the right face offline, no text reflow when it lands.
  GoogleFonts.config.allowRuntimeFetching = false;
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(
        const ['google_fonts'], await rootBundle.loadString('assets/fonts/OFL.txt'));
    // Open game content shown in the app (OGL 1.0a §10 wants the full text).
    yield LicenseEntryWithLineBreaks(const ['Game content: CC BY 4.0'],
        await rootBundle.loadString('assets/licenses/CC-BY-4.0-attributions.txt'));
    yield LicenseEntryWithLineBreaks(const ['Game content: OGL 1.0a'],
        await rootBundle.loadString('assets/licenses/OGL-1.0a.txt'));
  });

  // Player sub-window entrypoint — desktop_multi_window launches us with
  // ['multi_window', <windowId>, <argument>]. The sub-isolate needs neither
  // SoLoud nor AppPaths nor uiState — it is a pure rendering slave driven
  // by IPC from the DM. Branch BEFORE any of those heavy initializers.
  if (args.isNotEmpty && args.first == 'multi_window') {
    playerWindowMain(args);
    return;
  }

  // Initialize binding in the root zone — runZonedGuarded around runApp causes
  // a "Zone mismatch" warning on hot restart, so we use PlatformDispatcher's
  // global error hook for uncaught async errors instead.
  WidgetsFlutterBinding.ensureInitialized();
  LogBuffer.install();
  // Phase 0 — frame build/raster histograms (no-op in release).
  PerfProbe.instance.hookFrameTimings();

  // M5: ImageCache tavanını açıkça belirle (varsayılan 100MB / 1000 girdi).
  // Büyük world map + token + pin görselleri uzun oturumda öngörülebilir bir
  // sınırda kalsın — sınırsız büyüme yerine kontrollü cap.
  // MEDIA-7: mobil cihazlarda daha düşük tavan — düşük-RAM Android/iOS'ta
  // OOM-kill baskısını azalt (büyük battle-map görselleri MEDIA-1 ile birlikte).
  final bool isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
  PaintingBinding.instance.imageCache
    ..maximumSizeBytes = (isMobile ? 80 : 128) << 20
    ..maximumSize = isMobile ? 800 : 1500;

  // appDatabaseProvider re-creates AppDatabase when activeUserIdProvider
  // flips (sign-in/out). Old instance is disposed (close()) but Drift's
  // multi-instance debug check still fires during the brief overlap.
  // Different user paths => different QueryExecutor => no real race.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  // Reverse-IPC handler so sub-windows can notify the DM. The player window's
  // `WindowListener.onWindowClose` fires this when the user clicks the native
  // X button. We do TWO things:
  //
  //   1. Bump `playerWindowClosedSignal` so the DM's `ProjectionController`
  //      flips the cast icon back to "closed" immediately.
  //   2. Hide the sub-window via `WindowController.fromWindowId(id).hide()`.
  //      We deliberately do NOT close/destroy it: destroying routes through
  //      `FlutterEngineRemoveView` on the implicit view, which the current
  //      engine rejects (`kInvalidArguments`) and then segfaults on during GL
  //      teardown. Hiding keeps the window + engine alive for reuse.
  DesktopMultiWindow.setMethodHandler((call, fromWindowId) async {
    if (call.method == ProjectionIpcMethods.playerClosed) {
      playerWindowClosedSignal.value++;
      try {
        await WindowController.fromWindowId(fromWindowId).hide();
      } catch (_) {
        // Already gone or in a bad state — fine. The DM-side cast icon
        // already flipped via the signal above, so the UI stays consistent.
      }
    }
    return null;
  });

  // Hide any sub-windows that survived a previous run (or hot restart).
  // The player window's engine is not torn down by hot restart, so without
  // this we end up with stale player windows running OLD code from the
  // previous build. Hiding (not closing) them avoids the implicit-view
  // teardown crash and leaves them safe to be re-shown later.
  try {
    final stale = await DesktopMultiWindow.getAllSubWindowIds();
    for (final id in stale) {
      try {
        await WindowController.fromWindowId(id).hide();
      } catch (_) {
        // Best-effort: window may already be gone or in a bad state.
      }
    }
  } catch (_) {
    // getAllSubWindowIds isn't supported on every platform — skip.
  }

  FlutterError.onError = (details) {
    LogBuffer.instance.recordError(
      details.exception,
      details.stack,
      context: 'FlutterError',
    );
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    LogBuffer.instance.recordError(error, stack, context: 'PlatformDispatcher');
    return true; // swallow — already logged
  };

  runApp(const _BootstrapGate());
}

/// Secondary entry point for the screencast presentation engine.
/// Must live in the root library (main.dart) because Android's
/// [DartExecutor.DartEntrypoint] with a null library URI only searches
/// the root library for the function name.
@pragma('vm:entry-point')
void screencastMain() => screencast_entry.screencastMain();

/// Splash + bootstrap sequence. Runs the async initialization steps
/// (AppPaths / Supabase / SoLoud / windowManager / UiState) while showing
/// a progress card with the current step name, then swaps itself out for
/// the real app once everything is ready.
///
/// Lives OUTSIDE of [ProviderScope] because the loaded [UiStateNotifier]
/// is passed as an override into the scope we create for [DungeonMasterApp].
class _BootstrapGate extends StatefulWidget {
  const _BootstrapGate();

  @override
  State<_BootstrapGate> createState() => _BootstrapGateState();
}

class _BootstrapGateState extends State<_BootstrapGate> {
  String _message = 'Starting Dungeon Master Tool...';
  UiStateNotifier? _uiStateNotifier;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  void _setMessage(String m) {
    if (mounted) setState(() => _message = m);
  }

  Future<void> _bootstrap() async {
    try {
      _setMessage('Preparing file system...');

      // UiState load doesn't depend on AppPaths (uses SharedPreferences) — fire
      // it in parallel so the SharedPreferences disk read overlaps with the
      // AppPaths bootstrap instead of waiting in series after.
      final uiStateNotifier = UiStateNotifier();
      final uiStateLoad = _initUiState(uiStateNotifier);

      // Heartbeat (admin panel `last_active_at` / `app_version` / `platform`)
      // reads `appVersion`; resolve it from pubspec via PackageInfo before
      // Supabase init so the first RPC carries the real installed build.
      final appVersionLoad = initAppVersion();

      // The hub builds CharactersTab on its first frame, and that tab reads the
      // bundled SRD map; build it on another core while the splash is up.
      final srdPrewarm = prewarmBuiltinSrdEntities();

      // SoLoud is lazy: only soundpad_engine.dart touches it, and that fires
      // when the user opens the soundpad — well after first paint. Pushing it
      // off the critical path saves up to 3s of cold-start when the audio
      // device is slow to respond.
      unawaited(_initSoLoud());

      await AppPaths.initialize();

      _setMessage('Initializing services...');

      // Critical path for first paint:
      // - Supabase: AuthNotifier._init reads Supabase.instance during first
      //   provider mount; router checks currentSession on initial route.
      // - windowManager: native OS window must be configured + shown.
      // - UiState: theme + locale must be loaded before render to avoid a
      //   visible flicker as the app re-themes itself.
      await Future.wait<void>([
        appVersionLoad.then((_) => _initSupabase()),
        _initWindowManager(),
        uiStateLoad,
        srdPrewarm,
      ]);

      if (!mounted) return;
      setState(() => _uiStateNotifier = uiStateNotifier);
    } catch (e, st) {
      LogBuffer.instance.recordError(e, st, context: 'Bootstrap');
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _initSupabase() async {
    if (!SupabaseConfig.isConfigured) return;
    try {
      await Supabase.initialize(
        url: SupabaseConfig.url,
        anonKey: SupabaseConfig.anonKey,
      ).timeout(const Duration(seconds: 3));
      // Drives profiles_private.last_active_at / app_version / platform updates
      // (migration 023). Fires now (existing session), on every signedIn /
      // tokenRefreshed event (handles late sign-in after boot), and on a
      // 15-min foreground timer (long sessions stay marked active).
      HeartbeatService.instance.start();
    } catch (e, st) {
      LogBuffer.instance.recordError(e, st, context: 'Supabase.init');
      debugPrint('Supabase init failed – online features disabled: $e');
    }
  }

  Future<void> _initSoLoud() async {
    try {
      await SoLoud.instance.init().timeout(const Duration(seconds: 3));
    } catch (e, st) {
      LogBuffer.instance.recordError(e, st, context: 'SoLoud.init');
      debugPrint('SoLoud init failed – audio disabled: $e');
    }
  }

  Future<void> _initWindowManager() async {
    if (kIsWeb ||
        !(Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      return;
    }
    try {
      await windowManager.ensureInitialized().timeout(
            const Duration(seconds: 3),
          );
      await windowManager.waitUntilReadyToShow(
        const WindowOptions(
          // Debug'da minimum yok — pencereyi telefon boyutuna küçültüp
          // mobil layout'u denemek için. Release'te 600: 768px laptop
          // ekranlarına sığsın (issue #99).
          minimumSize: kDebugMode ? Size(300, 400) : Size(900, 600),
          title: 'Dungeon Master Tool',
          titleBarStyle: TitleBarStyle.normal,
        ),
        () async {
          await windowManager.show();
          await windowManager.focus();
        },
      );
    } catch (e, st) {
      LogBuffer.instance.recordError(e, st, context: 'windowManager.init');
      debugPrint('windowManager init failed: $e');
    }
  }

  Future<void> _initUiState(UiStateNotifier notifier) async {
    try {
      await notifier.load().timeout(const Duration(seconds: 3));
    } catch (e, st) {
      LogBuffer.instance.recordError(e, st, context: 'UiState.load');
      debugPrint('UiState load failed – using defaults: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: const Color(0xFF1A1814),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Startup failed:\n$_error',
                style: const TextStyle(color: Colors.white70),
              ),
            ),
          ),
        ),
      );
    }

    if (_uiStateNotifier == null) {
      // Splash — dark background, app icon, spinner + bootstrap message.
      // Colors match the app's dark theme (castle-gold accent on near-black).
      const bg = Color(0xFF1A1814);
      const gold = Color(0xFFC8A24B);
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: bg,
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/app_icon_transparent.png',
                  width: 160,
                  height: 160,
                  filterQuality: FilterQuality.medium,
                ),
                const SizedBox(height: 24),
                const SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    valueColor: AlwaysStoppedAnimation<Color>(gold),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  _message,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Colors.white70,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return ProviderScope(
      overrides: [
        uiStateProvider.overrideWith(
          (ref) => _uiStateNotifier!..bindRef(ref),
        ),
      ],
      child: const DungeonMasterApp(),
    );
  }
}
