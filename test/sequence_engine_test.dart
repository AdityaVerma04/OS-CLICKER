import 'package:flutter_test/flutter_test.dart';
import 'package:tapflow/core/engine/click_performer.dart';
import 'package:tapflow/core/engine/sequence_engine.dart';
import 'package:tapflow/core/models/click_profile.dart';
import 'package:tapflow/core/models/execution_state.dart';
import 'package:tapflow/core/models/platform_capabilities.dart';
import 'package:tapflow/core/models/sequence_step.dart';
import 'package:tapflow/core/validation/profile_validator.dart';

class _FakeClickPerformer implements ClickPerformer {
  final List<({int x, int y, MouseButton button})> recorded = [];
  bool shouldSucceed = true;

  @override
  Future<bool> performClick({
    required int x,
    required int y,
    required MouseButton button,
  }) async {
    if (!shouldSucceed) return false;
    recorded.add((x: x, y: y, button: button));
    return true;
  }
}

void main() {
  group('ProfileValidator', () {
    test('rejects negative coordinates and zero-delay sequences', () {
      final profile = ClickProfile(
        id: 'p1',
        name: 'Bad Profile',
        steps: const [
          SequenceStep(
            id: 's1',
            type: StepType.click,
            x: -10,
            y: 20,
            delayBeforeMs: 0,
            delayAfterMs: 0,
          ),
        ],
        updatedAt: DateTime(2026),
      );

      final res = ProfileValidator.validateProfile(profile, forExecution: true);
      expect(res.isValid, isFalse);
      expect(res.errors.any((e) => e.contains('negative coordinates')), isTrue);
      expect(res.errors.any((e) => e.contains('10ms')), isTrue);
    });

    test('blocks execution on iOS limited mode with plain-language message', () {
      final profile = ClickProfile(
        id: 'p2',
        name: 'Valid Steps',
        steps: const [
          SequenceStep(
            id: 's1',
            type: StepType.click,
            x: 100,
            y: 100,
            delayAfterMs: 100,
          ),
        ],
        updatedAt: DateTime(2026),
      );

      final res = ProfileValidator.validateProfile(
        profile,
        capabilities: PlatformCapabilities.iosLimited(),
        forExecution: true,
      );
      expect(res.isValid, isFalse);
      expect(res.errors.first, contains('iOS'));
    });

    test('blocks execution on Android when Accessibility Service is disabled', () {
      final profile = ClickProfile(
        id: 'p3',
        name: 'Android Profile',
        steps: const [
          SequenceStep(
            id: 's1',
            type: StepType.click,
            x: 100,
            y: 200,
            delayAfterMs: 50,
          ),
        ],
        updatedAt: DateTime(2026),
      );

      const androidDisabled = PlatformCapabilities(
        platform: TapFlowPlatform.android,
        canClick: true,
        canCaptureScreenCoordinates: false,
        canGlobalEmergencyShortcut: false,
        requiresExplicitPermission: true,
        hasPermission: false,
        isLimitedMode: true,
        statusHeadline: 'Android • Accessibility Service Disabled',
        permissionExplanation: 'Enable TapFlow in Android Accessibility Settings.',
      );

      final res = ProfileValidator.validateProfile(
        profile,
        capabilities: androidDisabled,
        forExecution: true,
      );
      expect(res.isValid, isFalse);
      expect(res.errors.first, contains('Accessibility'));
    });
  });

  group('SequenceEngine', () {
    test('executes click + repeatStep respecting max cycles', () async {
      final performer = _FakeClickPerformer();
      final engine = SequenceEngine(performer: performer);

      final profile = ClickProfile(
        id: 'run1',
        name: 'Repeat Test',
        steps: const [
          SequenceStep(
            id: 's1',
            type: StepType.click,
            x: 120,
            y: 240,
            delayBeforeMs: 0,
            delayAfterMs: 10,
          ),
          SequenceStep(
            id: 's2',
            type: StepType.repeatStep,
            targetStepIndex: 0,
            repeatCount: 2,
          ),
        ],
        runLimit: const RunLimit(mode: RunLimitMode.cycles, value: 2),
        updatedAt: DateTime(2026),
      );

      await engine.start(profile);
      // Each cycle: 1 click from s1 + 2 clicks from s2 = 3 clicks * 2 cycles = 6 clicks
      expect(performer.recorded.length, 6);
      expect(engine.currentSnapshot.completedClicks, 6);
      expect(engine.currentSnapshot.completedCycles, 2);
      expect(engine.currentSnapshot.status, ExecutionStatus.stopped);
      engine.dispose();
    });

    test('stops immediately when OS rejects a click', () async {
      final performer = _FakeClickPerformer()..shouldSucceed = false;
      final engine = SequenceEngine(performer: performer);

      final profile = ClickProfile(
        id: 'run2',
        name: 'Failure Test',
        steps: const [
          SequenceStep(
            id: 's1',
            type: StepType.click,
            x: 50,
            y: 60,
            delayAfterMs: 20,
          ),
        ],
        runLimit: const RunLimit(mode: RunLimitMode.cycles, value: 5),
        updatedAt: DateTime(2026),
      );

      await engine.start(profile);
      expect(performer.recorded, isEmpty);
      expect(engine.currentSnapshot.status, ExecutionStatus.stopped);
      expect(engine.currentSnapshot.lastError, isNotNull);
      engine.dispose();
    });
  });
}
