#ifndef RUNNER_TAPFLOW_PLUGIN_H_
#define RUNNER_TAPFLOW_PLUGIN_H_

#include <windows.h>

#include <flutter/encodable_value.h>
#include <flutter/event_channel.h>
#include <flutter/event_stream_handler_functions.h>
#include <flutter/flutter_engine.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <atomic>
#include <memory>
#include <string>

class TapFlowPlugin {
 public:
  explicit TapFlowPlugin(HWND hwnd, flutter::FlutterEngine* engine);
  ~TapFlowPlugin();

  bool HandleWindowMessage(HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam);

 private:
  static constexpr int kEmergencyHotkeyId = 0x5446;  // 'TF'

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  flutter::EncodableMap GetCapabilitiesMap();
  bool PerformClick(int x, int y, const std::string& button);
  bool ParseShortcut(const std::string& shortcut, UINT* modifiers, UINT* vk,
                     std::string* error_out);
  void UnregisterShortcut();
  void EmitEvent(const std::string& type);

  HWND hwnd_;
  bool hotkey_registered_ = false;
  std::atomic<bool> capturing_{false};

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> method_channel_;
  std::unique_ptr<flutter::EventChannel<flutter::EncodableValue>> event_channel_;
  std::unique_ptr<flutter::EventSink<flutter::EncodableValue>> event_sink_;
};

#endif  // RUNNER_TAPFLOW_PLUGIN_H_
