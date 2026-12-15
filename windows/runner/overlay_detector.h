#ifndef RUNNER_OVERLAY_DETECTOR_H_
#define RUNNER_OVERLAY_DETECTOR_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>

/// 运行期只读检测当前进程是否被常见游戏覆层/加速工具（如游戏加加、RTSS 等）
/// 注入了图形 Hook DLL，供界面向用户展示排除引导提示。
class OverlayDetector {
 public:
  explicit OverlayDetector(flutter::BinaryMessenger* messenger);
  ~OverlayDetector();

  OverlayDetector(const OverlayDetector&) = delete;
  OverlayDetector& operator=(const OverlayDetector&) = delete;

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  flutter::EncodableList DetectInjectedOverlays() const;

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};

#endif  // RUNNER_OVERLAY_DETECTOR_H_
