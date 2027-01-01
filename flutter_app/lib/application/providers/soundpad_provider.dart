import 'dart:io';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_paths.dart';
import '../../data/services/soundpad_meta.dart';
import '../../data/services/soundpad_engine.dart';
import '../../data/services/soundpad_loader.dart';
import '../../domain/entities/audio/audio_models.dart';
import '../../domain/entities/audio/world_soundpad.dart';
import '../../domain/entities/events/event_envelope.dart';
import '../../domain/entities/events/event_types.dart';
import '../services/event_bus.dart';
import 'event_bus_provider.dart';
import 'ui_state_provider.dart';

// =============================================================================
// Infrastructure Providers
// =============================================================================

/// Çözümlenmiş soundpad dizin yolu.
final soundpadRootProvider = Provider<String>((ref) => AppPaths.soundpadRoot);

/// Global library (ambience + sfx listeleri, YAML'dan parse).
final soundpadLibraryProvider = FutureProvider<SoundpadLibrary>((ref) {
  final root = ref.watch(soundpadRootProvider);
  return SoundpadLoader.loadGlobalLibrary(root);
});

/// Soundpad kök dizinindeki tüm dosyaların toplam boyutu (byte).
/// Settings tab'da "kullanılan storage" göstergesini beslemek için.
/// Kullanıcının kendi seslerine verdiği açıklama ve kapaklar.
final soundMetaProvider = FutureProvider<Map<String, SoundMeta>>((ref) =>
    SoundpadMetaStore.load(ref.watch(soundpadRootProvider)));

final soundpadTotalSizeProvider = FutureProvider<int>((ref) async {
  final root = ref.watch(soundpadRootProvider);
  final dir = Directory(root);
  if (!await dir.exists()) return 0;
  var total = 0;
  await for (final entry in dir.list(recursive: true, followLinks: false)) {
    if (entry is File) {
      try {
        total += await entry.length();
      } catch (_) {
        // İzin hataları vs. — yoksay.
      }
    }
  }
  return total;
});

/// Tüm müzik temaları.
final soundpadThemesProvider = FutureProvider<Map<String, SoundpadTheme>>((ref) {
  final root = ref.watch(soundpadRootProvider);
  return SoundpadLoader.loadAllThemes(root);
});

/// Audio engine singleton — widget tree'den bağımsız, uzun ömürlü.
final soundpadEngineProvider = Provider<SoundpadEngine>((ref) {
  final engine = SoundpadEngine();
  ref.onDispose(engine.dispose);
  return engine;
});

// =============================================================================
// Dünya sesleri — bu cihazda olmayan, dünyadan inen tema ve sesler
// =============================================================================

/// `world_soundpad_provider` doldurur. Oyuncuda [preferWorld]: aynı id'li
/// kendi sesi varsa da DM'in gönderdiği çalınır.
class WorldSoundExtras {
  const WorldSoundExtras({
    this.themes = const {},
    this.library = const SoundpadLibrary(),
    this.preferWorld = false,
  });

  final Map<String, SoundpadTheme> themes;
  final SoundpadLibrary library;
  final bool preferWorld;
}

final worldSoundExtrasProvider =
    StateProvider<WorldSoundExtras>((_) => const WorldSoundExtras());

/// Yerel temalar + dünya temaları; çalan ve listeleyen her şey bunu okur.
final soundpadMergedThemesProvider =
    Provider<AsyncValue<Map<String, SoundpadTheme>>>((ref) {
  final extras = ref.watch(worldSoundExtrasProvider);
  return ref.watch(soundpadThemesProvider).whenData((local) => extras
          .preferWorld
      ? {...local, ...extras.themes}
      : {...extras.themes, ...local});
});

final soundpadMergedLibraryProvider =
    Provider<AsyncValue<SoundpadLibrary>>((ref) {
  final extras = ref.watch(worldSoundExtrasProvider);
  List<T> merge<T>(List<T> local, List<T> world, String Function(T) id) {
    final first = extras.preferWorld ? world : local;
    final second = extras.preferWorld ? local : world;
    final seen = {for (final e in first) id(e)};
    return [...first, ...second.where((e) => !seen.contains(id(e)))];
  }

  return ref.watch(soundpadLibraryProvider).whenData((local) => SoundpadLibrary(
        ambience:
            merge(local.ambience, extras.library.ambience, (e) => e.id),
        sfx: merge(local.sfx, extras.library.sfx, (e) => e.id),
        shortcuts: local.shortcuts,
      ));
});

