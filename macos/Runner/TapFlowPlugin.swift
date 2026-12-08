import ApplicationServices
import Carbon
import Cocoa
import FlutterMacOS

final class TapFlowPlugin: NSObject, FlutterStreamHandler {
  private let methodChannel: FlutterMethodChannel
  private let eventChannel: FlutterEventChannel
  private var eventSink: FlutterEventSink?
  private var hotKeyRef: EventHotKeyRef?
  private var eventHandlerRef: EventHandlerRef?
  private var captureMonitor: Any?

  init(messenger: FlutterBinaryMessenger) {
    self.methodChannel = FlutterMethodChannel(
      name: "com.tapflow/native",
      binaryMessenger: messenger
    )
    self.eventChannel = FlutterEventChannel(
      name: "com.tapflow/events",
      binaryMessenger: messenger
    )
    super.init()
    methodChannel.setMethodCallHandler(handle)
    eventChannel.setStreamHandler(self)
  }

  deinit {
    unregisterHotKey()
    if let monitor = captureMonitor {
      NSEvent.removeMonitor(monitor)
    }
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    self.eventSink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    self.eventSink = nil
    return nil
  }

  private func emitEvent(_ type: String) {
    DispatchQueue.main.async { [weak self] in
      self?.eventSink?(["type": type])
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getCapabilities":
      let trusted = AXIsProcessTrusted()
      result([
        "platform": "macos",
        "canClick": true,
        "canCaptureScreenCoordinates": trusted,
        "canGlobalEmergencyShortcut": true,
        "requiresExplicitPermission": true,
        "hasPermission": trusted,
        "isLimitedMode": !trusted,
        "statusHeadline": trusted
          ? "macOS • Accessibility Granted"
          : "macOS • Accessibility Permission Required",
        "permissionExplanation": trusted
          ? "Accessibility access is enabled. TapFlow can click screen coordinates and listen for the emergency shortcut."
          : "macOS requires Accessibility permission in System Settings > Privacy & Security > Accessibility before TapFlow can send clicks or capture global coordinates.",
        "canOpenPermissionSettings": true,
        "isWayland": false,
      ])

    case "performClick":
      guard AXIsProcessTrusted(),
            let args = call.arguments as? [String: Any],
            let x = args["x"] as? Int,
            let y = args["y"] as? Int else {
        result(false)
        return
      }
      let buttonName = (args["button"] as? String) ?? "left"
      result(performClick(x: x, y: y, button: buttonName))

    case "captureNextCoordinate":
      guard AXIsProcessTrusted() else {
        result(nil)
        return
      }
      let args = call.arguments as? [String: Any]
      let timeoutSec = max(2, min(30, (args?["timeoutSeconds"] as? Int) ?? 10))
      captureNextClick(timeoutSeconds: timeoutSec, result: result)

    case "registerEmergencyShortcut":
      let args = call.arguments as? [String: Any]
      let shortcut = (args?["shortcut"] as? String) ?? "Ctrl+Alt+F4"
      result(registerEmergencyShortcut(shortcut))

    case "unregisterEmergencyShortcut":
      unregisterHotKey()
      result(nil)

    case "openPermissionSettings":
      if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
        NSWorkspace.shared.open(url)
        result(true)
      } else {
        result(false)
      }

    case "getAppDataDir":
      let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
      let dir = base?.appendingPathComponent("TapFlow", isDirectory: true).path ?? ""
      result(dir)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func performClick(x: Int, y: Int, button: String) -> Bool {
    let point = CGPoint(x: x, y: y)
    let downType: CGEventType
    let upType: CGEventType
    let mouseBtn: CGMouseButton

    switch button {
    case "right":
      downType = .rightMouseDown
      upType = .rightMouseUp
      mouseBtn = .right
    case "middle":
      downType = .otherMouseDown
      upType = .otherMouseUp
      mouseBtn = .center
    default:
      downType = .leftMouseDown
      upType = .leftMouseUp
      mouseBtn = .left
    }

    guard let move = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: mouseBtn),
          let down = CGEvent(mouseEventSource: nil, mouseType: downType, mouseCursorPosition: point, mouseButton: mouseBtn),
          let up = CGEvent(mouseEventSource: nil, mouseType: upType, mouseCursorPosition: point, mouseButton: mouseBtn) else {
      return false
    }

    move.post(tap: .cghidEventTap)
    down.post(tap: .cghidEventTap)
    up.post(tap: .cghidEventTap)
    return true
  }

