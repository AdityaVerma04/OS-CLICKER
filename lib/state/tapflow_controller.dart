import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/engine/sequence_engine.dart';
import '../core/models/click_profile.dart';
import '../core/models/execution_state.dart';
import '../core/models/platform_capabilities.dart';
import '../core/models/sequence_step.dart';
import '../core/storage/profile_repository.dart';
import '../core/validation/profile_validator.dart';
import '../platform/platform_bridge.dart';

class TapFlowController extends ChangeNotifier {
  TapFlowController({
    PlatformBridge? bridge,
    ProfileRepository? repository,
    SequenceEngine? engine,
  })  : _bridge = bridge ?? PlatformBridge(),
        _repositoryOverride = repository {
    _engine = engine ?? SequenceEngine(performer: _bridge);
    _engineSub = _engine.stream.listen((snap) {
      _snapshot = snap;
      if (snap.status == ExecutionStatus.stopped) {
        _bridge.setAndroidOverlayRunning(false);
      }
      notifyListeners();
    });
    _emergencySub = _bridge.onEmergencyStop.listen((_) {
      emergencyStop();
    });
    _permSub = _bridge.onPermissionChanged.listen((_) {
      refreshCapabilities();
    });
  }

  final PlatformBridge _bridge;
  final ProfileRepository? _repositoryOverride;
  late final SequenceEngine _engine;
  ProfileRepository? _repository;

  StreamSubscription<ExecutionSnapshot>? _engineSub;
  StreamSubscription<void>? _emergencySub;
  StreamSubscription<void>? _permSub;

  PlatformCapabilities _capabilities = const PlatformCapabilities(
    platform: TapFlowPlatform.unsupported,
    canClick: false,
    canCaptureScreenCoordinates: false,
    canGlobalEmergencyShortcut: false,
    requiresExplicitPermission: false,
    hasPermission: false,
    isLimitedMode: true,
    statusHeadline: 'Detecting platform...',
    permissionExplanation: '',
  );

  List<ClickProfile> _profiles = [];
  int _selectedProfileIndex = 0;
  ExecutionSnapshot _snapshot = const ExecutionSnapshot();
  bool _initialized = false;
  bool _isCapturingCoordinate = false;
  String? _shortcutError;
  String? _bannerError;

  PlatformCapabilities get capabilities => _capabilities;
  List<ClickProfile> get profiles => List.unmodifiable(_profiles);
  int get selectedProfileIndex => _selectedProfileIndex;
  ClickProfile? get activeProfile =>
      _profiles.isEmpty ? null : _profiles[_selectedProfileIndex];
  ExecutionSnapshot get snapshot => _snapshot;
  bool get initialized => _initialized;
  bool get isCapturingCoordinate => _isCapturingCoordinate;
  String? get shortcutError => _shortcutError;
  String? get bannerError => _bannerError;

  ValidationResult get currentValidation {
    final profile = activeProfile;
    if (profile == null) {
      return const ValidationResult(errors: ['No profile selected.']);
    }
    return ProfileValidator.validateProfile(
      profile,
      capabilities: _capabilities,
      forExecution: false,
    );
  }

  Future<void> initialize() async {
    if (_initialized) return;
    _capabilities = await _bridge.getCapabilities();

    if (_repositoryOverride != null) {
      _repository = _repositoryOverride;
    } else {
      final dir = await _bridge.getAppDataDir();
      _repository = ProfileRepository(storageDirectoryPath: dir);
    }

    _profiles = await _repository!.loadProfiles();
    if (_selectedProfileIndex >= _profiles.length) {
      _selectedProfileIndex = 0;
    }

    if (_capabilities.canGlobalEmergencyShortcut && activeProfile != null) {
      await applyEmergencyShortcut(activeProfile!.emergencyShortcut);
    }

    _initialized = true;
    notifyListeners();
  }

  Future<void> refreshCapabilities() async {
    _capabilities = await _bridge.getCapabilities();
    notifyListeners();
  }

  Future<void> openPermissionSettings() async {
    await _bridge.openPermissionSettings();
  }

  Future<void> selectProfile(int index) async {
    if (index < 0 || index >= _profiles.length) return;
    if (_snapshot.status != ExecutionStatus.stopped) return;
    _selectedProfileIndex = index;
    _bannerError = null;
    if (_capabilities.canGlobalEmergencyShortcut) {
      await applyEmergencyShortcut(_profiles[index].emergencyShortcut);
    }
    notifyListeners();
  }

  Future<void> createProfile(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final profile = ClickProfile(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: trimmed,
      steps: const [],
      runLimit: const RunLimit(mode: RunLimitMode.cycles, value: 10),
      emergencyShortcut: activeProfile?.emergencyShortcut ?? 'Ctrl+Alt+F4',
      updatedAt: DateTime.now(),
    );
    _profiles = [..._profiles, profile];
    _selectedProfileIndex = _profiles.length - 1;
    await _persistProfiles();
    notifyListeners();
  }