// =============================================================================
// Ambience Slot State
// =============================================================================

class AmbienceSlotState {
  final String? ambienceId;
  final double volume; // 0.0-1.0

  /// Girişin kaçıncı dosyası çalıyor — oyuncular da aynısını çalsın.
  final int file;

  const AmbienceSlotState({this.ambienceId, this.volume = 0.7, this.file = 0});

  AmbienceSlotState copyWith(
      {String? ambienceId, double? volume, int? file, bool clearId = false}) {
    return AmbienceSlotState(
      ambienceId: clearId ? null : (ambienceId ?? this.ambienceId),
      volume: volume ?? this.volume,
      file: file ?? this.file,
    );
  }
}

// =============================================================================
// Soundpad UI State
// =============================================================================

class SoundpadState {
  final String? activeThemeId;
  final String? activeStateName;
  final int intensityLevel;
  final List<AmbienceSlotState> ambienceSlots;
  final bool musicPlaying;

  /// Son tetiklenen efekt.
  final SfxCue? sfx;

  const SoundpadState({
    this.activeThemeId,
    this.activeStateName,
    this.intensityLevel = 0,
    this.ambienceSlots = const [],
    this.musicPlaying = false,
    this.sfx,
  });

  SoundPlayback get playback => SoundPlayback(
        themeId: activeThemeId,
        stateName: activeStateName,
        intensity: intensityLevel,
        ambience: [
          for (final s in ambienceSlots)
            AmbienceCue(id: s.ambienceId, volume: s.volume, file: s.file),
        ],
        sfx: sfx,
      );

  SoundpadState copyWith({
    String? activeThemeId,
    String? activeStateName,
    int? intensityLevel,
    List<AmbienceSlotState>? ambienceSlots,
    bool? musicPlaying,
    SfxCue? sfx,
    bool clearTheme = false,
    bool clearState = false,
  }) {
    return SoundpadState(
      activeThemeId: clearTheme ? null : (activeThemeId ?? this.activeThemeId),
      activeStateName: clearState ? null : (activeStateName ?? this.activeStateName),
      intensityLevel: intensityLevel ?? this.intensityLevel,
      ambienceSlots: ambienceSlots ?? this.ambienceSlots,
      musicPlaying: musicPlaying ?? this.musicPlaying,
      sfx: sfx ?? this.sfx,
    );
  }
}

// =============================================================================
// SoundpadNotifier — reactive state + engine yönetimi
// =============================================================================

class SoundpadNotifier extends StateNotifier<SoundpadState> {
  final SoundpadEngine _engine;
  final String _soundpadRoot;
  final Ref _ref;
  final AppEventBus _eventBus;
  SoundpadLibrary _library = const SoundpadLibrary();
  Map<String, SoundpadTheme> _themes = {};
  final _rng = Random();

  SoundpadNotifier(this._engine, this._soundpadRoot, this._ref, this._eventBus)
      : super(SoundpadState(
          ambienceSlots: List.generate(
            SoundpadEngine.ambienceSlotCount,
            (_) => const AmbienceSlotState(),
          ),
        )) {
    // Master volume senkronizasyonu
    _ref.listen<double>(
      uiStateProvider.select((s) => s.volume),
      (_, volume) => _engine.setMasterVolume(volume),
      fireImmediately: true,
    );
  }

  void setLibrary(SoundpadLibrary lib) => _library = lib;
  void setThemes(Map<String, SoundpadTheme> themes) => _themes = themes;

  SoundpadLibrary get library => _library;
  Map<String, SoundpadTheme> get themes => _themes;

  // --- Theme ---

  void selectTheme(String? themeId) {
    if (themeId == null) {
      _engine.setTheme(null);
      state = state.copyWith(clearTheme: true, clearState: true, musicPlaying: false, intensityLevel: 0);
      _emitAudioState();
      return;
    }

    // _themes normalde listener ile seed edilir; bir ordering regression'a
    // karşı provider'dan güncel değeri de dene.
    if (!_themes.containsKey(themeId)) {
      final fresh = _ref.read(soundpadMergedThemesProvider).valueOrNull;
      if (fresh != null) _themes = fresh;
    }
    final theme = _themes[themeId];
    if (theme == null) return;

    _engine.setTheme(theme);
    state = state.copyWith(
      activeThemeId: themeId,
      activeStateName: _engine.currentStateId,
      intensityLevel: 0,
      musicPlaying: true,
    );
    _emitAudioState();
  }

