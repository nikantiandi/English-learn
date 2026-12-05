#include "win32_window.h"

#include <commctrl.h>
#include <dwmapi.h>
#include <flutter_windows.h>

#include <algorithm>
#include <cstdio>
#include <cwchar>

#include "resource.h"

namespace {

/// Window attribute that enables dark mode window decorations.
///
/// Redefined in case the developer's machine has a Windows SDK older than
/// version 10.0.22000.0.
/// See: https://docs.microsoft.com/windows/win32/api/dwmapi/ne-dwmapi-dwmwindowattribute
#ifndef DWMWA_USE_IMMERSIVE_DARK_MODE
#define DWMWA_USE_IMMERSIVE_DARK_MODE 20
#endif

constexpr const wchar_t kWindowClassName[] = L"FLUTTER_RUNNER_WIN32_WINDOW";

// Identifier for the one-shot timer that unwedges the resize pipeline when a
// frame callback is dropped (window occluded, composition target lost).
constexpr UINT_PTR kSizeWatchdogTimerId = 0x4E53;
constexpr UINT kSizeWatchdogTimeoutMs = 250;

// The engine's frame callback runs inside the engine's own frame. Resizing the
// content or re-registering the callback from there is not re-entrant, so the
// callback only posts this message and the resize is applied on a fresh stack.
constexpr UINT kResizeFrameReadyMessage = WM_APP + 0x51;

/// Registry key for app theme preference.
///
/// A value of 0 indicates apps should use dark mode. A non-zero or missing
/// value indicates apps should use light mode.
constexpr const wchar_t kGetPreferredBrightnessRegKey[] =
  L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize";
constexpr const wchar_t kGetPreferredBrightnessRegValue[] = L"AppsUseLightTheme";

// The number of Win32Window objects that currently exist.
static int g_active_window_count = 0;

using EnableNonClientDpiScaling = BOOL __stdcall(HWND hwnd);

// Scale helper to convert logical scaler values to physical using passed in
// scale factor
int Scale(int source, double scale_factor) {
  return static_cast<int>(source * scale_factor);
}

// Dynamically loads the |EnableNonClientDpiScaling| from the User32 module.
// This API is only needed for PerMonitor V1 awareness mode.
void EnableFullDpiSupportIfAvailable(HWND hwnd) {
  HMODULE user32_module = LoadLibraryA("User32.dll");
  if (!user32_module) {
    return;
  }
  auto enable_non_client_dpi_scaling =
      reinterpret_cast<EnableNonClientDpiScaling*>(
          GetProcAddress(user32_module, "EnableNonClientDpiScaling"));
  if (enable_non_client_dpi_scaling != nullptr) {
    enable_non_client_dpi_scaling(hwnd);
  }
  FreeLibrary(user32_module);
}

// Diagnostic timing for the resize path. Enable with
// BILISUB_STUDIO_RESIZE_LOG=1. One line is appended per completed drag, so the
// hot path never touches the file system.
bool ResizeTraceEnabled() {
  static int enabled = -1;
  if (enabled < 0) {
    wchar_t value[8] = {};
    enabled =
        GetEnvironmentVariableW(L"BILISUB_STUDIO_RESIZE_LOG", value, 8) > 0
            ? 1
            : 0;
  }
  return enabled == 1;
}

double NowMs() {
  static LARGE_INTEGER frequency = [] {
    LARGE_INTEGER value = {};
    QueryPerformanceFrequency(&value);
    return value;
  }();
  LARGE_INTEGER counter = {};
  QueryPerformanceCounter(&counter);
  return 1000.0 * static_cast<double>(counter.QuadPart) /
         static_cast<double>(frequency.QuadPart);
}

struct DragTrace {
  bool active = false;
  double started_ms = 0;
  double last_apply_ms = 0;
  int size_messages = 0;
  int applies = 0;
  int frames = 0;
  double max_apply_ms = 0;
  double max_gap_ms = 0;
};

DragTrace g_drag;

void FlushDragTrace() {
  if (!g_drag.active) {
    g_drag = DragTrace{};
    return;
  }
  const DragTrace trace = g_drag;
  g_drag = DragTrace{};

  if (!ResizeTraceEnabled()) {
    return;
  }

  wchar_t path[MAX_PATH] = {};
  DWORD length = GetModuleFileNameW(nullptr, path, MAX_PATH);
  if (length == 0 || length >= MAX_PATH) {
    return;
  }
  wchar_t* slash = wcsrchr(path, L'\\');
  if (slash == nullptr) {
    return;
  }
  wcscpy_s(slash + 1, MAX_PATH - (slash + 1 - path), L"resize_steps.log");

  FILE* file = nullptr;
  if (_wfopen_s(&file, path, L"a") != 0 || file == nullptr) {
    return;
  }
  fprintf(file,
          "drag ms=%.0f size_msgs=%d applies=%d frames=%d "
          "max_apply=%.1f max_gap=%.1f\n",
          trace.started_ms > 0 ? NowMs() - trace.started_ms : 0.0,
          trace.size_messages, trace.applies, trace.frames, trace.max_apply_ms,
          trace.max_gap_ms);
  fclose(file);
}

}  // namespace

