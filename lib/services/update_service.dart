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
  static final Set<String> _activeDownloadDirs = <String>{};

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
      validateDownloadHost: true,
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
    Duration progressInterval = const Duration(milliseconds: 100),
    Directory? downloadDir,
  }) async {
    if (!_isSecureUri(info.downloadUrl)) {
      throw const UpdateServiceException('安装包下载地址必须使用 HTTPS。');
    }
    if (!_isAllowedDownloadHost(info.downloadUrl)) {
      throw UpdateServiceException(
        '安装包下载地址不在可信域名列表中（${info.downloadUrl.host}）。',
      );
    }

    final ownsTempDir = downloadDir == null;
    final directory = downloadDir ?? _resolveResumeDirectory(info);
    await cleanupStaleTempDirs(excludeDir: ownsTempDir ? directory : null);
    await directory.create(recursive: true);
    final dirKey = p.normalize(directory.absolute.path).toLowerCase();
    if (!_activeDownloadDirs.add(dirKey)) {
      throw const UpdateServiceException('安装包正在下载中，请稍候。');
    }
    final destination = File(
      p.join(directory.path, 'english-learn-setup-${info.version}.exe'),
    );
    final partial = File('${destination.path}.part');
    var deletePartialOnError = false;
    try {
      var existingLength = await _readExistingPartialLength(partial);
      var allowRangeRetry = true;
      late ({HttpClient client, HttpClientResponse response, bool ownsClient})
      opened;
      var resuming = false;
      int? totalBytes;

      while (true) {
        final headers = existingLength > 0
            ? {
                HttpHeaders.rangeHeader: 'bytes=$existingLength-',
                HttpHeaders.acceptEncodingHeader: 'identity',
              }
            : null;
        opened = await _openFollowingSecureRedirects(
          info.downloadUrl,
          requestTimeout: const Duration(seconds: 20),
          validateDownloadHost: true,
          extraHeaders: headers,
        );
        final response = opened.response;
        final status = response.statusCode;

        if (existingLength > 0 && status == HttpStatus.partialContent) {
          final parsed = _parseContentRange(
            response.headers.value(HttpHeaders.contentRangeHeader),
          );
          final isValidResume = parsed != null &&
              parsed.start == existingLength &&
              parsed.end >= parsed.start &&
              (parsed.total == null ||
                  (parsed.total! > 0 &&
                      parsed.total! <= _maxInstallerBytes &&
                      parsed.start < parsed.total! &&
                      parsed.end == parsed.total! - 1));
          if (isValidResume) {
            resuming = true;
            totalBytes = parsed.total ??
                (response.contentLength > 0
                    ? existingLength + response.contentLength
                    : null);
            break;
          }
          await _drainAndCloseOpened(opened);
          if (!allowRangeRetry) {
            throw const UpdateServiceException('服务器返回了无效的断点续传响应。');
          }
          allowRangeRetry = false;
          existingLength = 0;
          continue;
        }

        if (status == HttpStatus.ok) {
          resuming = false;
          existingLength = 0;
          totalBytes = response.contentLength > 0
              ? response.contentLength
              : null;
          break;
        }

        if (existingLength > 0 &&
            status == HttpStatus.requestedRangeNotSatisfiable &&
            allowRangeRetry) {
          await _drainAndCloseOpened(opened);
          allowRangeRetry = false;
          final existingHash = (await _computeFileSha256(partial))
              .toLowerCase();
          if (existingHash.isNotEmpty &&
              existingHash == info.sha256.toLowerCase()) {
            onProgress?.call(existingLength, existingLength);
            await partial.rename(destination.path);
            return destination;
          }
          existingLength = 0;
          await _safeDeleteFile(partial);
          continue;
        }

        await _drainAndCloseOpened(opened);
        throw UpdateServiceException('安装包下载失败（HTTP $status）。');
      }

      final response = opened.response;
      final progressWatch = Stopwatch()..start();
      int? lastReportedLength;
      Duration? lastReportedAt;

      void reportProgress(int received, {bool force = false}) {
        if (onProgress == null) return;
        final elapsed = progressWatch.elapsed;
        if (!force &&
            lastReportedAt != null &&
            (elapsed - lastReportedAt!) < progressInterval) {
          return;
        }
        if (lastReportedLength == received && !force) return;
        lastReportedLength = received;
        lastReportedAt = elapsed;
        onProgress(received, totalBytes);
      }

      var length = existingLength;
      _DigestSink? digestSink;
      try {
        final sink = partial.openWrite(
          mode: resuming ? FileMode.append : FileMode.write,
        );
        final activeDigestSink = resuming ? null : _DigestSink();
        digestSink = activeDigestSink;
        final hashInput = activeDigestSink == null
            ? null
            : sha256.startChunkedConversion(activeDigestSink);
        try {
          await for (final chunk in response.timeout(chunkTimeout)) {
            if (_disposed) {
              throw const UpdateServiceException('更新下载已取消。');
            }
            length += chunk.length;
            if (length > _maxInstallerBytes) {
              deletePartialOnError = true;
              throw const UpdateServiceException('安装包超过 500MB，已取消下载。');
            }
            sink.add(chunk);
            hashInput?.add(chunk);
            reportProgress(length);
          }
          await sink.flush();
          if (lastReportedLength != length) {
            reportProgress(length, force: true);
          }
        } finally {
          await sink.close();
          hashInput?.close();
          activeDigestSink?.close();
        }
      } finally {
        if (opened.ownsClient) {
          _activeClients.remove(opened.client);
          opened.client.close(force: true);
        }
      }

      final actualHex = resuming
          ? (await _computeFileSha256(partial)).toLowerCase()
          : (digestSink?.value?.toString().toLowerCase() ?? '');
      if (actualHex.isEmpty || actualHex != info.sha256.toLowerCase()) {
        deletePartialOnError = true;
        throw const UpdateServiceException('安装包校验失败，可能已损坏或被篡改。');
      }
      await partial.rename(destination.path);
      return destination;
    } catch (_) {
      if (deletePartialOnError) {
        if (ownsTempDir) {
          await _safeDeleteDirectory(directory);
        } else {
          await _safeDeleteFile(partial);
        }
      }
      rethrow;
    } finally {
      _activeDownloadDirs.remove(dirKey);
    }
  }

  Directory _resolveResumeDirectory(UpdateInfo info) {
    final safeVersion = info.version
        .toString()
        .replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final hashPrefix = info.sha256.toLowerCase();
    final hashTag = hashPrefix.length >= 12
        ? hashPrefix.substring(0, 12)
        : hashPrefix;
    return Directory(
      p.join(Directory.systemTemp.path, '$_tempDirPrefix$safeVersion-$hashTag'),
    );
  }

  Future<int> _readExistingPartialLength(File partial) async {
    try {
      if (!await partial.exists()) return 0;
      final len = await partial.length();
      if (len <= 0) return 0;
      if (len >= _maxInstallerBytes) {
        await _safeDeleteFile(partial);
        return 0;
      }
      return len;
    } catch (_) {
      return 0;
    }
  }

  ({int start, int end, int? total})? _parseContentRange(String? header) {
    if (header == null) return null;
    final match = RegExp(
      r'^bytes\s+(\d+)-(\d+)/(\d+|\*)$',
      caseSensitive: false,
    ).firstMatch(header.trim());
    if (match == null) return null;
    final start = int.tryParse(match.group(1)!);
    final end = int.tryParse(match.group(2)!);
    if (start == null || end == null || start < 0 || end < start) return null;
    final totalRaw = match.group(3)!;
    final total = totalRaw == '*' ? null : int.tryParse(totalRaw);
    if (total != null && (total <= 0 || end >= total)) return null;
    return (start: start, end: end, total: total);
  }

  Future<String> _computeFileSha256(File file) async {
    final digestSink = _DigestSink();
    final input = sha256.startChunkedConversion(digestSink);
    try {
      await for (final chunk in file.openRead()) {
        input.add(chunk);
      }
    } finally {
      input.close();
    }
    return digestSink.value?.toString() ?? '';
  }

  Future<void> _drainAndCloseOpened(
    ({HttpClient client, HttpClientResponse response, bool ownsClient}) opened,
  ) async {
    if (opened.ownsClient) {
      _activeClients.remove(opened.client);
      opened.client.close(force: true);
      return;
    }
    try {
      await opened.response.drain<void>().timeout(const Duration(seconds: 2));
    } catch (_) {
      // 忽略超时或断开的响应体排空异常。
    }
  }

  Future<void> _safeDeleteFile(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // 忽略清理临时文件失败。
    }
  }

  /// 清理系统临时目录下超过 [maxAge] 的旧更新安装目录，避免长期堆积。
  static Future<int> cleanupStaleTempDirs({
    Duration maxAge = const Duration(hours: 24),
    Directory? rootDir,
    Directory? excludeDir,
  }) async {
    var removed = 0;
    final dir = rootDir ?? Directory.systemTemp;
    final cutoff = DateTime.now().subtract(maxAge);
    final excludeKey = excludeDir == null
        ? null
        : p.normalize(excludeDir.absolute.path).toLowerCase();
    try {
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! Directory) continue;
        final name = p.basename(entity.path);
        if (!name.startsWith(_tempDirPrefix)) continue;
        if (excludeKey != null &&
            p.normalize(entity.absolute.path).toLowerCase() == excludeKey) {
          continue;
        }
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
    Map<String, String>? extraHeaders,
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
        extraHeaders?.forEach(request.headers.set);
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
    return _allowedDownloadHosts.contains(host);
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
