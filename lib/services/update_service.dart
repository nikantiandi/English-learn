import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';

import 'app_http_client.dart';

class UpdateServiceException implements Exception {
  const UpdateServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}

class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.notes,
    required this.downloadUrl,
    required this.sha256,
  });

  final Version version;
  final String notes;
  final Uri downloadUrl;
  final String sha256;

  bool isNewerThan(Version currentVersion) => version > currentVersion;
}

class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}

class UpdateService {
  UpdateService({
    this.manifestUrl =
        'https://github.com/nikantiandi/English-learn/releases/latest/download/update-manifest.json',
    HttpClient? client,
    this.httpClientFactory,
    this.allowInsecureLocalhost = false,
    Set<String>? allowedDownloadHosts,
    this.chunkTimeout = const Duration(seconds: 30),
  }) : _customClient = client,
       _allowedDownloadHosts =
           allowedDownloadHosts ?? defaultAllowedDownloadHosts;

  static const Set<String> defaultAllowedDownloadHosts = {
    'github.com',
    'objects.githubusercontent.com',
    'release-assets.githubusercontent.com',
  };

  final String manifestUrl;
  final HttpClient? _customClient;
  final AppHttpClientFactory? httpClientFactory;
  final bool allowInsecureLocalhost;
  final Set<String> _allowedDownloadHosts;
  final Duration chunkTimeout;
  final Set<HttpClient> _activeClients = {};
  bool _disposed = false;
  static const _maxRedirects = 5;
  static const _maxManifestBytes = 1024 * 1024;
  static const _maxInstallerBytes = 500 * 1024 * 1024;
  static const _tempDirPrefix = 'english-learn-update-';

  Future<UpdateInfo?> checkForUpdate(String currentVersionText) async {
    final Version current;
    try {
      current = Version.parse(currentVersionText.trim());
    } catch (_) {
      throw const UpdateServiceException('当前应用版本号格式无效。');
    }
    final manifestUri = Uri.tryParse(manifestUrl);
    if (manifestUri == null || !_isSecureUri(manifestUri)) {
      throw const UpdateServiceException('更新清单地址必须使用 HTTPS。');
    }

    final opened = await _openFollowingSecureRedirects(
      manifestUri,
      requestTimeout: const Duration(seconds: 15),
      validateDownloadHost: false,
    );
    final response = opened.response;
    final builder = BytesBuilder(copy: false);
    try {
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw UpdateServiceException('更新服务返回 HTTP ${response.statusCode}。');
      }

      await for (final chunk in response.timeout(chunkTimeout)) {
        builder.add(chunk);
        if (builder.length > _maxManifestBytes) {
          throw const UpdateServiceException('更新清单内容过大。');
        }
      }
    } finally {
      if (opened.ownsClient) {
        _activeClients.remove(opened.client);
        opened.client.close(force: true);
      }
    }

    final dynamic decoded;
    try {
      var raw = utf8.decode(builder.takeBytes());
      if (raw.startsWith('\uFEFF')) {
        raw = raw.substring(1);
      }
      decoded = jsonDecode(raw);
    } catch (_) {
      throw const UpdateServiceException('更新清单不是有效的 JSON。');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const UpdateServiceException('更新清单格式不正确。');
    }