  // --- State ---

  void selectState(String stateName) {
    _engine.queueState(stateName);
    state = state.copyWith(activeStateName: stateName);
  }

  // --- Intensity ---

  void setIntensity(int level) {
    _engine.setIntensity(level);
    state = state.copyWith(intensityLevel: level);
    _emitAudioState();
  }

  // --- EventBus emission ---

  /// Audio state'ini EventBus'a emit eder. Future NetworkBridge bunu
  /// player'lara forward eder — onlar kendi bilgisayarlarında çalar.
  void _emitAudioState() {
    _eventBus.emit(EventEnvelope.now(
      EventTypes.audioStateChanged,
      {
        'theme': state.activeThemeId ?? '',
        'intensity': state.intensityLevel.toString(),
        'master_volume': 1.0,
      },
    ));
  }

  // --- Ambience ---

  void setAmbienceSlot(int index, String? ambienceId) {
    final entry =
        _library.ambience.where((a) => a.id == ambienceId).firstOrNull;
    final file = entry == null || entry.files.isEmpty
        ? 0
        : _rng.nextInt(entry.files.length);
    _playAmbienceSlot(
        index, ambienceId, state.ambienceSlots[index].volume, file);
  }

  void _playAmbienceSlot(int index, String? id, double volume, int file) {
    _engine.playAmbience(
        index, id, volume * 100, _library, _soundpadRoot,
        fileIndex: file);

    final slots = List<AmbienceSlotState>.from(state.ambienceSlots);
    slots[index] = id == null
        ? const AmbienceSlotState()
        : AmbienceSlotState(ambienceId: id, volume: volume, file: file);
    state = state.copyWith(ambienceSlots: slots);
  }

  void setAmbienceVolume(int index, double volume) {
    _engine.setAmbienceVolume(index, volume);

    final slots = List<AmbienceSlotState>.from(state.ambienceSlots);
    slots[index] = slots[index].copyWith(volume: volume);
    state = state.copyWith(ambienceSlots: slots);
  }

  // --- SFX ---

  void playSfx(String sfxId) {
    final entry = _library.sfx.where((e) => e.id == sfxId).firstOrNull;
    if (entry == null || entry.files.isEmpty) return;
    final file = _rng.nextInt(entry.files.length);
    _engine.playSfx(sfxId, _library, _soundpadRoot, fileIndex: file);
    state = state.copyWith(
        sfx: SfxCue(id: sfxId, seq: (state.sfx?.seq ?? 0) + 1, file: file));
    _eventBus.emit(EventEnvelope.now(
      EventTypes.audioTrackTriggered,
      {'track_id': sfxId, 'track_name': sfxId},
    ));
  }

  // --- Oyuncu: DM'de çalanı uygula ---

  Future<void> _applying = Future.value();
  int? _lastSfxSeq;

  /// DM'in [next] durumunu bu cihazda çalar. [playSfx] false ise (ilk
  /// okuma) efekt çalınmaz: geçmişte kalmış bir efekt sonradan duyulmasın.
  Future<void> applyPlayback(SoundPlayback next, {bool playSfx = true}) =>
      _applying = _applying.then((_) => _apply(next, playSfx)).catchError((_) {});

  Future<void> _apply(SoundPlayback next, bool sfx) async {
    if (!mounted) return;
    final theme = next.themeId == null ? null : _themes[next.themeId];
    if (theme == null) {
      if (state.activeThemeId != null) {
        await _engine.setTheme(null);
        if (!mounted) return;
        state = state.copyWith(
            clearTheme: true, clearState: true, musicPlaying: false);
      }
    } else {
      if (state.activeThemeId != theme.id) {
        _engine.setIntensity(next.intensity);
        await _engine.setTheme(theme);
        if (!mounted) return;
        state = state.copyWith(
          activeThemeId: theme.id,
          activeStateName: _engine.currentStateId,
          intensityLevel: next.intensity,
          musicPlaying: true,
        );
      }
      final wanted = next.stateName;
      if (wanted != null && wanted != state.activeStateName) {
        selectState(wanted);
      }
      if (next.intensity != state.intensityLevel) setIntensity(next.intensity);
    }

    for (var i = 0; i < state.ambienceSlots.length; i++) {
      final cue =
          i < next.ambience.length ? next.ambience[i] : const AmbienceCue();
      final slot = state.ambienceSlots[i];
      final known = _library.ambience.any((a) => a.id == cue.id);
      final id = known ? cue.id : null;
      if (id != slot.ambienceId || (id != null && cue.file != slot.file)) {
        _playAmbienceSlot(i, id, cue.volume, cue.file);
      } else if (id != null && cue.volume != slot.volume) {
        setAmbienceVolume(i, cue.volume);
      }
    }

    final cue = next.sfx;
    final fresh = cue != null && cue.seq != _lastSfxSeq;
    _lastSfxSeq = cue?.seq;
    if (fresh && sfx) {
      await _engine.playSfx(cue.id, _library, _soundpadRoot,
          fileIndex: cue.file);
    }
  }

