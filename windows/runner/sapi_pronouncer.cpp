#include "sapi_pronouncer.h"

#include <flutter/standard_method_codec.h>

#include <algorithm>
#include <cmath>
#include <cwchar>
#include <string>

namespace {

constexpr char kChannelName[] = "bilisub_studio/pronunciation";

std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) {
    return {};
  }
  const int required = ::MultiByteToWideChar(
      CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), nullptr, 0);
  if (required <= 0) {
    return {};
  }
  std::wstring wide(static_cast<size_t>(required), L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                        wide.data(), required);
  return wide;
}

/// 从 SAPI 语音属性的 Language 字段（如 "409"、"809"、"409;9"）解析主语言 ID。
/// 英语主语言 ID（LANG_ENGLISH）为 0x09，美式英语（en-US）为 0x0409。
unsigned long ParsePrimaryLcid(const wchar_t* value) {
  if (value == nullptr || *value == L'\0') {
    return 0;
  }
  wchar_t* end = nullptr;
  return std::wcstoul(value, &end, 16);
}

/// 将 BCP-47 英文区域代码（如 "en-US"、"en-GB"）映射为 Windows LCID。
unsigned long LocaleToLcid(const std::string& locale) {
  std::string lower;
  lower.reserve(locale.size());
  for (unsigned char ch : locale) {
    if (ch >= 'A' && ch <= 'Z') {
      lower.push_back(static_cast<char>(ch - 'A' + 'a'));
    } else {
      lower.push_back(static_cast<char>(ch));
    }
  }
  if (lower == "en-gb" || lower == "en_gb" || lower == "uk") {
    return 0x0809;
  }
  return 0x0409;
}

}  // namespace

SapiPronouncer::SapiPronouncer(flutter::BinaryMessenger* messenger) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, kChannelName, &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleMethodCall(call, std::move(result)); });
}

SapiPronouncer::~SapiPronouncer() {
  if (channel_) {
    channel_->SetMethodCallHandler(nullptr);
    channel_.reset();
  }
  if (voice_ != nullptr) {
    voice_->Speak(L"", SPF_ASYNC | SPF_PURGEBEFORESPEAK, nullptr);
    voice_->Release();
    voice_ = nullptr;
  }
}

void SapiPronouncer::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();
  if (method == "speak") {
    const std::string* text = nullptr;
    double rate = 0.95;
    std::string locale = "en-US";
    if (const auto* arguments =
            std::get_if<flutter::EncodableMap>(call.arguments())) {
      const auto text_it = arguments->find(flutter::EncodableValue("text"));
      if (text_it != arguments->end() &&
          std::holds_alternative<std::string>(text_it->second)) {
        text = &std::get<std::string>(text_it->second);
      }
      const auto rate_it = arguments->find(flutter::EncodableValue("rate"));
      if (rate_it != arguments->end() &&
          std::holds_alternative<double>(rate_it->second)) {
        rate = std::get<double>(rate_it->second);
      }
      const auto locale_it = arguments->find(flutter::EncodableValue("locale"));
      if (locale_it != arguments->end() &&
          std::holds_alternative<std::string>(locale_it->second)) {
        locale = std::get<std::string>(locale_it->second);
      }
    } else {
      text = std::get_if<std::string>(call.arguments());
    }
    if (text == nullptr || text->empty()) {
      result->Success(flutter::EncodableValue(false));
      return;
    }
    result->Success(flutter::EncodableValue(Speak(*text, rate, locale)));
    return;
  }
  if (method == "isSpeaking") {
    result->Success(flutter::EncodableValue(IsSpeaking()));
    return;
  }
  if (method == "stop") {
    result->Success(flutter::EncodableValue(Stop()));
    return;
  }
  result->NotImplemented();
}

bool SapiPronouncer::EnsureVoice() {
  if (voice_ != nullptr) {
    return true;
  }
  const ULONGLONG now = ::GetTickCount64();
  if (last_init_fail_tick_ != 0 && (now - last_init_fail_tick_) < 30000) {
    return false;
  }

  ISpVoice* created = nullptr;
  const HRESULT hr = ::CoCreateInstance(
      CLSID_SpVoice, nullptr, CLSCTX_ALL, IID_ISpVoice,
      reinterpret_cast<void**>(&created));
  if (FAILED(hr) || created == nullptr) {
    last_init_fail_tick_ = now;
    return false;
  }
  last_init_fail_tick_ = 0;
  voice_ = created;
  SelectEnglishVoice(0x0409);
  voice_->SetRate(-1);
  return true;
}

