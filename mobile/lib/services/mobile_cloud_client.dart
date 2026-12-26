import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../models/models.dart';

const String defaultCloudServerUrl = 'http://47.93.63.138:8765';

String normalizeServerUrl(String raw) {
  var trimmed = raw.trim();
  if (trimmed.isEmpty) return defaultCloudServerUrl;
  if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
    trimmed = 'https://$trimmed';
  }
  while (trimmed.endsWith('/')) {
    trimmed = trimmed.substring(0, trimmed.length - 1);
  }
  return trimmed;
}

/// 当地址为非本机回环的明文 `http://` 时返回 `true`，供界面提示 TLS 风险。
bool isInsecureRemoteCloudUrl(String raw) {
  final parsed = Uri.tryParse(raw.trim());
  if (parsed == null || parsed.scheme.toLowerCase() != 'http') return false;
  final host = parsed.host.trim().toLowerCase();
  return host != 'localhost' && host != '127.0.0.1' && host != '::1';
}

class MobileCloudException implements Exception {
  const MobileCloudException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() => message;
}

class MobileDownloadCancelledException implements Exception {
  const MobileDownloadCancelledException([this.message = '已取消音频下载']);

  final String message;

  @override
  String toString() => message;
}

class MobileDownloadCancelToken {
  bool _cancelled = false;
  final List<void Function()> _listeners = [];

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    final copy = List<void Function()>.from(_listeners);
    _listeners.clear();
    for (final fn in copy) {
      try {
        fn();
      } catch (_) {}
    }
  }

  void onCancel(void Function() listener) {
    if (_cancelled) {
      listener();
    } else {
      _listeners.add(listener);
    }
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }
}

class MobileCloudClient {
  MobileCloudClient({HttpClient Function()? httpClientFactory})
      : _customHttpClientFactory = httpClientFactory;

  final HttpClient Function()? _customHttpClientFactory;
  HttpClient? _sharedClient;

  static HttpClient _defaultClient() {
    return HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..idleTimeout = const Duration(seconds: 15)
      ..maxConnectionsPerHost = 6;
  }

  HttpClient _acquireJsonClient() {
    if (_customHttpClientFactory != null) {
      return _customHttpClientFactory();
    }
    return _sharedClient ??= _defaultClient();
  }

  HttpClient _createDownloadClient() {
    return (_customHttpClientFactory ?? _defaultClient)();
  }

  void close({bool force = false}) {
    final client = _sharedClient;
    _sharedClient = null;
    client?.close(force: force);
  }

  Uri _uri(String serverUrl, String path) {
    return Uri.parse('${normalizeServerUrl(serverUrl)}$path');
  }

  Future<CloudServerHealth> checkHealth(String serverUrl) async {
    final json = await _requestJson(
      method: 'GET',
      uri: _uri(serverUrl, '/api/health'),
    );
    return CloudServerHealth.fromJson(json);
  }

  Future<AuthSession> register({
    required String serverUrl,
    required String username,
    required String password,
    String displayName = '',
    String inviteCode = '',
    String deviceName = 'Android Phone',
  }) async {
    final normUrl = normalizeServerUrl(serverUrl);
    final json = await _requestJson(
      method: 'POST',
      uri: _uri(normUrl, '/api/auth/register'),
      jsonBody: {
        'username': username.trim(),
        'password': password,
        'displayName': displayName.trim(),
        'inviteCode': inviteCode.trim(),
        'deviceName': deviceName,
      },
    );
    return AuthSession(
      serverUrl: normUrl,
      accessToken: (json['accessToken'] as String?) ?? '',
      expiresAt: (json['expiresAt'] as String?) ?? '',
      user: MobileUser.fromJson(
        Map<String, dynamic>.from((json['user'] as Map?) ?? const {}),
      ),
    );
  }

  Future<AuthSession> login({
    required String serverUrl,
    required String username,
    required String password,
    String deviceName = 'Android Phone',
  }) async {
    final normUrl = normalizeServerUrl(serverUrl);
    final json = await _requestJson(
      method: 'POST',
      uri: _uri(normUrl, '/api/auth/login'),
      jsonBody: {
        'username': username.trim(),
        'password': password,
        'deviceName': deviceName,
      },
    );
    return AuthSession(
      serverUrl: normUrl,
      accessToken: (json['accessToken'] as String?) ?? '',
      expiresAt: (json['expiresAt'] as String?) ?? '',
      user: MobileUser.fromJson(
        Map<String, dynamic>.from((json['user'] as Map?) ?? const {}),
      ),
    );
  }

  Future<void> logout({
    required String serverUrl,
    required String token,
  }) async {
    try {
      await _requestJson(
        method: 'POST',
        uri: _uri(serverUrl, '/api/auth/logout'),
        token: token,
      );
    } catch (_) {
      // Best-effort server revoke on logout
    }
  }

  Future<MobileUser> fetchMe({
    required String serverUrl,
    required String token,
  }) async {
    final json = await _requestJson(
      method: 'GET',
      uri: _uri(serverUrl, '/api/auth/me'),
      token: token,
    );
    return MobileUser.fromJson(
      Map<String, dynamic>.from((json['user'] as Map?) ?? const {}),
    );
  }

