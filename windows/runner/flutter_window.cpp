#include "flutter_window.h"

#include <commctrl.h>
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
  file_drop_bridge_ = std::make_unique<FileDropBridge>(
      flutter_controller_->engine()->messenger());
  flutter_view_hwnd_ = flutter_controller_->view()->GetNativeWindow();
  SetChildContent(flutter_view_hwnd_);
  ::SetWindowSubclass(flutter_view_hwnd_, BlockAccessibilityProbe, 1, 0);
  const bool top_drop_ok = file_drop_bridge_->AttachWindow(GetHandle());
  const bool view_drop_ok =
      file_drop_bridge_->AttachWindow(flutter_view_hwnd_);
  if (!top_drop_ok && !view_drop_ok) {
    // 若 OLE RegisterDragDrop 失败，保留 WM_DROPFILES 作为兜底导入方式。
    ::DragAcceptFiles(GetHandle(), TRUE);
  }

  waiting_for_initial_frame_ = true;
  flutter_controller_->engine()->SetNextFrameCallback([this]() {
    RevealWindowAfterFirstFrame();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::RevealWindowAfterFirstFrame() {
  if (!waiting_for_initial_frame_) {
    return;
  }
  waiting_for_initial_frame_ = false;
  HWND hwnd = GetHandle();
  if (hwnd != nullptr && !::IsWindowVisible(hwnd)) {
    if (::IsZoomed(hwnd)) {
      ::ShowWindow(hwnd, SW_SHOWMAXIMIZED);
    } else {
      this->Show();
    }
  }
}

void FlutterWindow::OnDestroy() {
  waiting_for_initial_frame_ = false;
  if (flutter_view_hwnd_ != nullptr) {
    ::RemoveWindowSubclass(flutter_view_hwnd_, BlockAccessibilityProbe, 1);
    flutter_view_hwnd_ = nullptr;
  }
  if (file_drop_bridge_) {
    file_drop_bridge_->Detach();
    file_drop_bridge_.reset();
  }
  ::DragAcceptFiles(GetHandle(), FALSE);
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

  // 启动阶段 window_manager 修改标题栏样式或恢复窗口位置会触发 WM_SIZE，
  // 若直接覆写引擎的单一 SetNextFrameCallback，会丢弃 OnCreate 的首帧显示回调。
  // 在首次显示完成前将首帧显示与 resize 回调串联起来。
  if (waiting_for_initial_frame_) {
    flutter_controller_->engine()->SetNextFrameCallback(
        [this, cb = std::move(callback)]() {
          RevealWindowAfterFirstFrame();
          if (cb) {
            cb();
          }
        });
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

  if (message == WM_SHOWWINDOW && wparam == TRUE) {
    waiting_for_initial_frame_ = false;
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
      flutter::EncodableList paths = FileDropBridge::ExtractPathsFromHdrop(hdrop);
      ::DragFinish(hdrop);
      if (file_drop_bridge_ && !paths.empty()) {
        file_drop_bridge_->NotifyFilesDropped(std::move(paths));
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
