#include "tapflow_plugin.h"

#include <shlobj.h>

#include <algorithm>
#include <cctype>
#include <sstream>
#include <thread>
#include <vector>

namespace {

std::string ToLower(std::string s) {
  std::transform(s.begin(), s.end(), s.begin(),
                 [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
  return s;
}

std::string Trim(const std::string& s) {
  size_t start = 0;
  while (start < s.size() && std::isspace(static_cast<unsigned char>(s[start]))) {
    ++start;
  }
  size_t end = s.size();
  while (end > start && std::isspace(static_cast<unsigned char>(s[end - 1]))) {
    --end;
  }
  return s.substr(start, end - start);
}

}  // namespace

TapFlowPlugin::TapFlowPlugin(HWND hwnd, flutter::FlutterEngine* engine)
    : hwnd_(hwnd) {
  method_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          engine->messenger(), "com.tapflow/native",
          &flutter::StandardMethodCodec::GetInstance());

  method_channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        HandleMethodCall(call, std::move(result));
      });

  event_channel_ =
      std::make_unique<flutter::EventChannel<flutter::EncodableValue>>(
          engine->messenger(), "com.tapflow/events",
          &flutter::StandardMethodCodec::GetInstance());

  auto handler = std::make_unique<
      flutter::StreamHandlerFunctions<flutter::EncodableValue>>(
      [this](const flutter::EncodableValue* arguments,
             std::unique_ptr<flutter::EventSink<flutter::EncodableValue>>&& events)
          -> std::unique_ptr<flutter::StreamHandlerError<flutter::EncodableValue>> {
        event_sink_ = std::move(events);
        return nullptr;
      },
      [this](const flutter::EncodableValue* arguments)
          -> std::unique_ptr<flutter::StreamHandlerError<flutter::EncodableValue>> {
        event_sink_.reset();
        return nullptr;
      });

  event_channel_->SetStreamHandler(std::move(handler));
}

TapFlowPlugin::~TapFlowPlugin() {
  capturing_ = false;
  UnregisterShortcut();
}

bool TapFlowPlugin::HandleWindowMessage(HWND hwnd, UINT message, WPARAM wparam,
                                        LPARAM lparam) {
  if (message == WM_HOTKEY && static_cast<int>(wparam) == kEmergencyHotkeyId) {
    EmitEvent("emergencyStop");
    return true;
  }
  return false;
}

void TapFlowPlugin::EmitEvent(const std::string& type) {
  if (!event_sink_) return;
  flutter::EncodableMap payload;
  payload[flutter::EncodableValue("type")] = flutter::EncodableValue(type);
  event_sink_->Success(flutter::EncodableValue(payload));
}

flutter::EncodableMap TapFlowPlugin::GetCapabilitiesMap() {
  flutter::EncodableMap map;
  map[flutter::EncodableValue("platform")] = flutter::EncodableValue("windows");
  map[flutter::EncodableValue("canClick")] = flutter::EncodableValue(true);
  map[flutter::EncodableValue("canCaptureScreenCoordinates")] =
      flutter::EncodableValue(true);
  map[flutter::EncodableValue("canGlobalEmergencyShortcut")] =
      flutter::EncodableValue(true);
  map[flutter::EncodableValue("requiresExplicitPermission")] =
      flutter::EncodableValue(false);
  map[flutter::EncodableValue("hasPermission")] = flutter::EncodableValue(true);
  map[flutter::EncodableValue("isLimitedMode")] = flutter::EncodableValue(false);
  map[flutter::EncodableValue("statusHeadline")] =
      flutter::EncodableValue("Windows • Full Input Control Ready");
  map[flutter::EncodableValue("permissionExplanation")] = flutter::EncodableValue(
      "Uses Windows SendInput for screen-coordinate clicks and RegisterHotKey for the global emergency stop.");
  map[flutter::EncodableValue("canOpenPermissionSettings")] =
      flutter::EncodableValue(false);
  map[flutter::EncodableValue("isWayland")] = flutter::EncodableValue(false);
  return map;
}