  Future<void> renameActiveProfile(String name) async {
    final trimmed = name.trim();
    final current = activeProfile;
    if (trimmed.isEmpty || current == null) return;
    await _updateActiveProfile(current.copyWith(name: trimmed));
  }

  Future<void> deleteActiveProfile() async {
    if (_profiles.length <= 1) return;
    if (_snapshot.status != ExecutionStatus.stopped) return;
    final next = [..._profiles]..removeAt(_selectedProfileIndex);
    _profiles = next;
    _selectedProfileIndex =
        _selectedProfileIndex.clamp(0, _profiles.length - 1);
    await _persistProfiles();
    notifyListeners();
  }

  Future<void> addStep(SequenceStep step) async {
    final current = activeProfile;
    if (current == null) return;
    await _updateActiveProfile(
      current.copyWith(steps: [...current.steps, step]),
    );
  }

  Future<void> updateStep(int index, SequenceStep step) async {
    final current = activeProfile;
    if (current == null || index < 0 || index >= current.steps.length) return;
    final nextSteps = [...current.steps];
    nextSteps[index] = step;
    await _updateActiveProfile(current.copyWith(steps: nextSteps));
  }

  Future<void> removeStep(int index) async {
    final current = activeProfile;
    if (current == null || index < 0 || index >= current.steps.length) return;
    final nextSteps = [...current.steps]..removeAt(index);
    await _updateActiveProfile(current.copyWith(steps: nextSteps));
  }

  Future<void> moveStep(int oldIndex, int newIndex) async {
    final current = activeProfile;
    if (current == null) return;
    if (oldIndex < 0 ||
        oldIndex >= current.steps.length ||
        newIndex < 0 ||
        newIndex >= current.steps.length) {
      return;
    }
    final nextSteps = [...current.steps];
    final item = nextSteps.removeAt(oldIndex);
    nextSteps.insert(newIndex, item);
    await _updateActiveProfile(current.copyWith(steps: nextSteps));
  }

  Future<void> updateRunLimit(RunLimit limit) async {
    final current = activeProfile;
    if (current == null) return;
    await _updateActiveProfile(current.copyWith(runLimit: limit));
  }

  Future<bool> applyEmergencyShortcut(String shortcut) async {
    final current = activeProfile;
    if (!_capabilities.canGlobalEmergencyShortcut) {
      _shortcutError =
          'Global emergency shortcuts are not supported on ${_capabilities.platform.displayName}.';
      notifyListeners();
      return false;
    }
    final res = await _bridge.registerEmergencyShortcut(shortcut);
    if (res.ok) {
      _shortcutError = null;
      if (current != null) {
        await _updateActiveProfile(current.copyWith(emergencyShortcut: shortcut));
      }
      notifyListeners();
      return true;
    } else {
      _shortcutError = res.error ?? 'Could not register shortcut "$shortcut".';
      notifyListeners();
      return false;
    }
  }

  Future<({int x, int y})?> captureCoordinateFromScreen() async {
    if (!_capabilities.canCaptureScreenCoordinates) return null;
    _isCapturingCoordinate = true;
    notifyListeners();
    try {
      return await _bridge.captureNextCoordinate(timeoutSeconds: 10);
    } finally {
      _isCapturingCoordinate = false;
      notifyListeners();
    }
  }

  ValidationResult validateForStart() {
    final profile = activeProfile;
    if (profile == null) {
      return const ValidationResult(errors: ['No profile selected.']);
    }
    return ProfileValidator.validateProfile(
      profile,
      capabilities: _capabilities,
      forExecution: true,
    );
  }

  Future<void> startSequence() async {
    _bannerError = null;
    final profile = activeProfile;
    if (profile == null) return;

    final validation = validateForStart();
    if (!validation.isValid) {
      _bannerError = validation.errors.first;
      notifyListeners();
      return;
    }

    await _bridge.setAndroidOverlayRunning(true);
    unawaited(_engine.start(profile));
    notifyListeners();
  }

  void pauseSequence() {
    _engine.pause();
  }

  void resumeSequence() {
    _engine.resume();
  }

  void stopSequence() {
    _engine.stop();
    _bridge.setAndroidOverlayRunning(false);
  }

  void emergencyStop() {
    _engine.emergencyStop();
    _bridge.setAndroidOverlayRunning(false);
  }

  void clearBannerError() {
    _bannerError = null;
    notifyListeners();
  }

  Future<void> _updateActiveProfile(ClickProfile updated) async {
    _profiles[_selectedProfileIndex] = updated.copyWith(updatedAt: DateTime.now());
    _bannerError = null;
    await _persistProfiles();
    notifyListeners();
  }

  Future<void> _persistProfiles() async {
    await _repository?.saveProfiles(_profiles);
  }

  @override
  void dispose() {
    _engineSub?.cancel();
    _emergencySub?.cancel();
    _permSub?.cancel();
    _engine.dispose();
    _bridge.dispose();
    super.dispose();
  }
}
