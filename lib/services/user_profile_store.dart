import 'dart:io';

import 'package:path/path.dart' as p;

import 'app_logger.dart';
import 'app_paths.dart';
import 'json_state_file.dart';

/// 本地用户资料（未登录云端时独立生效，登录后与云端账号信息协同展示）。
class UserProfile {
  const UserProfile({
    this.nickname = defaultNickname,
    this.bio = defaultBio,
    this.avatarColorIndex = 0,
    this.avatarImagePath,
    this.createdAt,
  });

  static const String defaultNickname = '英语学习者';
  static const String defaultBio = '坚持每日精听、阅读与复盘';
  static const int avatarColorCount = 6;

  final String nickname;
  final String bio;
  final int avatarColorIndex;
  final String? avatarImagePath;
  final DateTime? createdAt;

  bool get isDefaultNickname =>
      nickname.trim().isEmpty || nickname.trim() == defaultNickname;

  String get effectiveNickname {
    final trimmed = nickname.trim();
    return trimmed.isEmpty ? defaultNickname : trimmed;
  }

  String get effectiveBio {
    final trimmed = bio.trim();
    return trimmed.isEmpty ? defaultBio : trimmed;
  }

  int get safeColorIndex =>
      avatarColorIndex.clamp(0, avatarColorCount - 1).toInt();

  UserProfile copyWith({
    String? nickname,
    String? bio,
    int? avatarColorIndex,
    String? avatarImagePath,
    bool clearAvatarImage = false,
    DateTime? createdAt,
  }) {
    return UserProfile(
      nickname: nickname ?? this.nickname,
      bio: bio ?? this.bio,
      avatarColorIndex: avatarColorIndex ?? this.avatarColorIndex,
      avatarImagePath: clearAvatarImage
          ? null
          : (avatarImagePath ?? this.avatarImagePath),
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

/// 本地个人资料持久化：保存在 `%APPDATA%\English-learn\profile.json`，
/// 自定义头像图片复制到 `%APPDATA%\English-learn\avatars\`，避免原图移动后失效。
class UserProfileStore {
  UserProfileStore({this.baseDir});

  static const _fileName = 'profile.json';
  static const _formatVersion = 1;

  final String? baseDir;

  String get _directory => AppPaths.resolveDataDirectory(override: baseDir);
  String get filePath => p.join(_directory, _fileName);
  String get avatarsDirectory => p.join(_directory, 'avatars');

  late final JsonStateFile _state = JsonStateFile(filePath);

  Future<UserProfile> load() async {
    final raw = await _state.read();
    if (raw is! Map) {
      return UserProfile(createdAt: DateTime.now().toUtc());
    }
    final nickname = _nonEmpty(raw['nickname']) ?? UserProfile.defaultNickname;
    final bio = _nonEmpty(raw['bio']) ?? UserProfile.defaultBio;
    final colorIdx = ((raw['avatarColorIndex'] as num?)?.toInt() ?? 0)
        .clamp(0, UserProfile.avatarColorCount - 1)
        .toInt();
    var avatarPath = _nonEmpty(raw['avatarImagePath']);
    if (avatarPath != null && !await File(avatarPath).exists()) {
      avatarPath = null;
    }
    final createdAtRaw = _nonEmpty(raw['createdAt']);
    final createdAt = createdAtRaw == null
        ? null
        : DateTime.tryParse(createdAtRaw);
    return UserProfile(
      nickname: nickname,
      bio: bio,
      avatarColorIndex: colorIdx,
      avatarImagePath: avatarPath,
      createdAt: createdAt,
    );
  }

  Future<UserProfile> save(UserProfile profile) async {
    final normalized = profile.copyWith(
      nickname: profile.effectiveNickname,
      bio: profile.effectiveBio,
      avatarColorIndex: profile.safeColorIndex,
      createdAt: profile.createdAt ?? DateTime.now().toUtc(),
    );
    await _state.write({
      'version': _formatVersion,
      'nickname': normalized.nickname,
      'bio': normalized.bio,
      'avatarColorIndex': normalized.avatarColorIndex,
      if (normalized.avatarImagePath != null)
        'avatarImagePath': normalized.avatarImagePath,
      if (normalized.createdAt != null)
        'createdAt': normalized.createdAt!.toUtc().toIso8601String(),
    });
    return normalized;
  }

  /// 将用户选择的本地头像图片安全复制到应用数据目录中，并清理旧头像文件。
  Future<String> importAvatarImage(
    String sourceFilePath, {
    String? previousManagedPath,
  }) async {
    final source = File(sourceFilePath);
    if (!await source.exists()) {
      throw const FileSystemException('找不到所选图片文件。');
    }
    final dir = Directory(avatarsDirectory);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    var ext = p.extension(sourceFilePath).toLowerCase();
    if (ext.isEmpty || ext.length > 8) {
      ext = '.png';
    }
    final targetPath = p.join(
      dir.path,
      'avatar_${DateTime.now().microsecondsSinceEpoch}$ext',
    );
    await source.copy(targetPath);
    if (previousManagedPath != null) {
      await deleteManagedAvatar(previousManagedPath);
    }
    return targetPath;
  }

  Future<void> deleteManagedAvatar(String avatarPath) async {
    try {
      final managedDir = p.normalize(avatarsDirectory);
      final normalized = p.normalize(avatarPath);
      if (!p.isWithin(managedDir, normalized)) return;
      final file = File(normalized);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (error, stack) {
      AppLogger.write('UserProfileStore.deleteAvatar', error, stack);
    }
  }

  String? _nonEmpty(Object? raw) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
