#include "flutter_window.h"

#include <commctrl.h>
#include <flutter/standard_method_codec.h>
#include <shellapi.h>

#include <optional>
#include <string>
#include <utility>
#include <vector>

#include "flutter/generated_plugin_registrant.h"

namespace {

/// Flutter 3.50.0 的 Windows 无障碍桥接在 MSAA 命中测试时存在空指针缺陷：
/// flutter_platform_node_delegate_windows.cc 的 HitTestSync 没有检查
/// GetFlutterPlatformNodeDelegateFromID 是否返回空委托，某些辅助功能客户端
/// （输入法、录屏/覆盖层、系统外壳）在窗口出现或界面变化时会触发崩溃。
/// 在引擎修复前不向这些客户端暴露语义树；需要辅助功能时可设置
/// BILISUB_STUDIO_ENABLE_ACCESSIBILITY=1 恢复。
bool IsAccessibilityBridgeEnabled() {
  static const bool enabled = [] {
    wchar_t value[8] = {};
    const DWORD length = ::GetEnvironmentVariableW(
        L"BILISUB_STUDIO_ENABLE_ACCESSIBILITY", value, 8);
    return length == 1 && value[0] == L'1';
  }();
  return enabled;
}

/// Flutter 的视图子窗口也会直接响应辅助功能查询，需要在子窗口上再挡一层。
LRESULT CALLBACK BlockAccessibilityProbe(HWND hwnd, UINT message,
                                         WPARAM wparam, LPARAM lparam,
                                         UINT_PTR subclass_id,
                                         DWORD_PTR ref_data) {
  if (message == WM_GETOBJECT && !IsAccessibilityBridgeEnabled()) {
    return 0;
  }
  return ::DefSubclassProc(hwnd, message, wparam, lparam);
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  pronouncer_ = std::make_unique<SapiPronouncer>(
      flutter_controller_->engine()->messenger());
  overlay_detector_ = std::make_unique<OverlayDetector>(
      flutter_controller_->engine()->messenger());
  desktop_tray_ = std::make_unique<DesktopTray>(
      GetHandle(), flutter_controller_->engine()->messenger());
  file_drop_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "bilisub_studio/file_drop",
          &flutter::StandardMethodCodec::GetInstance());
  ::DragAcceptFiles(GetHandle(), TRUE);
  SetChildContent(flutter_controller_->view()->GetNativeWindow());
  ::SetWindowSubclass(flutter_controller_->view()->GetNativeWindow(),
                      BlockAccessibilityProbe, 1, 0);

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    if (!::IsWindowVisible(GetHandle())) {
      this->Show();
    }
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  ::DragAcceptFiles(GetHandle(), FALSE);
  file_drop_channel_.reset();
  desktop_tray_.reset();
  overlay_detector_.reset();
  pronouncer_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

void FlutterWindow::RequestNextContentFrame(std::function<void()> callback) {
  if (!flutter_controller_ || !flutter_controller_->engine()) {
    Win32Window::RequestNextContentFrame(std::move(callback));
    return;
  }

  // The resize itself already makes the engine produce a frame, so forcing one
  // here would only add a synchronous render on top of the window move.
  flutter_controller_->engine()->SetNextFrameCallback(std::move(callback));
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // 不把窗口交给辅助功能客户端，避免触发引擎命中测试的原生崩溃。
  // 这是稳定性保护，不影响键盘、鼠标和输入法文本通道。
  if (message == WM_GETOBJECT && !IsAccessibilityBridgeEnabled()) {
    return 0;
  }

  // 引擎每收到一条 WM_SIZE 就会重建一次交换链。快速拖拽时一帧内会来好几条，
  // 多出来的重建全部堆在光栅线程上然后被丢弃。这里把尺寸变化扣下来，
  // 交给 Win32Window 每帧最多放行一次，避免重复重建。
  if (message == WM_SIZE && wparam != SIZE_MINIMIZED) {
    return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
  }

  if (desktop_tray_ && desktop_tray_->HandleMessage(message, wparam, lparam)) {
    return 0;
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_DROPFILES: {
      HDROP hdrop = reinterpret_cast<HDROP>(wparam);
      const UINT count = ::DragQueryFileW(hdrop, 0xFFFFFFFF, nullptr, 0);
      flutter::EncodableList paths;
      paths.reserve(count);
      for (UINT i = 0; i < count; ++i) {
        const UINT length = ::DragQueryFileW(hdrop, i, nullptr, 0);
        if (length == 0) continue;
        std::wstring wide_path(length + 1, L'\0');
        ::DragQueryFileW(hdrop, i, wide_path.data(), length + 1);
        wide_path.resize(length);
        const int utf8_len = ::WideCharToMultiByte(
            CP_UTF8, 0, wide_path.data(), static_cast<int>(wide_path.size()),
            nullptr, 0, nullptr, nullptr);
        if (utf8_len > 0) {
          std::string utf8_path(utf8_len, '\0');
          ::WideCharToMultiByte(
              CP_UTF8, 0, wide_path.data(), static_cast<int>(wide_path.size()),
              utf8_path.data(), utf8_len, nullptr, nullptr);
          paths.emplace_back(std::move(utf8_path));
        }
      }
      ::DragFinish(hdrop);
      if (file_drop_channel_ && !paths.empty()) {
        file_drop_channel_->InvokeMethod(
            "onFilesDropped",
            std::make_unique<flutter::EncodableValue>(std::move(paths)));
      }
      return 0;
    }
    case WM_FONTCHANGE:
      if (flutter_controller_ && flutter_controller_->engine()) {
        flutter_controller_->engine()->ReloadSystemFonts();
      }
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
