#include "tapflow_plugin.h"

#include <algorithm>
#include <atomic>
#include <cctype>
#include <cstdlib>
#include <cstring>
#include <sstream>
#include <string>
#include <thread>
#include <unistd.h>
#include <vector>

#ifdef HAVE_X11_XTEST
#include <X11/Xlib.h>
#include <X11/extensions/XTest.h>
#include <X11/keysym.h>
#endif

namespace {

FlMethodChannel* g_method_channel = nullptr;
FlEventChannel* g_event_channel = nullptr;
std::atomic<bool> g_event_listening{false};
std::atomic<bool> g_hotkey_thread_running{false};
std::atomic<bool> g_capturing{false};

bool IsWaylandSession() {
  const char* wayland = std::getenv("WAYLAND_DISPLAY");
  const char* session_type = std::getenv("XDG_SESSION_TYPE");
  if (wayland != nullptr && std::strlen(wayland) > 0) return true;
  if (session_type != nullptr && std::strcmp(session_type, "wayland") == 0) {
    return true;
  }
  return false;
}

bool HasYdotoolReady() {
  gchar* bin = g_find_program_in_path("ydotool");
  if (bin == nullptr) return false;
  g_free(bin);

  if (access("/dev/uinput", W_OK) == 0) return true;
  const char* runtime_dir = std::getenv("XDG_RUNTIME_DIR");
  if (runtime_dir != nullptr) {
    std::string sock = std::string(runtime_dir) + "/.ydotool_socket";
    if (access(sock.c_str(), W_OK) == 0) return true;
  }
  if (access("/tmp/.ydotool_socket", W_OK) == 0) return true;
  return false;
}

bool PerformWaylandYdotoolClick(int x, int y, const std::string& button) {
  std::string x_str = std::to_string(std::max(0, x));
  std::string y_str = std::to_string(std::max(0, y));
  const char* move_argv[] = {
      "ydotool", "mousemove", "--absolute", "-x", x_str.c_str(), "-y", y_str.c_str(), nullptr
  };
  gint move_status = 0;
  if (!g_spawn_sync(nullptr, const_cast<gchar**>(move_argv), nullptr,
                    G_SPAWN_SEARCH_PATH, nullptr, nullptr, nullptr, nullptr,
                    &move_status, nullptr) ||
      move_status != 0) {
    return false;
  }

  const char* btn_code = "0xC0";  // Left click (down+up)
  if (button == "right") btn_code = "0xC1";
  else if (button == "middle") btn_code = "0xC2";

  const char* click_argv[] = {"ydotool", "click", btn_code, nullptr};
  gint click_status = 0;
  return g_spawn_sync(nullptr, const_cast<gchar**>(click_argv), nullptr,
                      G_SPAWN_SEARCH_PATH, nullptr, nullptr, nullptr, nullptr,
                      &click_status, nullptr) &&
         click_status == 0;
}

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

gboolean EmitEmergencyStopOnMainThread(gpointer user_data) {
  if (g_event_listening && g_event_channel != nullptr) {
    g_autoptr(FlValue) map = fl_value_new_map();
    fl_value_set_string_take(map, "type", fl_value_new_string("emergencyStop"));
    fl_event_channel_send(g_event_channel, map, nullptr, nullptr);
  }
  return G_SOURCE_REMOVE;
}

#ifdef HAVE_X11_XTEST
bool ParseX11Shortcut(const std::string& shortcut, unsigned int* mods,
                      KeySym* keysym, std::string* error_out) {
  *mods = 0;
  *keysym = NoSymbol;

  std::stringstream ss(shortcut);
  std::string token;
  std::vector<std::string> parts;
  while (std::getline(ss, token, '+')) {
    std::string t = ToLower(Trim(token));
    if (!t.empty()) parts.push_back(t);
  }

  if (parts.size() < 2) {
    *error_out = "Include at least one modifier and a key (for example Ctrl+Alt+F4).";
    return false;
  }

  for (size_t i = 0; i < parts.size(); ++i) {
    const auto& p = parts[i];
    if (p == "ctrl" || p == "control") {
      *mods |= ControlMask;
    } else if (p == "alt") {
      *mods |= Mod1Mask;
    } else if (p == "shift") {
      *mods |= ShiftMask;
    } else if (p == "super" || p == "win" || p == "meta") {
      *mods |= Mod4Mask;
    } else if (i == parts.size() - 1) {
      if (p.size() == 1 && p[0] >= 'a' && p[0] <= 'z') {
        std::string upper(1, static_cast<char>(std::toupper(p[0])));
        *keysym = XStringToKeysym(upper.c_str());
      } else if (p.size() >= 2 && p[0] == 'f') {
        std::string fkey = "F" + p.substr(1);
        *keysym = XStringToKeysym(fkey.c_str());
      } else if (p == "esc" || p == "escape") {
        *keysym = XK_Escape;
      } else if (p == "space") {
        *keysym = XK_space;
      }
    }
  }

  if (*keysym == NoSymbol || *mods == 0) {
    *error_out = "Unsupported shortcut \"" + shortcut + "\". Try Ctrl+Alt+F4 or Ctrl+Shift+X.";
    return false;
  }
  return true;
}
#endif

FlValue* BuildCapabilities() {
  const bool wayland = IsWaylandSession();
  const bool ydotool_ready = wayland && HasYdotoolReady();
#ifdef HAVE_X11_XTEST
  const bool xtest_ready = !wayland;
#else
  const bool xtest_ready = false;
#endif
  const bool can_click = xtest_ready || ydotool_ready;

  FlValue* map = fl_value_new_map();
  fl_value_set_string_take(map, "platform", fl_value_new_string("linux"));
  fl_value_set_string_take(map, "canClick", fl_value_new_bool(can_click));
  fl_value_set_string_take(map, "canCaptureScreenCoordinates",
                           fl_value_new_bool(xtest_ready));
  fl_value_set_string_take(map, "canGlobalEmergencyShortcut",
                           fl_value_new_bool(xtest_ready));
  fl_value_set_string_take(map, "requiresExplicitPermission",
                           fl_value_new_bool(wayland && !ydotool_ready));
  fl_value_set_string_take(map, "hasPermission", fl_value_new_bool(can_click));
  fl_value_set_string_take(map, "isLimitedMode", fl_value_new_bool(!xtest_ready));
  fl_value_set_string_take(map, "canOpenPermissionSettings",
                           fl_value_new_bool(false));
  fl_value_set_string_take(map, "isWayland", fl_value_new_bool(wayland));

  if (wayland && ydotool_ready) {
    fl_value_set_string_take(
        map, "statusHeadline",
        fl_value_new_string("Linux (Wayland / GNOME) • ydotool Ready"));
    fl_value_set_string_take(
        map, "permissionExplanation",
        fl_value_new_string(
            "Using ydotool (/dev/uinput) for screen-coordinate clicking on Wayland."));
    fl_value_set_string_take(
        map, "limitationNotice",
        fl_value_new_string(
            "Wayland blocks background coordinate capture and global hotkeys. "
            "Enter X/Y manually and use the in-app Emergency Stop button (or switch to Xorg for full capture & hotkeys)."));
  } else if (wayland) {
    fl_value_set_string_take(
        map, "statusHeadline",
        fl_value_new_string("Linux (Wayland / GNOME) • Setup Needed"));
    fl_value_set_string_take(
        map, "permissionExplanation",
        fl_value_new_string(
            "Wayland isolates apps from X11 clicking. Install ydotool and grant /dev/uinput access "
            "(or switch to an Ubuntu on Xorg session) to enable clicking."));
    fl_value_set_string_take(
        map, "limitationNotice",
        fl_value_new_string(
            "Live clicking is disabled until ydotool + /dev/uinput access is configured (see README), "
            "or you log into an X11/Xorg session."));
  } else if (!xtest_ready) {
    fl_value_set_string_take(
        map, "statusHeadline",
        fl_value_new_string("Linux • XTest Library Missing"));
    fl_value_set_string_take(
        map, "permissionExplanation",
        fl_value_new_string(
            "TapFlow was built without libxtst-dev. Install libxtst-dev and rebuild."));
  } else {
    fl_value_set_string_take(
        map, "statusHeadline",
        fl_value_new_string("Linux (X11) • Full Input Control Ready"));
    fl_value_set_string_take(
        map, "permissionExplanation",
        fl_value_new_string(
            "Uses X11 XTest for screen-coordinate clicks and XGrabKey for the emergency stop."));
  }

  return map;
}

void MethodCallHandler(FlMethodChannel* channel, FlMethodCall* method_call,
                       gpointer user_data) {
  const gchar* method = fl_method_call_get_name(method_call);
  FlValue* args = fl_method_call_get_args(method_call);

  if (std::strcmp(method, "getCapabilities") == 0) {
    g_autoptr(FlValue) caps = BuildCapabilities();
    fl_method_call_respond_success(method_call, caps, nullptr);
    return;
  }

  if (std::strcmp(method, "performClick") == 0) {
    bool ok = false;
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
      FlValue* vx = fl_value_lookup_string(args, "x");
      FlValue* vy = fl_value_lookup_string(args, "y");
      FlValue* vbtn = fl_value_lookup_string(args, "button");
      int x = vx ? static_cast<int>(fl_value_get_int(vx)) : 0;
      int y = vy ? static_cast<int>(fl_value_get_int(vy)) : 0;
      const char* btn = vbtn ? fl_value_get_string(vbtn) : "left";

      if (IsWaylandSession()) {
        ok = PerformWaylandYdotoolClick(x, y, btn ? btn : "left");
      } else {
#ifdef HAVE_X11_XTEST
        unsigned int xbtn = 1;
        if (std::strcmp(btn, "right") == 0) xbtn = 3;
        else if (std::strcmp(btn, "middle") == 0) xbtn = 2;

        Display* dpy = XOpenDisplay(nullptr);
        if (dpy != nullptr) {
          XTestFakeMotionEvent(dpy, -1, x, y, CurrentTime);
          XTestFakeButtonEvent(dpy, xbtn, True, CurrentTime);
          XTestFakeButtonEvent(dpy, xbtn, False, CurrentTime);
          XFlush(dpy);
          XCloseDisplay(dpy);
          ok = true;
        }
#endif
      }
    }
    g_autoptr(FlValue) res = fl_value_new_bool(ok);
    fl_method_call_respond_success(method_call, res, nullptr);
    return;
  }

