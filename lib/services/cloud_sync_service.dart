import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../models.dart';
import 'app_logger.dart';
import 'cloud_sync_store.dart';

class CloudSyncException implements Exception {
  const CloudSyncException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  bool get isUnauthorized => statusCode == HttpStatus.unauthorized;

  @override
  String toString() => message;
}

class CloudAuthResult {
  const CloudAuthResult({
    required this.accessToken,
    required this.userId,
    required this.username,
    required this.displayName,
    this.role = 'user',
    this.expiresAt = '',
  });

  final String accessToken;
  final String userId;
  final String username;
  final String displayName;
  final String role;
  final String expiresAt;

  factory CloudAuthResult.fromJson(Map<String, dynamic> json) {
    final user = json['user'] is Map
        ? Map<String, dynamic>.from(json['user'] as Map)
        : const <String, dynamic>{};
    final username = (user['username'] as String?) ?? '';
    return CloudAuthResult(
      accessToken: (json['accessToken'] as String?) ?? '',
      userId: (user['id'] as String?) ?? '',
      username: username,
      displayName: (user['displayName'] as String?) ?? username,
      role: (user['role'] as String?) ?? 'user',
      expiresAt: (json['expiresAt'] as String?) ?? '',
    );
  }
}

class CloudBackupMeta {
  const CloudBackupMeta({
    required this.uploadedAt,
    required this.exportedAt,
    required this.sha256,
    required this.sizeBytes,
  });

  final DateTime? uploadedAt;
  final DateTime? exportedAt;
  final String sha256;
  final int sizeBytes;

  factory CloudBackupMeta.fromJson(Map<String, dynamic> json) {
    return CloudBackupMeta(
      uploadedAt: DateTime.tryParse((json['uploadedAt'] as String?) ?? ''),
      exportedAt: DateTime.tryParse((json['exportedAt'] as String?) ?? ''),
      sha256: (json['sha256'] as String?) ?? '',
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
    );
  }
}

class CloudStatus {
  const CloudStatus({
    required this.backup,
    required this.episodeCount,
    required this.storageUsageBytes,
    this.storageQuotaBytes = 0,
    this.articleCount = 0,
    this.savedWordCount = 0,
  });

  final CloudBackupMeta? backup;
  final int episodeCount;
  final int storageUsageBytes;
  final int storageQuotaBytes;
  final int articleCount;
  final int savedWordCount;

  factory CloudStatus.fromJson(Map<String, dynamic> json) {
    final rawBackup = json['backup'];
    return CloudStatus(
      backup: rawBackup is Map
          ? CloudBackupMeta.fromJson(Map<String, dynamic>.from(rawBackup))
          : null,
      episodeCount: (json['episodeCount'] as num?)?.toInt() ?? 0,
      storageUsageBytes: (json['storageUsageBytes'] as num?)?.toInt() ?? 0,
      storageQuotaBytes: (json['storageQuotaBytes'] as num?)?.toInt() ?? 0,
      articleCount: (json['articleCount'] as num?)?.toInt() ?? 0,
      savedWordCount: (json['savedWordCount'] as num?)?.toInt() ?? 0,
    );
  }
}

class CloudEpisodeSummary {
  const CloudEpisodeSummary({
    required this.id,
    required this.series,
    required this.title,
    required this.durationSeconds,
    required this.sentenceCount,
    required this.audioSizeBytes,
    this.pushedAt,
    this.isDemo = false,
  });

  final String id;
  final String series;
  final String title;
  final double durationSeconds;
  final int sentenceCount;
  final int audioSizeBytes;
  final DateTime? pushedAt;
  final bool isDemo;

