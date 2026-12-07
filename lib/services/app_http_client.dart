import 'dart:io';

import '../models.dart';

const _cnDirectDomains = <String>[
  'bilibili.com',
  'b23.tv',
  'bilivideo.com',
  'hdslb.com',
  'douyin.com',
  'iesdouyin.com',
  'deepseek.com',
  'iciba.com',
  'youdao.com',
  'dict.cn',
];

bool isLocalHostName(String host) {
  final lower = host.trim().toLowerCase();
  return lower == 'localhost' ||
      lower == '127.0.0.1' ||
      lower == '::1' ||
      lower.endsWith('.localhost');
}

bool isCnDirectHostName(String host) {
  final lower = host.trim().toLowerCase();
  if (lower.isEmpty) return false;
  for (final domain in _cnDirectDomains) {
    if (lower == domain || lower.endsWith('.$domain')) {
      return true;
    }
  }
  return false;
}

/// 解析目标请求在 Dart [HttpClient.findProxy] 中应使用的代理指令。
///
/// - 本机回环地址恒定返回 `DIRECT`；
/// - `ProxyMode.none` 恒定返回 `DIRECT`；
/// - `ProxyMode.custom` 且为 HTTP/HTTPS 代理时返回 `PROXY host:port`（若开启国内直连且命中则 `DIRECT`）；
/// - `ProxyMode.system` 交由 [HttpClient.findProxyFromEnvironment] 处理。
String resolveDartProxyDirective(
  Uri targetUri, {
  required ProxyMode proxyMode,
  String? rawProxyUrl,
  bool bypassCnDirect = true,
}) {
  if (isLocalHostName(targetUri.host)) {
    return 'DIRECT';
  }
  if (proxyMode == ProxyMode.none) {
    return 'DIRECT';
  }
  if (bypassCnDirect && isCnDirectHostName(targetUri.host)) {
    return 'DIRECT';
  }
  if (proxyMode == ProxyMode.custom) {
    final parsed = _parseHttpProxyUri(rawProxyUrl);
    if (parsed != null) {
      return 'PROXY ${_proxyHost(parsed)}:${_proxyPort(parsed)}';
    }
    return 'DIRECT';
  }
  return HttpClient.findProxyFromEnvironment(targetUri);
}

/// 将 [DownloadSettings] 与原始代理地址（含可选认证信息）应用到 Dart [HttpClient]。
void configureHttpClientProxy(
  HttpClient client, {
  required ProxyMode proxyMode,
  String? rawProxyUrl,
  bool bypassCnDirect = true,
}) {
  client.findProxy = (uri) => resolveDartProxyDirective(
    uri,
    proxyMode: proxyMode,
    rawProxyUrl: rawProxyUrl,
    bypassCnDirect: bypassCnDirect,
  );
  if (proxyMode != ProxyMode.custom) return;

  final parsed = _parseHttpProxyUri(rawProxyUrl);
  if (parsed == null || parsed.userInfo.isEmpty) return;
  final sep = parsed.userInfo.indexOf(':');
  final username = sep < 0
      ? Uri.decodeComponent(parsed.userInfo)
      : Uri.decodeComponent(parsed.userInfo.substring(0, sep));
  final password = sep < 0
      ? ''
      : Uri.decodeComponent(parsed.userInfo.substring(sep + 1));
  client.addProxyCredentials(
    parsed.host,
    _proxyPort(parsed),
    '',
    HttpClientBasicCredentials(username, password),
  );
}

Uri? _parseHttpProxyUri(String? rawProxyUrl) {
  final value = rawProxyUrl?.trim() ?? '';
  if (value.isEmpty) return null;
  final uri = Uri.tryParse(value);
  if (uri == null || uri.host.isEmpty) return null;
  final scheme = uri.scheme.toLowerCase();
  if (scheme != 'http' && scheme != 'https') return null;
  return uri;
}

int _proxyPort(Uri uri) =>
    uri.hasPort ? uri.port : (uri.scheme.toLowerCase() == 'https' ? 443 : 80);

String _proxyHost(Uri uri) =>
    uri.host.contains(':') ? '[${uri.host}]' : uri.host;

/// 统一的 Dart [HttpClient] 代理配置工厂，供 AI、词典与更新服务复用。
class AppHttpClientFactory {
  const AppHttpClientFactory({
    required this.downloadSettingsLoader,
    required this.rawProxyUrlLoader,
  });

  final Future<DownloadSettings> Function() downloadSettingsLoader;
  final Future<String> Function() rawProxyUrlLoader;

  Future<HttpClient> create({
    Duration connectionTimeout = const Duration(seconds: 15),
  }) async {
    final client = HttpClient()..connectionTimeout = connectionTimeout;
    await configure(client);
    return client;
  }

  Future<void> configure(HttpClient client) async {
    try {
      final settings = await downloadSettingsLoader();
      final rawProxy = settings.proxyMode == ProxyMode.custom
          ? await rawProxyUrlLoader()
          : '';
      configureHttpClientProxy(
        client,
        proxyMode: settings.proxyMode,
        rawProxyUrl: rawProxy,
        bypassCnDirect: settings.bypassCnDirect,
      );
    } catch (_) {
      // 读取代理配置失败时回退系统默认行为，避免阻断请求。
    }
  }
}