// Manages the Win32Window's window class registration.
class WindowClassRegistrar {
 public:
  ~WindowClassRegistrar() = default;

  // Returns the singleton registrar instance.
  static WindowClassRegistrar* GetInstance() {
    if (!instance_) {
      instance_ = new WindowClassRegistrar();
    }
    return instance_;
  }

  // Returns the name of the window class, registering the class if it hasn't
  // previously been registered.
  const wchar_t* GetWindowClass();

  // Unregisters the window class. Should only be called if there are no
  // instances of the window.
  void UnregisterWindowClass();

 private:
  WindowClassRegistrar() = default;

  static WindowClassRegistrar* instance_;

  bool class_registered_ = false;
};

WindowClassRegistrar* WindowClassRegistrar::instance_ = nullptr;

const wchar_t* WindowClassRegistrar::GetWindowClass() {
  if (!class_registered_) {
    WNDCLASS window_class{};
    window_class.hCursor = LoadCursor(nullptr, IDC_ARROW);
    window_class.lpszClassName = kWindowClassName;
    window_class.style = CS_HREDRAW | CS_VREDRAW;
    window_class.cbClsExtra = 0;
    window_class.cbWndExtra = 0;
    window_class.hInstance = GetModuleHandle(nullptr);
    window_class.hIcon =
        LoadIcon(window_class.hInstance, MAKEINTRESOURCE(IDI_APP_ICON));
    // Match the app's cream surface so the strip a fast drag exposes between
    // two content frames reads as padding instead of a flash.
    static HBRUSH background_brush = CreateSolidBrush(RGB(0xF2, 0xF1, 0xDB));
    window_class.hbrBackground = background_brush;
    window_class.lpszMenuName = nullptr;
    window_class.lpfnWndProc = Win32Window::WndProc;
    RegisterClass(&window_class);
    class_registered_ = true;
  }
  return kWindowClassName;
}

void WindowClassRegistrar::UnregisterWindowClass() {
  UnregisterClass(kWindowClassName, nullptr);
  class_registered_ = false;
}

Win32Window::Win32Window() {
  ++g_active_window_count;
}

Win32Window::~Win32Window() {
  --g_active_window_count;
  Destroy();
}

bool Win32Window::Create(const std::wstring& title,
                         const Point& origin,
                         const Size& size) {
  Destroy();

  const wchar_t* window_class =
      WindowClassRegistrar::GetInstance()->GetWindowClass();

  const POINT target_point = {static_cast<LONG>(origin.x),
                              static_cast<LONG>(origin.y)};
  HMONITOR monitor = MonitorFromPoint(target_point, MONITOR_DEFAULTTONEAREST);
  UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
  double scale_factor = dpi / 96.0;

  // WS_CLIPCHILDREN keeps the parent from repainting the area the Flutter
  // child already covers.
  HWND window = CreateWindow(
      window_class, title.c_str(), WS_OVERLAPPEDWINDOW | WS_CLIPCHILDREN,
      Scale(origin.x, scale_factor), Scale(origin.y, scale_factor),
      Scale(size.width, scale_factor), Scale(size.height, scale_factor),
      nullptr, nullptr, GetModuleHandle(nullptr), this);

  if (!window) {
    return false;
  }

  UpdateTheme(window);

  return OnCreate();
}

bool Win32Window::Show() {
  return ShowWindow(window_handle_, SW_SHOWNORMAL);
}

// static
LRESULT CALLBACK Win32Window::WndProc(HWND const window,
                                      UINT const message,
                                      WPARAM const wparam,
                                      LPARAM const lparam) noexcept {
  if (message == WM_NCCREATE) {
    auto window_struct = reinterpret_cast<CREATESTRUCT*>(lparam);
    SetWindowLongPtr(window, GWLP_USERDATA,
                     reinterpret_cast<LONG_PTR>(window_struct->lpCreateParams));

    auto that = static_cast<Win32Window*>(window_struct->lpCreateParams);
    EnableFullDpiSupportIfAvailable(window);
    that->window_handle_ = window;
  } else if (Win32Window* that = GetThisFromHandle(window)) {
    return that->MessageHandler(window, message, wparam, lparam);
  }

  return DefWindowProc(window, message, wparam, lparam);
}

