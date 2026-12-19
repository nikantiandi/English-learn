import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';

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

/// 判断代理地址是否为 SOCKS5 协议（Dart 原生 HttpClient 暂不支持 SOCKS5）。
bool isSocksProxyUrl(String? rawProxyUrl) {
  final value = rawProxyUrl?.trim().toLowerCase() ?? '';
  return value.startsWith('socks5://') || value.startsWith('socks5h://');
}

typedef WindowsSystemProxySnapshot = ({
  bool enabled,
  String server,
  String overrideList,
});

/// 仅供测试注入的 Windows 系统代理快照读取器。
@visibleForTesting
WindowsSystemProxySnapshot? Function()? windowsSystemProxyReaderOverride;

WindowsSystemProxySnapshot? _cachedWindowsProxy;
DateTime? _cachedWindowsProxyAt;
const _windowsProxyCacheTtl = Duration(seconds: 5);

typedef _RegGetValueWNative =
    Int32 Function(
      IntPtr hkey,
      Pointer<Utf16> lpSubKey,
      Pointer<Utf16> lpValue,
      Uint32 dwFlags,
      Pointer<Uint32> pdwType,
      Pointer<Void> pvData,
      Pointer<Uint32> pcbData,
    );
typedef _RegGetValueWDart =
    int Function(
      int hkey,
      Pointer<Utf16> lpSubKey,
      Pointer<Utf16> lpValue,
      int dwFlags,
      Pointer<Uint32> pdwType,
      Pointer<Void> pvData,
      Pointer<Uint32> pcbData,
    );

_RegGetValueWDart? _regGetValueW;

_RegGetValueWDart? _loadRegGetValueW() {
  if (_regGetValueW != null) return _regGetValueW;
  try {
    final advapi32 = DynamicLibrary.open('advapi32.dll');
    _regGetValueW = advapi32
        .lookupFunction<_RegGetValueWNative, _RegGetValueWDart>('RegGetValueW');
    return _regGetValueW;
  } catch (_) {
    return null;
  }
}

WindowsSystemProxySnapshot? _readWindowsSystemProxy() {
  final override = windowsSystemProxyReaderOverride;
  if (override != null) return override();
  if (!Platform.isWindows || Platform.environment.containsKey('FLUTTER_TEST')) {
    return null;
  }
  final now = DateTime.now();
  if (_cachedWindowsProxyAt != null &&
      now.difference(_cachedWindowsProxyAt!) < _windowsProxyCacheTtl) {
    return _cachedWindowsProxy;
  }
  final regGetValue = _loadRegGetValueW();
  if (regGetValue == null) return null;

  const hkeyCurrentUser = 0x80000001;
  const rrfRtRegDword = 0x00000010;
  const rrfRtRegSz = 0x00000002;
  const subKeyStr =
      r'Software\Microsoft\Windows\CurrentVersion\Internet Settings';

  final subKey = subKeyStr.toNativeUtf16();
  try {
    int readDword(String valueName) {
      final namePtr = valueName.toNativeUtf16();
      final dataPtr = calloc<Uint32>();
      final sizePtr = calloc<Uint32>()..value = 4;
      try {
        final status = regGetValue(
          hkeyCurrentUser,
          subKey,
          namePtr,
          rrfRtRegDword,
          nullptr,
          dataPtr.cast(),
          sizePtr,
        );
        return status == 0 ? dataPtr.value : 0;
      } finally {
        calloc.free(namePtr);
        calloc.free(dataPtr);
        calloc.free(sizePtr);
      }
    }

    String readString(String valueName) {
      final namePtr = valueName.toNativeUtf16();
      final sizePtr = calloc<Uint32>();
      try {
        var status = regGetValue(
          hkeyCurrentUser,
          subKey,
          namePtr,
          rrfRtRegSz,
          nullptr,
          nullptr,
          sizePtr,
        );
        if (status != 0 || sizePtr.value <= 2 || sizePtr.value > 32768) {
          return '';
        }
        final buf = calloc<Uint8>(sizePtr.value);
        try {
          status = regGetValue(
            hkeyCurrentUser,
            subKey,
            namePtr,
            rrfRtRegSz,
            nullptr,
            buf.cast(),
            sizePtr,
          );
          if (status != 0) return '';
          return buf.cast<Utf16>().toDartString();
        } finally {
          calloc.free(buf);
        }
      } finally {
        calloc.free(namePtr);
        calloc.free(sizePtr);
      }
    }

    final enabled = readDword('ProxyEnable') != 0;
    final snapshot = (
      enabled: enabled,
      server: enabled ? readString('ProxyServer').trim() : '',
      overrideList: enabled ? readString('ProxyOverride').trim() : '',
    );
    _cachedWindowsProxy = snapshot;
    _cachedWindowsProxyAt = now;
    return snapshot;
  } catch (_) {
    return null;
  } finally {
    calloc.free(subKey);
  }
}

