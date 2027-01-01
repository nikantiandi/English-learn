import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'app_http_client.dart';
import 'app_paths.dart';
import 'pronunciation_service.dart';

typedef PronunciationAudioFetcher =
    Future<({Uint8List bytes, String? contentType})?> Function(
      Uri uri,
      Duration timeout,
    );

/// 单词/短语在线真人发音的本地磁盘缓存。
///
/// 使用公开词典语音接口按口音（美音/英音）拉取 MP3 并缓存至用户目录；
/// 命中后离线直接播放，拉取失败时记录短时负缓存并快速交由调用方回退系统语音。
class PronunciationAudioCache {
  PronunciationAudioCache({
    String? cacheDir,
    this.httpClientFactory,
    this.fetcher,
    DateTime Function()? clock,
    this.requestTimeout = const Duration(milliseconds: 2500),
    this.failureCooldown = const Duration(minutes: 5),
    this.maxBytes = 50 * 1024 * 1024,
    this.maxFiles = 2000,
    bool? networkEnabled,
  }) : cacheDir =
           cacheDir ??
           p.join(AppPaths.resolveDataDirectory(), 'cache', 'pronunciation'),
       _clock = clock ?? DateTime.now,
       _networkEnabled =
           networkEnabled ?? !Platform.environment.containsKey('FLUTTER_TEST');

  final String cacheDir;
  final AppHttpClientFactory? httpClientFactory;
  final PronunciationAudioFetcher? fetcher;
  final DateTime Function() _clock;
  final Duration requestTimeout;
  final Duration failureCooldown;
  final int maxBytes;
  final int maxFiles;
  final bool _networkEnabled;

  static const int minAudioBytes = 512;
  static const int maxAudioBytes = 512 * 1024;
  static final RegExp _hasAsciiLetter = RegExp(r'[A-Za-z]');
  static final RegExp _multiSpace = RegExp(r'\s+');
  static final RegExp _nonSlugChar = RegExp(r'[^a-z0-9]+');

  final Map<String, Future<File?>> _inFlight = <String, Future<File?>>{};
  final Map<String, DateTime> _failedUntil = <String, DateTime>{};
  HttpClient? _pooledClient;
  HttpProxyConfigSnapshot? _pooledProxyConfig;
  DateTime? _pooledProxyConfigAt;
  static const Duration _proxyConfigCacheTtl = Duration(seconds: 30);
  bool _evicting = false;
  bool _disposed = false;

  /// 判断输入文本是否适合走词典真人音频（单词与不超过 4 个词的短语）。
  static bool isEligibleForHumanAudio(String text) {
    final normalized = normalizeQuery(text);
    if (normalized.isEmpty || normalized.length > 60) return false;
    if (!_hasAsciiLetter.hasMatch(normalized)) return false;
    final words = normalized.split(' ');
    return words.length <= 4;
  }

  static String normalizeQuery(String text) {
    return text.trim().replaceAll(_multiSpace, ' ').toLowerCase();
  }

  static Uri buildYoudaoVoiceUri(String normalizedText, PronunciationAccent accent) {
    // 有道词典语音接口：type=1 英音，type=2 美音。
    final type = accent == PronunciationAccent.uk ? '1' : '2';
    return Uri.https('dict.youdao.com', '/dictvoice', <String, String>{
      'audio': normalizedText,
      'type': type,
    });
  }

  static bool isValidAudioBytes(Uint8List bytes, {String? contentType}) {
    if (bytes.length < minAudioBytes || bytes.length > maxAudioBytes) {
      return false;
    }
    final ct = contentType?.trim().toLowerCase() ?? '';
    if (ct.startsWith('text/') || ct.contains('html') || ct.contains('json')) {
      return false;
    }
    // MP3 ID3 tag
    if (bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33) return true;
    // MP3 MPEG audio frame sync (11 bits set)
    if (bytes[0] == 0xFF && (bytes[1] & 0xE0) == 0xE0) return true;
    // WAV RIFF
    if (bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46) {
      return true;
    }
    // OGG
    if (bytes[0] == 0x4F &&
        bytes[1] == 0x67 &&
        bytes[2] == 0x67 &&
        bytes[3] == 0x53) {
      return true;
    }
    // MP4 / M4A ftyp
    if (bytes.length >= 8 &&
        bytes[4] == 0x66 &&
        bytes[5] == 0x74 &&
        bytes[6] == 0x79 &&
        bytes[7] == 0x70) {
      return true;
    }
    return ct.startsWith('audio/');
  }

