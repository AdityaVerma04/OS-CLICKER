import '../models/click_profile.dart';
import '../models/platform_capabilities.dart';
import '../models/sequence_step.dart';

class ValidationResult {
  const ValidationResult({
    this.errors = const [],
    this.warnings = const [],
  });

  final List<String> errors;
  final List<String> warnings;

  bool get isValid => errors.isEmpty;
}

class ProfileValidator {
  static const int minClickIntervalMs = 10;

  static ValidationResult validateProfile(
    ClickProfile profile, {
    PlatformCapabilities? capabilities,
    bool forExecution = false,
  }) {
    final errors = <String>[];
    final warnings = <String>[];

    if (profile.name.trim().isEmpty) {
      errors.add('Profile name cannot be empty.');
    }

    if (profile.steps.isEmpty) {
      if (forExecution) {
        errors.add('Add at least one step to the sequence before starting.');
      } else {
        warnings.add('This profile has no steps yet.');
      }
    }

    var hasAnyTimingDelay = false;

    for (var i = 0; i < profile.steps.length; i++) {
      final step = profile.steps[i];
      final stepNum = i + 1;

      if (step.delayBeforeMs < 0 || step.delayAfterMs < 0) {
        errors.add('Step $stepNum has a negative delay. Delays must be 0 ms or greater.');
      }

      if (step.repeatCount < 1) {
        errors.add('Step $stepNum repeat count must be at least 1.');
      }

      switch (step.type) {
        case StepType.click:
          if (step.x < 0 || step.y < 0) {
            errors.add(
              'Step $stepNum has negative coordinates (${step.x}, ${step.y}). '
              'Enter non-negative screen coordinates.',
            );
          }
          if (step.delayBeforeMs + step.delayAfterMs >= minClickIntervalMs) {
            hasAnyTimingDelay = true;
          }
          break;

        case StepType.wait:
          if (step.durationMs < 1) {
            errors.add('Step $stepNum (Wait) must be at least 1 ms.');
          } else {
            hasAnyTimingDelay = true;
          }
          break;

        case StepType.repeatStep:
          if (step.targetStepIndex < 0 || step.targetStepIndex >= profile.steps.length) {
            errors.add(
              'Step $stepNum (Repeat Step) points to a step that does not exist.',
            );
          } else if (step.targetStepIndex == i) {
            errors.add(
              'Step $stepNum (Repeat Step) cannot repeat itself.',
            );
          } else if (profile.steps[step.targetStepIndex].type == StepType.repeatStep) {
            errors.add(
              'Step $stepNum (Repeat Step) cannot target another Repeat Step.',
            );
          }
          break;

        case StepType.pause:
          hasAnyTimingDelay = true;
          break;
      }
    }

    if (profile.steps.isNotEmpty && !hasAnyTimingDelay) {
      errors.add(
        'At least one step must include a delay or wait of ${minClickIntervalMs}ms or more '
        'to prevent the system from becoming unresponsive.',
      );
    }

    if (!profile.runLimit.isUnlimited && profile.runLimit.value < 1) {
      errors.add('Run limit value must be at least 1.');
    }

    if (forExecution && capabilities != null) {
      if (!capabilities.canClick) {
        errors.add(
          capabilities.limitationNotice ??
              'Live clicking is not supported on ${capabilities.platform.displayName}.',
        );
      } else if (capabilities.requiresExplicitPermission &&
          !capabilities.hasPermission) {
        errors.add(
          'Permission required: ${capabilities.permissionExplanation}',
        );
      }
    }

    return ValidationResult(errors: errors, warnings: warnings);
  }
}
