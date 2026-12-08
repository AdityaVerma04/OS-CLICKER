import 'dart:async';

import '../models/click_profile.dart';
import '../models/execution_state.dart';
import '../models/sequence_step.dart';
import 'click_performer.dart';

class SequenceEngine {
  SequenceEngine({required ClickPerformer performer}) : _performer = performer;

  final ClickPerformer _performer;
  final _controller = StreamController<ExecutionSnapshot>.broadcast();

  ExecutionSnapshot _snapshot = const ExecutionSnapshot();
  bool _stopRequested = false;
  bool _pauseRequested = false;
  Completer<void>? _resumeCompleter;
  Timer? _elapsedTimer;
  Stopwatch? _stopwatch;

  Stream<ExecutionSnapshot> get stream => _controller.stream;
  ExecutionSnapshot get currentSnapshot => _snapshot;

  void _emit(ExecutionSnapshot next) {
    _snapshot = next;
    if (!_controller.isClosed) {
      _controller.add(next);
    }
  }

  Future<void> start(ClickProfile profile) async {
    if (_snapshot.status != ExecutionStatus.stopped) return;

    _stopRequested = false;
    _pauseRequested = false;
    _resumeCompleter = null;
    _stopwatch = Stopwatch()..start();

    _emit(const ExecutionSnapshot(
      status: ExecutionStatus.running,
      currentStepIndex: 0,
      currentStepLabel: 'Starting...',
      completedClicks: 0,
      completedCycles: 0,
      elapsedMs: 0,
    ));

    _elapsedTimer?.cancel();
    _elapsedTimer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (_snapshot.status == ExecutionStatus.running && _stopwatch != null) {
        _emit(_snapshot.copyWith(elapsedMs: _stopwatch!.elapsedMilliseconds));
      }
    });

    try {
      await _runLoop(profile);
    } catch (e) {
      _emit(_snapshot.copyWith(
        status: ExecutionStatus.stopped,
        lastError: 'Execution stopped due to an unexpected error: $e',
      ));
    } finally {
      _cleanupRun();
    }
  }

  void pause() {
    if (_snapshot.status != ExecutionStatus.running) return;
    _pauseRequested = true;
    _stopwatch?.stop();
    _emit(_snapshot.copyWith(
      status: ExecutionStatus.paused,
      currentStepLabel: 'Paused by user',
      elapsedMs: _stopwatch?.elapsedMilliseconds ?? _snapshot.elapsedMs,
    ));
  }

  void resume() {
    if (_snapshot.status != ExecutionStatus.paused) return;
    _pauseRequested = false;
    _stopwatch?.start();
    _emit(_snapshot.copyWith(status: ExecutionStatus.running));
    _resumeCompleter?.complete();
    _resumeCompleter = null;
  }

  void stop({String? reason}) {
    _stopRequested = true;
    _pauseRequested = false;
    _resumeCompleter?.complete();
    _resumeCompleter = null;
    _stopwatch?.stop();
    _elapsedTimer?.cancel();
    _elapsedTimer = null;

    _emit(_snapshot.copyWith(
      status: ExecutionStatus.stopped,
      currentStepLabel: reason ?? 'Stopped',
      elapsedMs: _stopwatch?.elapsedMilliseconds ?? _snapshot.elapsedMs,
    ));
  }

  void emergencyStop() {
    stop(reason: 'Emergency Stop triggered');
  }

  void _cleanupRun() {
    _stopwatch?.stop();
    _elapsedTimer?.cancel();
    _elapsedTimer = null;
    if (_snapshot.status != ExecutionStatus.stopped) {
      _emit(_snapshot.copyWith(
        status: ExecutionStatus.stopped,
        currentStepLabel: _stopRequested ? 'Stopped' : 'Completed',
        elapsedMs: _stopwatch?.elapsedMilliseconds ?? _snapshot.elapsedMs,
      ));
    }
  }

  bool _hasReachedLimit(ClickProfile profile) {
    final limit = profile.runLimit;
    switch (limit.mode) {
      case RunLimitMode.cycles:
        return _snapshot.completedCycles >= limit.value;
      case RunLimitMode.clicks:
        return _snapshot.completedClicks >= limit.value;
      case RunLimitMode.durationSeconds:
        final elapsedSec = (_stopwatch?.elapsedMilliseconds ?? 0) / 1000.0;
        return elapsedSec >= limit.value;
      case RunLimitMode.unlimited:
        return false;
    }
  }

  Future<bool> _waitWhilePaused() async {
    while (_pauseRequested && !_stopRequested) {
      _resumeCompleter ??= Completer<void>();
      await _resumeCompleter!.future;
    }
    return !_stopRequested;
  }

  Future<bool> _interruptibleDelay(int ms) async {
    if (ms <= 0) return !_stopRequested;
    const sliceMs = 50;
    var remaining = ms;
    while (remaining > 0) {
      if (_stopRequested) return false;
      if (_pauseRequested) {
        final ok = await _waitWhilePaused();
        if (!ok) return false;
      }
      final chunk = remaining > sliceMs ? sliceMs : remaining;
      await Future<void>.delayed(Duration(milliseconds: chunk));
      remaining -= chunk;
    }
    return !_stopRequested;
  }

  Future<void> _runLoop(ClickProfile profile) async {
    while (!_stopRequested && !_hasReachedLimit(profile)) {
      for (var i = 0; i < profile.steps.length; i++) {
        if (_stopRequested || _hasReachedLimit(profile)) break;
        if (!await _waitWhilePaused()) break;

        final step = profile.steps[i];
        await _executeStep(profile, step, i);
      }

      if (_stopRequested) break;
      _emit(_snapshot.copyWith(
        completedCycles: _snapshot.completedCycles + 1,
        elapsedMs: _stopwatch?.elapsedMilliseconds ?? _snapshot.elapsedMs,
      ));
    }
  }

  Future<void> _executeStep(
    ClickProfile profile,
    SequenceStep step,
    int stepIndex, {
    bool isRepeatedTarget = false,
  }) async {
    if (_stopRequested || _hasReachedLimit(profile)) return;

    switch (step.type) {
      case StepType.click:
        for (var r = 0; r < step.repeatCount; r++) {
          if (_stopRequested || _hasReachedLimit(profile)) break;
          if (!await _waitWhilePaused()) break;

          _emit(_snapshot.copyWith(
            currentStepIndex: stepIndex,
            currentStepLabel: step.effectiveLabel(stepIndex),
            currentX: step.x,
            currentY: step.y,
            elapsedMs: _stopwatch?.elapsedMilliseconds ?? _snapshot.elapsedMs,
          ));

          if (!await _interruptibleDelay(step.delayBeforeMs)) break;

          final ok = await _performer.performClick(
            x: step.x,
            y: step.y,
            button: step.button,
          );

          if (!ok) {
            stop(
              reason: 'Stopped: OS rejected click at (${step.x}, ${step.y}). '
                  'Check permissions.',
            );
            _emit(_snapshot.copyWith(
              lastError:
                  'Could not perform click at (${step.x}, ${step.y}). '
                  'Verify TapFlow has permission to control input.',
            ));
            return;
          }

          _emit(_snapshot.copyWith(
            completedClicks: _snapshot.completedClicks + 1,
            elapsedMs: _stopwatch?.elapsedMilliseconds ?? _snapshot.elapsedMs,
          ));

          if (!await _interruptibleDelay(step.delayAfterMs)) break;
        }
        break;

      case StepType.wait:
        for (var r = 0; r < step.repeatCount; r++) {
          if (_stopRequested || _hasReachedLimit(profile)) break;
          _emit(_snapshot.copyWith(
            currentStepIndex: stepIndex,
            currentStepLabel: step.effectiveLabel(stepIndex),
            clearCoordinates: true,
            elapsedMs: _stopwatch?.elapsedMilliseconds ?? _snapshot.elapsedMs,
          ));
          if (!await _interruptibleDelay(step.delayBeforeMs)) break;
          if (!await _interruptibleDelay(step.durationMs)) break;
          if (!await _interruptibleDelay(step.delayAfterMs)) break;
        }
        break;

      case StepType.repeatStep:
        if (isRepeatedTarget) return;
        if (step.targetStepIndex >= 0 &&
            step.targetStepIndex < profile.steps.length &&
            step.targetStepIndex != stepIndex) {
          final target = profile.steps[step.targetStepIndex];
          for (var r = 0; r < step.repeatCount; r++) {
            if (_stopRequested || _hasReachedLimit(profile)) break;
            await _executeStep(
              profile,
              target,
              step.targetStepIndex,
              isRepeatedTarget: true,
            );
          }
        }
        break;

      case StepType.pause:
        _emit(_snapshot.copyWith(
          currentStepIndex: stepIndex,
          currentStepLabel: step.effectiveLabel(stepIndex),
          clearCoordinates: true,
        ));
        pause();
        await _waitWhilePaused();
        break;
    }
  }

  void dispose() {
    _elapsedTimer?.cancel();
    _controller.close();
  }
}