  String cacheFilePathFor(String text, PronunciationAccent accent) {
    final normalized = normalizeQuery(text);
    final hash = sha1.convert(utf8.encode('${accent.name}:$normalized'));
    final shortHash = hash.toString().substring(0, 10);
    final slugRaw = normalized.replaceAll(_nonSlugChar, '_').replaceAll(
      RegExp(r'^_+|_+$'),
      '',
    );
    final slug = slugRaw.length > 24 ? slugRaw.substring(0, 24) : slugRaw;
    final safeSlug = slug.isEmpty ? 'word' : slug;
    return p.join(cacheDir, '${accent.name}_${safeSlug}_$shortHash.mp3');
  }

  /// 获取或下载对应词条的本地真人发音音频文件；不可用或超时时返回 `null`。
  Future<File?> resolveAudioFile(
    String text,
    PronunciationAccent accent,
  ) async {
    if (_disposed || !isEligibleForHumanAudio(text)) return null;
    final normalized = normalizeQuery(text);
    final targetPath = cacheFilePathFor(normalized, accent);
    final targetFile = File(targetPath);

    try {
      if (await targetFile.exists()) {
        final stat = await targetFile.stat();
        if (stat.size >= minAudioBytes) {
          unawaited(_touchFileQuietly(targetFile));
          return targetFile;
        }
        await targetFile.delete().catchError((_) => targetFile);
      }
    } catch (_) {
      // 忽略本地检查异常，继续尝试拉取。
    }

    if (!_networkEnabled && fetcher == null) return null;

    final key = '${accent.name}:$normalized';
    final now = _clock();
    final failedUntil = _failedUntil[key];
    if (failedUntil != null && now.isBefore(failedUntil)) {
      return null;
    }

    final existing = _inFlight[key];
    if (existing != null) return existing;

    final future = _fetchAndCache(normalized, accent, targetFile, key);
    _inFlight[key] = future;
    return future.whenComplete(() {
      if (identical(_inFlight[key], future)) {
        _inFlight.remove(key);
      }
    });
  }

  Future<File?> _fetchAndCache(
    String normalized,
    PronunciationAccent accent,
    File targetFile,
    String key,
  ) async {
    try {
      final uri = buildYoudaoVoiceUri(normalized, accent);
      final result = await (fetcher != null
          ? fetcher!(uri, requestTimeout)
          : _downloadViaHttp(uri));
      if (_disposed || result == null) {
        _failedUntil[key] = _clock().add(failureCooldown);
        return null;
      }
      if (!isValidAudioBytes(result.bytes, contentType: result.contentType)) {
        _failedUntil[key] = _clock().add(failureCooldown);
        return null;
      }

      final dir = Directory(cacheDir);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final tmp = File(
        '${targetFile.path}.${_clock().microsecondsSinceEpoch}.tmp',
      );
      try {
        await tmp.writeAsBytes(result.bytes, flush: true);
        if (await targetFile.exists()) {
          await targetFile.delete().catchError((_) => targetFile);
        }
        await tmp.rename(targetFile.path);
      } finally {
        if (await tmp.exists()) {
          await tmp.delete().catchError((_) => tmp);
        }
      }

      _failedUntil.remove(key);
      unawaited(_evictIfNeeded());
      return targetFile;
    } catch (_) {
      _failedUntil[key] = _clock().add(failureCooldown);
      return null;
    }
  }