  if (std::strcmp(method, "captureNextCoordinate") == 0) {
#ifdef HAVE_X11_XTEST
    if (!IsWaylandSession() && !g_capturing.exchange(true)) {
      g_usleep(350000);
      Display* dpy = XOpenDisplay(nullptr);
      if (dpy != nullptr) {
        Window root = DefaultRootWindow(dpy);
        XGrabPointer(dpy, root, False, ButtonPressMask, GrabModeAsync,
                     GrabModeAsync, None, None, CurrentTime);
        XEvent ev;
        bool got = false;
        int rx = 0, ry = 0;
        for (int i = 0; i < 200; ++i) {
          if (XPending(dpy) > 0) {
            XNextEvent(dpy, &ev);
            if (ev.type == ButtonPress) {
              rx = ev.xbutton.x_root;
              ry = ev.xbutton.y_root;
              got = true;
              break;
            }
          }
          g_usleep(50000);
        }
        XUngrabPointer(dpy, CurrentTime);
        XCloseDisplay(dpy);
        g_capturing = false;
        if (got) {
          g_autoptr(FlValue) map = fl_value_new_map();
          fl_value_set_string_take(map, "x", fl_value_new_int(rx));
          fl_value_set_string_take(map, "y", fl_value_new_int(ry));
          fl_method_call_respond_success(method_call, map, nullptr);
          return;
        }
      }
      g_capturing = false;
    }
#endif
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }

  if (std::strcmp(method, "registerEmergencyShortcut") == 0) {
    g_autoptr(FlValue) resp = fl_value_new_map();
#ifdef HAVE_X11_XTEST
    if (IsWaylandSession()) {
      fl_value_set_string_take(resp, "ok", fl_value_new_bool(false));
      fl_value_set_string_take(
          resp, "error",
          fl_value_new_string("Global shortcuts are not available under Wayland."));
      fl_method_call_respond_success(method_call, resp, nullptr);
      return;
    }

    std::string shortcut = "Ctrl+Alt+F4";
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
      FlValue* vs = fl_value_lookup_string(args, "shortcut");
      if (vs != nullptr) shortcut = fl_value_get_string(vs);
    }

    unsigned int mods = 0;
    KeySym sym = NoSymbol;
    std::string err;
    if (!ParseX11Shortcut(shortcut, &mods, &sym, &err)) {
      fl_value_set_string_take(resp, "ok", fl_value_new_bool(false));
      fl_value_set_string_take(resp, "error", fl_value_new_string(err.c_str()));
      fl_method_call_respond_success(method_call, resp, nullptr);
      return;
    }

    g_hotkey_thread_running = false;
    g_usleep(60000);
    g_hotkey_thread_running = true;

    std::thread([mods, sym]() {
      Display* dpy = XOpenDisplay(nullptr);
      if (!dpy) return;
      Window root = DefaultRootWindow(dpy);
      KeyCode kc = XKeysymToKeycode(dpy, sym);
      XGrabKey(dpy, kc, mods, root, True, GrabModeAsync, GrabModeAsync);
      XGrabKey(dpy, kc, mods | Mod2Mask, root, True, GrabModeAsync, GrabModeAsync);
      XSelectInput(dpy, root, KeyPressMask);

      while (g_hotkey_thread_running) {
        while (XPending(dpy) > 0) {
          XEvent ev;
          XNextEvent(dpy, &ev);
          if (ev.type == KeyPress && ev.xkey.keycode == kc) {
            g_idle_add(EmitEmergencyStopOnMainThread, nullptr);
          }
        }
        g_usleep(40000);
      }

      XUngrabKey(dpy, kc, mods, root);
      XUngrabKey(dpy, kc, mods | Mod2Mask, root);
      XCloseDisplay(dpy);
    }).detach();