  private func captureNextClick(timeoutSeconds: Int, result: @escaping FlutterResult) {
    if let existing = captureMonitor {
      NSEvent.removeMonitor(existing)
      captureMonitor = nil
    }

    var completed = false
    DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(350)) { [weak self] in
      guard let self = self else { return }
      self.captureMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
        guard !completed else { return }
        completed = true
        if let monitor = self?.captureMonitor {
          NSEvent.removeMonitor(monitor)
          self?.captureMonitor = nil
        }
        let loc = CGEvent(source: nil)?.location ?? .zero
        result(["x": Int(loc.x), "y": Int(loc.y)])
      }

      DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(timeoutSeconds)) { [weak self] in
        guard !completed else { return }
        completed = true
        if let monitor = self?.captureMonitor {
          NSEvent.removeMonitor(monitor)
          self?.captureMonitor = nil
        }
        result(nil)
      }
    }
  }

  private func unregisterHotKey() {
    if let hk = hotKeyRef {
      UnregisterEventHotKey(hk)
      hotKeyRef = nil
    }
    if let eh = eventHandlerRef {
      RemoveEventHandler(eh)
      eventHandlerRef = nil
    }
  }

  private func registerEmergencyShortcut(_ shortcut: String) -> [String: Any] {
    guard let parsed = parseShortcut(shortcut) else {
      return [
        "ok": false,
        "error": "Unsupported shortcut \"\(shortcut)\". Try Ctrl+Alt+F4, Ctrl+Shift+X, or Alt+F9.",
      ]
    }

    unregisterHotKey()

    var eventType = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard),
      eventKind: UInt32(kEventHotKeyPressed)
    )
    let selfPtr = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())

    let statusHandler = InstallEventHandler(
      GetApplicationEventTarget(),
      { _, _, userData -> OSStatus in
        guard let userData = userData else { return noErr }
        let plugin = Unmanaged<TapFlowPlugin>.fromOpaque(userData).takeUnretainedValue()
        plugin.emitEvent("emergencyStop")
        return noErr
      },
      1,
      &eventType,
      selfPtr,
      &eventHandlerRef
    )

    if statusHandler != noErr {
      return ["ok": false, "error": "macOS failed to install hotkey handler (status \(statusHandler))."]
    }

    let hotKeyID = EventHotKeyID(signature: OSType(0x54464C57), id: 1)
    let status = RegisterEventHotKey(
      parsed.keyCode,
      parsed.modifiers,
      hotKeyID,
      GetApplicationEventTarget(),
      0,
      &hotKeyRef
    )

    if status != noErr {
      unregisterHotKey()
      return [
        "ok": false,
        "error": "macOS could not register \"\(shortcut)\". It may conflict with a system shortcut.",
      ]
    }
    return ["ok": true]
  }

  private func parseShortcut(_ shortcut: String) -> (modifiers: UInt32, keyCode: UInt32)? {
    let parts = shortcut
      .split(separator: "+")
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
      .filter { !$0.isEmpty }
    guard parts.count >= 2 else { return nil }

    var modifiers: UInt32 = 0
    var keyCode: UInt32?

    for (idx, part) in parts.enumerated() {
      if part == "ctrl" || part == "control" {
        modifiers |= UInt32(controlKey)
      } else if part == "alt" || part == "option" {
        modifiers |= UInt32(optionKey)
      } else if part == "shift" {
        modifiers |= UInt32(shiftKey)
      } else if part == "cmd" || part == "command" || part == "meta" {
        modifiers |= UInt32(cmdKey)
      } else if idx == parts.count - 1 {
        keyCode = macKeyCode(part)
      }
    }

    guard modifiers != 0, let code = keyCode else { return nil }
    return (modifiers, code)
  }

  private func macKeyCode(_ key: String) -> UInt32? {
    switch key {
    case "f1": return UInt32(kVK_F1)
    case "f2": return UInt32(kVK_F2)
    case "f3": return UInt32(kVK_F3)
    case "f4": return UInt32(kVK_F4)
    case "f5": return UInt32(kVK_F5)
    case "f6": return UInt32(kVK_F6)
    case "f7": return UInt32(kVK_F7)
    case "f8": return UInt32(kVK_F8)
    case "f9": return UInt32(kVK_F9)
    case "f10": return UInt32(kVK_F10)
    case "f11": return UInt32(kVK_F11)
    case "f12": return UInt32(kVK_F12)
    case "escape", "esc": return UInt32(kVK_Escape)
    case "space": return UInt32(kVK_Space)
    case "a": return UInt32(kVK_ANSI_A)
    case "s": return UInt32(kVK_ANSI_S)
    case "d": return UInt32(kVK_ANSI_D)
    case "f": return UInt32(kVK_ANSI_F)
    case "x": return UInt32(kVK_ANSI_X)
    case "z": return UInt32(kVK_ANSI_Z)
    case "q": return UInt32(kVK_ANSI_Q)
    default: return nil
    }
  }
}
