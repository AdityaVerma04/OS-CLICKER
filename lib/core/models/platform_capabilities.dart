enum TapFlowPlatform {
  windows,
  macos,
  linux,
  android,
  ios,
  unsupported;

  String get displayName {
    switch (this) {
      case TapFlowPlatform.windows:
        return 'Windows';
      case TapFlowPlatform.macos:
        return 'macOS';
      case TapFlowPlatform.linux:
        return 'Linux';
      case TapFlowPlatform.android:
        return 'Android';
      case TapFlowPlatform.ios:
        return 'iOS';
      case TapFlowPlatform.unsupported:
        return 'Unsupported';
    }
  }

  bool get isDesktop =>
      this == TapFlowPlatform.windows ||
      this == TapFlowPlatform.macos ||
      this == TapFlowPlatform.linux;

  static TapFlowPlatform fromString(String value) {
    return TapFlowPlatform.values.firstWhere(
      (e) => e.name == value.toLowerCase(),
      orElse: () => TapFlowPlatform.unsupported,
    );
  }
}

class PlatformCapabilities {
  const PlatformCapabilities({
    required this.platform,
    required this.canClick,
    required this.canCaptureScreenCoordinates,
    required this.canGlobalEmergencyShortcut,
    required this.requiresExplicitPermission,
    required this.hasPermission,
    required this.isLimitedMode,
    required this.statusHeadline,
    required this.permissionExplanation,
    this.limitationNotice,
    this.canOpenPermissionSettings = false,
    this.isWayland = false,
  });

  final TapFlowPlatform platform;
  final bool canClick;
  final bool canCaptureScreenCoordinates;
  final bool canGlobalEmergencyShortcut;
  final bool requiresExplicitPermission;
  final bool hasPermission;
  final bool isLimitedMode;
  final String statusHeadline;
  final String permissionExplanation;
  final String? limitationNotice;
  final bool canOpenPermissionSettings;
  final bool isWayland;

  bool get canExecuteSequences =>
      canClick && (!requiresExplicitPermission || hasPermission);

  factory PlatformCapabilities.fromMap(Map<dynamic, dynamic> map) {
    return PlatformCapabilities(
      platform:
          TapFlowPlatform.fromString(map['platform'] as String? ?? 'unsupported'),
      canClick: map['canClick'] as bool? ?? false,
      canCaptureScreenCoordinates:
          map['canCaptureScreenCoordinates'] as bool? ?? false,
      canGlobalEmergencyShortcut:
          map['canGlobalEmergencyShortcut'] as bool? ?? false,
      requiresExplicitPermission:
          map['requiresExplicitPermission'] as bool? ?? false,
      hasPermission: map['hasPermission'] as bool? ?? false,
      isLimitedMode: map['isLimitedMode'] as bool? ?? true,
      statusHeadline:
          map['statusHeadline'] as String? ?? 'Checking platform capabilities...',
      permissionExplanation: map['permissionExplanation'] as String? ?? '',
      limitationNotice: map['limitationNotice'] as String?,
      canOpenPermissionSettings:
          map['canOpenPermissionSettings'] as bool? ?? false,
      isWayland: map['isWayland'] as bool? ?? false,
    );
  }

  static PlatformCapabilities iosLimited() => const PlatformCapabilities(
        platform: TapFlowPlatform.ios,
        canClick: false,
        canCaptureScreenCoordinates: false,
        canGlobalEmergencyShortcut: false,
        requiresExplicitPermission: false,
        hasPermission: false,
        isLimitedMode: true,
        statusHeadline: 'iOS Limited Mode — Sequence Designer Only',
        permissionExplanation:
            'iOS does not allow apps to send taps or clicks inside other apps. '
            'You can create, save, edit, and review click profiles here, '
            'but live cross-app clicking is unavailable on iOS.',
        limitationNotice:
            'Live clicking, screen coordinate capture, and global emergency shortcuts '
            'are disabled on iOS due to platform security restrictions.',
        canOpenPermissionSettings: false,
      );
}