bool _matchesWindowsProxyOverride(Uri targetUri, String overrideList) {
  if (overrideList.isEmpty) return false;
  final host = targetUri.host.toLowerCase();
  for (final rawRule in overrideList.split(';')) {
    final rule = rawRule.trim().toLowerCase();
    if (rule.isEmpty) continue;
    if (rule == '<local>') {
      if (!host.contains('.')) return true;
      continue;
    }
    final pattern = RegExp(
      '^${RegExp.escape(rule).replaceAll(r'\*', '.*')}\$',
      caseSensitive: false,
    );
    if (pattern.hasMatch(host)) return true;
  }
  return false;
}

/// 解析 Windows 注册表 `ProxyServer` 字符串（支持 `host:port` 与 `http=...;https=...`）。
@visibleForTesting
String? parseWindowsProxyServerForUri(Uri targetUri, String proxyServer) {
  final raw = proxyServer.trim();
  if (raw.isEmpty) return null;
  String? selected;
  if (raw.contains('=')) {
    final scheme = targetUri.scheme.toLowerCase();
    final map = <String, String>{};
    for (final part in raw.split(';')) {
      final eq = part.indexOf('=');
      if (eq <= 0) continue;
      final key = part.substring(0, eq).trim().toLowerCase();
      final val = part.substring(eq + 1).trim();
      if (key.isNotEmpty && val.isNotEmpty) {
        map[key] = val;
      }
    }
    selected = map[scheme] ?? map['http'] ?? map['https'];
  } else {
    selected = raw;
  }
  if (selected == null || selected.isEmpty) return null;
  final normalized = selected.contains('://') ? selected : 'http://$selected';
  final parsed = _parseHttpProxyUri(normalized);
  if (parsed == null) return null;
  return 'PROXY ${_proxyHost(parsed)}:${_proxyPort(parsed)}';
}

/// 解析目标请求在 Dart [HttpClient.findProxy] 中应使用的代理指令。
///
/// - 本机回环地址恒定返回 `DIRECT`；
/// - `ProxyMode.none` 恒定返回 `DIRECT`；
/// - `ProxyMode.custom` 且为 HTTP/HTTPS 代理时返回 `PROXY host:port`（若开启国内直连且命中则 `DIRECT`）；
/// - `ProxyMode.system` 先检查环境变量，未配置时在 Windows 下读取 WinINET 系统代理设置。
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
  final envDirective = HttpClient.findProxyFromEnvironment(targetUri);
  if (envDirective != 'DIRECT') {
    return envDirective;
  }
  final winProxy = _readWindowsSystemProxy();
  if (winProxy != null &&
      winProxy.enabled &&
      winProxy.server.isNotEmpty &&
      !_matchesWindowsProxyOverride(targetUri, winProxy.overrideList)) {
    final parsed = parseWindowsProxyServerForUri(targetUri, winProxy.server);
    if (parsed != null) return parsed;
  }
  return 'DIRECT';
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

/// 将 `PROXY host:port` 指令转换为媒体播放器（libmpv）可用的 `http://host:port` 地址。
String? _proxyDirectiveToHttpUrl(String directive) {
  for (final raw in directive.split(';')) {
    final token = raw.trim();
    if (token.isEmpty || token.toUpperCase() == 'DIRECT') continue;
    final upper = token.toUpperCase();
    if (upper.startsWith('PROXY ')) {
      final hostPort = token.substring(6).trim();
      if (hostPort.isNotEmpty) {
        return hostPort.contains('://') ? hostPort : 'http://$hostPort';
      }
    }
  }
  return null;
}

Uri? _parseMediaProxyUri(String? rawProxyUrl) {
  final value = rawProxyUrl?.trim() ?? '';
  if (value.isEmpty) return null;
  final uri = Uri.tryParse(value);
  if (uri == null || uri.host.isEmpty) return null;
  final scheme = uri.scheme.toLowerCase();
  if (scheme != 'http' &&
      scheme != 'https' &&
      scheme != 'socks5' &&
      scheme != 'socks5h') {
    return null;
  }
  return uri;
}

