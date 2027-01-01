#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <functional>
#include <memory>

#include "desktop_tray.h"
#include "file_drop_target.h"
#include "overlay_detector.h"
#include "sapi_pronouncer.h"
#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  void RequestNextContentFrame(std::function<void()> callback) override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  void RevealWindowAfterFirstFrame();

  // The project to run.
  flutter::DartProject project_;

  // True until the window has been shown for the first time after startup.
  bool waiting_for_initial_frame_ = false;

  // Cached Flutter view HWND so OnDestroy can cleanly remove its subclass.
  HWND flutter_view_hwnd_ = nullptr;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // Native Windows SAPI5 pronunciation channel for vocabulary playback.
  std::unique_ptr<SapiPronouncer> pronouncer_;

  // Read-only runtime detector for injected game overlay DLLs (GamePP, RTSS...).
  std::unique_ptr<OverlayDetector> overlay_detector_;

  // Native OLE IDropTarget + WM_DROPFILES bridge for file drops and hover feedback.
  std::unique_ptr<FileDropBridge> file_drop_bridge_;

  // Native Shell_NotifyIconW system tray and toast notification bridge.
  std::unique_ptr<DesktopTray> desktop_tray_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
