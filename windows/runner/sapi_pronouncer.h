#ifndef RUNNER_SAPI_PRONOUNCER_H_
#define RUNNER_SAPI_PRONOUNCER_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>
#include <sapi.h>

#include <memory>
#include <string>

/// 原生 Windows SAPI5 单词朗读通道（零子进程、零冷启动、随时打断重播）。
class SapiPronouncer {
 public:
  explicit SapiPronouncer(flutter::BinaryMessenger* messenger);
  ~SapiPronouncer();

  SapiPronouncer(const SapiPronouncer&) = delete;
  SapiPronouncer& operator=(const SapiPronouncer&) = delete;

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  bool EnsureVoice();
  void SelectEnglishVoice(unsigned long target_lcid);
  bool Speak(const std::string& utf8_text,
             double rate,
             const std::string& locale);
  bool Stop();
  bool IsSpeaking();

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  ISpVoice* voice_ = nullptr;
  ULONGLONG last_init_fail_tick_ = 0;
  bool speech_active_ = false;
  unsigned long selected_lcid_ = 0;
  unsigned long attempted_lcid_ = 0;
};

#endif  // RUNNER_SAPI_PRONOUNCER_H_
