#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

namespace {

constexpr wchar_t kSingleInstanceMutexName[] =
    L"EnglishLearnStudioSingleInstanceMutex";
constexpr wchar_t kWindowTitle[] = L"English-learn · BiliSub Studio";
constexpr wchar_t kLegacyWindowTitle[] = L"BiliSub Studio · 英语精听";

void FocusExistingWindow() {
  HWND existing = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", kWindowTitle);
  if (existing == nullptr) {
    existing = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", kLegacyWindowTitle);
  }
  if (existing != nullptr) {
    if (::IsIconic(existing)) {
      ::ShowWindow(existing, SW_RESTORE);
    }
    ::SetForegroundWindow(existing);
  }
}

/// 在系统错误报告接管前，把原生异常写进用户目录，方便下次定位闪退。
LONG WINAPI LogNativeCrash(EXCEPTION_POINTERS* info) {
  if (info == nullptr || info->ExceptionRecord == nullptr) {
    return EXCEPTION_CONTINUE_SEARCH;
  }
  wchar_t appdata[MAX_PATH] = {};
  if (::GetEnvironmentVariableW(L"APPDATA", appdata, MAX_PATH) == 0) {
    return EXCEPTION_CONTINUE_SEARCH;
  }

  wchar_t parent[MAX_PATH * 2] = {};
  wchar_t directory[MAX_PATH * 2] = {};
  wchar_t path[MAX_PATH * 2] = {};
  ::wsprintfW(parent, L"%s\\English-learn", appdata);
  ::wsprintfW(directory, L"%s\\logs", parent);
  ::CreateDirectoryW(parent, nullptr);
  ::CreateDirectoryW(directory, nullptr);
  ::wsprintfW(path, L"%s\\native-crash.log", directory);

  HANDLE file = ::CreateFileW(path, FILE_APPEND_DATA, FILE_SHARE_READ, nullptr,
                              OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (file != INVALID_HANDLE_VALUE) {
    char line[256] = {};
    const int length = ::wsprintfA(
        line, "exception=0x%08lX address=%p\r\n",
        info->ExceptionRecord->ExceptionCode,
        info->ExceptionRecord->ExceptionAddress);
    DWORD written = 0;
    ::WriteFile(file, line, static_cast<DWORD>(length), &written, nullptr);
    ::CloseHandle(file);
  }

  // 继续交给 Windows 错误报告，保留系统事件日志和转储。
  return EXCEPTION_CONTINUE_SEARCH;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  ::SetUnhandledExceptionFilter(LogNativeCrash);

  // 单实例保护：避免同时运行两个窗口并发写入本地 SQLite 与 JSON 状态。
  HANDLE single_instance_mutex =
      ::CreateMutexW(nullptr, FALSE, kSingleInstanceMutexName);
  if (single_instance_mutex != nullptr &&
      ::GetLastError() == ERROR_ALREADY_EXISTS) {
    FocusExistingWindow();
    ::CloseHandle(single_instance_mutex);
    return EXIT_SUCCESS;
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  // Diagnostic escape hatch for comparing renderer resize behavior on this
  // machine. Normal launches keep the engine default (Impeller).
  wchar_t disable_impeller[8] = {};
  if (::GetEnvironmentVariableW(L"BILISUB_STUDIO_DISABLE_IMPELLER",
                                disable_impeller, 8) > 0) {
    project.set_impeller_switch(flutter::ImpellerSwitch::Disabled);
  }

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);

  // Win32Window::Create 会按窗口 DPI 放大尺寸与坐标，这里先用逻辑像素
  // 算出居中位置，避免高分屏下窗口跑出屏幕。
  const double scale = static_cast<double>(::GetDpiForSystem()) / 96.0;
  const int screen_width =
      static_cast<int>(::GetSystemMetrics(SM_CXSCREEN) / scale);
  const int screen_height =
      static_cast<int>(::GetSystemMetrics(SM_CYSCREEN) / scale);
  int width = screen_width - 120;
  int height = screen_height - 120;
  if (width > 1440) width = 1440;
  if (height > 900) height = 900;
  if (width < 1024) width = 1024;
  if (height < 680) height = 680;
  int origin_x = (screen_width - width) / 2;
  int origin_y = (screen_height - height) / 2;
  if (origin_x < 0) origin_x = 0;
  if (origin_y < 0) origin_y = 0;

  Win32Window::Size size(width, height);
  Win32Window::Point origin(origin_x, origin_y);
  if (!window.Create(kWindowTitle, origin, size)) {
    if (single_instance_mutex != nullptr) {
      ::CloseHandle(single_instance_mutex);
    }
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  if (single_instance_mutex != nullptr) {
    ::CloseHandle(single_instance_mutex);
  }
  return EXIT_SUCCESS;
}