  Future<({Uint8List bytes, String? contentType})?> _downloadViaHttp(
    Uri uri,
  ) async {
    final deadline = DateTime.now().add(requestTimeout);
    Duration remaining() {
      final left = deadline.difference(DateTime.now());
      if (left <= Duration.zero) {
        throw TimeoutException('Pronunciation audio fetch timed out');
      }
      return left;
    }

    final client = await _acquireHttpClient();
    final request = await client.getUrl(uri).timeout(remaining());
    request.headers.set(HttpHeaders.userAgentHeader, 'EnglishLearn/1.0');
    final response = await request.close().timeout(remaining());
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      return null;
    }
    final contentType = response.headers.contentType?.mimeType;
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(remaining())) {
      builder.add(chunk);
      if (builder.length > maxAudioBytes) {
        return null;
      }
    }
    return (bytes: builder.takeBytes(), contentType: contentType);
  }

  Future<HttpClient> _acquireHttpClient() async {
    final factory = httpClientFactory;
    if (factory == null) {
      return _pooledClient ??= HttpClient()..connectionTimeout = requestTimeout;
    }
    final now = _clock();
    final existing = _pooledClient;
    final lastChecked = _pooledProxyConfigAt;
    if (existing != null &&
        lastChecked != null &&
        now.difference(lastChecked) < _proxyConfigCacheTtl) {
      return existing;
    }
    final snapshot = await factory.resolveProxyConfig();
    _pooledProxyConfigAt = _clock();
    if (existing != null && _pooledProxyConfig == snapshot) {
      return existing;
    }
    final created = factory.createFromSnapshot(
      snapshot,
      connectionTimeout: requestTimeout,
    );
    _pooledClient = created;
    _pooledProxyConfig = snapshot;
    existing?.close(force: false);
    return created;
  }

  Future<void> _touchFileQuietly(File file) async {
    try {
      await file.setLastModified(_clock());
    } catch (_) {
      // 仅用于近似 LRU，忽略只读/占用错误。
    }
  }

  Future<void> _evictIfNeeded() async {
    if (_evicting || _disposed) return;
    _evicting = true;
    try {
      final dir = Directory(cacheDir);
      if (!await dir.exists()) return;
      final entries = <({File file, int size, DateTime modified})>[];
      var totalBytes = 0;
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        if (!entity.path.toLowerCase().endsWith('.mp3')) continue;
        final stat = await entity.stat();
        totalBytes += stat.size;
        entries.add((
          file: entity,
          size: stat.size,
          modified: stat.modified,
        ));
      }
      if (totalBytes <= maxBytes && entries.length <= maxFiles) return;

      entries.sort((a, b) => a.modified.compareTo(b.modified));
      final targetBytes = (maxBytes * 0.8).round();
      final targetFiles = (maxFiles * 0.8).round();
      var remainingFiles = entries.length;
      for (final entry in entries) {
        if (totalBytes <= targetBytes && remainingFiles <= targetFiles) break;
        try {
          await entry.file.delete();
          totalBytes -= entry.size;
          remainingFiles--;
        } catch (_) {
          // 跳过被播放器占用的文件。
        }
      }
    } catch (_) {
      // 清理失败不影响主流程。
    } finally {
      _evicting = false;
    }
  }

  /// 统计当前缓存文件数与总字节数。
  Future<({int fileCount, int totalBytes})> stats() async {
    final dir = Directory(cacheDir);
    if (!await dir.exists()) return (fileCount: 0, totalBytes: 0);
    var count = 0;
    var bytes = 0;
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      if (!entity.path.toLowerCase().endsWith('.mp3')) continue;
      final stat = await entity.stat();
      count++;
      bytes += stat.size;
    }
    return (fileCount: count, totalBytes: bytes);
  }

  /// 清空本地真人发音缓存文件与失败冷却记录。
  Future<int> clear() async {
    _failedUntil.clear();
    final dir = Directory(cacheDir);
    if (!await dir.exists()) return 0;
    var deleted = 0;
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      try {
        await entity.delete();
        deleted++;
      } catch (_) {
        // 忽略正在播放占用的文件。
      }
    }
    return deleted;
  }

  void dispose() {
    _disposed = true;
    _pooledClient?.close(force: true);
    _pooledClient = null;
  }
}