LRESULT
Win32Window::MessageHandler(HWND hwnd,
                            UINT const message,
                            WPARAM const wparam,
                            LPARAM const lparam) noexcept {
  switch (message) {
    case WM_DESTROY:
      KillTimer(hwnd, kSizeWatchdogTimerId);
      size_pending_ = false;
      frame_callback_pending_ = false;
      g_drag = DragTrace{};
      window_handle_ = nullptr;
      Destroy();
      if (quit_on_close_) {
        PostQuitMessage(0);
      }
      return 0;

    case WM_ENTERSIZEMOVE:
      if (ResizeTraceEnabled()) {
        g_drag = DragTrace{};
        g_drag.active = true;
        g_drag.started_ms = NowMs();
      }
      return 0;

    case WM_EXITSIZEMOVE:
      // The modal loop can end on a size the content has not been given yet.
      // The gate is deliberately not forced open: if a frame is already in
      // flight, re-registering its callback would drop the one the engine is
      // still holding, and the settle happens when that frame reports back.
      size_pending_ = true;
      ApplyPendingSize();
      FlushDragTrace();
      if (child_content_ != nullptr) {
        SetFocus(child_content_);
      }
      return 0;

    // WM_SIZING is deliberately not handled. The outer frame is resized by
    // DefWindowProc at the pointer's own rate; nothing here waits for content.
    case WM_SIZE: {
      if (child_content_ == nullptr) {
        return 0;
      }
      if (wparam == SIZE_MINIMIZED) {
        KillTimer(hwnd, kSizeWatchdogTimerId);
        size_pending_ = false;
        frame_callback_pending_ = false;
        return 0;
      }
      size_pending_ = true;
      if (g_drag.active) {
        ++g_drag.size_messages;
      }
      ApplyPendingSize();
      return 0;
    }

    case WM_DPICHANGED: {
      auto newRectSize = reinterpret_cast<RECT*>(lparam);
      LONG newWidth = newRectSize->right - newRectSize->left;
      LONG newHeight = newRectSize->bottom - newRectSize->top;

      SetWindowPos(hwnd, nullptr, newRectSize->left, newRectSize->top, newWidth,
                   newHeight, SWP_NOZORDER | SWP_NOACTIVATE);

      return 0;
    }
    case WM_GETMINMAXINFO: {
      auto* info = reinterpret_cast<MINMAXINFO*>(lparam);
      const UINT dpi = GetDpiForWindow(hwnd);
      info->ptMinTrackSize.x = MulDiv(1024, dpi, 96);
      info->ptMinTrackSize.y = MulDiv(680, dpi, 96);
      return 0;
    }

    case WM_TIMER:
      if (wparam == kSizeWatchdogTimerId) {
        KillTimer(hwnd, kSizeWatchdogTimerId);
        // A frame callback can be dropped while the window loses its
        // composition target. Never let that wedge the resize pipeline.
        frame_callback_pending_ = false;
        size_pending_ = true;
        ApplyPendingSize();
        return 0;
      }
      break;

    case kResizeFrameReadyMessage: {
      if (g_drag.active) {
        ++g_drag.frames;
      }
      if (frame_callback_pending_) {
        frame_callback_pending_ = false;
        DisarmSizeWatchdog();
      }
      // The pointer may have kept moving while this frame was in flight.
      ApplyPendingSize();
      return 0;
    }

    case WM_ACTIVATE:
      if (child_content_ != nullptr) {
        SetFocus(child_content_);
      }
      return 0;

    case WM_DWMCOLORIZATIONCOLORCHANGED:
      UpdateTheme(hwnd);
      return 0;
  }

  return DefWindowProc(window_handle_, message, wparam, lparam);
}

void Win32Window::ApplyPendingSize() {
  if (!size_pending_ || frame_callback_pending_ || child_content_ == nullptr ||
      window_handle_ == nullptr) {
    return;
  }

  RECT client = {};
  if (!GetClientRect(window_handle_, &client)) {
    return;
  }
  const int width = client.right - client.left;
  const int height = client.bottom - client.top;
  if (width <= 0 || height <= 0) {
    return;
  }

  size_pending_ = false;
  if (width == applied_width_ && height == applied_height_) {
    return;
  }

  applied_width_ = width;
  applied_height_ = height;
  frame_callback_pending_ = true;

  const double started_ms = g_drag.active ? NowMs() : 0.0;

  // Resizing the child is what hands the new metrics to the engine: the
  // embedder resizes its surface from the view HWND's own WM_SIZE, so this is
  // the single source of truth for both the layout and the input transform.
  ResizeChildToClient(width, height);

  if (g_drag.active) {
    const double finished_ms = NowMs();
    ++g_drag.applies;
    g_drag.max_apply_ms =
        std::max(g_drag.max_apply_ms, finished_ms - started_ms);
    if (g_drag.last_apply_ms > 0) {
      g_drag.max_gap_ms =
          std::max(g_drag.max_gap_ms, started_ms - g_drag.last_apply_ms);
    }
    g_drag.last_apply_ms = started_ms;
  }

  ArmSizeWatchdog();

  const HWND hwnd = window_handle_;
  RequestNextContentFrame([hwnd]() {
    if (Win32Window* self = GetThisFromHandle(hwnd)) {
      self->OnFramePresented();
    }
  });
}

