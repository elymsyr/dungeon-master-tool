/// Dünyanın ortak ses listesi ve o anda ne çaldığı.
///
/// Liste dünya ayarlarında (`world_settings.soundpad`) durur ve DM'in
/// `world_soundpad` bulut satırıyla oyunculara gider. Kendi eklenen sesler
/// `dmt-content://` ref'i taşır (dünya medyası olarak yüklenir), resmi
/// paketlerin sesleri yalnız paket id'si taşır (oyuncu katalogdan indirir).
library;

/// `world_settings` içindeki anahtar.
const String kWorldSoundpadKey = 'soundpad';

enum WorldSoundKind { theme, ambience, sfx }

class WorldSound {
  const WorldSound({
    required this.id,
    required this.kind,
    required this.name,
    this.packId,
    this.author,
    this.files = const [],
    this.states = const {},
    this.bytes = 0,
  });

  /// Soundpad'deki id (tema klasörü ya da kütüphane girişi).
  final String id;
  final WorldSoundKind kind;
  final String name;

  /// Resmi katalog paketi; doluysa [files] ve [states] boştur.
  final String? packId;

  /// Mağazadaki yükleyen; null = DM'in kendi eklediği.
  final String? author;

  /// Ortam sesi / efekt dosyaları (`dmt-content://`), sırası sabit.
  final List<String> files;

  /// Tema: durum → katman → `dmt-content://`.
  final Map<String, Map<String, String>> states;

  /// Buluta yüklenecek toplam boyut; resmi pakette 0.
  final int bytes;

  bool get isOfficial => packId != null;

  /// Listede aynı sesi ayıran anahtar (tema ve efekt aynı id'yi taşıyabilir).
  String get key => '${kind.name}:$id';

  Iterable<String> get refs => [
        ...files,
        for (final tracks in states.values) ...tracks.values,
      ];

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'name': name,
        if (packId != null) 'pack': packId,
        if (author != null) 'author': author,
        if (files.isNotEmpty) 'files': files,
        if (states.isNotEmpty) 'states': states,
        if (bytes > 0) 'bytes': bytes,
      };

  static WorldSound? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final kind = WorldSoundKind.values.asNameMap()[json['kind']];
    if (id is! String || id.isEmpty || kind == null) return null;
    final files = json['files'];
    final states = json['states'];
    return WorldSound(
      id: id,
      kind: kind,
      name: json['name'] is String ? json['name'] as String : id,
      packId: json['pack'] is String ? json['pack'] as String : null,
      author: json['author'] is String ? json['author'] as String : null,
      files: files is List ? files.whereType<String>().toList() : const [],
      states: states is Map
          ? {
              for (final s in states.entries)
                if (s.value is Map)
                  '${s.key}': {
                    for (final t in (s.value as Map).entries)
                      if (t.value is String) '${t.key}': t.value as String,
                  },
            }
          : const {},
      bytes: json['bytes'] is num ? (json['bytes'] as num).toInt() : 0,
    );
  }

  static List<WorldSound> listFromJson(Object? json) => json is List
      ? [for (final e in json) ?WorldSound.fromJson(e)]
      : const [];
}

class AmbienceCue {
  const AmbienceCue({this.id, this.volume = 0.7, this.file = 0});

  final String? id;
  final double volume;

  /// Girişin dosya listesinde kaçıncı dosya çalıyor.
  final int file;

  Map<String, dynamic> toJson() =>
      id == null ? const {} : {'id': id, 'volume': volume, 'file': file};

  static AmbienceCue fromJson(Object? json) {
    if (json is! Map || json['id'] is! String) return const AmbienceCue();
    return AmbienceCue(
      id: json['id'] as String,
      volume: json['volume'] is num ? (json['volume'] as num).toDouble() : 0.7,
      file: json['file'] is num ? (json['file'] as num).toInt() : 0,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AmbienceCue &&
      other.id == id &&
      other.volume == volume &&
      other.file == file;

  @override
  int get hashCode => Object.hash(id, volume, file);
}

/// Tek seferlik efekt. [seq] her basışta artar; aynı efekt iki kez basılınca
/// oyuncu da iki kez duyar.
class SfxCue {
  const SfxCue({required this.id, required this.seq, this.file = 0});

  final String id;
  final int seq;
  final int file;

  Map<String, dynamic> toJson() => {'id': id, 'seq': seq, 'file': file};

  static SfxCue? fromJson(Object? json) {
    if (json is! Map || json['id'] is! String || json['seq'] is! num) {
      return null;
    }
    return SfxCue(
      id: json['id'] as String,
      seq: (json['seq'] as num).toInt(),
      file: json['file'] is num ? (json['file'] as num).toInt() : 0,
    );
  }
}

/// DM'de şu an çalan. Boş hali = sessizlik.
class SoundPlayback {
  const SoundPlayback({
    this.themeId,
    this.stateName,
    this.intensity = 0,
    this.ambience = const [],
    this.sfx,
  });

  final String? themeId;
  final String? stateName;
  final int intensity;
  final List<AmbienceCue> ambience;
  final SfxCue? sfx;

  bool get isSilent =>
      themeId == null && ambience.every((a) => a.id == null);

  Map<String, dynamic> toJson() => {
        if (themeId != null) 'theme': themeId,
        if (stateName != null) 'state': stateName,
        if (intensity != 0) 'intensity': intensity,
        if (ambience.any((a) => a.id != null))
          'ambience': [for (final a in ambience) a.toJson()],
        if (sfx != null) 'sfx': sfx!.toJson(),
      };

  static SoundPlayback fromJson(Object? json) {
    if (json is! Map) return const SoundPlayback();
    final ambience = json['ambience'];
    return SoundPlayback(
      themeId: json['theme'] is String ? json['theme'] as String : null,
      stateName: json['state'] is String ? json['state'] as String : null,
      intensity:
          json['intensity'] is num ? (json['intensity'] as num).toInt() : 0,
      ambience: ambience is List
          ? [for (final a in ambience) AmbienceCue.fromJson(a)]
          : const [],
      sfx: SfxCue.fromJson(json['sfx']),
    );
  }
}
