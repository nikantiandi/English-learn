import 'dart:async';

import 'package:path/path.dart' as p;

import 'app_paths.dart';
import 'json_state_file.dart';
import 'secret_store.dart';

/// 规范化并校验个人云服务地址（允许 `http://` 与 `https://`，去除末尾斜杠）。
String normalizeCloudServerUrl(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    throw const FormatException('请输入云端服务器地址。');
  }
  final parsed = Uri.tryParse(trimmed);
  if (parsed == null ||
      (parsed.scheme != 'http' && parsed.scheme != 'https') ||
      parsed.host.trim().isEmpty) {
    throw const FormatException(
      '服务器地址格式无效，请使用 http:// 或 https:// 开头（例如 http://47.93.63.138:8765）。',
    );
  }
  var normalized = trimmed;
  while (normalized.endsWith('/')) {
    normalized = normalized.substring(0, normalized.length - 1);
  }
  return normalized;
}

/// 当地址为非本机回环的明文 `http://` 时返回 `true`，供界面提示 TLS 风险。
bool isInsecureRemoteCloudUrl(String raw) {
  final parsed = Uri.tryParse(raw.trim());
  if (parsed == null || parsed.scheme.toLowerCase() != 'http') return false;
  final host = parsed.host.trim().toLowerCase();
  return host != 'localhost' && host != '127.0.0.1' && host != '::1';
}

class CloudSyncSettings {
  const CloudSyncSettings({
    this.serverUrl = '',
    this.hasToken = false,
    this.userId,
    this.username,
    this.displayName,
    this.boundUserId,
    this.autoSyncEnabled = true,
    this.lastReadingSyncAt,
    this.lastListeningSyncAt,
    this.readingSinceSeq,
    this.listeningSinceSeq,
    this.lastBackupAt,
    this.lastBackupSha256,
    this.lastBackupSizeBytes,
  });

  final String serverUrl;
  final bool hasToken;
  final String? userId;
  final String? username;
  final String? displayName;
  final String? boundUserId;
  final bool autoSyncEnabled;
  final DateTime? lastReadingSyncAt;
  final DateTime? lastListeningSyncAt;
  final int? readingSinceSeq;
  final int? listeningSinceSeq;
  final DateTime? lastBackupAt;
  final String? lastBackupSha256;
  final int? lastBackupSizeBytes;

  bool get isConfigured => serverUrl.isNotEmpty && hasToken;
  bool get isLoggedIn =>
      serverUrl.isNotEmpty &&
      hasToken &&
      userId != null &&
      userId!.isNotEmpty;

  CloudSyncSettings copyWith({
    String? serverUrl,
    bool? hasToken,
    String? userId,
    String? username,
    String? displayName,
    String? boundUserId,
    bool? autoSyncEnabled,
    DateTime? lastReadingSyncAt,
    DateTime? lastListeningSyncAt,
    int? readingSinceSeq,
    int? listeningSinceSeq,
    DateTime? lastBackupAt,
    String? lastBackupSha256,
    int? lastBackupSizeBytes,
    bool clearAccount = false,
    bool clearBackupMeta = false,
    bool clearSyncCursors = false,
  }) {
    return CloudSyncSettings(
      serverUrl: serverUrl ?? this.serverUrl,
      hasToken: hasToken ?? this.hasToken,
      userId: clearAccount ? null : (userId ?? this.userId),
      username: clearAccount ? null : (username ?? this.username),
      displayName: clearAccount ? null : (displayName ?? this.displayName),
      boundUserId: boundUserId ?? this.boundUserId,
      autoSyncEnabled: autoSyncEnabled ?? this.autoSyncEnabled,
      lastReadingSyncAt: lastReadingSyncAt ?? this.lastReadingSyncAt,
      lastListeningSyncAt: lastListeningSyncAt ?? this.lastListeningSyncAt,
      readingSinceSeq: clearSyncCursors
          ? null
          : (readingSinceSeq ?? this.readingSinceSeq),
      listeningSinceSeq: clearSyncCursors
          ? null
          : (listeningSinceSeq ?? this.listeningSinceSeq),
      lastBackupAt: clearBackupMeta
          ? null
          : (lastBackupAt ?? this.lastBackupAt),
      lastBackupSha256: clearBackupMeta
          ? null
          : (lastBackupSha256 ?? this.lastBackupSha256),
      lastBackupSizeBytes: clearBackupMeta
          ? null
          : (lastBackupSizeBytes ?? this.lastBackupSizeBytes),
    );
  }
}