/// 解析目标媒体流（如播客在线试听）在 libmpv `http-proxy` 中应使用的代理地址。
///
/// 支持 `ProxyMode.system`（环境变量与 Windows 系统代理）以及 `ProxyMode.custom`
/// （含 HTTP/HTTPS/SOCKS5 及账号密码认证），并遵循国内直连与本地回环规则。
String? resolveMediaProxyUrl(
  Uri targetUri, {
  required ProxyMode proxyMode,
  String? rawProxyUrl,
  bool bypassCnDirect = true,
}) {
  if (isLocalHostName(targetUri.host)) return null;
  if (proxyMode == ProxyMode.none) return null;
  if (bypassCnDirect && isCnDirectHostName(targetUri.host)) return null;

  if (proxyMode == ProxyMode.custom) {
    final parsed = _parseMediaProxyUri(rawProxyUrl);
    return parsed?.toString();
  }

  final directive = resolveDartProxyDirective(
    targetUri,
    proxyMode: proxyMode,
    rawProxyUrl: rawProxyUrl,
    bypassCnDirect: bypassCnDirect,
  );
  return _proxyDirectiveToHttpUrl(directive);
}

/// 代理配置快照，用于判断复用的 [HttpClient] 是否需要重建。
typedef HttpProxyConfigSnapshot = ({
  ProxyMode proxyMode,
  String rawProxyUrl,
  bool bypassCnDirect,
});

/// 统一的 Dart [HttpClient] 代理配置工厂，供 AI、词典与更新服务复用。
class AppHttpClientFactory {
  const AppHttpClientFactory({
    required this.downloadSettingsLoader,
    required this.rawProxyUrlLoader,
  });

  final Future<DownloadSettings> Function() downloadSettingsLoader;
  final Future<String> Function() rawProxyUrlLoader;

  /// 读取当前代理配置快照；失败时回退系统默认代理，避免阻断请求。
  Future<HttpProxyConfigSnapshot> resolveProxyConfig() async {
    try {
      final settings = await downloadSettingsLoader();
      final rawProxy = settings.proxyMode == ProxyMode.custom
          ? await rawProxyUrlLoader()
          : '';
      return (
        proxyMode: settings.proxyMode,
        rawProxyUrl: rawProxy,
        bypassCnDirect: settings.bypassCnDirect,
      );
    } catch (_) {
      return (
        proxyMode: ProxyMode.system,
        rawProxyUrl: '',
        bypassCnDirect: true,
      );
    }
  }

  /// 基于已解析的代理快照创建 [HttpClient]。
  HttpClient createFromSnapshot(
    HttpProxyConfigSnapshot snapshot, {
    Duration connectionTimeout = const Duration(seconds: 15),
  }) {
    final client = HttpClient()..connectionTimeout = connectionTimeout;
    configureHttpClientProxy(
      client,
      proxyMode: snapshot.proxyMode,
      rawProxyUrl: snapshot.rawProxyUrl,
      bypassCnDirect: snapshot.bypassCnDirect,
    );
    return client;
  }

  Future<HttpClient> create({
    Duration connectionTimeout = const Duration(seconds: 15),
  }) async {
    final snapshot = await resolveProxyConfig();
    return createFromSnapshot(snapshot, connectionTimeout: connectionTimeout);
  }

  Future<void> configure(HttpClient client) async {
    final snapshot = await resolveProxyConfig();
    configureHttpClientProxy(
      client,
      proxyMode: snapshot.proxyMode,
      rawProxyUrl: snapshot.rawProxyUrl,
      bypassCnDirect: snapshot.bypassCnDirect,
    );
  }

  /// 为媒体播放器解析当前生效的代理 URL（支持系统代理、带认证代理及 SOCKS5）。
  Future<String?> resolveMediaProxyUrlFor(Uri targetUri) async {
    try {
      final settings = await downloadSettingsLoader();
      final rawProxy = settings.proxyMode == ProxyMode.custom
          ? await rawProxyUrlLoader()
          : '';
      return resolveMediaProxyUrl(
        targetUri,
        proxyMode: settings.proxyMode,
        rawProxyUrl: rawProxy,
        bypassCnDirect: settings.bypassCnDirect,
      );
    } catch (_) {
      return null;
    }
  }
}
