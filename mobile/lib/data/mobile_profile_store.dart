import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// 本地可编辑的个人资料（与电脑端 `UserProfile` 对齐，按账号保存在手机本地）。
class MobileUserProfile {
  const MobileUserProfile({
    this.nickname = '',
    this.bio = defaultBio,
    this.avatarColorIndex = 0,
    this.avatarImagePath,
    this.createdAt,
  });

  static const String defaultNickname = '英语学习者';
  static const String defaultBio = '坚持每日精听、阅读与复盘';
  static const int avatarColorCount = 6;

  /// 为空时自动回退至云端账号昵称（或用户名）。
  final String nickname;
  final String bio;
  final int avatarColorIndex;
  final String? avatarImagePath;
  final DateTime? createdAt;

  bool get hasCustomNickname => nickname.trim().isNotEmpty;

  String get effectiveBio {
    final trimmed = bio.trim();
    return trimmed.isEmpty ? defaultBio : trimmed;
  }

  int get safeColorIndex =>
      avatarColorIndex.clamp(0, avatarColorCount - 1).toInt();

  MobileUserProfile copyWith({
    String? nickname,
    String? bio,
    int? avatarColorIndex,
    String? avatarImagePath,
    bool clearAvatarImage = false,
    DateTime? createdAt,
  }) {
    return MobileUserProfile(
      nickname: nickname ?? this.nickname,
      bio: bio ?? this.bio,
      avatarColorIndex: avatarColorIndex ?? this.avatarColorIndex,
      avatarImagePath:
          clearAvatarImage ? null : (avatarImagePath ?? this.avatarImagePath),
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

/// 移动端个人资料持久化存储。
class MobileUserProfileStore {
  MobileUserProfileStore({required this.baseDir, required this.userId});

  final String baseDir;
  final String userId;

  String get _safeUserId {
    final cleaned = userId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return cleaned.isEmpty ? 'default' : cleaned;
  }

  String get filePath => p.join(baseDir, 'mobile_profile_$_safeUserId.json');
  String get avatarsDirectory => p.join(baseDir, 'avatars');

  Future<MobileUserProfile> load() async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        return MobileUserProfile(createdAt: DateTime.now().toUtc());
      }
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) {
        return MobileUserProfile(createdAt: DateTime.now().toUtc());
      }
      final map = Map<String, dynamic>.from(decoded);
      final nickname = (map['nickname'] as String?)?.trim() ?? '';
      final bioRaw = (map['bio'] as String?)?.trim() ?? '';
      final colorIdx = ((map['avatarColorIndex'] as num?)?.toInt() ?? 0)
          .clamp(0, MobileUserProfile.avatarColorCount - 1)
          .toInt();
      var avatarPath = (map['avatarImagePath'] as String?)?.trim();
      if (avatarPath == null ||
          avatarPath.isEmpty ||
          !await File(avatarPath).exists()) {
        avatarPath = null;
      }
      final createdAtRaw = (map['createdAt'] as String?)?.trim();
      final createdAt = createdAtRaw == null || createdAtRaw.isEmpty
          ? null
          : DateTime.tryParse(createdAtRaw);
      return MobileUserProfile(
        nickname: nickname,
        bio: bioRaw.isEmpty ? MobileUserProfile.defaultBio : bioRaw,
        avatarColorIndex: colorIdx,
        avatarImagePath: avatarPath,
        createdAt: createdAt,
      );
    } catch (_) {
      return MobileUserProfile(createdAt: DateTime.now().toUtc());
    }
  }

  Future<MobileUserProfile> save(MobileUserProfile profile) async {
    final normalized = profile.copyWith(
      nickname: profile.nickname.trim(),
      bio: profile.effectiveBio,
      avatarColorIndex: profile.safeColorIndex,
      createdAt: profile.createdAt ?? DateTime.now().toUtc(),
    );
    final file = File(filePath);
    await file.parent.create(recursive: true);
    await file.writeAsString(
      jsonEncode({
        'version': 1,
        'nickname': normalized.nickname,
        'bio': normalized.bio,
        'avatarColorIndex': normalized.avatarColorIndex,
        if (normalized.avatarImagePath != null)
          'avatarImagePath': normalized.avatarImagePath,
        if (normalized.createdAt != null)
          'createdAt': normalized.createdAt!.toUtc().toIso8601String(),
      }),
      flush: true,
    );
    return normalized;
  }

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
      ext = '.jpg';
    }
    final targetPath = p.join(
      dir.path,
      'avatar_${_safeUserId}_${DateTime.now().microsecondsSinceEpoch}$ext',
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
    } catch (_) {}
  }
}
