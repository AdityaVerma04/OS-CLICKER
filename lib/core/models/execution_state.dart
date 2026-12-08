enum ExecutionStatus {
  stopped,
  running,
  paused;

  String get displayName {
    switch (this) {
      case ExecutionStatus.stopped:
        return 'Stopped';
      case ExecutionStatus.running:
        return 'Running';
      case ExecutionStatus.paused:
        return 'Paused';
    }
  }
}

class ExecutionSnapshot {
  const ExecutionSnapshot({
    this.status = ExecutionStatus.stopped,
    this.currentStepIndex = -1,
    this.currentStepLabel = 'Idle',
    this.currentX,
    this.currentY,
    this.completedClicks = 0,
    this.completedCycles = 0,
    this.elapsedMs = 0,
    this.lastError,
  });

  final ExecutionStatus status;
  final int currentStepIndex;
  final String currentStepLabel;
  final int? currentX;
  final int? currentY;
  final int completedClicks;
  final int completedCycles;
  final int elapsedMs;
  final String? lastError;

  ExecutionSnapshot copyWith({
    ExecutionStatus? status,
    int? currentStepIndex,
    String? currentStepLabel,
    int? currentX,
    int? currentY,
    bool clearCoordinates = false,
    int? completedClicks,
    int? completedCycles,
    int? elapsedMs,
    String? lastError,
    bool clearError = false,
  }) {
    return ExecutionSnapshot(
      status: status ?? this.status,
      currentStepIndex: currentStepIndex ?? this.currentStepIndex,
      currentStepLabel: currentStepLabel ?? this.currentStepLabel,
      currentX: clearCoordinates ? null : (currentX ?? this.currentX),
      currentY: clearCoordinates ? null : (currentY ?? this.currentY),
      completedClicks: completedClicks ?? this.completedClicks,
      completedCycles: completedCycles ?? this.completedCycles,
      elapsedMs: elapsedMs ?? this.elapsedMs,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}
