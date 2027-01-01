#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <strsafe.h>
#include <windows.h>

#include <cstdint>
#include <cwchar>

#include "flutter_window.h"
#include "utils.h"

// 声明不接受 RTSS（RivaTuner Statistics Server）等游戏覆层挂钩，
// 避免按需渲染的桌面窗口被误判为游戏并触发 OSD 卡顿。
extern "C" __declspec(dllexport) DWORD RTSSHooksCompatibility = 0x00000000;

namespace {

constexpr wchar_t kSingleInstanceMutexName[] =
    L"EnglishLearnStudioSingleInstanceMutex";
HANDLE g_single_instance_mutex = nullptr;
constexpr wchar_t kWindowTitle[] = L"English-learn · BiliSub Studio";
constexpr wchar_t kWindowTitleBase[] = L"English-learn";
constexpr wchar_t kWindowTitlePrefix[] = L"English-learn · ";
constexpr wchar_t kLegacyWindowTitle[] = L"BiliSub Studio · 英语精听";

BOOL CALLBACK FindExistingAppWindowProc(HWND hwnd, LPARAM lparam) {
  wchar_t class_name[64] = {};
  if (::GetClassNameW(hwnd, class_name, _countof(class_name)) == 0) {
    return TRUE;
  }
  if (std::wcscmp(class_name, L"FLUTTER_RUNNER_WIN32_WINDOW") != 0) {
    return TRUE;
  }
  wchar_t title[256] = {};
  if (::GetWindowTextW(hwnd, title, _countof(title)) > 0) {
    if (std::wcscmp(title, kWindowTitleBase) == 0 ||
        std::wcsncmp(title, kWindowTitlePrefix,
                     _countof(kWindowTitlePrefix) - 1) == 0 ||
        std::wcscmp(title, kLegacyWindowTitle) == 0) {
      *reinterpret_cast<HWND*>(lparam) = hwnd;
      return FALSE;
    }
  }
  return TRUE;
}

void FocusExistingWindow() {
  HWND existing = nullptr;
  ::EnumWindows(FindExistingAppWindowProc, reinterpret_cast<LPARAM>(&existing));
  if (existing != nullptr) {
    const UINT wake_msg =
        ::RegisterWindowMessageW(DesktopTray::kWakeExistingWindowMessageName);
    if (wake_msg != 0) {
      ::PostMessageW(existing, wake_msg, 0, 0);
    }
    if (!::IsWindowVisible(existing)) {
      ::ShowWindow(existing,
                   ::IsZoomed(existing) ? SW_SHOWMAXIMIZED : SW_SHOWNORMAL);
    } else if (::IsIconic(existing)) {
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
  if (FAILED(::StringCchPrintfW(parent, _countof(parent), L"%s\\English-learn",
                                appdata)) ||
      FAILED(::StringCchPrintfW(directory, _countof(directory), L"%s\\logs",
                                parent)) ||
      FAILED(::StringCchPrintfW(path, _countof(path), L"%s\\native-crash.log",
                                directory))) {
    return EXCEPTION_CONTINUE_SEARCH;
  }
  ::CreateDirectoryW(parent, nullptr);
  ::CreateDirectoryW(directory, nullptr);

  HANDLE file = ::CreateFileW(path, FILE_APPEND_DATA, FILE_SHARE_READ, nullptr,
                              OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (file != INVALID_HANDLE_VALUE) {
    SYSTEMTIME st = {};
    ::GetLocalTime(&st);

    void* const addr = info->ExceptionRecord->ExceptionAddress;
    HMODULE module = nullptr;
    wchar_t module_path[MAX_PATH] = {};
    const wchar_t* module_name = L"unknown";
    uintptr_t offset = 0;
    if (::GetModuleHandleExW(
            GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS |
                GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
            static_cast<LPCWSTR>(addr), &module) &&
        module != nullptr) {
      offset = reinterpret_cast<uintptr_t>(addr) -
               reinterpret_cast<uintptr_t>(module);
      if (::GetModuleFileNameW(module, module_path, _countof(module_path)) >
          0) {
        const wchar_t* slash = std::wcsrchr(module_path, L'\\');
        module_name = slash != nullptr ? slash + 1 : module_path;
      }
    }

    char module_utf8[MAX_PATH * 3] = {};
    const int converted = ::WideCharToMultiByte(
        CP_UTF8, 0, module_name, -1, module_utf8,
        static_cast<int>(_countof(module_utf8)), nullptr, nullptr);
    if (converted <= 0) {
      ::StringCchCopyA(module_utf8, _countof(module_utf8), "unknown");
    } else {
      module_utf8[_countof(module_utf8) - 1] = '\0';
    }

    char line[512] = {};
    size_t remaining = 0;
    if (SUCCEEDED(::StringCchPrintfExA(
            line, _countof(line), nullptr, &remaining, 0,
            "%04u-%02u-%02uT%02u:%02u:%02u.%03u exception=0x%08lX "
            "address=%p module=%s+0x%Ix\r\n",
            st.wYear, st.wMonth, st.wDay, st.wHour, st.wMinute, st.wSecond,
            st.wMilliseconds, info->ExceptionRecord->ExceptionCode, addr,
            module_utf8, offset))) {
      const DWORD length = static_cast<DWORD>(_countof(line) - remaining);
      DWORD written = 0;
      ::WriteFile(file, line, length, &written, nullptr);
    }
    ::CloseHandle(file);
  }

  // 继续交给 Windows 错误报告，保留系统事件日志和转储。
  return EXCEPTION_CONTINUE_SEARCH;
}

}  // namespace

void ReleaseSingleInstanceMutex() {
  if (g_single_instance_mutex != nullptr) {
    ::CloseHandle(g_single_instance_mutex);
    g_single_instance_mutex = nullptr;
  }
}

bool ReacquireSingleInstanceMutex() {
  if (g_single_instance_mutex != nullptr) {
    return true;
  }
  HANDLE handle = ::CreateMutexW(nullptr, FALSE, kSingleInstanceMutexName);
  if (handle == nullptr) {
    return false;
  }
  if (::GetLastError() == ERROR_ALREADY_EXISTS) {
    ::CloseHandle(handle);
    return false;
  }
  g_single_instance_mutex = handle;
  return true;
}

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  ::SetUnhandledExceptionFilter(LogNativeCrash);

  // 单实例保护：避免同时运行两个窗口并发写入本地 SQLite 与 JSON 状态。
  g_single_instance_mutex =
      ::CreateMutexW(nullptr, FALSE, kSingleInstanceMutexName);
  if (g_single_instance_mutex != nullptr &&
      ::GetLastError() == ERROR_ALREADY_EXISTS) {
    FocusExistingWindow();
    ReleaseSingleInstanceMutex();
    return EXIT_SUCCESS;
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM/OLE (required for RegisterDragDrop / IDropTarget as well
  // as plugins and SAPI5).
  const HRESULT ole_hr = ::OleInitialize(nullptr);

  // 屏蔽全局 Vulkan 隐式层（游戏加加、录屏/FPS 覆层常通过注册表隐式层自动注入），
  // 避免其介入 Impeller 渲染管线导致掉帧卡顿；外部显式设置该变量时保留外部值。
  if (::GetEnvironmentVariableW(L"VK_LOADER_LAYERS_DISABLE", nullptr, 0) == 0) {
    ::SetEnvironmentVariableW(L"VK_LOADER_LAYERS_DISABLE", L"~implicit~");
  }

  flutter::DartProject project(L"data");

  // 桌面阅读/精听软件无需独显，优先选择低功耗核显以省电并降低被游戏加速工具误判的概率；
  // 无核显（如单独显台式机）时引擎会自动回退到独显。
  project.set_gpu_preference(flutter::GpuPreference::LowPowerPreference);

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

  // Win32Window::Create 会按窗口 DPI 放大尺寸与坐标，这里按主屏可用工作区（扣除任务栏）
  // 折算逻辑像素尺寸并钳位，避免 1080p @ 150%/175% 高缩放下窗口被任务栏截断或跑出屏幕。
  const double scale = static_cast<double>(::GetDpiForSystem()) / 96.0;
  RECT work_area = {};
  int work_left = 0;
  int work_top = 0;
  int work_width = static_cast<int>(::GetSystemMetrics(SM_CXSCREEN) / scale);
  int work_height = static_cast<int>(::GetSystemMetrics(SM_CYSCREEN) / scale);
  if (::SystemParametersInfoW(SPI_GETWORKAREA, 0, &work_area, 0)) {
    work_left = static_cast<int>(work_area.left / scale);
    work_top = static_cast<int>(work_area.top / scale);
    work_width =
        static_cast<int>((work_area.right - work_area.left) / scale);
    work_height =
        static_cast<int>((work_area.bottom - work_area.top) / scale);
  }
  const int margin_x = work_width >= 1120 ? 120 : 32;
  const int margin_y = work_height >= 700 ? 100 : 24;
  int width = work_width - margin_x;
  int height = work_height - margin_y;
  if (width > 1440) width = 1440;
  if (height > 900) height = 900;
  if (width < 960) width = 960;
  if (height < 560) height = 560;
  if (work_width > 0 && width > work_width) width = work_width;
  if (work_height > 0 && height > work_height) height = work_height;
  int origin_x = work_left + (work_width - width) / 2;
  int origin_y = work_top + (work_height - height) / 2;
  if (origin_x < work_left) origin_x = work_left;
  if (origin_y < work_top) origin_y = work_top;

  Win32Window::Size size(width, height);
  Win32Window::Point origin(origin_x, origin_y);
  if (!window.Create(kWindowTitle, origin, size)) {
    ReleaseSingleInstanceMutex();
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  if (SUCCEEDED(ole_hr)) {
    ::OleUninitialize();
  }
  ReleaseSingleInstanceMutex();
  return EXIT_SUCCESS;
}
