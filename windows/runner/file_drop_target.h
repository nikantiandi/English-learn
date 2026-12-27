#ifndef RUNNER_FILE_DROP_TARGET_H_
#define RUNNER_FILE_DROP_TARGET_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>
#include <string>
#include <vector>

/// 原生 Windows OLE `IDropTarget` 桥接器。
/// 在保留 `WM_DROPFILES` 兜底的前提下，补充 `onDragEnter` / `onDragLeave`
/// 悬停回调，供 Flutter 界面展示「松开导入音视频 / 阅读文档」引导遮罩。
class FileDropBridge {
 public:
  explicit FileDropBridge(flutter::BinaryMessenger* messenger);
  ~FileDropBridge();

  FileDropBridge(const FileDropBridge&) = delete;
  FileDropBridge& operator=(const FileDropBridge&) = delete;

  /// 为指定窗口注册 OLE 拖放目标；成功返回 true。
  /// 可同时注册顶层窗口与 Flutter 子视图窗口，内部会合并跨窗口悬停事件。
  bool AttachWindow(HWND hwnd);

  /// 撤销所有已注册窗口的拖放目标并断开回调引用。
  void Detach();

  /// 直接派发已解析好的文件列表（供 `WM_DROPFILES` 兜底路径复用）。
  void NotifyFilesDropped(flutter::EncodableList paths);

  /// 从 `HDROP` 提取 UTF-8 文件路径；`max_count == 0` 表示不限制数量。
  static flutter::EncodableList ExtractPathsFromHdrop(HDROP hdrop,
                                                      UINT max_count = 0);

 private:
  class DropTarget;

  struct RegisteredTarget {
    HWND hwnd = nullptr;
    DropTarget* target = nullptr;
  };

  void HandleDragEnter(flutter::EncodableList paths);
  void HandleDragLeave();
  void HandleDrop(flutter::EncodableList paths);

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::vector<RegisteredTarget> targets_;
  int drag_depth_ = 0;
};

#endif  // RUNNER_FILE_DROP_TARGET_H_
