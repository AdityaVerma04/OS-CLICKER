# TapFlow

**TapFlow** is a cross-platform auto-clicker for general repetitive tasks, built with Flutter and native OS input backends. It separates shared sequence logic from platform-specific input and shortcut code, surfaces clear platform capabilities, and keeps emergency-stop controls visible at all times.

---

## Features

- **Named Profiles:** Create, rename, switch, and delete saved automation profiles (stored locally as JSON).
- **Ordered Action Sequences:** Build multi-step sequences with:
  - **Click** at screen coordinates `(x, y)` (Left, Right, or Middle button on desktop; tap on Android)
  - **Wait** for a configured duration (ms)
  - **Repeat Step** to repeat a previous step `N` times
  - **Pause** to pause execution until manually resumed
- **Coordinate Entry & Capture:** Capture coordinates directly from the screen on supported desktop platforms, or enter `X` and `Y` manually.
- **Timing & Run Limits:** Configure per-step `Delay Before`, `Delay After`, `Repeat Count`, and an overall run limit (`Max Cycles`, `Max Clicks`, `Max Duration`, or `Unlimited` with a mandatory confirmation prompt).
- **Live Telemetry & Controls:** Real-time Running / Paused / Stopped status, current step, coordinates, elapsed time, completed click count, and completed cycles.
- **Global Emergency Stop:** Uses **`Ctrl+Alt+F4`** by default on desktop and lets you change the shortcut if another app reserves it.
- **Validation & Safety:** Validates coordinates, delays (minimum 10 ms safeguard), repeat targets, and OS permissions with plain-language error messages. Designed strictly for general repetitive tasks.

---

## Platform Behavior & Limitations

| Platform | Screen Clicking | Coordinate Capture | Global Emergency Shortcut | Notes |
| --- | --- | --- | --- | --- |
| **Windows** | Yes (`SendInput`) | Yes (`GetCursorPos` + click) | Yes (`RegisterHotKey`, default `Ctrl+Alt+F4`) | Full support across monitors. |
| **macOS** | Yes (`CGEvent`) | Yes (`NSEvent` global monitor) | Yes (Carbon `RegisterEventHotKey`) | Requires **Accessibility** permission in System Settings. |
| **Linux (X11)** | Yes (`XTest`) | Yes (`XGrabPointer`) | Yes (`XGrabKey`) | Requires X11 (`libx11-dev`, `libxtst-dev`). |
| **Linux (Wayland / GNOME)** | Yes (via `ydotool`) | No (Manual X/Y entry) | No (In-app Stop / GNOME shortcut) | Requires `ydotool` + `/dev/uinput` access (see below). Or log into an **Ubuntu on Xorg** session for full capture & hotkeys. |
| **Android** | Yes (`AccessibilityService`) | No (Manual X/Y entry) | No (In-app + Notification Stop) | Requires explicitly enabling **TapFlow** in Android Accessibility Settings. Includes an ongoing notification with a one-tap **Stop Sequence** button. |
| **iOS** | **No** | **No** | **No** | **Limited Mode (Sequence Designer Only):** iOS does not permit apps to click inside other apps. Disabled controls stay inactive and are clearly explained. |

---

## Project Architecture

- `lib/core/` — Platform-independent sequence logic:
  - `models/` (`SequenceStep`, `ClickProfile`, `RunLimit`, `PlatformCapabilities`, `ExecutionSnapshot`)
  - `validation/` (`ProfileValidator`)
  - `engine/` (`SequenceEngine`, `ClickPerformer` interface)
  - `storage/` (`ProfileRepository`)
- `lib/platform/` — `PlatformBridge` (`MethodChannel('com.tapflow/native')` & `EventChannel('com.tapflow/events')`)
- `lib/state/` — `TapFlowController`
- `lib/ui/` — Material 3 interface (`TapFlowHomePage`, `StepEditorDialog`, `ShortcutDialog`)
- Native backends:
  - Windows: `windows/runner/tapflow_plugin.cpp`
  - macOS: `macos/Runner/TapFlowPlugin.swift`
  - Linux: `linux/runner/tapflow_plugin.cc`
  - Android: `android/app/src/main/kotlin/com/tapflow/tapflow/TapFlowAccessibilityService.kt` & `MainActivity.kt`
  - iOS: `ios/Runner/AppDelegate.swift`

---

## Terminal Install & Run

### Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (`3.38+`)
- Platform toolchains:
  - **Windows:** Visual Studio 2022 with *Desktop development with C++*
  - **macOS:** Xcode + CocoaPods
  - **Linux:** `clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libx11-dev libxtst-dev`
  - **Android:** Android SDK + Java 17
  - **iOS:** Xcode on macOS

### Install dependencies & run tests

```bash
flutter pub get
flutter analyze
flutter test
```

### Run on your current platform

```bash
# Windows
flutter run -d windows

# macOS
flutter run -d macos

# Linux
flutter run -d linux

# Android (with device/emulator connected)
flutter run -d android

# iOS (Limited Mode, macOS host required)
flutter run -d ios
```

---

## Permissions Setup

### Linux (Ubuntu + GNOME Wayland)
1. Install `ydotool`:
   ```bash
   sudo apt update && sudo apt install -y ydotool
   ```
2. Grant your user access to `/dev/uinput` (so `ydotool` can send clicks without `sudo`):
   ```bash
   echo 'KERNEL=="uinput", GROUP="input", MODE="0660"' | sudo tee /etc/udev/rules.d/80-uinput.rules
   sudo usermod -aG input "$USER"
   sudo udevadm control --reload-rules && sudo udevadm trigger
   ```
   Log out and back in for the `input` group membership to take effect.
3. On Ubuntu 24.04+, start the `ydotoold` user service if required:
   ```bash
   systemctl --user enable --now ydotool
   ```
4. Launch TapFlow—it will automatically detect `ydotool` and show **Linux (Wayland / GNOME) • ydotool Ready**.
   - *(Tip: For a global emergency stop on GNOME Wayland, open **Settings → Keyboard → View and Customize Shortcuts → Custom Shortcuts** and bind a key like `Ctrl+Alt+F4` to `pkill -f tapflow`, or use the in-app **Emergency Stop** button. Alternatively, choose **Ubuntu on Xorg** at the login screen for native coordinate capture and global shortcuts without `ydotool`.)*

### macOS
1. Launch TapFlow. If Accessibility is not yet granted, click **Open Settings** in the top banner (or open **System Settings → Privacy & Security → Accessibility**).
2. Enable **TapFlow** in the list.
3. Click **Refresh Status** in TapFlow.

### Android
1. Launch TapFlow and tap **Open Settings** in the top banner (or open **Settings → Accessibility → TapFlow**).
2. Turn on the **TapFlow** Accessibility Service. TapFlow only uses `dispatchGesture` to tap at your configured coordinates and does not read screen text or personal data.
3. Return to TapFlow — the status banner will update to **Android • Accessibility Service Enabled**.
4. While a sequence is running, you can stop it from inside TapFlow or by tapping **Stop Sequence** on the persistent TapFlow notification.

---

## Packaging & GitHub Releases

### Local release builds

```bash
# Windows
flutter build windows --release

# macOS
flutter build macos --release

# Linux
flutter build linux --release

# Android APK
flutter build apk --release

# iOS (Limited Mode, requires Apple signing in Xcode)
flutter build ios --release
```

### Automated GitHub Release workflow

The repository includes [`.github/workflows/release.yml`](.github/workflows/release.yml), which:
1. Runs `flutter analyze` and `flutter test`.
2. Builds release artifacts for **Windows** (`TapFlow-windows-x64.zip`), **macOS** (`TapFlow-macos-universal.zip`), **Linux** (`TapFlow-linux-x64.tar.gz`), and **Android** (`TapFlow-android.apk`).
3. Publishes all packaged artifacts to a GitHub Release when you push a version tag:

```bash
git tag v1.0.0
git push origin v1.0.0
```

---

## Troubleshooting

- **Emergency shortcut fails to register on Windows/macOS/Linux:** Another application or the OS already reserves that key combination. Click the **Stop Key** chip in the top bar to pick a different combination (e.g., `Ctrl+Shift+X` or `Alt+F9`).
- **Linux shows Limited Mode:** You are running a Wayland session. Log out and select an **X11 / Xorg** session at the login screen to enable live clicking and global shortcuts.
- **Clicks do not register on macOS:** Verify TapFlow is enabled in **System Settings → Privacy & Security → Accessibility**, then click **Refresh Status**. If you rebuilt the app, toggle the permission off and back on so macOS recognizes the new binary signature.
- **Android stops clicking when switching apps:** Ensure battery optimization is not killing TapFlow in the background and that the Accessibility Service remains enabled.
