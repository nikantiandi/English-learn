#ifndef RUNNER_SAPI_PRONOUNCER_H_
#define RUNNER_SAPI_PRONOUNCER_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>
#include <sapi.h>

#include <atomic>
#include <condition_variable>
#include <deque>
#include <memory>
#include <mutex>
#include <string>
#include <thread>

/// 原生 Windows SAPI5 单词朗读通道（独立 STA 后台线程初始化 COM 与枚举语音，不阻塞 UI 线程）。
class SapiPronouncer {
 public:
  explicit SapiPronouncer(flutter::BinaryMessenger* messenger);
  ~SapiPronouncer();

  SapiPronouncer(const SapiPronouncer&) = delete;
  SapiPronouncer& operator=(const SapiPronouncer&) = delete;

 private:
  struct Command {
    enum class Kind { kSpeak, kStop, kIsSpeaking };

    Kind kind = Kind::kStop;
    std::string text;
    double rate = 0.95;
    std::string locale = "en-US";
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result;
  };

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void EnsureWorkerStartedLocked();
  void WorkerLoop();

  // 以下方法仅在 STA 后台工作线程内调用。
  bool EnsureVoiceOnWorker();
  void SelectEnglishVoiceOnWorker(unsigned long target_lcid);
  bool SpeakOnWorker(const std::string& utf8_text,
                     double rate,
                     const std::string& locale);
  bool StopOnWorker();
  bool IsSpeakingOnWorker();

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;

  std::mutex mutex_;
  std::condition_variable cv_;
  std::deque<Command> queue_;
  std::thread worker_thread_;
  bool worker_started_ = false;
  bool shutting_down_ = false;

  std::atomic<bool> speech_active_{false};

  // 仅由 STA 工作线程独占访问。
  ISpVoice* voice_ = nullptr;
  ULONGLONG last_init_fail_tick_ = 0;
  unsigned long selected_lcid_ = 0;
  unsigned long attempted_lcid_ = 0;
};

#endif  // RUNNER_SAPI_PRONOUNCER_H_
