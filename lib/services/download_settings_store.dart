import '../models.dart';
import 'config_repository.dart';
import 'secret_store.dart';

/// 下载与网络设置的可注入接口，便于界面测试时不碰真实配置。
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

/// 维护下载与网络配置；代理凭据保存在 Windows 安全存储中。
class BiliSubDownloadSettingsStore implements DownloadSettingsStore {
  BiliSubDownloadSettingsStore({
    String? configPath,
    ConfigRepository? repository,
    SecretStore? secretStore,
  }) : _repository =
           repository ??
           ConfigRepository(
             configPath ?? (throw ArgumentError('configPath is required')),
           ),
       _secrets = secretStore ?? FlutterSecureSecretStore();

  final ConfigRepository _repository;
  final SecretStore _secrets;

  static const _validProxySchemes = {'http', 'https', 'socks5', 'socks5h'};

  @override
  Future<DownloadSettings> load() async {
    return _viewFromRaw(await _loadMigratedRaw());
  }

  /// 仅供内部网络层读取完整代理地址；UI 继续使用去除凭据的 [load]。
  Future<String> loadRawProxyUrl() async {
    final raw = await _loadMigratedRaw();
    final download = _asMap(raw['download']);
    final mode = _text(download?['proxy_mode']).toLowerCase();
    if (mode != 'custom') return '';
    final sanitized = _text(download?['proxy_url']);
    final hasAuth =
        download?['has_proxy_auth'] == true ||
        (Uri.tryParse(sanitized)?.userInfo.isNotEmpty ?? false);
    if (!hasAuth) return sanitized;
    return await _secrets.read(proxyUrlSecretKey) ?? sanitized;
  }

  @override
  Future<DownloadSettings> save(DownloadSettings settings) async {
    await _validate(settings);
    String? secretToWrite;
    String? previousSecret;
    var shouldDeleteSecret = false;

    final Map<String, dynamic> raw;
    try {
      raw = await _repository.update((current) async {
        final existingDownload =
            _asMap(current['download']) ?? <String, dynamic>{};
        final existingRawProxy = _text(existingDownload['proxy_url']);
        final existingHadAuth =
            existingDownload['has_proxy_auth'] == true ||
            (Uri.tryParse(existingRawProxy)?.userInfo.isNotEmpty ?? false);
        final existingSecret = existingHadAuth
            ? await _secrets.read(proxyUrlSecretKey)
            : null;
        previousSecret = existingSecret;

        var nextRawProxy = settings.proxyUrl.trim();
        var hasAuth = false;
        secretToWrite = null;
        shouldDeleteSecret = false;

        if (settings.proxyMode == ProxyMode.custom) {
          final uri = Uri.parse(nextRawProxy);
          if (uri.userInfo.isNotEmpty) {
            secretToWrite = nextRawProxy;
            nextRawProxy = _stripProxyAuth(nextRawProxy).$1;
            hasAuth = true;
          } else if (existingSecret != null) {
            final existingUri = Uri.tryParse(existingSecret);
            if (existingUri != null && _sameEndpoint(existingUri, uri)) {
              hasAuth = true;
            } else {
              shouldDeleteSecret = true;
            }
          }
        } else if (nextRawProxy.isEmpty) {
          if (existingSecret != null || existingHadAuth) {
            shouldDeleteSecret = true;
          }
        } else if (existingSecret != null) {
          final existingUri = Uri.tryParse(existingSecret);
          final nextUri = Uri.tryParse(nextRawProxy);
          if (existingUri != null &&
              nextUri != null &&
              _sameEndpoint(existingUri, nextUri)) {
            hasAuth = true;
          } else {
            shouldDeleteSecret = true;
          }
        }

        if (secretToWrite != null) {
          await _secrets.write(proxyUrlSecretKey, secretToWrite!);
        }

        final cookieBrowser = settings.cookieBrowser.trim().toLowerCase();
        final cookieFiles = settings.effectiveCookieFiles;
        final cookieFile = cookieFiles.isEmpty ? '' : cookieFiles.first;
        final browser = supportedCookieBrowsers.contains(cookieBrowser)
            ? cookieBrowser
            : 'edge';

        current['download'] = <String, dynamic>{
          ...existingDownload,
          'proxy_mode': settings.proxyMode.id,
          'proxy_url': nextRawProxy,
          'has_proxy_auth': hasAuth,
          'bypass_cn_direct': settings.bypassCnDirect,
          'cookie_mode': settings.cookieMode.id,
          'cookie_browser': browser,
          'cookie_file': cookieFile,
          'cookie_files': cookieFiles,
        };
        current['cookies_from_browser'] =
            settings.cookieMode == CookieMode.browser ? browser : '';
        return current;
      });
    } catch (_) {
      if (secretToWrite != null) {
        try {
          if (previousSecret != null) {
            await _secrets.write(proxyUrlSecretKey, previousSecret!);
          } else {
            await _secrets.delete(proxyUrlSecretKey);
          }
        } catch (_) {
          // 回滚失败时不掩盖原始错误。
        }
      }
      rethrow;
    }

    if (shouldDeleteSecret) {
      await _secrets.delete(proxyUrlSecretKey);
    }
    return _viewFromRaw(raw);
  }

