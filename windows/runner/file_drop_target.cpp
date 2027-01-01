#include "file_drop_target.h"

#include <flutter/standard_method_codec.h>
#include <ole2.h>
#include <shellapi.h>

#include <array>
#include <atomic>
#include <cwctype>
#include <string>
#include <string_view>
#include <utility>

namespace {

constexpr UINT kMaxDragPreviewPaths = 200;

constexpr std::array<std::wstring_view, 20> kSupportedDropExtensions = {
    // 音视频
    L"mp3", L"m4a", L"aac", L"wav", L"flac", L"ogg", L"opus", L"mp4", L"mkv",
    L"mov", L"webm", L"avi", L"flv",
    // 阅读文档
    L"txt", L"md", L"markdown", L"epub", L"pdf", L"html", L"htm",
};

bool IsSupportedDropPath(const std::wstring& path) {
  if (path.empty()) return false;
  const DWORD attrs = ::GetFileAttributesW(path.c_str());
  if (attrs != INVALID_FILE_ATTRIBUTES &&
      (attrs & FILE_ATTRIBUTE_DIRECTORY) != 0) {
    return false;
  }
  const size_t sep = path.find_last_of(L"\\/");
  const size_t dot = path.find_last_of(L'.');
  if (dot == std::wstring::npos ||
      (sep != std::wstring::npos && dot < sep) ||
      dot + 1 >= path.size()) {
    return false;
  }
  std::wstring ext = path.substr(dot + 1);
  for (wchar_t& ch : ext) {
    ch = static_cast<wchar_t>(std::towlower(ch));
  }
  for (const auto supported : kSupportedDropExtensions) {
    if (ext == supported) return true;
  }
  return false;
}

bool HasFileDropFormat(IDataObject* data_object) {
  if (data_object == nullptr) return false;
  FORMATETC fmt = {CF_HDROP, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL};
  return data_object->QueryGetData(&fmt) == S_OK;
}

struct ExtractedDropData {
  flutter::EncodableList paths;
  bool has_supported = false;
};

ExtractedDropData ExtractDropDataFromDataObject(IDataObject* data_object,
                                                UINT max_count) {
  ExtractedDropData result;
  if (data_object == nullptr) return result;

  FORMATETC fmt = {CF_HDROP, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL};
  STGMEDIUM stg = {};
  if (FAILED(data_object->GetData(&fmt, &stg))) {
    return result;
  }
  if (stg.tymed == TYMED_HGLOBAL && stg.hGlobal != nullptr) {
    HDROP hdrop = static_cast<HDROP>(::GlobalLock(stg.hGlobal));
    if (hdrop != nullptr) {
      UINT count = ::DragQueryFileW(hdrop, 0xFFFFFFFF, nullptr, 0);
      if (max_count > 0 && count > max_count) {
        count = max_count;
      }
      result.paths.reserve(count);
      for (UINT i = 0; i < count; ++i) {
        const UINT length = ::DragQueryFileW(hdrop, i, nullptr, 0);
        if (length == 0) continue;
        std::wstring wide_path(length + 1, L'\0');
        ::DragQueryFileW(hdrop, i, wide_path.data(), length + 1);
        wide_path.resize(length);
        if (!IsSupportedDropPath(wide_path)) continue;
        result.has_supported = true;
        const int utf8_len = ::WideCharToMultiByte(
            CP_UTF8, 0, wide_path.data(), static_cast<int>(wide_path.size()),
            nullptr, 0, nullptr, nullptr);
        if (utf8_len > 0) {
          std::string utf8_path(utf8_len, '\0');
          ::WideCharToMultiByte(
              CP_UTF8, 0, wide_path.data(), static_cast<int>(wide_path.size()),
              utf8_path.data(), utf8_len, nullptr, nullptr);
          result.paths.emplace_back(std::move(utf8_path));
        }
      }
      ::GlobalUnlock(stg.hGlobal);
    }
  }
  // 切勿对 IDataObject 返回的 HGLOBAL 调用 DragFinish，应由 ReleaseStgMedium 释放。
  ::ReleaseStgMedium(&stg);
  return result;
}

DWORD PickDropEffect(DWORD allowed_effects, bool has_files) {
  if (!has_files) return DROPEFFECT_NONE;
  if ((allowed_effects & DROPEFFECT_COPY) != 0) return DROPEFFECT_COPY;
  if ((allowed_effects & DROPEFFECT_LINK) != 0) return DROPEFFECT_LINK;
  if ((allowed_effects & DROPEFFECT_MOVE) != 0) return DROPEFFECT_MOVE;
  return DROPEFFECT_NONE;
}

}  // namespace

class FileDropBridge::DropTarget final : public IDropTarget {
 public:
  explicit DropTarget(FileDropBridge* bridge) : bridge_(bridge) {}

  void DetachBridge() { bridge_ = nullptr; }
  void ResetEntered() { entered_ = false; }

  // IUnknown
  IFACEMETHODIMP QueryInterface(REFIID riid, void** ppv) override {
    if (ppv == nullptr) return E_POINTER;
    if (riid == IID_IUnknown || riid == IID_IDropTarget) {
      *ppv = static_cast<IDropTarget*>(this);
      AddRef();
      return S_OK;
    }
    *ppv = nullptr;
    return E_NOINTERFACE;
  }

  IFACEMETHODIMP_(ULONG) AddRef() override {
    return static_cast<ULONG>(ref_count_.fetch_add(1) + 1);
  }

  IFACEMETHODIMP_(ULONG) Release() override {
    const LONG remaining = ref_count_.fetch_sub(1) - 1;
    if (remaining == 0) {
      delete this;
    }
    return static_cast<ULONG>(remaining);
  }

