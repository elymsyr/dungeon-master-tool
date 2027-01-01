import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../presentation/theme/dm_tool_colors.dart';
import '../../presentation/theme/palettes.dart';
import 'ui_state_provider.dart';

/// Aktif renk paletini tutar. UiState'den başlatılır, değişiklikler persist edilir.
class ThemeNotifier extends StateNotifier<String> {
  final Ref _ref;

  ThemeNotifier(this._ref) : super('dark') {
    // UiState'den başlat
    // Eski 20 temadan biri kayıtlıysa en yakın palete çevrilir.
    state = paletteId(_ref.read(uiStateProvider).themeName);
  }

  void setTheme(String themeName) {
    if (themeNames.contains(themeName)) {
      state = themeName;
      _ref.read(uiStateProvider.notifier).update((s) => s.copyWith(themeName: themeName));
    }
  }
}

final themeProvider = StateNotifierProvider<ThemeNotifier, String>(
  (ref) => ThemeNotifier(ref),
);

final layoutStyleProvider = Provider<LayoutStyle>((ref) {
  final name = ref.watch(uiStateProvider.select((s) => s.layoutStyle));
  return LayoutStyle.values.asNameMap()[name] ?? LayoutStyle.klasik;
});

final cornerStyleProvider = Provider<CornerStyle>((ref) {
  final name = ref.watch(uiStateProvider.select((s) => s.cornerStyle));
  return CornerStyle.values.asNameMap()[name] ?? CornerStyle.small;
});
