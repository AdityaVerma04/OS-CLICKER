import 'dart:convert';
import 'dart:io';

import '../models/click_profile.dart';
import '../models/sequence_step.dart';

class ProfileRepository {
  ProfileRepository({required String storageDirectoryPath})
      : _file = File('$storageDirectoryPath${Platform.pathSeparator}tapflow_profiles.json');

  final File _file;

  Future<List<ClickProfile>> loadProfiles() async {
    try {
      if (!await _file.exists()) {
        final defaults = [_defaultProfile()];
        await saveProfiles(defaults);
        return defaults;
      }
      final raw = await _file.readAsString();
      if (raw.trim().isEmpty) {
        return [_defaultProfile()];
      }
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return [_defaultProfile()];
      }
      final profiles = decoded
          .whereType<Map<String, dynamic>>()
          .map(ClickProfile.fromJson)
          .toList();
      return profiles.isEmpty ? [_defaultProfile()] : profiles;
    } catch (_) {
      return [_defaultProfile()];
    }
  }

  Future<void> saveProfiles(List<ClickProfile> profiles) async {
    if (!await _file.parent.exists()) {
      await _file.parent.create(recursive: true);
    }
    final encoded = const JsonEncoder.withIndent('  ')
        .convert(profiles.map((p) => p.toJson()).toList());
    await _file.writeAsString(encoded);
  }

  static ClickProfile _defaultProfile() {
    return ClickProfile(
      id: 'default-profile',
      name: 'General Repetitive Task',
      description: 'Sample 2-step sequence. Adjust coordinates and delays for your task.',
      steps: const [
        SequenceStep(
          id: 'step-1',
          type: StepType.click,
          label: 'Primary Click',
          x: 400,
          y: 300,
          button: MouseButton.left,
          delayBeforeMs: 100,
          delayAfterMs: 400,
          repeatCount: 1,
        ),
        SequenceStep(
          id: 'step-2',
          type: StepType.wait,
          label: 'Cooldown Wait',
          durationMs: 500,
        ),
      ],
      runLimit: const RunLimit(mode: RunLimitMode.cycles, value: 5),
      emergencyShortcut: 'Ctrl+Alt+F4',
      updatedAt: DateTime.now(),
    );
  }
}
