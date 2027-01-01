#include "desktop_tray.h"

#include <flutter/standard_method_codec.h>
#include <shellapi.h>
#include <strsafe.h>

#include <string>

#include "resource.h"

namespace {

constexpr UINT kTrayIconId = 1;
constexpr UINT kMenuIdRestore = 1001;
constexpr UINT kMenuIdExit = 1002;

}  // namespace

DesktopTray::DesktopTray(HWND hwnd, flutter::BinaryMessenger* messenger)
    : hwnd_(hwnd),
      taskbar_created_msg_(::RegisterWindowMessageW(L"TaskbarCreated")),
      wake_existing_window_msg_(
          ::RegisterWindowMessageW(kWakeExistingWindowMessageName)),
      channel_(
          std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
              messenger, "bilisub_studio/desktop_tray",
              &flutter::StandardMethodCodec::GetInstance())) {
  channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        HandleMethodCall(call, std::move(result));
      });
}

DesktopTray::~DesktopTray() {
  if (alive_) {
    *alive_ = false;
  }
  if (channel_) {
    channel_->SetMethodCallHandler(nullptr);
    channel_.reset();
  }
  HideIcon();
  if (icon_ != nullptr) {
    ::DestroyIcon(icon_);
    icon_ = nullptr;
  }
}

std::wstring DesktopTray::Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) return std::wstring();
  const int size = ::MultiByteToWideChar(
      CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), nullptr, 0);
  if (size <= 0) return std::wstring();
  std::wstring wide(size, L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(),
                        static_cast<int>(utf8.size()), wide.data(), size);
  return wide;
}

void DesktopTray::EnsureIconHandle() {
  if (icon_ != nullptr) return;
  const int cx = ::GetSystemMetrics(SM_CXSMICON);
  const int cy = ::GetSystemMetrics(SM_CYSMICON);
  icon_ = reinterpret_cast<HICON>(
      ::LoadImageW(::GetModuleHandleW(nullptr),
                   MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON, cx, cy,
                   LR_DEFAULTCOLOR));
  if (icon_ == nullptr) {
    icon_ = ::LoadIconW(nullptr, IDI_APPLICATION);
  }
}

bool DesktopTray::ShowOrUpdateIcon(const std::wstring& tooltip) {
  if (hwnd_ == nullptr || !::IsWindow(hwnd_)) return false;
  EnsureIconHandle();
  last_tooltip_ = tooltip.empty() ? L"English-learn" : tooltip;

  NOTIFYICONDATAW nid = {};
  nid.cbSize = sizeof(NOTIFYICONDATAW);
  nid.hWnd = hwnd_;
  nid.uID = kTrayIconId;
  nid.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP | NIF_SHOWTIP;
  nid.uCallbackMessage = kTrayCallbackMessage;
  nid.hIcon = icon_;
  ::StringCchCopyW(nid.szTip, _countof(nid.szTip), last_tooltip_.c_str());

  const DWORD action = icon_visible_ ? NIM_MODIFY : NIM_ADD;
  const BOOL ok = ::Shell_NotifyIconW(action, &nid);
  if (!ok && action == NIM_MODIFY) {
    icon_visible_ = ::Shell_NotifyIconW(NIM_ADD, &nid) == TRUE;
    return icon_visible_;
  }
  if (ok) {
    icon_visible_ = true;
  }
  return ok == TRUE;
}

bool DesktopTray::HideIcon() {
  if (!icon_visible_ || hwnd_ == nullptr) {
    icon_visible_ = false;
    return true;
  }
  NOTIFYICONDATAW nid = {};
  nid.cbSize = sizeof(NOTIFYICONDATAW);
  nid.hWnd = hwnd_;
  nid.uID = kTrayIconId;
  const BOOL ok = ::Shell_NotifyIconW(NIM_DELETE, &nid);
  icon_visible_ = false;
  return ok == TRUE;
}

bool DesktopTray::ShowNotification(const std::wstring& title,
                                   const std::wstring& body,
                                   bool is_error) {
  if (!icon_visible_ && !ShowOrUpdateIcon(last_tooltip_)) {
    return false;
  }
  NOTIFYICONDATAW nid = {};
  nid.cbSize = sizeof(NOTIFYICONDATAW);
  nid.hWnd = hwnd_;
  nid.uID = kTrayIconId;
  nid.uFlags = NIF_INFO;
  nid.dwInfoFlags =
      (is_error ? NIIF_ERROR : NIIF_INFO) | NIIF_RESPECT_QUIET_TIME;
  ::StringCchCopyW(nid.szInfoTitle, _countof(nid.szInfoTitle), title.c_str());
  ::StringCchCopyW(nid.szInfo, _countof(nid.szInfo), body.c_str());
  return ::Shell_NotifyIconW(NIM_MODIFY, &nid) == TRUE;
}