void Win32Window::ResizeChildToClient(int client_width, int client_height) {
  if (child_content_ == nullptr || window_handle_ == nullptr) {
    return;
  }
  if (client_width == child_width_ && client_height == child_height_) {
    return;
  }

  // The child is kept exactly at the client size, and it must stay that way: the
  // embedder derives both its view metrics and its pointer transform from this
  // HWND's own WM_SIZE. Filtering or faking that message makes the engine render
  // at one size while the window is another, which shows up as stretched content
  // and clicks landing on the wrong widget.
  SetWindowPos(child_content_, nullptr, 0, 0, client_width, client_height,
               SWP_NOZORDER | SWP_NOACTIVATE);
  child_width_ = client_width;
  child_height_ = client_height;
}

void Win32Window::OnFramePresented() {
  // Runs inside the engine's frame callback. Posting instead of resizing here
  // keeps the child resize and SetNextFrameCallback off the engine's frame
  // stack, which cannot be re-entered safely.
  const HWND hwnd = window_handle_;
  if (hwnd != nullptr) {
    PostMessage(hwnd, kResizeFrameReadyMessage, 0, 0);
  }
}

void Win32Window::ArmSizeWatchdog() {
  if (window_handle_ != nullptr) {
    SetTimer(window_handle_, kSizeWatchdogTimerId, kSizeWatchdogTimeoutMs,
             nullptr);
  }
}

void Win32Window::DisarmSizeWatchdog() {
  if (window_handle_ != nullptr) {
    KillTimer(window_handle_, kSizeWatchdogTimerId);
  }
}

void Win32Window::Destroy() {
  OnDestroy();

  if (window_handle_) {
    DestroyWindow(window_handle_);
    window_handle_ = nullptr;
  }
  if (g_active_window_count == 0) {
    WindowClassRegistrar::GetInstance()->UnregisterWindowClass();
  }
}

Win32Window* Win32Window::GetThisFromHandle(HWND const window) noexcept {
  return reinterpret_cast<Win32Window*>(
      GetWindowLongPtr(window, GWLP_USERDATA));
}

void Win32Window::SetChildContent(HWND content) {
  child_content_ = content;
  SetParent(content, window_handle_);

  RECT frame = GetClientArea();
  const int width = frame.right - frame.left;
  const int height = frame.bottom - frame.top;

  SetWindowPos(content, nullptr, 0, 0, width, height,
               SWP_NOZORDER | SWP_NOACTIVATE);
  child_width_ = width;
  child_height_ = height;

  // The controller was constructed with this exact size, so treat it as already
  // applied and let the first WM_SIZE drive the rest.
  applied_width_ = width;
  applied_height_ = height;

  SetFocus(child_content_);
}

RECT Win32Window::GetClientArea() {
  RECT frame;
  GetClientRect(window_handle_, &frame);
  return frame;
}

HWND Win32Window::GetHandle() {
  return window_handle_;
}

void Win32Window::SetQuitOnClose(bool quit_on_close) {
  quit_on_close_ = quit_on_close;
}

bool Win32Window::OnCreate() {
  // No-op; provided for subclasses.
  return true;
}

void Win32Window::OnDestroy() {
  // No-op; provided for subclasses.
}

void Win32Window::RequestNextContentFrame(std::function<void()> callback) {
  if (callback) {
    callback();
  }
}

void Win32Window::UpdateTheme(HWND const window) {
  DWORD light_mode;
  DWORD light_mode_size = sizeof(light_mode);
  LSTATUS result = RegGetValue(HKEY_CURRENT_USER, kGetPreferredBrightnessRegKey,
                               kGetPreferredBrightnessRegValue,
                               RRF_RT_REG_DWORD, nullptr, &light_mode,
                               &light_mode_size);

  if (result == ERROR_SUCCESS) {
    BOOL enable_dark_mode = light_mode == 0;
    DwmSetWindowAttribute(window, DWMWA_USE_IMMERSIVE_DARK_MODE,
                          &enable_dark_mode, sizeof(enable_dark_mode));
  }
}
