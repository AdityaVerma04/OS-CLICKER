import '../models/sequence_step.dart';

/// Platform-agnostic interface for executing input actions.
///
/// Shared sequence logic in [SequenceEngine] depends only on this interface,
/// keeping OS-specific input and shortcut code isolated in `lib/platform/`.
abstract class ClickPerformer {
  Future<bool> performClick({
    required int x,
    required int y,
    required MouseButton button,
  });
}
