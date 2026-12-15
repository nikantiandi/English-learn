#include "overlay_detector.h"

#include <flutter/standard_method_codec.h>
#include <psapi.h>

#include <algorithm>
#include <cwchar>
#include <cwctype>
#include <iterator>
#include <string>
#include <unordered_set>
#include <vector>

namespace {

constexpr char kChannelName[] = "bilisub_studio/runtime_diagnostics";

struct OverlaySignature {
  const char* id;
  const char* display_name;
};

std::string WideToUtf8(const std::wstring& wide) {
  if (wide.empty()) {
    return {};
  }
  const int required = ::WideCharToMultiByte(
      CP_UTF8, 0, wide.data(), static_cast<int>(wide.size()), nullptr, 0,
      nullptr, nullptr);
  if (required <= 0) {
    return {};
  }
  std::string utf8(static_cast<size_t>(required), '\0');
  ::WideCharToMultiByte(CP_UTF8, 0, wide.data(), static_cast<int>(wide.size()),
                        utf8.data(), required, nullptr, nullptr);
  return utf8;
}

std::wstring ToLower(std::wstring value) {
  std::transform(value.begin(), value.end(), value.begin(),
                 [](wchar_t ch) { return static_cast<wchar_t>(::towlower(ch)); });
  return value;
}

bool StartsWith(const std::wstring& value, const wchar_t* prefix) {
  const size_t prefix_len = std::wcslen(prefix);
  return value.size() >= prefix_len && value.compare(0, prefix_len, prefix) == 0;
}

bool Contains(const std::wstring& value, const wchar_t* needle) {
  return value.find(needle) != std::wstring::npos;
}

bool IsSystemDirectoryPath(const std::wstring& lower_path) {
  return Contains(lower_path, L"\\windows\\system32\\") ||
         Contains(lower_path, L"\\windows\\syswow64\\") ||
         Contains(lower_path, L"\\windows\\winsxs\\");
}

bool MatchOverlaySignature(const std::wstring& lower_path,
                           const std::wstring& lower_name,
                           OverlaySignature* matched) {
  if (lower_name.empty() || IsSystemDirectoryPath(lower_path)) {
    return false;
  }

  // 游戏加加（GamePP）：如 GamePP_DxHook.dll、gpp-graphics-hook64.dll、
  // GPP_VKLayer64.dll，或位于 \GamePP\ 安装目录下的注入模块。
  if (Contains(lower_name, L"gamepp") || Contains(lower_path, L"\\gamepp\\") ||
      Contains(lower_path, L"\\gamepp64\\") ||
      StartsWith(lower_name, L"gpp_") || StartsWith(lower_name, L"gpp-") ||
      StartsWith(lower_name, L"gpphook")) {
    *matched = {"gamepp", "游戏加加 (GamePP)"};
    return true;
  }

  // RivaTuner Statistics Server（微星小飞机 OSD 覆层）。
  if (Contains(lower_name, L"rtsshooks") ||
      Contains(lower_name, L"rtssvklayer") ||
      Contains(lower_path, L"\\rivatuner statistics server\\")) {
    *matched = {"rtss", "RTSS (微星小飞机覆层)"};
    return true;
  }

  // Special K 游戏画质/帧率注入层。
  if (lower_name == L"specialk64.dll" || lower_name == L"specialk32.dll" ||
      lower_name == L"specialk.dll") {
    *matched = {"specialk", "Special K"};
    return true;
  }

  // ReShade 后处理画质注入层。
  if (Contains(lower_name, L"reshade")) {
    *matched = {"reshade", "ReShade"};
    return true;
  }

  // Fraps 帧率覆层。
  if (lower_name == L"fraps64.dll" || lower_name == L"fraps32.dll") {
    *matched = {"fraps", "Fraps"};
    return true;
  }

  return false;
}

}  // namespace

OverlayDetector::OverlayDetector(flutter::BinaryMessenger* messenger) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, kChannelName, &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleMethodCall(call, std::move(result)); });
}

OverlayDetector::~OverlayDetector() {
  if (channel_) {
    channel_->SetMethodCallHandler(nullptr);
    channel_.reset();
  }
}

void OverlayDetector::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (call.method_name() == "detectGameOverlays") {
    result->Success(flutter::EncodableValue(DetectInjectedOverlays()));
    return;
  }
  result->NotImplemented();
}

flutter::EncodableList OverlayDetector::DetectInjectedOverlays() const {
  flutter::EncodableList detected;
  const HANDLE process = ::GetCurrentProcess();

  std::vector<HMODULE> modules(256);
  DWORD bytes_needed = 0;
  size_t module_count = 0;
  for (int attempt = 0; attempt < 3; ++attempt) {
    const DWORD buffer_bytes =
        static_cast<DWORD>(modules.size() * sizeof(HMODULE));
    if (!::EnumProcessModules(process, modules.data(), buffer_bytes,
                              &bytes_needed)) {
      return detected;
    }
    if (bytes_needed <= buffer_bytes) {
      module_count = bytes_needed / sizeof(HMODULE);
      break;
    }
    module_count = modules.size();
    modules.resize(bytes_needed / sizeof(HMODULE) + 32);
  }
  modules.resize(module_count);

  std::unordered_set<std::string> seen_ids;
  wchar_t path_buffer[MAX_PATH * 4] = {};
  for (HMODULE module : modules) {
    if (module == nullptr) {
      continue;
    }
    const DWORD length = ::GetModuleFileNameExW(
        process, module, path_buffer,
        static_cast<DWORD>(std::size(path_buffer)));
    if (length == 0 || length >= std::size(path_buffer)) {
      continue;
    }

    const std::wstring full_path(path_buffer, length);
    const size_t slash = full_path.find_last_of(L"\\/");
    const std::wstring file_name =
        slash == std::wstring::npos ? full_path : full_path.substr(slash + 1);

    OverlaySignature signature{};
    if (!MatchOverlaySignature(ToLower(full_path), ToLower(file_name),
                               &signature)) {
      continue;
    }
    if (!seen_ids.insert(signature.id).second) {
      continue;
    }

    flutter::EncodableMap entry;
    entry[flutter::EncodableValue("id")] =
        flutter::EncodableValue(std::string(signature.id));
    entry[flutter::EncodableValue("name")] =
        flutter::EncodableValue(std::string(signature.display_name));
    entry[flutter::EncodableValue("module")] =
        flutter::EncodableValue(WideToUtf8(file_name));
    detected.push_back(flutter::EncodableValue(std::move(entry)));
  }

  return detected;
}