bool TapFlowPlugin::PerformClick(int x, int y, const std::string& button) {
  const int v_left = GetSystemMetrics(SM_XVIRTUALSCREEN);
  const int v_top = GetSystemMetrics(SM_YVIRTUALSCREEN);
  const int v_width = GetSystemMetrics(SM_CXVIRTUALSCREEN);
  const int v_height = GetSystemMetrics(SM_CYVIRTUALSCREEN);

  if (v_width <= 0 || v_height <= 0) {
    return false;
  }

  const double norm_x =
      ((static_cast<double>(x - v_left) * 65535.0) / static_cast<double>(v_width - 1));
  const double norm_y =
      ((static_cast<double>(y - v_top) * 65535.0) / static_cast<double>(v_height - 1));

  DWORD down_flag = MOUSEEVENTF_LEFTDOWN;
  DWORD up_flag = MOUSEEVENTF_LEFTUP;
  if (button == "right") {
    down_flag = MOUSEEVENTF_RIGHTDOWN;
    up_flag = MOUSEEVENTF_RIGHTUP;
  } else if (button == "middle") {
    down_flag = MOUSEEVENTF_MIDDLEDOWN;
    up_flag = MOUSEEVENTF_MIDDLEUP;
  }

  INPUT inputs[3] = {};
  inputs[0].type = INPUT_MOUSE;
  inputs[0].mi.dx = static_cast<LONG>(norm_x);
  inputs[0].mi.dy = static_cast<LONG>(norm_y);
  inputs[0].mi.dwFlags = MOUSEEVENTF_MOVE | MOUSEEVENTF_ABSOLUTE | MOUSEEVENTF_VIRTUALDESK;

  inputs[1].type = INPUT_MOUSE;
  inputs[1].mi.dwFlags = down_flag;

  inputs[2].type = INPUT_MOUSE;
  inputs[2].mi.dwFlags = up_flag;

  const UINT sent = SendInput(3, inputs, sizeof(INPUT));
  return sent == 3;
}

bool TapFlowPlugin::ParseShortcut(const std::string& shortcut, UINT* modifiers,
                                  UINT* vk, std::string* error_out) {
  *modifiers = 0;
  *vk = 0;

  std::stringstream ss(shortcut);
  std::string token;
  std::vector<std::string> parts;
  while (std::getline(ss, token, '+')) {
    const std::string t = ToLower(Trim(token));
    if (!t.empty()) {
      parts.push_back(t);
    }
  }

  if (parts.empty()) {
    *error_out = "Shortcut cannot be empty.";
    return false;
  }

  for (size_t i = 0; i < parts.size(); ++i) {
    const auto& p = parts[i];
    if (p == "ctrl" || p == "control") {
      *modifiers |= MOD_CONTROL;
    } else if (p == "alt") {
      *modifiers |= MOD_ALT;
    } else if (p == "shift") {
      *modifiers |= MOD_SHIFT;
    } else if (p == "win" || p == "super" || p == "meta") {
      *modifiers |= MOD_WIN;
    } else if (i == parts.size() - 1) {
      if (p.size() == 1 && p[0] >= 'a' && p[0] <= 'z') {
        *vk = static_cast<UINT>(std::toupper(static_cast<unsigned char>(p[0])));
      } else if (p.size() == 1 && p[0] >= '0' && p[0] <= '9') {
        *vk = static_cast<UINT>(p[0]);
      } else if (p.size() >= 2 && p[0] == 'f') {
        try {
          int f_num = std::stoi(p.substr(1));
          if (f_num >= 1 && f_num <= 12) {
            *vk = static_cast<UINT>(VK_F1 + (f_num - 1));
          }
        } catch (...) {
        }
      } else if (p == "esc" || p == "escape") {
        *vk = VK_ESCAPE;
      } else if (p == "space") {
        *vk = VK_SPACE;
      }
    }
  }

  if (*vk == 0) {
    *error_out =
        "Unsupported key in shortcut \"" + shortcut +
        "\". Use combinations like Ctrl+Alt+F4, Ctrl+Shift+X, or Alt+F9.";
    return false;
  }
  if (*modifiers == 0) {
    *error_out =
        "Include at least one modifier (Ctrl, Alt, or Shift) for a global emergency shortcut.";
    return false;
  }
  return true;
}

void TapFlowPlugin::UnregisterShortcut() {
  if (hotkey_registered_ && hwnd_ != nullptr) {
    UnregisterHotKey(hwnd_, kEmergencyHotkeyId);
    hotkey_registered_ = false;
  }
}