  // IDropTarget
  IFACEMETHODIMP DragEnter(IDataObject* data_object, DWORD key_state,
                           POINTL pt, DWORD* effect) override {
    (void)key_state;
    (void)pt;
    const bool has_format = HasFileDropFormat(data_object);
    ExtractedDropData data;
    if (has_format) {
      data = ExtractDropDataFromDataObject(data_object, kMaxDragPreviewPaths);
    }
    last_effect_ = effect != nullptr
                       ? PickDropEffect(*effect, data.has_supported)
                       : DROPEFFECT_NONE;
    if (effect != nullptr) {
      *effect = last_effect_;
    }
    if (data.has_supported && bridge_ != nullptr) {
      entered_ = true;
      bridge_->HandleDragEnter(std::move(data.paths));
    } else {
      entered_ = false;
    }
    return S_OK;
  }

  IFACEMETHODIMP DragOver(DWORD key_state, POINTL pt, DWORD* effect) override {
    (void)key_state;
    (void)pt;
    if (effect != nullptr) {
      *effect = last_effect_ & *effect;
      if (*effect == DROPEFFECT_NONE && last_effect_ != DROPEFFECT_NONE) {
        *effect = last_effect_;
      }
    }
    return S_OK;
  }

  IFACEMETHODIMP DragLeave() override {
    last_effect_ = DROPEFFECT_NONE;
    if (entered_ && bridge_ != nullptr) {
      entered_ = false;
      bridge_->HandleDragLeave();
    } else {
      entered_ = false;
    }
    return S_OK;
  }

  IFACEMETHODIMP Drop(IDataObject* data_object, DWORD key_state, POINTL pt,
                      DWORD* effect) override {
    (void)key_state;
    (void)pt;
    const bool has_format = HasFileDropFormat(data_object);
    ExtractedDropData data;
    if (has_format) {
      data = ExtractDropDataFromDataObject(data_object, 0);
    }
    const DWORD resolved_effect =
        effect != nullptr ? PickDropEffect(*effect, data.has_supported)
                          : DROPEFFECT_NONE;
    if (effect != nullptr) {
      *effect = resolved_effect;
    }
    last_effect_ = DROPEFFECT_NONE;
    entered_ = false;
    if (bridge_ != nullptr) {
      if (data.has_supported) {
        bridge_->HandleDrop(std::move(data.paths));
      } else {
        bridge_->HandleDragLeave();
      }
    }
    return S_OK;
  }

 private:
  ~DropTarget() = default;

  std::atomic<LONG> ref_count_{1};
  FileDropBridge* bridge_ = nullptr;
  DWORD last_effect_ = DROPEFFECT_NONE;
  bool entered_ = false;
};

FileDropBridge::FileDropBridge(flutter::BinaryMessenger* messenger)
    : channel_(
          std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
              messenger, "bilisub_studio/file_drop",
              &flutter::StandardMethodCodec::GetInstance())) {}

FileDropBridge::~FileDropBridge() { Detach(); }

bool FileDropBridge::AttachWindow(HWND hwnd) {
  if (hwnd == nullptr || !::IsWindow(hwnd)) return false;
  for (const auto& entry : targets_) {
    if (entry.hwnd == hwnd) return true;
  }

  auto* target = new DropTarget(this);
  const HRESULT hr = ::RegisterDragDrop(hwnd, target);
  if (FAILED(hr)) {
    target->DetachBridge();
    target->Release();
    return false;
  }
  targets_.push_back(RegisteredTarget{hwnd, target});
  return true;
}

void FileDropBridge::Detach() {
  for (auto& entry : targets_) {
    if (entry.target != nullptr) {
      entry.target->DetachBridge();
    }
    if (entry.hwnd != nullptr && ::IsWindow(entry.hwnd)) {
      ::RevokeDragDrop(entry.hwnd);
    }
    if (entry.target != nullptr) {
      entry.target->Release();
    }
  }
  targets_.clear();
  drag_depth_ = 0;
}

void FileDropBridge::NotifyFilesDropped(flutter::EncodableList paths) {
  if (!channel_ || paths.empty()) return;
  channel_->InvokeMethod(
      "onFilesDropped",
      std::make_unique<flutter::EncodableValue>(std::move(paths)));
}

flutter::EncodableList FileDropBridge::ExtractPathsFromHdrop(HDROP hdrop,
                                                             UINT max_count) {
  flutter::EncodableList paths;
  if (hdrop == nullptr) return paths;

  UINT count = ::DragQueryFileW(hdrop, 0xFFFFFFFF, nullptr, 0);
  if (max_count > 0 && count > max_count) {
    count = max_count;
  }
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
  return paths;
}

void FileDropBridge::HandleDragEnter(flutter::EncodableList paths) {
  drag_depth_++;
  if (drag_depth_ == 1 && channel_) {
    channel_->InvokeMethod(
        "onDragEnter",
        std::make_unique<flutter::EncodableValue>(std::move(paths)));
  }
}

void FileDropBridge::HandleDragLeave() {
  if (drag_depth_ > 0) {
    drag_depth_--;
  }
  if (drag_depth_ == 0 && channel_) {
    channel_->InvokeMethod("onDragLeave", nullptr);
  }
}

void FileDropBridge::HandleDrop(flutter::EncodableList paths) {
  drag_depth_ = 0;
  for (auto& entry : targets_) {
    if (entry.target != nullptr) {
      entry.target->ResetEntered();
    }
  }
  if (channel_) {
    channel_->InvokeMethod("onDragLeave", nullptr);
  }
  NotifyFilesDropped(std::move(paths));
}