    fl_value_set_string_take(resp, "ok", fl_value_new_bool(true));
#else
    fl_value_set_string_take(resp, "ok", fl_value_new_bool(false));
    fl_value_set_string_take(
        resp, "error",
        fl_value_new_string("XTest/X11 development headers were not available at build time."));
#endif
    fl_method_call_respond_success(method_call, resp, nullptr);
    return;
  }

  if (std::strcmp(method, "unregisterEmergencyShortcut") == 0) {
    g_hotkey_thread_running = false;
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }

  if (std::strcmp(method, "getAppDataDir") == 0) {
    const char* xdg = std::getenv("XDG_DATA_HOME");
    const char* home = std::getenv("HOME");
    std::string dir;
    if (xdg && std::strlen(xdg) > 0) {
      dir = std::string(xdg) + "/TapFlow";
    } else if (home) {
      dir = std::string(home) + "/.local/share/TapFlow";
    }
    g_autoptr(FlValue) res = fl_value_new_string(dir.c_str());
    fl_method_call_respond_success(method_call, res, nullptr);
    return;
  }

  if (std::strcmp(method, "openPermissionSettings") == 0) {
    g_autoptr(FlValue) res = fl_value_new_bool(false);
    fl_method_call_respond_success(method_call, res, nullptr);
    return;
  }

  fl_method_call_respond_not_implemented(method_call, nullptr);
}

FlMethodErrorResponse* EventListenCb(FlEventChannel* channel, FlValue* args,
                                     gpointer user_data) {
  g_event_listening = true;
  return nullptr;
}

FlMethodErrorResponse* EventCancelCb(FlEventChannel* channel, FlValue* args,
                                     gpointer user_data) {
  g_event_listening = false;
  return nullptr;
}

}  // namespace

void tapflow_plugin_register_with_registrar(FlPluginRegistry* registry) {
  g_autoptr(FlPluginRegistrar) registrar =
      fl_plugin_registry_get_registrar_for_plugin(registry, "TapFlowPlugin");
  FlBinaryMessenger* messenger = fl_plugin_registrar_get_messenger(registrar);

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  g_method_channel = fl_method_channel_new(messenger, "com.tapflow/native",
                                           FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(g_method_channel, MethodCallHandler,
                                            nullptr, nullptr);

  g_event_channel = fl_event_channel_new(messenger, "com.tapflow/events",
                                         FL_METHOD_CODEC(codec));
  fl_event_channel_set_stream_handlers(g_event_channel, EventListenCb,
                                       EventCancelCb, nullptr, nullptr);
}
