import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tapflow/core/models/click_profile.dart';
import 'package:tapflow/core/models/platform_capabilities.dart';
import 'package:tapflow/core/models/sequence_step.dart';
import 'package:tapflow/core/storage/profile_repository.dart';
import 'package:tapflow/main.dart';
import 'package:tapflow/platform/platform_bridge.dart';
import 'package:tapflow/state/tapflow_controller.dart';

class _FakeBridge implements PlatformBridge {
  _FakeBridge(this._caps);

  final PlatformCapabilities _caps;

  @override
  Stream<void> get onEmergencyStop => const Stream.empty();

  @override
  Stream<void> get onPermissionChanged => const Stream.empty();

  @override
  Future<PlatformCapabilities> getCapabilities() async => _caps;

  @override
  Future<bool> performClick({
    required int x,
    required int y,
    required MouseButton button,
  }) async =>
      true;

  @override
  Future<({int x, int y})?> captureNextCoordinate({
    int timeoutSeconds = 10,
  }) async =>
      null;

  @override
  Future<ShortcutRegistrationResult> registerEmergencyShortcut(
    String shortcut,
  ) async =>
      const ShortcutRegistrationResult(ok: true);

  @override
  Future<void> unregisterEmergencyShortcut() async {}

  @override
  Future<bool> openPermissionSettings() async => false;

  @override
  Future<String> getAppDataDir() async => '.';

  @override
  Future<void> setAndroidOverlayRunning(bool running) async {}

  @override
  void dispose() {}
}

class _InMemoryProfileRepository implements ProfileRepository {
  _InMemoryProfileRepository(this._profiles);

  List<ClickProfile> _profiles;

  @override
  Future<List<ClickProfile>> loadProfiles() async => _profiles;

  @override
  Future<void> saveProfiles(List<ClickProfile> profiles) async {
    _profiles = profiles;
  }
}

void main() {
  testWidgets('iOS limited mode disables Start button and shows notice',
      (WidgetTester tester) async {
    final repo = _InMemoryProfileRepository([
      ClickProfile(
        id: 'ios-prof',
        name: 'iOS Sequence',
        steps: const [
          SequenceStep(id: 's1', type: StepType.wait, durationMs: 100),
        ],
        updatedAt: DateTime(2026),
      ),
    ]);

    final controller = TapFlowController(
      bridge: _FakeBridge(PlatformCapabilities.iosLimited()),
      repository: repo,
    );

    await controller.initialize();
    await tester.pumpWidget(TapFlowApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.textContaining('iOS Limited Mode'), findsOneWidget);
    final startButton = tester.widget<ButtonStyleButton>(
      find.ancestor(
        of: find.text('Start'),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      ),
    );
    expect(startButton.onPressed, isNull);
  });

  testWidgets('Unlimited run requires confirmation dialog before starting',
      (WidgetTester tester) async {
    final repo = _InMemoryProfileRepository([
      ClickProfile(
        id: 'unlimited-prof',
        name: 'Unlimited Test',
        steps: const [
          SequenceStep(id: 's1', type: StepType.wait, durationMs: 100),
        ],
        runLimit: const RunLimit(mode: RunLimitMode.unlimited),
        updatedAt: DateTime(2026),
      ),
    ]);

    const winCaps = PlatformCapabilities(
      platform: TapFlowPlatform.windows,
      canClick: true,
      canCaptureScreenCoordinates: true,
      canGlobalEmergencyShortcut: true,
      requiresExplicitPermission: false,
      hasPermission: true,
      isLimitedMode: false,
      statusHeadline: 'Windows • Full Input Control Ready',
      permissionExplanation: 'Ready',
    );

    final controller = TapFlowController(
      bridge: _FakeBridge(winCaps),
      repository: repo,
    );

    await controller.initialize();
    await tester.pumpWidget(TapFlowApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();

    expect(find.text('Confirm Unlimited Run'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });
}
