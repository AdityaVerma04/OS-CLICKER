enum StepType {
  click,
  wait,
  repeatStep,
  pause;

  String get displayName {
    switch (this) {
      case StepType.click:
        return 'Click';
      case StepType.wait:
        return 'Wait';
      case StepType.repeatStep:
        return 'Repeat Step';
      case StepType.pause:
        return 'Pause';
    }
  }

  static StepType fromJson(String value) {
    return StepType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => StepType.click,
    );
  }
}

enum MouseButton {
  left,
  right,
  middle;

  String get displayName {
    switch (this) {
      case MouseButton.left:
        return 'Left Click';
      case MouseButton.right:
        return 'Right Click';
      case MouseButton.middle:
        return 'Middle Click';
    }
  }

  static MouseButton fromJson(String value) {
    return MouseButton.values.firstWhere(
      (e) => e.name == value,
      orElse: () => MouseButton.left,
    );
  }
}

class SequenceStep {
  const SequenceStep({
    required this.id,
    required this.type,
    this.label = '',
    this.x = 0,
    this.y = 0,
    this.button = MouseButton.left,
    this.delayBeforeMs = 0,
    this.delayAfterMs = 250,
    this.durationMs = 1000,
    this.repeatCount = 1,
    this.targetStepIndex = 0,
  });

  final String id;
  final StepType type;
  final String label;
  final int x;
  final int y;
  final MouseButton button;
  final int delayBeforeMs;
  final int delayAfterMs;
  final int durationMs;
  final int repeatCount;
  final int targetStepIndex;

  String effectiveLabel(int index) {
    if (label.trim().isNotEmpty) return label.trim();
    switch (type) {
      case StepType.click:
        return 'Click ($x, $y)';
      case StepType.wait:
        return 'Wait ${durationMs}ms';
      case StepType.repeatStep:
        return 'Repeat Step ${targetStepIndex + 1} × $repeatCount';
      case StepType.pause:
        return 'Pause until resumed';
    }
  }

  SequenceStep copyWith({
    String? id,
    StepType? type,
    String? label,
    int? x,
    int? y,
    MouseButton? button,
    int? delayBeforeMs,
    int? delayAfterMs,
    int? durationMs,
    int? repeatCount,
    int? targetStepIndex,
  }) {
    return SequenceStep(
      id: id ?? this.id,
      type: type ?? this.type,
      label: label ?? this.label,
      x: x ?? this.x,
      y: y ?? this.y,
      button: button ?? this.button,
      delayBeforeMs: delayBeforeMs ?? this.delayBeforeMs,
      delayAfterMs: delayAfterMs ?? this.delayAfterMs,
      durationMs: durationMs ?? this.durationMs,
      repeatCount: repeatCount ?? this.repeatCount,
      targetStepIndex: targetStepIndex ?? this.targetStepIndex,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'label': label,
        'x': x,
        'y': y,
        'button': button.name,
        'delayBeforeMs': delayBeforeMs,
        'delayAfterMs': delayAfterMs,
        'durationMs': durationMs,
        'repeatCount': repeatCount,
        'targetStepIndex': targetStepIndex,
      };

  factory SequenceStep.fromJson(Map<String, dynamic> json) {
    return SequenceStep(
      id: json['id'] as String? ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      type: StepType.fromJson(json['type'] as String? ?? 'click'),
      label: json['label'] as String? ?? '',
      x: (json['x'] as num?)?.toInt() ?? 0,
      y: (json['y'] as num?)?.toInt() ?? 0,
      button: MouseButton.fromJson(json['button'] as String? ?? 'left'),
      delayBeforeMs: (json['delayBeforeMs'] as num?)?.toInt() ?? 0,
      delayAfterMs: (json['delayAfterMs'] as num?)?.toInt() ?? 250,
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 1000,
      repeatCount: (json['repeatCount'] as num?)?.toInt() ?? 1,
      targetStepIndex: (json['targetStepIndex'] as num?)?.toInt() ?? 0,
    );
  }
}