  Future<void> changePassword({
    required String serverUrl,
    required String token,
    required String oldPassword,
    required String newPassword,
  }) async {
    await _requestJson(
      method: 'POST',
      uri: _uri(serverUrl, '/api/auth/change-password'),
      token: token,
      jsonBody: {'oldPassword': oldPassword, 'newPassword': newPassword},
    );
  }

  Future<List<CloudSessionInfo>> listSessions({
    required String serverUrl,
    required String token,
  }) async {
    final json = await _requestJson(
      method: 'GET',
      uri: _uri(serverUrl, '/api/auth/sessions'),
      token: token,
    );
    final raw = json['sessions'];
    if (raw is! List) {
      throw const MobileCloudException('会话列表响应格式异常');
    }
    return [
      for (final item in raw)
        if (item is Map)
          CloudSessionInfo.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  Future<int> revokeOtherSessions({
    required String serverUrl,
    required String token,
  }) async {
    final json = await _requestJson(
      method: 'DELETE',
      uri: _uri(serverUrl, '/api/auth/sessions/others'),
      token: token,
    );
    return (json['revokedCount'] as num?)?.toInt() ?? 0;
  }

  Future<void> revokeSession({
    required String serverUrl,
    required String token,
    required String sessionId,
  }) async {
    await _requestJson(
      method: 'DELETE',
      uri: _uri(
        serverUrl,
        '/api/auth/sessions/${Uri.encodeComponent(sessionId)}',
      ),
      token: token,
    );
  }

  Future<void> deleteAccount({
    required String serverUrl,
    required String token,
    required String password,
  }) async {
    await _requestJson(
      method: 'DELETE',
      uri: _uri(serverUrl, '/api/auth/account'),
      token: token,
      jsonBody: {'password': password},
    );
  }

  Future<WrongBookResponse> fetchWrongBook({
    required String serverUrl,
    required String token,
    String status = 'active',
    String examType = 'all',
  }) async {
    final base = _uri(serverUrl, '/api/review/wrong-book');
    final uri = base.replace(queryParameters: {
      'status': status,
      'exam_type': examType,
    });
    final json = await _requestJson(
      method: 'GET',
      uri: uri,
      token: token,
    );
    return WrongBookResponse.fromJson(json);
  }

  Future<CloudAccountStatus> fetchStatus({
    required String serverUrl,
    required String token,
  }) async {
    final json = await _requestJson(
      method: 'GET',
      uri: _uri(serverUrl, '/api/status'),
      token: token,
    );
    return CloudAccountStatus.fromJson(json);
  }

  Future<Map<String, dynamic>> syncReading({
    required String serverUrl,
    required String token,
    required Map<String, dynamic> payload,
  }) {
    return _requestJson(
      method: 'POST',
      uri: _uri(serverUrl, '/api/sync/reading'),
      token: token,
      jsonBody: payload,
      timeout: const Duration(seconds: 45),
    );
  }

  Future<Map<String, dynamic>> syncListening({
    required String serverUrl,
    required String token,
    required Map<String, dynamic> payload,
  }) {
    return _requestJson(
      method: 'POST',
      uri: _uri(serverUrl, '/api/sync/listening'),
      token: token,
      jsonBody: payload,
      timeout: const Duration(seconds: 30),
    );
  }

  Future<List<MobileListeningEpisode>> listEpisodes({
    required String serverUrl,
    required String token,
  }) async {
    final json = await _requestJson(
      method: 'GET',
      uri: _uri(serverUrl, '/api/episodes'),
      token: token,
    );
    final raw = json['episodes'];
    if (raw is! List) {
      throw const MobileCloudException('服务器返回的精听列表格式无效。');
    }
    return [
      for (final item in raw)
        if (item is Map)
          MobileListeningEpisode.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  Future<({MobileListeningEpisode episode, List<MobileSubtitleItem> sentences})>
      fetchEpisodeDetail({
    required String serverUrl,
    required String token,
    required String episodeId,
  }) async {
    final json = await _requestJson(
      method: 'GET',
      uri: _uri(serverUrl, '/api/episodes/${Uri.encodeComponent(episodeId)}'),
      token: token,
    );
    final ep = MobileListeningEpisode.fromJson(json);
    final rawSentences = json['sentences'];
    final sentences = <MobileSubtitleItem>[
      if (rawSentences is List)
        for (final s in rawSentences)
          if (s is Map)
            MobileSubtitleItem.fromJson(Map<String, dynamic>.from(s)),
    ];
    return (episode: ep, sentences: sentences);
  }

  Future<void> deleteEpisode({
    required String serverUrl,
    required String token,
    required String episodeId,
  }) async {
    await _requestJson(
      method: 'DELETE',
      uri: _uri(serverUrl, '/api/episodes/${Uri.encodeComponent(episodeId)}'),
      token: token,
    );
  }

  Future<void> downloadEpisodeAudio({
    required String serverUrl,
    required String token,
    required String episodeId,
    required File destinationFile,
    void Function(int received, int total)? onProgress,
    MobileDownloadCancelToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled == true) {
      throw const MobileDownloadCancelledException();
    }
    final client = _createDownloadClient();
    void handleCancel() => client.close(force: true);
    cancelToken?.onCancel(handleCancel);
    IOSink? sink;
    try {
      final uri = _uri(
        serverUrl,
        '/api/episodes/${Uri.encodeComponent(episodeId)}/audio',
      );
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 25));
      req.followRedirects = false;
      if (cancelToken?.isCancelled == true) {
        throw const MobileDownloadCancelledException();
      }
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final resp = await req.close().timeout(const Duration(minutes: 5));
      if (cancelToken?.isCancelled == true) {
        throw const MobileDownloadCancelledException();
      }
      if (resp.statusCode >= 300 && resp.statusCode < 400) {
        await resp.drain<void>();
        throw MobileCloudException(
          '音频下载返回重定向（HTTP ${resp.statusCode}），为保护凭据安全已中止。',
          statusCode: resp.statusCode,
        );
      }
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        final bytes = await _collectBytes(resp);
        throw MobileCloudException(
          _extractDetail(bytes, fallback: '音频下载失败（HTTP ${resp.statusCode}）'),
          statusCode: resp.statusCode,
        );
      }
      final total = resp.contentLength;
      await destinationFile.parent.create(recursive: true);
      sink = destinationFile.openWrite();
      var received = 0;
      await for (final chunk in resp.timeout(const Duration(minutes: 5))) {
        if (cancelToken?.isCancelled == true) {
          throw const MobileDownloadCancelledException();
        }
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(received, total);
        if (cancelToken?.isCancelled == true) {
          throw const MobileDownloadCancelledException();
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;
    } on MobileDownloadCancelledException {
      rethrow;
    } on MobileCloudException {
      if (cancelToken?.isCancelled == true) {
        throw const MobileDownloadCancelledException();
      }
      rethrow;
    } catch (e) {
      if (cancelToken?.isCancelled == true) {
        throw const MobileDownloadCancelledException();
      }
      throw MobileCloudException('下载音频失败：$e');
    } finally {
      cancelToken?.removeListener(handleCancel);
      if (sink != null) {
        try {
          await sink.close();
        } catch (_) {}
      }
      client.close(force: true);
    }
  }

  Future<Map<String, dynamic>> _requestJson({
    required String method,
    required Uri uri,
    String? token,
    Map<String, dynamic>? jsonBody,
    Duration timeout = const Duration(seconds: 25),
  }) async {
    final client = _acquireJsonClient();
    final ownsClient = _customHttpClientFactory != null;
    try {
      final req = await client.openUrl(method, uri).timeout(timeout);
      req.followRedirects = false;
      if (token != null && token.trim().isNotEmpty) {
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${token.trim()}');
      }
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (jsonBody != null) {
        final encoded = utf8.encode(jsonEncode(jsonBody));
        req.headers.set(
          HttpHeaders.contentTypeHeader,
          'application/json; charset=utf-8',
        );
        req.contentLength = encoded.length;
        req.add(encoded);
      }
      final resp = await req.close().timeout(timeout);
      if (resp.statusCode >= 300 && resp.statusCode < 400) {
        await resp.drain<void>();
        throw MobileCloudException(
          '服务器返回重定向（HTTP ${resp.statusCode}），为保护凭据安全已中止，请直接配置最终 HTTPS 地址。',
          statusCode: resp.statusCode,
        );
      }
      final data = await _collectBytes(resp, timeout: timeout);
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final decoded = jsonDecode(utf8.decode(data));
        if (decoded is Map) {
          return Map<String, dynamic>.from(decoded);
        }
        return <String, dynamic>{};
      }
      throw MobileCloudException(
        _extractDetail(
          data,
          fallback: resp.statusCode == 401
              ? '登录状态已过期，请重新登录。'
              : '请求失败（HTTP ${resp.statusCode}）',
        ),
        statusCode: resp.statusCode,
      );
    } on MobileCloudException {
      rethrow;
    } on SocketException catch (e) {
      throw MobileCloudException('无法连接服务器（${e.message}），请检查网络或服务器地址。');
    } on HttpException catch (e) {
      throw MobileCloudException('网络请求失败：${e.message}');
    } catch (e) {
      throw MobileCloudException('请求异常：$e');
    } finally {
      if (ownsClient) {
        client.close(force: true);
      }
    }
  }

  Future<Uint8List> _collectBytes(
    HttpClientResponse resp, {
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in resp.timeout(timeout)) {
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  String _extractDetail(Uint8List data, {required String fallback}) {
    if (data.isEmpty) return fallback;
    try {
      final decoded = jsonDecode(utf8.decode(data, allowMalformed: true));
      if (decoded is Map && decoded['detail'] is String) {
        final text = (decoded['detail'] as String).trim();
        if (text.isNotEmpty) return text;
      }
    } catch (_) {}
    return fallback;
  }
}