void DesktopTray::ShowContextMenu() {
  if (hwnd_ == nullptr) return;
  HMENU menu = ::CreatePopupMenu();
  if (menu == nullptr) return;

  ::AppendMenuW(menu, MF_STRING, kMenuIdRestore, L"打开主窗口");
  ::SetMenuDefaultItem(menu, kMenuIdRestore, FALSE);
  ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  ::AppendMenuW(menu, MF_STRING, kMenuIdExit, L"退出");

  const HWND hwnd = hwnd_;
  const auto alive = alive_;
  POINT cursor = {};
  ::GetCursorPos(&cursor);
  ::SetForegroundWindow(hwnd);
  const UINT command = ::TrackPopupMenu(
      menu, TPM_RIGHTBUTTON | TPM_NONOTIFY | TPM_RETURNCMD, cursor.x, cursor.y,
      0, hwnd, nullptr);
  if (::IsWindow(hwnd)) {
    ::PostMessageW(hwnd, WM_NULL, 0, 0);
  }
  ::DestroyMenu(menu);

  if (!*alive || !channel_) return;
  if (command == kMenuIdRestore) {
    channel_->InvokeMethod("onRestoreRequested", nullptr);
  } else if (command == kMenuIdExit) {
    channel_->InvokeMethod("onExitRequested", nullptr);
  }
}

bool DesktopTray::HandleMessage(UINT message, WPARAM wparam, LPARAM lparam) {
  if (taskbar_created_msg_ != 0 && message == taskbar_created_msg_) {
    if (icon_visible_) {
      icon_visible_ = false;
      ShowOrUpdateIcon(last_tooltip_);
    }
    return false;
  }
  if (wake_existing_window_msg_ != 0 && message == wake_existing_window_msg_) {
    if (icon_visible_) {
      HideIcon();
    }
    if (channel_) {
      channel_->InvokeMethod("onRestoreRequested", nullptr);
    }
    return true;
  }
  if (message != kTrayCallbackMessage) return false;

  const UINT event = LOWORD(lparam);
  switch (event) {
    case WM_LBUTTONUP:
    case WM_LBUTTONDBLCLK:
      if (channel_) {
        channel_->InvokeMethod("onRestoreRequested", nullptr);
      }
      return true;
    case WM_RBUTTONUP:
    case WM_CONTEXTMENU:
      ShowContextMenu();
      return true;
    case NIN_BALLOONUSERCLICK:
      if (channel_) {
        channel_->InvokeMethod("onNotificationClicked", nullptr);
      }
      return true;
    default:
      return false;
  }
}

void DesktopTray::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto& method = call.method_name();
  if (method == "showIcon") {
    std::wstring tooltip = L"English-learn";
    if (const auto* args =
            std::get_if<flutter::EncodableMap>(call.arguments())) {
      auto it = args->find(flutter::EncodableValue("tooltip"));
      if (it != args->end()) {
        if (const auto* text = std::get_if<std::string>(&it->second)) {
          tooltip = Utf8ToWide(*text);
        }
      }
    }
    result->Success(flutter::EncodableValue(ShowOrUpdateIcon(tooltip)));
    return;
  }
  if (method == "hideIcon") {
    result->Success(flutter::EncodableValue(HideIcon()));
    return;
  }
  if (method == "showNotification") {
    std::wstring title = L"English-learn";
    std::wstring body;
    bool is_error = false;
    if (const auto* args =
            std::get_if<flutter::EncodableMap>(call.arguments())) {
      auto it_title = args->find(flutter::EncodableValue("title"));
      if (it_title != args->end()) {
        if (const auto* text = std::get_if<std::string>(&it_title->second)) {
          title = Utf8ToWide(*text);
        }
      }
      auto it_body = args->find(flutter::EncodableValue("body"));
      if (it_body != args->end()) {
        if (const auto* text = std::get_if<std::string>(&it_body->second)) {
          body = Utf8ToWide(*text);
        }
      }
      auto it_err = args->find(flutter::EncodableValue("isError"));
      if (it_err != args->end()) {
        if (const auto* flag = std::get_if<bool>(&it_err->second)) {
          is_error = *flag;
        }
      }
    }
    result->Success(
        flutter::EncodableValue(ShowNotification(title, body, is_error)));
    return;
  }
  if (method == "releaseSingleInstanceMutex") {
    ReleaseSingleInstanceMutex();
    result->Success(flutter::EncodableValue(true));
    return;
  }
  if (method == "reacquireSingleInstanceMutex") {
    result->Success(flutter::EncodableValue(ReacquireSingleInstanceMutex()));
    return;
  }
  result->NotImplemented();
}
