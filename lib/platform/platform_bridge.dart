import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import '../core/engine/click_performer.dart';
import '../core/models/platform_capabilities.dart';
import '../core/models/sequence_step.dart';

class ShortcutRegistrationResult {
  const ShortcutRegistrationResult({required this.ok, this.error});

  final bool ok;
  final String? error;
}

class PlatformBridge implements ClickPerformer {
  PlatformBridge() {
    _eventSub = _eventChannel.receiveBroadcastStream().listen((event) {
      if (event is Map) {
        final type = event['type'] as String?;
        if (type == 'emergencyStop') {
          _emergencyStopController.add(null);
        } else if (type == 'permissionChanged') {
          _permissionChangedController.add(null);
        }
      }
    }, onError: (_) {
      // Ignore stream errors on platforms that do not emit background events (e.g. iOS).
    });
  }

  static const MethodChannel _channel = MethodChannel('com.tapflow/native');
  static const EventChannel _eventChannel = EventChannel('com.tapflow/events');

  final _emergencyStopController = StreamController<void>.broadcast();
  final _permissionChangedController = StreamController<void>.broadcast();
  StreamSubscription<dynamic>? _eventSub;

  Stream<void> get onEmergencyStop => _emergencyStopController.stream;
  Stream<void> get onPermissionChanged => _permissionChangedController.stream;

  Future<PlatformCapabilities> getCapabilities() async {
    try {
      final result = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'getCapabilities',
      );
      if (result != null) {
        return PlatformCapabilities.fromMap(result);
      }
    } on MissingPluginException {
      // Fallback for unit tests or unsupported embedders
    } catch (_) {}

    if (Platform.isIOS) {
      return PlatformCapabilities.iosLimited();
    }
    return PlatformCapabilities(
      platform: _detectDartPlatform(),
      canClick: false,
      canCaptureScreenCoordinates: false,
      canGlobalEmergencyShortcut: false,
      requiresExplicitPermission: false,
      hasPermission: false,
      isLimitedMode: true,
      statusHeadline: 'Platform bridge unavailable',
      permissionExplanation:
          'Native input plugin is not initialized in this environment.',
    );
  }

  TapFlowPlatform _detectDartPlatform() {
    if (Platform.isWindows) return TapFlowPlatform.windows;
    if (Platform.isMacOS) return TapFlowPlatform.macos;
    if (Platform.isLinux) return TapFlowPlatform.linux;
    if (Platform.isAndroid) return TapFlowPlatform.android;
    if (Platform.isIOS) return TapFlowPlatform.ios;
    return TapFlowPlatform.unsupported;
  }

  @override
  Future<bool> performClick({
    required int x,
    required int y,
    required MouseButton button,
  }) async {
    try {
      final ok = await _channel.invokeMethod<bool>('performClick', {
        'x': x,
        'y': y,
        'button': button.name,
      });
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<({int x, int y})?> captureNextCoordinate({
    int timeoutSeconds = 10,
  }) async {
    try {
      final res = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'captureNextCoordinate',
        {'timeoutSeconds': timeoutSeconds},
      );
      if (res == null) return null;
      final x = (res['x'] as num?)?.toInt();
      final y = (res['y'] as num?)?.toInt();
      if (x == null || y == null) return null;
      return (x: x, y: y);
    } catch (_) {
      return null;
    }
  }

  Future<ShortcutRegistrationResult> registerEmergencyShortcut(
    String shortcut,
  ) async {
    try {
      final res = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'registerEmergencyShortcut',
        {'shortcut': shortcut},
      );
      final ok = res?['ok'] as bool? ?? false;
      final error = res?['error'] as String?;
      return ShortcutRegistrationResult(ok: ok, error: error);
    } catch (e) {
      return ShortcutRegistrationResult(
        ok: false,
        error: 'Could not register shortcut "$shortcut": $e',
      );
    }
  }

  Future<void> unregisterEmergencyShortcut() async {
    try {
      await _channel.invokeMethod<void>('unregisterEmergencyShortcut');
    } catch (_) {}
  }

  Future<bool> openPermissionSettings() async {
    try {
      final ok = await _channel.invokeMethod<bool>('openPermissionSettings');
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<String> getAppDataDir() async {
    try {
      final dir = await _channel.invokeMethod<String>('getAppDataDir');
      if (dir != null && dir.isNotEmpty) return dir;
    } catch (_) {}

    if (Platform.isWindows) {
      final appData = Platform.environment['APPDATA'] ?? Directory.current.path;
      return '$appData\\TapFlow';
    }
    final home = Platform.environment['HOME'] ?? Directory.current.path;
    return '$home/.tapflow';
  }

  Future<void> setAndroidOverlayRunning(bool running) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('setOverlayRunning', {
        'running': running,
      });
    } catch (_) {}
  }

  void dispose() {
    _eventSub?.cancel();
    _emergencyStopController.close();
    _permissionChangedController.close();
  }
}
