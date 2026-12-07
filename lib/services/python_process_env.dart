import 'dart:io';

import '../models.dart';

const _proxyEnvKeys = <String>[
  'HTTP_PROXY',
  'HTTPS_PROXY',
  'ALL_PROXY',
  'http_proxy',
  'https_proxy',
  'all_proxy',
];

/// 为 BiliSub Python 子进程构造最小化、可预测的环境变量。
///
/// - 自定义代理只通过 `ENGLISH_LEARN_PROXY_URL` 传递，不再覆盖全局
///   `HTTP_PROXY`/`HTTPS_PROXY`，避免破坏国内直连、本地 LLM 和 SOCKS5 回退；
/// - 显式直连模式（[ProxyMode.none]）主动清理继承的系统代理变量；
/// - 仅在需要 LLM 的调用中注入 `DEEPSEEK_API_KEY`。
Map<String, String> buildPythonProcessEnvironment({
  Map<String, String>? baseEnvironment,
  String? configPath,
  String? apiKey,
  bool includeApiKey = true,
  String? proxyUrl,
  ProxyMode? proxyMode,
  bool setDefaultHfEndpoint = false,
}) {
  final environment = Map<String, String>.from(
    baseEnvironment ?? Platform.environment,
  )
    ..['PYTHONIOENCODING'] = 'utf-8'
    ..['PYTHONUTF8'] = '1';

  final trimmedConfigPath = configPath?.trim() ?? '';
  if (trimmedConfigPath.isNotEmpty) {
    environment['ENGLISH_LEARN_CONFIG_PATH'] = trimmedConfigPath;
  }

  if (setDefaultHfEndpoint) {
    environment.putIfAbsent('HF_ENDPOINT', () => 'https://hf-mirror.com');
  }

  environment.remove('DEEPSEEK_API_KEY');
  final trimmedKey = apiKey?.trim() ?? '';
  if (includeApiKey && trimmedKey.isNotEmpty) {
    environment['DEEPSEEK_API_KEY'] = trimmedKey;
  }

  environment.remove('ENGLISH_LEARN_PROXY_URL');
  if (proxyMode == ProxyMode.none) {
    for (final key in _proxyEnvKeys) {
      environment.remove(key);
    }
  } else {
    final trimmedProxy = proxyUrl?.trim() ?? '';
    if (trimmedProxy.isNotEmpty) {
      environment['ENGLISH_LEARN_PROXY_URL'] = trimmedProxy;
    }
  }

  return environment;
}
