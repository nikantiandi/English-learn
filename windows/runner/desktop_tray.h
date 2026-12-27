#ifndef RUNNER_DESKTOP_TRAY_H_
#define RUNNER_DESKTOP_TRAY_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>
#include <string>

/// 原生 Windows 系统托盘与通知通道（零第三方插件依赖，基于 Shell_NotifyIconW）。
class DesktopTray {
 public:
  static constexpr UINT kTrayCallbackMessage = WM_APP + 0x42;

  DesktopTray(HWND hwnd, flutter::BinaryMessenger* messenger);
  ~DesktopTray();

  DesktopTray(const DesktopTray&) = delete;
  DesktopTray& operator=(const DesktopTray&) = delete;

  /// 由 FlutterWindow::MessageHandler 转发托盘回调与 TaskbarCreated 消息。
  bool HandleMessage(UINT message, WPARAM wparam, LPARAM lparam);

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  bool ShowOrUpdateIcon(const std::wstring& tooltip);
  bool HideIcon();
  bool ShowNotification(const std::wstring& title,
                        const std::wstring& body,
                        bool is_error);
  void ShowContextMenu();
  void EnsureIconHandle();

  static std::wstring Utf8ToWide(const std::string& utf8);

  HWND hwnd_ = nullptr;
  HICON icon_ = nullptr;
  bool icon_visible_ = false;
  UINT taskbar_created_msg_ = 0;
  std::wstring last_tooltip_ = L"English-learn";
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};

#endif  // RUNNER_DESKTOP_TRAY_H_
