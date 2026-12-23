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

class CloudSyncSettings {
  const CloudSyncSettings({
    this.serverUrl = '',
    this.hasToken = false,
    this.lastBackupAt,
    this.lastBackupSha256,
    this.lastBackupSizeBytes,
  });

  final String serverUrl;
  final bool hasToken;
  final DateTime? lastBackupAt;
  final String? lastBackupSha256;
  final int? lastBackupSizeBytes;

  bool get isConfigured => serverUrl.isNotEmpty && hasToken;

  CloudSyncSettings copyWith({
    String? serverUrl,
    bool? hasToken,
    DateTime? lastBackupAt,
    String? lastBackupSha256,
    int? lastBackupSizeBytes,
    bool clearBackupMeta = false,
  }) {
    return CloudSyncSettings(
      serverUrl: serverUrl ?? this.serverUrl,
      hasToken: hasToken ?? this.hasToken,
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
/// - 非敏感配置保存在 `%APPDATA%\English-learn\cloud_sync.json`
/// - 访问密钥仅保存在 Windows 安全存储（[SecretStore]），绝不写入明文 JSON。
class CloudSyncStore {
  CloudSyncStore({this.baseDir, SecretStore? secretStore})
    : _secrets = secretStore ?? FlutterSecureSecretStore();

  static const _fileName = 'cloud_sync.json';
  static const _formatVersion = 1;

  final String? baseDir;
  final SecretStore _secrets;

  String get _filePath =>
      p.join(AppPaths.resolveDataDirectory(override: baseDir), _fileName);

  late final JsonStateFile _state = JsonStateFile(_filePath);

  Future<CloudSyncSettings> load() async {
    final raw = await _state.read();
    final hasToken = await _hasStoredToken();
    if (raw is! Map) {
      return CloudSyncSettings(hasToken: hasToken);
    }
    final serverUrl = (raw['serverUrl'] as String?)?.trim() ?? '';
    final lastBackupRaw = raw['lastBackupAt'] as String?;
    final lastBackupAt = lastBackupRaw == null
        ? null
        : DateTime.tryParse(lastBackupRaw);
    final sha = (raw['lastBackupSha256'] as String?)?.trim();
    final size = (raw['lastBackupSizeBytes'] as num?)?.toInt();
    return CloudSyncSettings(
      serverUrl: serverUrl,
      hasToken: hasToken,
      lastBackupAt: lastBackupAt,
      lastBackupSha256: (sha == null || sha.isEmpty) ? null : sha,
      lastBackupSizeBytes: size,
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
  }) async {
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
  }

  Future<CloudSyncSettings> recordBackupSuccess({
    required DateTime syncedAt,
    required String sha256,
    required int sizeBytes,
  }) async {
    final current = await load();
    final next = current.copyWith(
      lastBackupAt: syncedAt.toUtc(),
      lastBackupSha256: sha256,
      lastBackupSizeBytes: sizeBytes,
    );
    await _persist(next);
    return next;
  }

  Future<void> _persist(CloudSyncSettings settings) async {
    final payload = <String, Object?>{
      'version': _formatVersion,
      'serverUrl': settings.serverUrl,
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
