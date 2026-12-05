import 'dart:convert';
import 'dart:io';

import '../models.dart';

/// 下载与网络设置的可注入接口，便于测试时不碰真实配置文件。
abstract class DownloadSettingsStore {
  Future<DownloadSettings> load();

  Future<DownloadSettings> save(DownloadSettings settings);
}

class DownloadSettingsStoreException implements Exception {
  DownloadSettingsStoreException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 读写 D:\BiliSub\config.json 中的 `download` 节点，并同步旧字段 `cookies_from_browser`。
///
/// 代理凭据（`user:pass@`）仅保存在配置文件中，不会回显到界面视图模型。
class BiliSubDownloadSettingsStore implements DownloadSettingsStore {
  BiliSubDownloadSettingsStore({required this.configPath});

  final String configPath;

  static const Set<String> _validProxySchemes = {
    'http',
    'https',
    'socks5',
    'socks5h',
  };

  @override
  Future<DownloadSettings> load() async {
    final raw = await _readRaw();
    return _viewFromRaw(raw);
  }

  /// 仅供内部网络层读取完整代理地址；UI 应继续使用去除凭据的 [load]。
  Future<String> loadRawProxyUrl() async {
    final raw = await _readRaw();
    final download = _asMap(raw['download']);
    final mode = _text(download?['proxy_mode']).toLowerCase();
    if (mode != 'custom') return '';
    return _text(download?['proxy_url']);
  }

  @override
  Future<DownloadSettings> save(DownloadSettings settings) async {
    final raw = await _readRaw();
    final existingDownload = _asMap(raw['download']) ?? <String, dynamic>{};
    final existingRawProxy = _text(existingDownload['proxy_url']);

    var nextRawProxy = settings.proxyUrl.trim();
    if (settings.proxyMode == ProxyMode.custom) {
      if (nextRawProxy.isEmpty) {
        throw DownloadSettingsStoreException(
          '自定义代理地址不能为空，例如 http://127.0.0.1:7890。',
        );
      }
      final uri = Uri.tryParse(nextRawProxy);
      if (uri == null ||
          !_validProxySchemes.contains(uri.scheme.toLowerCase()) ||
          uri.host.isEmpty) {
        throw DownloadSettingsStoreException(
          '代理地址格式不正确，需要以 http://、https:// 或 socks5:// 开头。',
        );
      }
      if (uri.userInfo.isEmpty && existingRawProxy.isNotEmpty) {
        final existingUri = Uri.tryParse(existingRawProxy);
        if (existingUri != null &&
            existingUri.userInfo.isNotEmpty &&
            _sameEndpoint(existingUri, uri)) {
          nextRawProxy = existingRawProxy;
        }
      }
    } else if (nextRawProxy.isNotEmpty) {
      final uri = Uri.tryParse(nextRawProxy);
      if (uri != null && uri.userInfo.isEmpty && existingRawProxy.isNotEmpty) {
        final existingUri = Uri.tryParse(existingRawProxy);
        if (existingUri != null &&
            existingUri.userInfo.isNotEmpty &&
            _sameEndpoint(existingUri, uri)) {
          nextRawProxy = existingRawProxy;
        }
      }
    }

    final cookieBrowser = settings.cookieBrowser.trim().toLowerCase();
    final cookieFiles = settings.effectiveCookieFiles;
    final cookieFile = cookieFiles.isEmpty ? '' : cookieFiles.first;
    if (settings.cookieMode == CookieMode.file && cookieFiles.isEmpty) {
      throw DownloadSettingsStoreException('请选择至少一个有效的 cookies.txt 文件。');
    }

    final browser = supportedCookieBrowsers.contains(cookieBrowser)
        ? cookieBrowser
        : 'edge';

    final download = <String, dynamic>{
      ...existingDownload,
      'proxy_mode': settings.proxyMode.id,
      'proxy_url': nextRawProxy,
      'bypass_cn_direct': settings.bypassCnDirect,
      'cookie_mode': settings.cookieMode.id,
      'cookie_browser': browser,
      'cookie_file': cookieFile,
      'cookie_files': cookieFiles,
    };
    raw['download'] = download;
    raw['cookies_from_browser'] = settings.cookieMode == CookieMode.browser
        ? browser
        : '';

    await _writeRaw(raw);
    return _viewFromRaw(raw);
  }

