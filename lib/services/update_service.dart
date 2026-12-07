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
  }) : _client = client ?? HttpClient(),
       _customClient = client != null,
       _allowedDownloadHosts =
           allowedDownloadHosts ?? defaultAllowedDownloadHosts;

  static const Set<String> defaultAllowedDownloadHosts = {
    'github.com',
    'objects.githubusercontent.com',
    'release-assets.githubusercontent.com',
  };

  final String manifestUrl;
  final HttpClient _client;
  final bool _customClient;
  final AppHttpClientFactory? httpClientFactory;
  final bool allowInsecureLocalhost;
  final Set<String> _allowedDownloadHosts;
  final Duration chunkTimeout;
  static const _maxRedirects = 5;
  static const _maxManifestBytes = 1024 * 1024;
  static const _maxInstallerBytes = 500 * 1024 * 1024;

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

    final response = await _openFollowingSecureRedirects(
      manifestUri,
      requestTimeout: const Duration(seconds: 15),
      validateDownloadHost: false,
    );
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw UpdateServiceException('更新服务返回 HTTP ${response.statusCode}。');
    }

    final builder = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(chunkTimeout)) {
      builder.add(chunk);
      if (builder.length > _maxManifestBytes) {
        throw const UpdateServiceException('更新清单内容过大。');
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

  Future<File> downloadInstaller(UpdateInfo info) async {
    if (!_isSecureUri(info.downloadUrl)) {
      throw const UpdateServiceException('安装包下载地址必须使用 HTTPS。');
    }
    if (!_isAllowedDownloadHost(info.downloadUrl)) {
      throw UpdateServiceException(
        '安装包下载地址不在可信域名列表中（${info.downloadUrl.host}）。',
      );
    }

    final directory = await Directory.systemTemp.createTemp(
      'english-learn-update-',
    );
    final destination = File(
      p.join(directory.path, 'english-learn-setup-${info.version}.exe'),
    );
    final partial = File('${destination.path}.part');
    try {
      final response = await _openFollowingSecureRedirects(
        info.downloadUrl,
        requestTimeout: const Duration(seconds: 20),
        validateDownloadHost: true,
      );
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw UpdateServiceException('安装包下载失败（HTTP ${response.statusCode}）。');
      }

      final digestSink = _DigestSink();
      final hashInput = sha256.startChunkedConversion(digestSink);
      final sink = partial.openWrite();
      var length = 0;
      try {
        await for (final chunk in response.timeout(chunkTimeout)) {
          length += chunk.length;
          if (length > _maxInstallerBytes) {
            throw const UpdateServiceException('安装包超过 500MB，已取消下载。');
          }
          sink.add(chunk);
          hashInput.add(chunk);
        }
        await sink.flush();
      } finally {
        await sink.close();
        hashInput.close();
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

  Future<HttpClientResponse> _openFollowingSecureRedirects(
    Uri initialUri, {
    required Duration requestTimeout,
    required bool validateDownloadHost,
  }) async {
    if (!_customClient && httpClientFactory != null) {
      await httpClientFactory!.configure(_client);
    }
    var current = initialUri;
    for (var hop = 0; hop <= _maxRedirects; hop++) {
      if (!_isSecureUri(current)) {
        throw const UpdateServiceException('更新请求被重定向到不安全的非 HTTPS 地址，已中止。');
      }
      if (validateDownloadHost && !_isAllowedDownloadHost(current)) {
        throw UpdateServiceException('安装包下载重定向到不受信任的域名（${current.host}）。');
      }
      final request = await _client.getUrl(current).timeout(requestTimeout);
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
      return response;
    }
    throw const UpdateServiceException('更新服务重定向次数过多。');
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

  void dispose() => _client.close(force: true);
}
