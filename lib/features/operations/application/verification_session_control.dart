import 'dart:async';

enum VerificationExecutionState {
  running,
  paused,
  waitingForWifi,
  cancelling,
  cancelled,
  completed,
  failed,
}

class VerificationSessionProgress {
  const VerificationSessionProgress({
    required this.sessionId,
    required this.requestedCount,
    required this.completedCount,
    required this.validCount,
    required this.invalidCount,
    required this.suspendedCount,
    required this.unknownCount,
    required this.state,
    this.currentItemLabel,
  });

  final String sessionId;
  final int requestedCount;
  final int completedCount;
  final int validCount;
  final int invalidCount;
  final int suspendedCount;
  final int unknownCount;
  final VerificationExecutionState state;
  final String? currentItemLabel;
}

class VerificationSessionRuntimeSnapshot {
  const VerificationSessionRuntimeSnapshot({
    required this.active,
    this.progress,
  });

  final bool active;
  final VerificationSessionProgress? progress;
}

/// Coordinates safe checkpoints between individual, documented verifier
/// requests. Pause and cancellation never cause an in-flight request to be
/// replayed. Cancellation takes effect after the current request returns.
class VerificationSessionControl {
  bool _pauseRequested = false;
  bool _cancelRequested = false;
  Completer<void>? _resumeSignal;

  bool get isPaused => _pauseRequested;
  bool get isCancellationRequested => _cancelRequested;

  void pause() {
    if (_cancelRequested) return;
    _pauseRequested = true;
  }

  void resume() {
    if (_cancelRequested) return;
    _pauseRequested = false;
    final signal = _resumeSignal;
    _resumeSignal = null;
    if (signal != null && !signal.isCompleted) {
      signal.complete();
    }
  }

  void cancel() {
    _cancelRequested = true;
    final signal = _resumeSignal;
    _resumeSignal = null;
    if (signal != null && !signal.isCompleted) {
      signal.complete();
    }
  }

  Future<bool> waitUntilRunnable({
    required Future<bool> Function() isWifiConnected,
    required void Function(VerificationExecutionState state) onState,
  }) async {
    while (!_cancelRequested) {
      if (_pauseRequested) {
        onState(VerificationExecutionState.paused);
        _resumeSignal ??= Completer<void>();
        await _resumeSignal!.future;
        continue;
      }

      var connected = false;
      try {
        connected = await isWifiConnected();
      } catch (_) {
        connected = false;
      }
      if (!connected) {
        onState(VerificationExecutionState.waitingForWifi);
        await Future<void>.delayed(const Duration(seconds: 2));
        continue;
      }

      onState(VerificationExecutionState.running);
      return true;
    }

    onState(VerificationExecutionState.cancelling);
    return false;
  }
}