void TapFlowPlugin::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();

  if (method == "getCapabilities") {
    result->Success(flutter::EncodableValue(GetCapabilitiesMap()));
    return;
  }

  if (method == "performClick") {
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    if (!args) {
      result->Success(flutter::EncodableValue(false));
      return;
    }
    int x = 0;
    int y = 0;
    std::string button = "left";
    auto it_x = args->find(flutter::EncodableValue("x"));
    auto it_y = args->find(flutter::EncodableValue("y"));
    auto it_btn = args->find(flutter::EncodableValue("button"));
    if (it_x != args->end() && std::holds_alternative<int32_t>(it_x->second)) {
      x = std::get<int32_t>(it_x->second);
    }
    if (it_y != args->end() && std::holds_alternative<int32_t>(it_y->second)) {
      y = std::get<int32_t>(it_y->second);
    }
    if (it_btn != args->end() && std::holds_alternative<std::string>(it_btn->second)) {
      button = std::get<std::string>(it_btn->second);
    }
    result->Success(flutter::EncodableValue(PerformClick(x, y, button)));
    return;
  }

  if (method == "captureNextCoordinate") {
    if (capturing_.exchange(true)) {
      result->Success(flutter::EncodableValue());
      return;
    }
    int timeout_sec = 10;
    if (const auto* args = std::get_if<flutter::EncodableMap>(call.arguments())) {
      auto it = args->find(flutter::EncodableValue("timeoutSeconds"));
      if (it != args->end() && std::holds_alternative<int32_t>(it->second)) {
        timeout_sec = std::max(2, std::min(30, std::get<int32_t>(it->second)));
      }
    }

    auto shared_result =
        std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>>(
            result.release());

    std::thread([this, timeout_sec, shared_result]() {
      // Wait briefly so the click on the "Capture" button itself finishes.
      Sleep(350);
      const DWORD deadline = GetTickCount() + static_cast<DWORD>(timeout_sec * 1000);
      bool captured = false;
      POINT pt = {0, 0};

      while (capturing_ && GetTickCount() < deadline) {
        if ((GetAsyncKeyState(VK_LBUTTON) & 0x8000) != 0) {
          if (GetCursorPos(&pt)) {
            captured = true;
          }
          break;
        }
        if ((GetAsyncKeyState(VK_ESCAPE) & 0x8000) != 0) {
          break;
        }
        Sleep(20);
      }

      capturing_ = false;
      if (captured) {
        flutter::EncodableMap map;
        map[flutter::EncodableValue("x")] = flutter::EncodableValue(static_cast<int32_t>(pt.x));
        map[flutter::EncodableValue("y")] = flutter::EncodableValue(static_cast<int32_t>(pt.y));
        shared_result->Success(flutter::EncodableValue(map));
      } else {
        shared_result->Success(flutter::EncodableValue());
      }
    }).detach();
    return;
  }

  if (method == "registerEmergencyShortcut") {
    std::string shortcut = "Ctrl+Alt+F4";
    if (const auto* args = std::get_if<flutter::EncodableMap>(call.arguments())) {
      auto it = args->find(flutter::EncodableValue("shortcut"));
      if (it != args->end() && std::holds_alternative<std::string>(it->second)) {
        shortcut = std::get<std::string>(it->second);
      }
    }

    UINT modifiers = 0;
    UINT vk = 0;
    std::string error;
    flutter::EncodableMap resp;

    if (!ParseShortcut(shortcut, &modifiers, &vk, &error)) {
      resp[flutter::EncodableValue("ok")] = flutter::EncodableValue(false);
      resp[flutter::EncodableValue("error")] = flutter::EncodableValue(error);
      result->Success(flutter::EncodableValue(resp));
      return;
    }

    UnregisterShortcut();
    if (RegisterHotKey(hwnd_, kEmergencyHotkeyId, modifiers | MOD_NOREPEAT, vk)) {
      hotkey_registered_ = true;
      resp[flutter::EncodableValue("ok")] = flutter::EncodableValue(true);
    } else {
      resp[flutter::EncodableValue("ok")] = flutter::EncodableValue(false);
      resp[flutter::EncodableValue("error")] = flutter::EncodableValue(
          "Windows could not reserve \"" + shortcut +
          "\" because another app or the OS is already using it. Please choose a different shortcut.");
    }
    result->Success(flutter::EncodableValue(resp));
    return;
  }

  if (method == "unregisterEmergencyShortcut") {
    UnregisterShortcut();
    result->Success();
    return;
  }

  if (method == "getAppDataDir") {
    PWSTR path = nullptr;
    std::string dir;
    if (SUCCEEDED(SHGetKnownFolderPath(FOLDERID_RoamingAppData, 0, nullptr, &path))) {
      int len = WideCharToMultiByte(CP_UTF8, 0, path, -1, nullptr, 0, nullptr, nullptr);
      if (len > 1) {
        dir.resize(len - 1);
        WideCharToMultiByte(CP_UTF8, 0, path, -1, &dir[0], len, nullptr, nullptr);
        dir += "\\TapFlow";
      }
      CoTaskMemFree(path);
    }
    result->Success(flutter::EncodableValue(dir));
    return;
  }

  if (method == "openPermissionSettings") {
    result->Success(flutter::EncodableValue(false));
    return;
  }

  result->NotImplemented();
}