  Future<void> _validate(DownloadSettings settings) async {
    if (settings.proxyMode == ProxyMode.custom) {
      final value = settings.proxyUrl.trim();
      if (value.isEmpty) {
        throw DownloadSettingsStoreException(
          '自定义代理地址不能为空，例如 http://127.0.0.1:7890。',
        );
      }
      final uri = Uri.tryParse(value);
      if (uri == null ||
          !_validProxySchemes.contains(uri.scheme.toLowerCase()) ||
          uri.host.isEmpty) {
        throw DownloadSettingsStoreException(
          '代理地址格式不正确，需要以 http://、https:// 或 socks5:// 开头。',
        );
      }
    }
    if (settings.cookieMode == CookieMode.file &&
        settings.effectiveCookieFiles.isEmpty) {
      throw DownloadSettingsStoreException('请选择至少一个有效的 cookies.txt 文件。');
    }
  }

  Future<Map<String, dynamic>> _loadMigratedRaw() async {
    final raw = await _repository.read();
    final download = _asMap(raw['download']);
    final proxy = _text(download?['proxy_url']);
    if (Uri.tryParse(proxy)?.userInfo.isNotEmpty != true) return raw;
    return _repository.update((current) async {
      final currentDownload = _asMap(current['download']);
      final currentProxy = _text(currentDownload?['proxy_url']);
      if (Uri.tryParse(currentProxy)?.userInfo.isNotEmpty == true) {
        await _secrets.write(proxyUrlSecretKey, currentProxy);
        currentDownload?['proxy_url'] = _stripProxyAuth(currentProxy).$1;
        currentDownload?['has_proxy_auth'] = true;
        if (currentDownload != null) current['download'] = currentDownload;
      }
      return current;
    });
  }

  DownloadSettings _viewFromRaw(Map<String, dynamic> raw) {
    final dl = _asMap(raw['download']);
    final proxyMode = switch (_text(dl?['proxy_mode']).toLowerCase()) {
      'none' => ProxyMode.none,
      'custom' => ProxyMode.custom,
      _ => ProxyMode.system,
    };

    final rawProxyUrl = _text(dl?['proxy_url']);
    final (displayProxy, hasUserInfo) = _stripProxyAuth(rawProxyUrl);
    final hasAuth = dl?['has_proxy_auth'] == true || hasUserInfo;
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
}

(String, bool) _stripProxyAuth(String rawUrl) {
  if (rawUrl.isEmpty) return ('', false);
  final uri = Uri.tryParse(rawUrl);
  if (uri == null || uri.userInfo.isEmpty) return (rawUrl, false);
  return (uri.replace(userInfo: '').toString(), true);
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
