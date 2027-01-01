import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'application/providers/locale_provider.dart';
import 'application/providers/theme_provider.dart';
import 'presentation/l10n/app_localizations.dart';
import 'presentation/router/app_router.dart';
import 'presentation/screens/startup/startup_sync_gate.dart';
import 'presentation/theme/palettes.dart';
import 'presentation/widgets/global_loading_overlay.dart';
import 'presentation/widgets/share_link_listener.dart';

class DungeonMasterApp extends ConsumerWidget {
  const DungeonMasterApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeName = ref.watch(themeProvider);
    final locale = ref.watch(localeProvider);

    return MaterialApp.router(
      title: 'Behind Goblin',
      debugShowCheckedModeBanner: false,
      theme: buildThemeData(
        themeName,
        layout: ref.watch(layoutStyleProvider),
        corner: ref.watch(cornerStyleProvider),
      ),
      // Tema değişimi animasyonunu kapat — anlık geçiş
      themeAnimationDuration: Duration.zero,
      locale: locale,
      supportedLocales: const [
        Locale('en'),
        Locale('tr'),
        Locale('de'),
        Locale('fr'),
      ],
      localizationsDelegates: const [
        L10n.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: appRouter,
      // Scrollbar ve scroll fizigi optimizasyonu
      scrollBehavior: const _AppScrollBehavior(),
      builder: (context, child) => Stack(
        children: [
          ShareLinkListener(
            child: StartupSyncGate(child: child ?? const SizedBox.shrink()),
          ),
          const GlobalLoadingOverlay(),
        ],
      ),
    );
  }
}

/// Mouse + touch + trackpad scroll desteği — desktop kullanıcıları icin
/// daha akici scroll deneyimi.
class _AppScrollBehavior extends MaterialScrollBehavior {
  const _AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      };

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    switch (getPlatform(context)) {
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        return const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        );
      case TargetPlatform.android:
      case TargetPlatform.fuchsia:
      case TargetPlatform.linux:
      case TargetPlatform.windows:
        return const ClampingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        );
    }
  }
}