  factory CloudEpisodeSummary.fromJson(Map<String, dynamic> json) {
    return CloudEpisodeSummary(
      id: (json['id'] as String?) ?? '',
      series: (json['series'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      durationSeconds: (json['duration'] as num?)?.toDouble() ?? 0,
      sentenceCount: (json['sentenceCount'] as num?)?.toInt() ?? 0,
      audioSizeBytes: (json['audioSizeBytes'] as num?)?.toInt() ?? 0,
      pushedAt: DateTime.tryParse((json['pushedAt'] as String?) ?? ''),
      isDemo: json['isDemo'] == true,
    );
  }
}

/// 为任意中英文精听集生成稳定且符合服务端规则的 ASCII ID（`ep-<12位hex>`）。
String deriveCloudEpisodeId(String series, String folder) {
  final digest = sha1.convert(utf8.encode('$series/$folder')).toString();
  return 'ep-${digest.substring(0, 12)}';
}

/// 多用户云服务器通信客户端（默认直连，绕过海外下载代理）。
class CloudSyncService {
  CloudSyncService({HttpClient Function()? httpClientFactory})
    : _httpClientFactory = httpClientFactory ?? _defaultDirectClient;

  final HttpClient Function() _httpClientFactory;

  static HttpClient _defaultDirectClient() {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..idleTimeout = const Duration(seconds: 15);
    client.findProxy = (_) => 'DIRECT';
    return client;
  }

  Uri _buildUri(String serverUrl, String path) {
    final base = normalizeCloudServerUrl(serverUrl);
    return Uri.parse('$base$path');
  }

  String _requireToken(String token) {
    final trimmed = token.trim();
    if (trimmed.isEmpty) {
      throw const CloudSyncException('请先登录云端账号。');
    }
    return trimmed;
  }

  Future<CloudAuthResult> register({
    required String serverUrl,
    required String username,
    required String password,
    String displayName = '',
    String inviteCode = '',
    String deviceName = 'Windows Desktop',
  }) async {
    final json = await _requestJson(
      method: 'POST',
      uri: _buildUri(serverUrl, '/api/auth/register'),
      bodyBytes: Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'username': username.trim(),
            'password': password,
            'displayName': displayName.trim(),
            'inviteCode': inviteCode.trim(),
            'deviceName': deviceName,
          }),
        ),
      ),
      contentType: 'application/json; charset=utf-8',
    );
    return CloudAuthResult.fromJson(json);
  }

  Future<CloudAuthResult> login({
    required String serverUrl,
    required String username,
    required String password,
    String deviceName = 'Windows Desktop',
  }) async {
    final json = await _requestJson(
      method: 'POST',
      uri: _buildUri(serverUrl, '/api/auth/login'),
      bodyBytes: Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'username': username.trim(),
            'password': password,
            'deviceName': deviceName,
          }),
        ),
      ),
      contentType: 'application/json; charset=utf-8',
    );
    return CloudAuthResult.fromJson(json);
  }

  Future<void> logout({
    required String serverUrl,
    required String token,
  }) async {
    try {
      await _requestJson(
        method: 'POST',
        uri: _buildUri(serverUrl, '/api/auth/logout'),
        token: _requireToken(token),
      );
    } catch (error, stack) {
      AppLogger.write('CloudSyncService.logout', error, stack);
    }
  }

  Future<Map<String, dynamic>> fetchMe({
    required String serverUrl,
    required String token,
  }) {
    return _requestJson(
      method: 'GET',
      uri: _buildUri(serverUrl, '/api/auth/me'),
      token: _requireToken(token),
    );
  }

  Future<Map<String, dynamic>> syncReading({
    required String serverUrl,
    required String token,
    required Map<String, dynamic> payload,
  }) {
    return _requestJson(
      method: 'POST',
      uri: _buildUri(serverUrl, '/api/sync/reading'),
      token: _requireToken(token),
      bodyBytes: Uint8List.fromList(utf8.encode(jsonEncode(payload))),
      contentType: 'application/json; charset=utf-8',
      timeout: const Duration(seconds: 60),
    );
  }

  Future<Map<String, dynamic>> syncListening({
    required String serverUrl,
    required String token,
    required Map<String, dynamic> payload,
  }) {
    return _requestJson(
      method: 'POST',
      uri: _buildUri(serverUrl, '/api/sync/listening'),
      token: _requireToken(token),
      bodyBytes: Uint8List.fromList(utf8.encode(jsonEncode(payload))),
      contentType: 'application/json; charset=utf-8',
      timeout: const Duration(seconds: 30),
    );
  }

  Future<CloudStatus> testConnection({
    required String serverUrl,
    required String token,
  }) async {
    final json = await _requestJson(
      method: 'GET',
      uri: _buildUri(serverUrl, '/api/status'),
      token: _requireToken(token),
    );
    return CloudStatus.fromJson(json);
  }

  Future<CloudBackupMeta> uploadBackup({
    required String serverUrl,
    required String token,
    required Uint8List zipBytes,
  }) async {
    final json = await _requestJson(
      method: 'POST',
      uri: _buildUri(serverUrl, '/api/backup'),
      token: _requireToken(token),
      bodyBytes: zipBytes,
      contentType: 'application/zip',
      timeout: const Duration(minutes: 3),
    );
    return CloudBackupMeta.fromJson(json);
  }

  Future<Uint8List> downloadLatestBackup({
    required String serverUrl,
    required String token,
  }) async {
    return _requestBytes(
      method: 'GET',
      uri: _buildUri(serverUrl, '/api/backup/latest'),
      token: _requireToken(token),
      timeout: const Duration(minutes: 3),
    );
  }

  Future<List<CloudEpisodeSummary>> listEpisodes({
    required String serverUrl,
    required String token,
  }) async {
    final json = await _requestJson(
      method: 'GET',
      uri: _buildUri(serverUrl, '/api/episodes'),
      token: _requireToken(token),
    );
    final rawList = json['episodes'];
    if (rawList is! List) return const [];
    return [
      for (final item in rawList)
        if (item is Map)
          CloudEpisodeSummary.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  Future<CloudEpisodeSummary> pushEpisode({
    required String serverUrl,
    required String token,
    required Episode episode,
    required List<Sentence> sentences,
    Set<int> starredIndices = const <int>{},
  }) async {
    final audioPath = episode.audioPath;
    if (audioPath == null || audioPath.trim().isEmpty) {
      throw const CloudSyncException('当前精听集缺少本地音频文件，无法推送。');
    }
    final audioFile = File(audioPath);
    if (!await audioFile.exists()) {
      throw const CloudSyncException('找不到本地音频文件，无法推送。');
    }
    if (sentences.isEmpty) {
      throw const CloudSyncException('当前精听集没有字幕句子，无法推送。');
    }

    final episodeId = deriveCloudEpisodeId(episode.series, episode.folder);
    final duration = sentences.isNotEmpty ? sentences.last.end : 0.0;
    final metaJson = jsonEncode({
      'series': episode.series,
      'title': episode.title,
      'duration': duration,
      'starredIndices': (starredIndices.toList()..sort()),
    });
    final sentencesJson = jsonEncode([
      for (final s in sentences)
        {
          'index': s.index,
          'start': s.start,
          'end': s.end,
          'text': s.text,
          'zh': s.zh,
        },
    ]);

    final audioLength = await audioFile.length();
    final audioName = p.basename(audioPath);
    final boundary =
        '----EnglishLearnBoundary${DateTime.now().microsecondsSinceEpoch}${Random().nextInt(99999)}';
    final prefixBytes = _buildMultipartPrefix(
      boundary: boundary,
      fields: {'meta': metaJson, 'sentences': sentencesJson},
      fileField: 'audio',
      fileName: audioName,
    );
    final suffixBytes = Uint8List.fromList(utf8.encode('\r\n--$boundary--\r\n'));

    final json = await _requestJson(
      method: 'POST',
      uri: _buildUri(serverUrl, '/api/episodes/$episodeId'),
      token: _requireToken(token),
      contentType: 'multipart/form-data; boundary=$boundary',
      contentLength: prefixBytes.length + audioLength + suffixBytes.length,
      bodyWriter: (request) async {
        request.add(prefixBytes);
        await request.addStream(audioFile.openRead());
        request.add(suffixBytes);
      },
      timeout: const Duration(minutes: 5),
    );
    return CloudEpisodeSummary.fromJson(json);
  }

  Future<void> deleteEpisode({
    required String serverUrl,
    required String token,
    required String episodeId,
  }) async {
    await _requestJson(
      method: 'DELETE',
      uri: _buildUri(
        serverUrl,
        '/api/episodes/${Uri.encodeComponent(episodeId)}',
      ),
      token: _requireToken(token),
    );
  }

  Uint8List _buildMultipartPrefix({
    required String boundary,
    required Map<String, String> fields,
    required String fileField,
    required String fileName,
  }) {
    final builder = BytesBuilder(copy: false);
    for (final entry in fields.entries) {
      builder.add(
        utf8.encode(
          '--$boundary\r\n'
          'Content-Disposition: form-data; name="${entry.key}"\r\n'
          'Content-Type: application/json; charset=utf-8\r\n\r\n'
          '${entry.value}\r\n',
        ),
      );
    }
    final safeName = fileName.replaceAll('"', '_');
    builder.add(
      utf8.encode(
        '--$boundary\r\n'
        'Content-Disposition: form-data; name="$fileField"; filename="$safeName"\r\n'
        'Content-Type: application/octet-stream\r\n\r\n',
      ),
    );
    return builder.takeBytes();
  }

  Future<Map<String, dynamic>> _requestJson({
    required String method,
    required Uri uri,
    String? token,
    Uint8List? bodyBytes,
    int? contentLength,
    Future<void> Function(HttpClientRequest request)? bodyWriter,
    String? contentType,
    Duration timeout = const Duration(seconds: 25),
  }) async {
    final bytes = await _requestBytes(
      method: method,
      uri: uri,
      token: token,
      bodyBytes: bodyBytes,
      contentLength: contentLength,
      bodyWriter: bodyWriter,
      contentType: contentType,
      timeout: timeout,
    );
    final raw = utf8.decode(bytes);
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw const CloudSyncException('云端返回格式异常。');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<Uint8List> _requestBytes({
    required String method,
    required Uri uri,
    String? token,
    Uint8List? bodyBytes,
    int? contentLength,
    Future<void> Function(HttpClientRequest request)? bodyWriter,
    String? contentType,
    Duration timeout = const Duration(seconds: 25),
  }) async {
    final client = _httpClientFactory();
    try {
      final request = await client.openUrl(method, uri).timeout(timeout);
      request.followRedirects = false;
      if (token != null && token.trim().isNotEmpty) {
        request.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer ${token.trim()}',
        );
      }
      request.headers.set(HttpHeaders.acceptHeader, '*/*');
      if (contentType != null) {
        request.headers.set(HttpHeaders.contentTypeHeader, contentType);
      }
      if (bodyWriter != null) {
        if (contentLength != null) {
          request.contentLength = contentLength;
        }
        await bodyWriter(request);
      } else if (bodyBytes != null) {
        request.contentLength = bodyBytes.length;
        request.add(bodyBytes);
      }
      final response = await request.close().timeout(timeout);
      if (response.statusCode >= 300 && response.statusCode < 400) {
        await response.drain<void>();
        throw CloudSyncException(
          '云端请求返回重定向（HTTP ${response.statusCode}），为保护凭据安全已中止，请直接配置最终 HTTPS 地址。',
          statusCode: response.statusCode,
        );
      }
      final chunks = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(timeout)) {
        chunks.add(chunk);
      }
      final data = chunks.takeBytes();

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return data;
      }

      String detail = _extractErrorDetail(data);
      if (response.statusCode == HttpStatus.unauthorized) {
        detail = detail.isEmpty ? '登录状态无效或已过期，请重新登录。' : detail;
      } else if (response.statusCode == HttpStatus.notFound) {
        detail = detail.isEmpty ? '云端未找到目标资源。' : detail;
      } else if (detail.isEmpty) {
        detail = '云端服务返回错误（HTTP ${response.statusCode}）。';
      }
      throw CloudSyncException(detail, statusCode: response.statusCode);
    } on CloudSyncException {
      rethrow;
    } on FormatException catch (e) {
      throw CloudSyncException(e.message);
    } on SocketException catch (e) {
      throw CloudSyncException('无法连接到云端服务器（${e.message}），请检查地址和端口放行状态。');
    } on HttpException catch (e) {
      throw CloudSyncException('云端请求失败：${e.message}');
    } catch (e) {
      throw CloudSyncException('云端同步异常：$e');
    } finally {
      client.close(force: true);
    }
  }

  String _extractErrorDetail(Uint8List data) {
    if (data.isEmpty) return '';
    try {
      final decoded = jsonDecode(utf8.decode(data, allowMalformed: true));
      if (decoded is Map && decoded['detail'] is String) {
        return (decoded['detail'] as String).trim();
      }
    } catch (_) {}
    return '';
  }
}