  DownloadSettings _viewFromRaw(Map<String, dynamic> raw) {
    final dl = _asMap(raw['download']);
    final proxyMode = switch (_text(dl?['proxy_mode']).toLowerCase()) {
      'none' => ProxyMode.none,
      'custom' => ProxyMode.custom,
      _ => ProxyMode.system,
    };

    final rawProxyUrl = _text(dl?['proxy_url']);
    final (displayProxy, hasAuth) = _stripProxyAuth(rawProxyUrl);

    final bypassRaw = dl?['bypass_cn_direct'];
    final bypassCnDirect = bypassRaw is bool ? bypassRaw : true;

    final legacyBrowser = _text(raw['cookies_from_browser']).toLowerCase();
    final cookieModeStr = _text(dl?['cookie_mode']).toLowerCase();
    final CookieMode cookieMode;
    if (cookieModeStr.isNotEmpty) {
      cookieMode = switch (cookieModeStr) {
        'browser' => CookieMode.browser,
        'file' => CookieMode.file,
        _ => CookieMode.none,
      };
    } else if (legacyBrowser.isNotEmpty) {
      cookieMode = CookieMode.browser;
    } else {
      cookieMode = CookieMode.none;
    }

    final rawBrowser = _text(dl?['cookie_browser']).toLowerCase();
    final resolvedBrowser = rawBrowser.isNotEmpty
        ? rawBrowser
        : (legacyBrowser.isNotEmpty ? legacyBrowser : 'edge');
    final cookieBrowser = supportedCookieBrowsers.contains(resolvedBrowser)
        ? resolvedBrowser
        : 'edge';

    final cookieFiles = <String>[];
    final rawFiles = dl?['cookie_files'];
    if (rawFiles is List) {
      for (final item in rawFiles) {
        final val = _text(item);
        if (val.isNotEmpty && !cookieFiles.contains(val)) {
          cookieFiles.add(val);
        }
      }
    }
    final legacySingleFile = _text(dl?['cookie_file']);
    if (legacySingleFile.isNotEmpty &&
        !cookieFiles.contains(legacySingleFile)) {
      cookieFiles.insert(0, legacySingleFile);
    }
    final cookieFile = cookieFiles.isEmpty ? '' : cookieFiles.first;

    return DownloadSettings(
      proxyMode: proxyMode,
      proxyUrl: displayProxy,
      hasProxyAuth: hasAuth,
      bypassCnDirect: bypassCnDirect,
      cookieMode: cookieMode,
      cookieBrowser: cookieBrowser,
      cookieFile: cookieFile,
      cookieFiles: List<String>.unmodifiable(cookieFiles),
    );
  }

  Future<Map<String, dynamic>> _readRaw() async {
    final file = File(configPath);
    if (!await file.exists()) {
      throw DownloadSettingsStoreException('找不到 BiliSub 配置文件：$configPath');
    }
    try {
      final decoded = jsonDecode(await file.readAsString(encoding: utf8));
      final map = _asMap(decoded);
      if (map == null) {
        throw const FormatException();
      }
      return map;
    } catch (_) {
      throw DownloadSettingsStoreException('BiliSub 配置文件不是有效的 JSON。');
    }
  }

  Future<void> _writeRaw(Map<String, dynamic> raw) async {
    final text = const JsonEncoder.withIndent('  ').convert(raw);
    final temp = File('$configPath.download.tmp');
    try {
      await temp.writeAsString(text, encoding: utf8, flush: true);
      try {
        await temp.rename(configPath);
        return;
      } catch (_) {
        // Windows 目标文件已存在时 rename 可能失败，退回直接覆盖。
      }
      await File(configPath).writeAsString(text, encoding: utf8, flush: true);
    } finally {
      try {
        if (await temp.exists()) await temp.delete();
      } catch (_) {
        // 清理临时文件失败不影响已保存的配置。
      }
    }
  }
}

(String, bool) _stripProxyAuth(String rawUrl) {
  if (rawUrl.isEmpty) return ('', false);
  final uri = Uri.tryParse(rawUrl);
  if (uri == null || uri.userInfo.isEmpty) return (rawUrl, false);
  final cleaned = uri.replace(userInfo: '').toString();
  return (cleaned, true);
}

bool _sameEndpoint(Uri a, Uri b) {
  return a.scheme.toLowerCase() == b.scheme.toLowerCase() &&
      a.host.toLowerCase() == b.host.toLowerCase() &&
      a.port == b.port;
}

Map<String, dynamic>? _asMap(dynamic value) {
  if (value is Map) return Map<String, dynamic>.from(value);
  return null;
}

String _text(dynamic value) {
  return value is String ? value.trim() : '';
}
