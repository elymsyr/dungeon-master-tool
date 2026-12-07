import 'dart:ui' show Color;

final _hex = RegExp(r'^#?([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$');

/// `#RRGGBB` / `#AARRGGBB` (`#` isteğe bağlı) → [Color]; 6 hane opak.
/// Renkler içe aktarılan içerikten de geliyor (`.dmtz`, paket, şema, DM'in
/// haritası): bozuk değer çizimde fırlatmaz, [fallback]'e düşer (RAPOR-3 #12).
Color parseHexColor(String hex, {Color fallback = const Color(0xFF808080)}) {
  final h = _hex.firstMatch(hex.trim())?.group(1);
  if (h == null) return fallback;
  final v = int.parse(h, radix: 16);
  return Color(h.length == 6 ? 0xFF000000 | v : v);
}