  // --- Stop ---

  void stopAmbience() {
    _engine.stopAmbience();
    state = state.copyWith(
      ambienceSlots: List.generate(
        SoundpadEngine.ambienceSlotCount,
        (_) => const AmbienceSlotState(),
      ),
    );
  }

  void stopAll() {
    _lastSfxSeq = null;
    _engine.stopAll();
    state = state.copyWith(
      clearTheme: true,
      clearState: true,
      musicPlaying: false,
      intensityLevel: 0,
      ambienceSlots: List.generate(
        SoundpadEngine.ambienceSlotCount,
        (_) => const AmbienceSlotState(),
      ),
    );
  }

  // --- Library Management ---

  Future<(bool, String)> addSound(String category, String name, String filePath) async {
    final result = await SoundpadLoader.addToLibrary(_soundpadRoot, category, name, filePath);
    if (result.$1) {
      // Library'yi yeniden yükle
      _ref.invalidate(soundpadLibraryProvider);
    }
    return result;
  }

  Future<(bool, String)> removeSound(String category, String soundId) async {
    // Çalan ortam sesini siliyorsak durdur (yoksa DM'de çalmaya devam eder).
    for (var i = 0; i < state.ambienceSlots.length; i++) {
      if (state.ambienceSlots[i].ambienceId == soundId) {
        _playAmbienceSlot(i, null, 0, 0);
      }
    }
    final result = await SoundpadLoader.removeFromLibrary(_soundpadRoot, category, soundId);
    if (result.$1) {
      _ref.invalidate(soundpadLibraryProvider);
    }
    return result;
  }

  // --- Theme Management ---

  Future<(bool, String)> createTheme(
    String name,
    String id,
    Map<String, Map<String, String>> stateMap,
  ) async {
    final result = await SoundpadLoader.createTheme(_soundpadRoot, name, id, stateMap);
    if (result.$1) {
      _ref.invalidate(soundpadThemesProvider);
    }
    return result;
  }

  Future<(bool, String)> deleteTheme(String themeId) async {
    // Çalan temayı siliyorsak durdur
    if (state.activeThemeId == themeId) {
      stopAll();
    }
    final result = await SoundpadLoader.deleteTheme(_soundpadRoot, themeId);
    if (result.$1) {
      _ref.invalidate(soundpadThemesProvider);
    }
    return result;
  }
}

// =============================================================================
// Main Provider
// =============================================================================

final soundpadStateProvider = StateNotifierProvider<SoundpadNotifier, SoundpadState>((ref) {
  final engine = ref.watch(soundpadEngineProvider);
  final root = ref.watch(soundpadRootProvider);
  final notifier = SoundpadNotifier(engine, root, ref, ref.read(eventBusProvider));

  // Library ve themes yüklendiğinde notifier'a aktar. fireImmediately: true —
  // notifier provider zaten çözülmüşken oluşturulursa (örn. mobilde soundpad
  // sekmesi sonradan açılınca) listener'ın mevcut değeri kaçırmaması için.
  // Aksi halde _themes boş kalır ve selectTheme sessizce no-op olur.
  ref.listen(soundpadMergedLibraryProvider, (_, asyncLib) {
    asyncLib.whenData(notifier.setLibrary);
  }, fireImmediately: true);
  ref.listen(soundpadMergedThemesProvider, (_, asyncThemes) {
    asyncThemes.whenData(notifier.setThemes);
  }, fireImmediately: true);

  return notifier;
});