/// 个人云端同步配置存储：
/// - 非敏感配置与账号元数据保存在 `%APPDATA%\English-learn\cloud_sync.json`
/// - 会话 Token 仅保存在 Windows 安全存储（[SecretStore]），绝不写入明文 JSON。
class CloudSyncStore {
  CloudSyncStore({this.baseDir, SecretStore? secretStore})
    : _secrets = secretStore ?? FlutterSecureSecretStore();

  static const _fileName = 'cloud_sync.json';
  static const _formatVersion = 2;

  final String? baseDir;
  final SecretStore _secrets;

  String get _filePath =>
      p.join(AppPaths.resolveDataDirectory(override: baseDir), _fileName);

  late final JsonStateFile _state = JsonStateFile(_filePath);
  Future<void> _opChain = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _opChain = _opChain.catchError((_) {}).then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stack) {
        completer.completeError(error, stack);
      }
    });
    return completer.future;
  }

  String? _nonEmpty(Object? raw) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  DateTime? _parseDate(Object? raw) {
    final s = _nonEmpty(raw);
    return s == null ? null : DateTime.tryParse(s);
  }

  Future<CloudSyncSettings> load() async {
    final raw = await _state.read();
    final hasToken = await _hasStoredToken();
    if (raw is! Map) {
      return CloudSyncSettings(hasToken: hasToken);
    }
    return CloudSyncSettings(
      serverUrl: (raw['serverUrl'] as String?)?.trim() ?? '',
      hasToken: hasToken,
      userId: _nonEmpty(raw['userId']),
      username: _nonEmpty(raw['username']),
      displayName: _nonEmpty(raw['displayName']),
      boundUserId: _nonEmpty(raw['boundUserId']),
      autoSyncEnabled: raw['autoSyncEnabled'] is bool
          ? raw['autoSyncEnabled'] as bool
          : true,
      lastReadingSyncAt: _parseDate(raw['lastReadingSyncAt']),
      lastListeningSyncAt: _parseDate(raw['lastListeningSyncAt']),
      readingSinceSeq: (raw['readingSinceSeq'] as num?)?.toInt(),
      listeningSinceSeq: (raw['listeningSinceSeq'] as num?)?.toInt(),
      lastBackupAt: _parseDate(raw['lastBackupAt']),
      lastBackupSha256: _nonEmpty(raw['lastBackupSha256']),
      lastBackupSizeBytes: (raw['lastBackupSizeBytes'] as num?)?.toInt(),
    );
  }

  Future<String?> readToken() async {
    final raw = await _secrets.read(cloudSyncTokenSecretKey);
    final trimmed = raw?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  Future<bool> _hasStoredToken() async {
    final token = await readToken();
    return token != null && token.isNotEmpty;
  }

  Future<CloudSyncSettings> save({
    required String serverUrl,
    String? token,
    bool clearToken = false,
  }) => _serialized(() async {
    final trimmedUrl = serverUrl.trim();
    final normalizedUrl = trimmedUrl.isEmpty
        ? ''
        : normalizeCloudServerUrl(trimmedUrl);

    if (clearToken) {
      await _secrets.delete(cloudSyncTokenSecretKey);
    } else if (token != null && token.trim().isNotEmpty) {
      await _secrets.write(cloudSyncTokenSecretKey, token.trim());
    }

    final current = await load();
    final next = current.copyWith(
      serverUrl: normalizedUrl,
      hasToken: await _hasStoredToken(),
    );
    await _persist(next);
    return next;
  });

  Future<CloudSyncSettings> saveAccountSession({
    required String serverUrl,
    required String accessToken,
    required String userId,
    required String username,
    required String displayName,
  }) => _serialized(() async {
    final normalizedUrl = normalizeCloudServerUrl(serverUrl);
    await _secrets.write(cloudSyncTokenSecretKey, accessToken.trim());
    final current = await load();
    final next = current.copyWith(
      serverUrl: normalizedUrl,
      hasToken: true,
      userId: userId.trim(),
      username: username.trim(),
      displayName: displayName.trim().isEmpty ? username.trim() : displayName.trim(),
    );
    await _persist(next);
    return next;
  });

  Future<CloudSyncSettings> clearAccountSession() => _serialized(() async {
    await _secrets.delete(cloudSyncTokenSecretKey);
    final current = await load();
    final next = current.copyWith(
      hasToken: false,
      clearAccount: true,
    );
    await _persist(next);
    return next;
  });

  Future<CloudSyncSettings> recordSyncSuccess({
    required String boundUserId,
    required DateTime syncedAt,
    int? readingSinceSeq,
    int? listeningSinceSeq,
  }) => _serialized(() async {
    final current = await load();
    final utc = syncedAt.toUtc();
    final next = current.copyWith(
      boundUserId: boundUserId.trim(),
      lastReadingSyncAt: utc,
      lastListeningSyncAt: utc,
      readingSinceSeq: readingSinceSeq,
      listeningSinceSeq: listeningSinceSeq,
    );
    await _persist(next);
    return next;
  });

  Future<CloudSyncSettings> clearSyncCursors() => _serialized(() async {
    final current = await load();
    if (current.readingSinceSeq == null && current.listeningSinceSeq == null) {
      return current;
    }
    final next = current.copyWith(clearSyncCursors: true);
    await _persist(next);
    return next;
  });

  Future<CloudSyncSettings> setAutoSyncEnabled(bool enabled) =>
      _serialized(() async {
        final current = await load();
        final next = current.copyWith(autoSyncEnabled: enabled);
        await _persist(next);
        return next;
      });

  Future<CloudSyncSettings> recordBackupSuccess({
    required DateTime syncedAt,
    required String sha256,
    required int sizeBytes,
  }) => _serialized(() async {
    final current = await load();
    final next = current.copyWith(
      lastBackupAt: syncedAt.toUtc(),
      lastBackupSha256: sha256,
      lastBackupSizeBytes: sizeBytes,
    );
    await _persist(next);
    return next;
  });

  Future<void> _persist(CloudSyncSettings settings) async {
    final payload = <String, Object?>{
      'version': _formatVersion,
      'serverUrl': settings.serverUrl,
      if (settings.userId != null) 'userId': settings.userId,
      if (settings.username != null) 'username': settings.username,
      if (settings.displayName != null) 'displayName': settings.displayName,
      if (settings.boundUserId != null) 'boundUserId': settings.boundUserId,
      'autoSyncEnabled': settings.autoSyncEnabled,
      if (settings.lastReadingSyncAt != null)
        'lastReadingSyncAt': settings.lastReadingSyncAt!.toUtc().toIso8601String(),
      if (settings.lastListeningSyncAt != null)
        'lastListeningSyncAt':
            settings.lastListeningSyncAt!.toUtc().toIso8601String(),
      if (settings.readingSinceSeq != null)
        'readingSinceSeq': settings.readingSinceSeq,
      if (settings.listeningSinceSeq != null)
        'listeningSinceSeq': settings.listeningSinceSeq,
      if (settings.lastBackupAt != null)
        'lastBackupAt': settings.lastBackupAt!.toUtc().toIso8601String(),
      if (settings.lastBackupSha256 != null)
        'lastBackupSha256': settings.lastBackupSha256,
      if (settings.lastBackupSizeBytes != null)
        'lastBackupSizeBytes': settings.lastBackupSizeBytes,
    };
    await _state.write(payload);
  }
}
