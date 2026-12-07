import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/pending_write_buffer.dart';

enum SaveStatus { saved, dirty, saving }

/// Kayıt durumu: [PendingWriteBuffer]'da bekleyen yazım varsa dirty,
/// boşalınca saved. Kaydı satır yazımları yapıyor; burada kaydetme yok.
class SaveStateNotifier extends StateNotifier<SaveStatus> {
  final Ref _ref;
  bool _disposed = false;

  SaveStateNotifier(this._ref) : super(SaveStatus.saved) {
    // PendingWriteBuffer tick'lerine bağlan — buffer'da pending iş varsa
    // dirty, fire/flush sonrası saved.
    final buffer = _ref.read(pendingWriteBufferProvider);
    buffer.tick.addListener(_onBufferTick);
  }

  bool _tickScheduled = false;

  /// Buffer tick gelir — `state =` build/teardown fazında yapılamaz (Riverpod
  /// "modify provider while building" atar; örn. MindMapScreen.deactivate →
  /// immediate schedule → _bumpTick). Faz güvenli değilse post-frame'e ertele.
  void _onBufferTick() {
    if (_disposed || !mounted) return;
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.idle ||
        phase == SchedulerPhase.postFrameCallbacks) {
      _applyTick();
      return;
    }
    if (_tickScheduled) return;
    _tickScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _tickScheduled = false;
      _applyTick();
    });
  }

  void _applyTick() {
    if (_disposed || !mounted) return;
    if (state == SaveStatus.saving) return;
    final hasPending = _ref.read(pendingWriteBufferProvider).hasPending;
    final next = hasPending ? SaveStatus.dirty : SaveStatus.saved;
    if (state != next) {
      state = next;
      if (!hasPending) {
        lastSavedAt = DateTime.now();
      }
    }
  }

  /// Last successful save timestamp — read imperatively for UI display.
  DateTime? lastSavedAt;

  @override
  void dispose() {
    _disposed = true;
    try {
      _ref.read(pendingWriteBufferProvider).tick.removeListener(_onBufferTick);
    } catch (_) {}
    super.dispose();
  }
}

final saveStateProvider =
    StateNotifierProvider<SaveStateNotifier, SaveStatus>((ref) {
  return SaveStateNotifier(ref);
});