void SapiPronouncer::SelectEnglishVoice(unsigned long target_lcid) {
  if (voice_ == nullptr) {
    return;
  }
  if (selected_lcid_ == target_lcid || attempted_lcid_ == target_lcid) {
    return;
  }
  attempted_lcid_ = target_lcid;

  ISpObjectTokenCategory* category = nullptr;
  HRESULT hr = ::CoCreateInstance(
      CLSID_SpObjectTokenCategory, nullptr, CLSCTX_ALL,
      IID_ISpObjectTokenCategory, reinterpret_cast<void**>(&category));
  if (FAILED(hr) || category == nullptr) {
    return;
  }

  hr = category->SetId(SPCAT_VOICES, FALSE);
  IEnumSpObjectTokens* tokens = nullptr;
  if (SUCCEEDED(hr)) {
    hr = category->EnumTokens(nullptr, nullptr, &tokens);
  }
  category->Release();
  if (FAILED(hr) || tokens == nullptr) {
    return;
  }

  ISpObjectToken* preferred = nullptr;
  ISpObjectToken* fallback_english = nullptr;
  ISpObjectToken* token = nullptr;
  ULONG fetched = 0;
  while (tokens->Next(1, &token, &fetched) == S_OK && fetched == 1) {
    ISpDataKey* attrs = nullptr;
    if (SUCCEEDED(token->OpenKey(L"Attributes", &attrs)) && attrs != nullptr) {
      wchar_t* lang = nullptr;
      if (SUCCEEDED(attrs->GetStringValue(L"Language", &lang)) &&
          lang != nullptr) {
        const unsigned long lcid = ParsePrimaryLcid(lang);
        ::CoTaskMemFree(lang);
        if (lcid == target_lcid) {
          if (preferred != nullptr) {
            preferred->Release();
          }
          preferred = token;
          token = nullptr;
          attrs->Release();
          break;
        }
        if ((lcid & 0x3FF) == 0x09 && fallback_english == nullptr) {
          fallback_english = token;
          token = nullptr;
        }
      }
      attrs->Release();
    }
    if (token != nullptr) {
      token->Release();
      token = nullptr;
    }
  }
  tokens->Release();

  ISpObjectToken* chosen = preferred != nullptr ? preferred : fallback_english;
  if (chosen != nullptr && SUCCEEDED(voice_->SetVoice(chosen))) {
    selected_lcid_ = target_lcid;
  }
  if (preferred != nullptr) {
    preferred->Release();
  }
  if (fallback_english != nullptr) {
    fallback_english->Release();
  }
}

bool SapiPronouncer::Speak(const std::string& utf8_text,
                           double rate,
                           const std::string& locale) {
  if (!EnsureVoice()) {
    return false;
  }
  const std::wstring wide = Utf8ToWide(utf8_text);
  if (wide.empty()) {
    return false;
  }
  SelectEnglishVoice(LocaleToLcid(locale));
  const int sapi_rate = std::clamp(
      static_cast<int>(std::lround((rate - 1.0) * 20.0)), -10, 10);
  voice_->SetRate(sapi_rate);
  speech_active_ = true;
  const HRESULT hr = voice_->Speak(
      wide.c_str(), SPF_ASYNC | SPF_PURGEBEFORESPEAK | SPF_IS_NOT_XML, nullptr);
  if (FAILED(hr)) {
    speech_active_ = false;
  }
  return SUCCEEDED(hr);
}

bool SapiPronouncer::Stop() {
  speech_active_ = false;
  if (voice_ == nullptr) {
    return true;
  }
  const HRESULT hr =
      voice_->Speak(L"", SPF_ASYNC | SPF_PURGEBEFORESPEAK, nullptr);
  return SUCCEEDED(hr);
}

bool SapiPronouncer::IsSpeaking() {
  if (!speech_active_ || voice_ == nullptr) {
    speech_active_ = false;
    return false;
  }
  SPVOICESTATUS status{};
  const HRESULT hr = voice_->GetStatus(&status, nullptr);
  if (FAILED(hr)) {
    speech_active_ = false;
    return false;
  }
  if (status.dwRunningState == SPRS_IS_SPEAKING) {
    return true;
  }
  speech_active_ = false;
  return false;
}
