import 'sequence_step.dart';

enum RunLimitMode {
  cycles,
  clicks,
  durationSeconds,
  unlimited;

  String get displayName {
    switch (this) {
      case RunLimitMode.cycles:
        return 'Max Cycles';
      case RunLimitMode.clicks:
        return 'Max Clicks';
      case RunLimitMode.durationSeconds:
        return 'Max Duration (sec)';
      case RunLimitMode.unlimited:
        return 'Unlimited (Until Stopped)';
    }
  }

  static RunLimitMode fromJson(String value) {
    return RunLimitMode.values.firstWhere(
      (e) => e.name == value,
      orElse: () => RunLimitMode.cycles,
    );
  }
}

class RunLimit {
  const RunLimit({
    this.mode = RunLimitMode.cycles,
    this.value = 10,
  });

  final RunLimitMode mode;
  final int value;

  bool get isUnlimited => mode == RunLimitMode.unlimited;

  RunLimit copyWith({
    RunLimitMode? mode,
    int? value,
  }) {
    return RunLimit(
      mode: mode ?? this.mode,
      value: value ?? this.value,
    );
  }

  Map<String, dynamic> toJson() => {
        'mode': mode.name,
        'value': value,
      };

  factory RunLimit.fromJson(Map<String, dynamic> json) {
    return RunLimit(
      mode: RunLimitMode.fromJson(json['mode'] as String? ?? 'cycles'),
      value: (json['value'] as num?)?.toInt() ?? 10,
    );
  }
}

class ClickProfile {
  const ClickProfile({
    required this.id,
    required this.name,
    this.description = '',
    this.steps = const [],
    this.runLimit = const RunLimit(),
    this.emergencyShortcut = 'Ctrl+Alt+F4',
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String description;
  final List<SequenceStep> steps;
  final RunLimit runLimit;
  final String emergencyShortcut;
  final DateTime updatedAt;

  ClickProfile copyWith({
    String? id,
    String? name,
    String? description,
    List<SequenceStep>? steps,
    RunLimit? runLimit,
    String? emergencyShortcut,
    DateTime? updatedAt,
  }) {
    return ClickProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      steps: steps ?? this.steps,
      runLimit: runLimit ?? this.runLimit,
      emergencyShortcut: emergencyShortcut ?? this.emergencyShortcut,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'steps': steps.map((s) => s.toJson()).toList(),
        'runLimit': runLimit.toJson(),
        'emergencyShortcut': emergencyShortcut,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory ClickProfile.fromJson(Map<String, dynamic> json) {
    final rawSteps = json['steps'] as List<dynamic>? ?? const [];
    return ClickProfile(
      id: json['id'] as String? ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      name: json['name'] as String? ?? 'Untitled Profile',
      description: json['description'] as String? ?? '',
      steps: rawSteps
          .whereType<Map<String, dynamic>>()
          .map(SequenceStep.fromJson)
          .toList(),
      runLimit: json['runLimit'] is Map<String, dynamic>
          ? RunLimit.fromJson(json['runLimit'] as Map<String, dynamic>)
          : const RunLimit(),
      emergencyShortcut: json['emergencyShortcut'] as String? ?? 'Ctrl+Alt+F4',
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}