    final Version version;
    try {
      version = Version.parse('${decoded['version'] ?? ''}'.trim());
    } catch (_) {
      throw const UpdateServiceException('更新清单中的版本号无效。');
    }
    final downloadUrl = Uri.tryParse('${decoded['downloadUrl'] ?? ''}');
    final sha256Hex = '${decoded['sha256'] ?? ''}'.toLowerCase();
    if (downloadUrl == null || !_isSecureUri(downloadUrl)) {
      throw const UpdateServiceException('安装包下载地址必须使用 HTTPS。');
    }
    if (!_isAllowedDownloadHost(downloadUrl)) {
      throw UpdateServiceException('安装包下载地址不在可信域名列表中（${downloadUrl.host}）。');
    }
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(sha256Hex)) {
      throw const UpdateServiceException('安装包 SHA-256 校验值无效。');
    }

    final info = UpdateInfo(
      version: version,
      notes: '${decoded['notes'] ?? ''}',
      downloadUrl: downloadUrl,
      sha256: sha256Hex,
    );
    return info.isNewerThan(current) ? info : null;
  }

  Future<File> downloadInstaller(
    UpdateInfo info, {
    void Function(int received, int? total)? onProgress,
  }) async {
    if (!_isSecureUri(info.downloadUrl)) {
      throw const UpdateServiceException('安装包下载地址必须使用 HTTPS。');
    }
    if (!_isAllowedDownloadHost(info.downloadUrl)) {
      throw UpdateServiceException(
        '安装包下载地址不在可信域名列表中（${info.downloadUrl.host}）。',
      );
    }

    await cleanupStaleTempDirs();
    final directory = await Directory.systemTemp.createTemp(_tempDirPrefix);
    final destination = File(
      p.join(directory.path, 'english-learn-setup-${info.version}.exe'),
    );
    final partial = File('${destination.path}.part');
    try {
      final opened = await _openFollowingSecureRedirects(
        info.downloadUrl,
        requestTimeout: const Duration(seconds: 20),
        validateDownloadHost: true,
      );
      final response = opened.response;
      final totalBytes = response.contentLength > 0
          ? response.contentLength
          : null;
      final digestSink = _DigestSink();
      try {
        if (response.statusCode != HttpStatus.ok) {
          await response.drain<void>();
          throw UpdateServiceException('安装包下载失败（HTTP ${response.statusCode}）。');
        }

        final hashInput = sha256.startChunkedConversion(digestSink);
        final sink = partial.openWrite();
        var length = 0;
        try {
          await for (final chunk in response.timeout(chunkTimeout)) {
            if (_disposed) {
              throw const UpdateServiceException('更新下载已取消。');
            }
            length += chunk.length;
            if (length > _maxInstallerBytes) {
              throw const UpdateServiceException('安装包超过 500MB，已取消下载。');
            }
            sink.add(chunk);
            hashInput.add(chunk);
            onProgress?.call(length, totalBytes);
          }
          await sink.flush();
        } finally {
          await sink.close();
          hashInput.close();
        }
      } finally {
        if (opened.ownsClient) {
          _activeClients.remove(opened.client);
          opened.client.close(force: true);
        }
      }

      final digest = digestSink.value;
      if (digest == null || digest.toString() != info.sha256) {
        throw const UpdateServiceException('安装包校验失败，可能已损坏或被篡改。');
      }
      await partial.rename(destination.path);
      return destination;
    } catch (_) {
      await _safeDeleteDirectory(directory);
      rethrow;
    }
  }

  /// 清理系统临时目录下超过 [maxAge] 的旧更新安装目录，避免长期堆积。
  static Future<int> cleanupStaleTempDirs({
    Duration maxAge = const Duration(hours: 24),
    Directory? rootDir,
  }) async {
    var removed = 0;
    final dir = rootDir ?? Directory.systemTemp;
    final cutoff = DateTime.now().subtract(maxAge);
    try {
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! Directory) continue;
        final name = p.basename(entity.path);
        if (!name.startsWith(_tempDirPrefix)) continue;
        try {
          final stat = await entity.stat();
          if (stat.modified.isBefore(cutoff)) {
            await entity.delete(recursive: true);
            removed++;
          }
        } catch (_) {
          // 正被安装程序占用的目录直接跳过。
        }
      }
    } catch (_) {
      // 忽略系统临时目录枚举异常。
    }
    return removed;
  }

  Future<({HttpClient client, HttpClientResponse response, bool ownsClient})>
  _openFollowingSecureRedirects(
    Uri initialUri, {
    required Duration requestTimeout,
    required bool validateDownloadHost,
  }) async {
    if (_disposed) {
      throw const UpdateServiceException('更新操作已取消。');
    }
    final ownsClient = _customClient == null;
    final client = _customClient ??
        (httpClientFactory != null
            ? await httpClientFactory!.create(connectionTimeout: requestTimeout)
            : (HttpClient()..connectionTimeout = requestTimeout));
    if (ownsClient) {
      if (_disposed) {
        client.close(force: true);
        throw const UpdateServiceException('更新操作已取消。');
      }
      _activeClients.add(client);
    }
    try {
      var current = initialUri;
      for (var hop = 0; hop <= _maxRedirects; hop++) {
        if (!_isSecureUri(current)) {
          throw const UpdateServiceException('更新请求被重定向到不安全的非 HTTPS 地址，已中止。');
        }
        if (validateDownloadHost && !_isAllowedDownloadHost(current)) {
          throw UpdateServiceException('安装包下载重定向到不受信任的域名（${current.host}）。');
        }
        final request = await client.getUrl(current).timeout(requestTimeout);
        request.followRedirects = false;
        request.headers.set(
          HttpHeaders.userAgentHeader,
          'EnglishLearn-Updater/1.0',
        );
        final response = await request.close().timeout(requestTimeout);
        if (_isRedirectStatus(response.statusCode)) {
          final location = response.headers.value(HttpHeaders.locationHeader);
          await response.drain<void>();
          if (location == null || location.trim().isEmpty) {
            throw const UpdateServiceException('更新服务返回了无效的重定向响应。');
          }
          if (hop == _maxRedirects) {
            throw const UpdateServiceException('更新服务重定向次数过多。');
          }
          current = current.resolve(location.trim());
          continue;
        }
        return (client: client, response: response, ownsClient: ownsClient);
      }
      throw const UpdateServiceException('更新服务重定向次数过多。');
    } catch (_) {
      if (ownsClient) {
        _activeClients.remove(client);
        client.close(force: true);
      }
      rethrow;
    }
  }

  bool _isRedirectStatus(int statusCode) =>
      statusCode == HttpStatus.movedPermanently ||
      statusCode == HttpStatus.found ||
      statusCode == HttpStatus.seeOther ||
      statusCode == HttpStatus.temporaryRedirect ||
      statusCode == HttpStatus.permanentRedirect;

  Future<void> _safeDeleteDirectory(Directory dir) async {
    try {
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {
      // 忽略清理临时目录失败。
    }
  }

  Future<void> launchInstaller(File installer) async {
    if (!await installer.exists()) {
      throw const UpdateServiceException('找不到已下载的安装包。');
    }
    await Process.start(
      installer.path,
      const [],
      mode: ProcessStartMode.detached,
    );
  }

  bool _isLocalhost(Uri uri) =>
      uri.host == 'localhost' || uri.host == '127.0.0.1' || uri.host == '::1';

  bool _isAllowedDownloadHost(Uri uri) {
    final host = uri.host.toLowerCase();
    if (allowInsecureLocalhost && _isLocalhost(uri)) {
      return true;
    }
    return _allowedDownloadHosts.any(
      (allowed) => host == allowed || host.endsWith('.$allowed'),
    );
  }

  bool _isSecureUri(Uri uri) {
    if (uri.scheme == 'https') return true;
    return allowInsecureLocalhost && uri.scheme == 'http' && _isLocalhost(uri);
  }

  void dispose() {
    _disposed = true;
    _customClient?.close(force: true);
    for (final client in _activeClients.toList()) {
      client.close(force: true);
    }
    _activeClients.clear();
  }
}
