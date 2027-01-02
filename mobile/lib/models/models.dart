import 'dart:convert';

import 'package:english_learn_shared/vocab_review.dart';

export 'package:english_learn_shared/vocab_review.dart';

typedef MobileVocabReviewState = VocabReviewState;

/// Parses article tags stored either as a Desktop JSON array (`["BBC","精听"]`)
/// or as a legacy comma/semicolon-separated string (`BBC, 精听`).
List<String> parseMobileArticleTags(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return const [];
  Iterable<String> parts;
  if (trimmed.startsWith('[')) {
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is List) {
        parts = decoded.map((e) => e.toString());
      } else {
        parts = trimmed.split(RegExp(r'[,，;；\n]+'));
      }
    } on FormatException {
      parts = trimmed.split(RegExp(r'[,，;；\n]+'));
    }
  } else {
    parts = trimmed.split(RegExp(r'[,，;；\n]+'));
  }
  final seen = <String>{};
  final result = <String>[];
  for (final item in parts) {
    final tag = item.trim();
    if (tag.isNotEmpty && seen.add(tag)) {
      result.add(tag);
    }
  }
  return result;
}

/// Encodes user-entered tags into the canonical JSON array format shared with Desktop.
String encodeMobileArticleTags(String raw) {
  final parsed = parseMobileArticleTags(raw);
  if (parsed.isEmpty) return '';
  return jsonEncode(parsed);
}

class MobileUser {
  const MobileUser({
    required this.id,
    required this.username,
    required this.displayName,
    required this.role,
    required this.storageQuotaBytes,
    required this.maxBackups,
    required this.createdAt,
  });

  final String id;
  final String username;
  final String displayName;
  final String role;
  final int storageQuotaBytes;
  final int maxBackups;
  final String createdAt;

  bool get isAdmin => role == 'admin';

  factory MobileUser.fromJson(Map<String, dynamic> json) {
    return MobileUser(
      id: (json['id'] as String?) ?? '',
      username: (json['username'] as String?) ?? '',
      displayName: (json['displayName'] as String?) ?? (json['username'] as String?) ?? '',
      role: (json['role'] as String?) ?? 'user',
      storageQuotaBytes: (json['storageQuotaBytes'] as num?)?.toInt() ?? 300 * 1024 * 1024,
      maxBackups: (json['maxBackups'] as num?)?.toInt() ?? 3,
      createdAt: (json['createdAt'] as String?) ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'displayName': displayName,
        'role': role,
        'storageQuotaBytes': storageQuotaBytes,
        'maxBackups': maxBackups,
        'createdAt': createdAt,
      };
}

class AuthSession {
  const AuthSession({
    required this.serverUrl,
    required this.accessToken,
    required this.expiresAt,
    required this.user,
  });

  final String serverUrl;
  final String accessToken;
  final String expiresAt;
  final MobileUser user;
}

class MobileReadingArticle {
  const MobileReadingArticle({
    required this.id,
    required this.title,
    required this.content,
    this.sourceType = 'manual',
    this.sourceName = '',
    this.author = '',
    this.publishedAt = '',
    this.summary = '',
    this.siteName = '',
    this.wordCount = 0,
    this.difficulty = '',
    this.folder = '',
    this.tags = '',
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String title;
  final String content;
  final String sourceType;
  final String sourceName;
  final String author;
  final String publishedAt;
  final String summary;
  final String siteName;
  final int wordCount;
  final String difficulty;
  final String folder;
  final String tags;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;

  List<String> get paragraphs {
    return content
        .split(RegExp(r'\n\s*\n'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList(growable: false);
  }

  factory MobileReadingArticle.fromJson(Map<String, dynamic> json) {
    final content = (json['content'] as String?) ?? '';
    final wc = (json['wordCount'] as num?)?.toInt() ??
        content.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).length;
    final created = (json['createdAt'] as String?) ?? DateTime.now().toUtc().toIso8601String();
    return MobileReadingArticle(
      id: (json['id'] as String?) ?? '',
      title: (json['title'] as String?) ?? 'Untitled',
      content: content,
      sourceType: (json['sourceType'] as String?) ?? 'manual',
      sourceName: (json['sourceName'] as String?) ?? '',
      author: (json['author'] as String?) ?? '',
      publishedAt: (json['publishedAt'] as String?) ?? '',
      summary: (json['summary'] as String?) ?? '',
      siteName: (json['siteName'] as String?) ?? '',
      wordCount: wc,
      difficulty: (json['difficulty'] as String?) ?? '',
      folder: (json['folder'] as String?) ?? '',
      tags: (json['tags'] as String?) ?? '',
      createdAt: created,
      updatedAt: (json['updatedAt'] as String?) ?? created,
      deletedAt: json['deletedAt'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'content': content,
        'sourceType': sourceType,
        'sourceName': sourceName,
        'author': author,
        'publishedAt': publishedAt,
        'summary': summary,
        'siteName': siteName,
        'wordCount': wordCount,
        'difficulty': difficulty,
        'folder': folder,
        'tags': tags,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
        'deletedAt': deletedAt,
      };
}

class MobileReadingProgress {
  const MobileReadingProgress({
    required this.articleId,
    required this.paragraphIndex,
    required this.percent,
    required this.updatedAt,
    this.completedAt,
    this.completedUpdatedAt,
  });

  final String articleId;
  final int paragraphIndex;
  final double percent;
  final String updatedAt;
  final String? completedAt;
  final String? completedUpdatedAt;

  bool get isCompleted => completedAt != null && completedAt!.isNotEmpty;

  factory MobileReadingProgress.fromJson(Map<String, dynamic> json) {
    final completedRaw = (json['completedAt'] as String?)?.trim();
    final completedUpdRaw = (json['completedUpdatedAt'] as String?)?.trim();
    return MobileReadingProgress(
      articleId: (json['articleId'] as String?) ?? '',
      paragraphIndex: (json['paragraphIndex'] as num?)?.toInt() ?? 0,
      percent: (json['percent'] as num?)?.toDouble() ?? 0.0,
      updatedAt: (json['updatedAt'] as String?) ?? DateTime.now().toUtc().toIso8601String(),
      completedAt: (completedRaw != null && completedRaw.isNotEmpty) ? completedRaw : null,
      completedUpdatedAt: (completedUpdRaw != null && completedUpdRaw.isNotEmpty)
          ? completedUpdRaw
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'articleId': articleId,
        'paragraphIndex': paragraphIndex,
        'percent': percent,
        'updatedAt': updatedAt,
        'completedAt': completedAt,
        if (completedUpdatedAt != null && completedUpdatedAt!.isNotEmpty)
          'completedUpdatedAt': completedUpdatedAt,
      };
}

class MobileReadingAnnotation {
  const MobileReadingAnnotation({
    required this.id,
    required this.articleId,
    this.paragraphIndex = 0,
    this.kind = 'highlight',
    this.selectedText = '',
    this.note = '',
    this.meaning = '',
    this.color = 'yellow',
    this.startOffset = 0,
    this.endOffset = 0,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String articleId;
  final int paragraphIndex;
  final String kind;
  final String selectedText;
  final String note;
  final String meaning;
  final String color;
  final int startOffset;
  final int endOffset;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;

  factory MobileReadingAnnotation.fromJson(Map<String, dynamic> json) {
    final created = (json['createdAt'] as String?) ?? DateTime.now().toUtc().toIso8601String();
    return MobileReadingAnnotation(
      id: (json['id'] as String?) ?? '',
      articleId: (json['articleId'] as String?) ?? '',
      paragraphIndex: (json['paragraphIndex'] as num?)?.toInt() ?? 0,
      kind: (json['kind'] as String?) ?? 'highlight',
      selectedText: (json['selectedText'] as String?) ?? '',
      note: (json['note'] as String?) ?? '',
      meaning: (json['meaning'] as String?) ?? '',
      color: (json['color'] as String?) ?? 'yellow',
      startOffset: (json['startOffset'] as num?)?.toInt() ?? 0,
      endOffset: (json['endOffset'] as num?)?.toInt() ?? 0,
      createdAt: created,
      updatedAt: (json['updatedAt'] as String?) ?? created,
      deletedAt: json['deletedAt'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'articleId': articleId,
        'paragraphIndex': paragraphIndex,
        'kind': kind,
        'selectedText': selectedText,
        'note': note,
        'meaning': meaning,
        'color': color,
        'startOffset': startOffset,
        'endOffset': endOffset,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
        'deletedAt': deletedAt,
      };
}

class MobileSavedWord {
  const MobileSavedWord({
    required this.id,
    this.articleId = '',
    this.sourceType = 'reading',
    this.sourceId = '',
    this.sourceTitle = '',
    this.wordId = '',
    required this.lemma,
    this.definition = '',
    this.pronunciation = '',
    this.contextMeaning = '',
    this.note = '',
    this.sentence = '',
    this.sentenceTranslation = '',
    this.paragraphIndex = 0,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String articleId;
  final String sourceType;
  final String sourceId;
  final String sourceTitle;
  final String wordId;
  final String lemma;
  final String definition;
  final String pronunciation;
  final String contextMeaning;
  final String note;
  final String sentence;
  final String sentenceTranslation;
  final int paragraphIndex;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;

  MobileSavedWord copyWith({
    String? note,
    String? contextMeaning,
    String? updatedAt,
    String? deletedAt,
  }) {
    return MobileSavedWord(
      id: id,
      articleId: articleId,
      sourceType: sourceType,
      sourceId: sourceId,
      sourceTitle: sourceTitle,
      wordId: wordId,
      lemma: lemma,
      definition: definition,
      pronunciation: pronunciation,
      contextMeaning: contextMeaning ?? this.contextMeaning,
      note: note ?? this.note,
      sentence: sentence,
      sentenceTranslation: sentenceTranslation,
      paragraphIndex: paragraphIndex,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  factory MobileSavedWord.fromJson(Map<String, dynamic> json) {
    final created = (json['createdAt'] as String?) ?? DateTime.now().toUtc().toIso8601String();
    return MobileSavedWord(
      id: (json['id'] as String?) ?? '',
      articleId: (json['articleId'] as String?) ?? '',
      sourceType: (json['sourceType'] as String?) ?? 'reading',
      sourceId: (json['sourceId'] as String?) ?? '',
      sourceTitle: (json['sourceTitle'] as String?) ?? '',
      wordId: (json['wordId'] as String?) ?? '',
      lemma: (json['lemma'] as String?) ?? '',
      definition: (json['definition'] as String?) ?? '',
      pronunciation: (json['pronunciation'] as String?) ?? '',
      contextMeaning: (json['contextMeaning'] as String?) ?? '',
      note: (json['note'] as String?) ?? '',
      sentence: (json['sentence'] as String?) ?? '',
      sentenceTranslation: (json['sentenceTranslation'] as String?) ?? '',
      paragraphIndex: (json['paragraphIndex'] as num?)?.toInt() ?? 0,
      createdAt: created,
      updatedAt: (json['updatedAt'] as String?) ?? created,
      deletedAt: json['deletedAt'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'articleId': articleId,
        'sourceType': sourceType,
        'sourceId': sourceId,
        'sourceTitle': sourceTitle,
        'wordId': wordId,
        'lemma': lemma,
        'definition': definition,
        'pronunciation': pronunciation,
        'contextMeaning': contextMeaning,
        'note': note,
        'sentence': sentence,
        'sentenceTranslation': sentenceTranslation,
        'paragraphIndex': paragraphIndex,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
        'deletedAt': deletedAt,
      };
}

class MobileAiCacheEntry {
  const MobileAiCacheEntry({
    required this.key,
    required this.kind,
    required this.content,
    required this.createdAt,
  });

  final String key;
  final String kind;
  final String content;
  final String createdAt;

  factory MobileAiCacheEntry.fromJson(Map<String, dynamic> json) {
    return MobileAiCacheEntry(
      key: (json['key'] as String?) ?? '',
      kind: (json['kind'] as String?) ?? '',
      content: (json['content'] as String?) ?? '',
      createdAt: (json['createdAt'] as String?) ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'key': key,
        'kind': kind,
        'content': content,
        'createdAt': createdAt,
      };
}

class MobileListeningEpisode {
  const MobileListeningEpisode({
    required this.id,
    required this.series,
    required this.title,
    required this.duration,
    required this.sentenceCount,
    required this.audioFile,
    required this.audioExt,
    required this.audioSizeBytes,
    required this.audioSha256,
    this.isDemo = false,
    this.pushedAt = '',
  });

  final String id;
  final String series;
  final String title;
  final double duration;
  final int sentenceCount;
  final String audioFile;
  final String audioExt;
  final int audioSizeBytes;
  final String audioSha256;
  final bool isDemo;
  final String pushedAt;

  factory MobileListeningEpisode.fromJson(Map<String, dynamic> json) {
    final audioFile = (json['audioFile'] as String?) ?? 'audio.mp3';
    final dotIdx = audioFile.lastIndexOf('.');
    final fallbackExt = dotIdx >= 0 ? audioFile.substring(dotIdx) : '.mp3';
    return MobileListeningEpisode(
      id: (json['id'] as String?) ?? '',
      series: (json['series'] as String?) ?? '未分类',
      title: (json['title'] as String?) ?? '',
      duration: (json['duration'] as num?)?.toDouble() ?? 0.0,
      sentenceCount: (json['sentenceCount'] as num?)?.toInt() ?? 0,
      audioFile: audioFile,
      audioExt: (json['audioExt'] as String?) ?? fallbackExt,
      audioSizeBytes: (json['audioSizeBytes'] as num?)?.toInt() ?? 0,
      audioSha256: (json['audioSha256'] as String?) ?? '',
      isDemo: json['isDemo'] == true || ((json['id'] as String?) ?? '').startsWith('demo-'),
      pushedAt: (json['pushedAt'] as String?) ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'series': series,
        'title': title,
        'duration': duration,
        'sentenceCount': sentenceCount,
        'audioFile': audioFile,
        'audioExt': audioExt,
        'audioSizeBytes': audioSizeBytes,
        'audioSha256': audioSha256,
        'isDemo': isDemo,
        'pushedAt': pushedAt,
      };
}

class MobileSubtitleItem {
  const MobileSubtitleItem({
    required this.index,
    required this.start,
    required this.end,
    required this.text,
    this.zh = '',
  });

  final int index;
  final double start;
  final double end;
  final String text;
  final String zh;

  factory MobileSubtitleItem.fromJson(Map<String, dynamic> json) {
    return MobileSubtitleItem(
      index: (json['index'] as num?)?.toInt() ?? 0,
      start: (json['start'] as num?)?.toDouble() ?? 0.0,
      end: (json['end'] as num?)?.toDouble() ?? 0.0,
      text: ((json['text'] as String?) ?? (json['en'] as String?) ?? '').trim(),
      zh: ((json['zh'] as String?) ?? '').trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'index': index,
        'start': start,
        'end': end,
        'text': text,
        'zh': zh,
      };
}

class MobileStarredChange {
  const MobileStarredChange({
    required this.starred,
    required this.updatedAt,
  });

  final bool starred;
  final String updatedAt;

  Map<String, dynamic> toJson() => {
        'starred': starred,
        'updatedAt': updatedAt,
      };

  static MobileStarredChange? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final starred = raw['starred'];
    final updatedAt = raw['updatedAt'];
    if (starred is! bool || updatedAt is! String || updatedAt.trim().isEmpty) {
      return null;
    }
    return MobileStarredChange(
      starred: starred,
      updatedAt: updatedAt.trim(),
    );
  }
}

Map<int, MobileStarredChange> parseMobileStarredChanges(Object? raw) {
  Object? source = raw;
  if (source is String && source.trim().isNotEmpty) {
    try {
      source = jsonDecode(source);
    } catch (_) {
      return const {};
    }
  }
  if (source is! Map) return const {};
  final result = <int, MobileStarredChange>{};
  for (final entry in source.entries) {
    final idx = int.tryParse('${entry.key}'.trim());
    if (idx == null || idx < 0) continue;
    final parsed = MobileStarredChange.fromJson(entry.value);
    if (parsed != null) {
      result[idx] = parsed;
    }
  }
  return Map<int, MobileStarredChange>.unmodifiable(result);
}

({List<int> starredIndices, Map<int, MobileStarredChange> starredChanges})
mergeMobileStarredState({
  required List<int> localStarred,
  required Map<int, MobileStarredChange> localChanges,
  required List<int> remoteStarred,
  required Map<int, MobileStarredChange> remoteChanges,
}) {
  DateTime parseUtc(String raw) =>
      DateTime.tryParse(raw.trim())?.toUtc() ??
      DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

  final mergedChanges = Map<int, MobileStarredChange>.of(localChanges);
  for (final entry in remoteChanges.entries) {
    final existing = mergedChanges[entry.key];
    if (existing == null ||
        !parseUtc(entry.value.updatedAt).isBefore(parseUtc(existing.updatedAt))) {
      mergedChanges[entry.key] = entry.value;
    }
  }

  final mergedStars = <int>{...localStarred, ...remoteStarred};
  for (final entry in mergedChanges.entries) {
    if (entry.value.starred) {
      mergedStars.add(entry.key);
    } else {
      mergedStars.remove(entry.key);
    }
  }

  final sorted = mergedStars.toList()..sort();
  return (
    starredIndices: sorted,
    starredChanges: Map<int, MobileStarredChange>.unmodifiable(mergedChanges),
  );
}

class MobileEpisodeProgress {
  const MobileEpisodeProgress({
    required this.episodeId,
    this.positionMs = 0,
    this.durationMs = 0,
    this.activeSentenceIndex = 0,
    this.totalSentences = 0,
    this.maxReachedIndex = 0,
    this.starredIndices = const <int>[],
    this.starredChanges = const <int, MobileStarredChange>{},
    this.listenedSeconds = 0,
    this.completed = false,
    this.lastStudiedAt = '',
    required this.updatedAt,
  });

  final String episodeId;
  final int positionMs;
  final int durationMs;
  final int activeSentenceIndex;
  final int totalSentences;
  final int maxReachedIndex;
  final List<int> starredIndices;
  final Map<int, MobileStarredChange> starredChanges;
  final int listenedSeconds;
  final bool completed;
  final String lastStudiedAt;
  final String updatedAt;

  double get percent {
    if (completed) return 1.0;
    if (totalSentences > 0) {
      return ((maxReachedIndex + 1) / totalSentences).clamp(0.0, 1.0);
    }
    if (durationMs > 0) {
      return (positionMs / durationMs).clamp(0.0, 1.0);
    }
    return 0.0;
  }

  MobileEpisodeProgress copyWith({
    int? positionMs,
    int? durationMs,
    int? activeSentenceIndex,
    int? totalSentences,
    int? maxReachedIndex,
    List<int>? starredIndices,
    Map<int, MobileStarredChange>? starredChanges,
    int? listenedSeconds,
    bool? completed,
    String? lastStudiedAt,
    String? updatedAt,
  }) {
    return MobileEpisodeProgress(
      episodeId: episodeId,
      positionMs: positionMs ?? this.positionMs,
      durationMs: durationMs ?? this.durationMs,
      activeSentenceIndex: activeSentenceIndex ?? this.activeSentenceIndex,
      totalSentences: totalSentences ?? this.totalSentences,
      maxReachedIndex: maxReachedIndex ?? this.maxReachedIndex,
      starredIndices: starredIndices ?? this.starredIndices,
      starredChanges: starredChanges ?? this.starredChanges,
      listenedSeconds: listenedSeconds ?? this.listenedSeconds,
      completed: completed ?? this.completed,
      lastStudiedAt: lastStudiedAt ?? this.lastStudiedAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory MobileEpisodeProgress.fromJson(Map<String, dynamic> json) {
    final rawStars = json['starredIndices'];
    final stars = <int>{};
    if (rawStars is List) {
      for (final item in rawStars) {
        if (item is num) stars.add(item.toInt());
      }
    } else if (rawStars is String && rawStars.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawStars);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is num) stars.add(item.toInt());
          }
        }
      } catch (_) {}
    }
    final changes = parseMobileStarredChanges(json['starredChanges']);
    final nowIso = DateTime.now().toUtc().toIso8601String();
    return MobileEpisodeProgress(
      episodeId: (json['episodeId'] as String?) ?? '',
      positionMs: (json['positionMs'] as num?)?.toInt() ?? 0,
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      activeSentenceIndex: (json['activeSentenceIndex'] as num?)?.toInt() ?? 0,
      totalSentences: (json['totalSentences'] as num?)?.toInt() ?? 0,
      maxReachedIndex: (json['maxReachedIndex'] as num?)?.toInt() ?? 0,
      starredIndices: stars.toList()..sort(),
      starredChanges: changes,
      listenedSeconds: (json['listenedSeconds'] as num?)?.toInt() ?? 0,
      completed: json['completed'] == true || json['completed'] == 1,
      lastStudiedAt: (json['lastStudiedAt'] as String?) ?? nowIso,
      updatedAt: (json['updatedAt'] as String?) ?? nowIso,
    );
  }

  Map<String, dynamic> toJson() => {
        'episodeId': episodeId,
        'positionMs': positionMs,
        'durationMs': durationMs,
        'activeSentenceIndex': activeSentenceIndex,
        'totalSentences': totalSentences,
        'maxReachedIndex': maxReachedIndex,
        'starredIndices': starredIndices,
        if (starredChanges.isNotEmpty)
          'starredChanges': {
            for (final entry in starredChanges.entries)
              '${entry.key}': entry.value.toJson(),
          },
        'listenedSeconds': listenedSeconds,
        'completed': completed,
        'lastStudiedAt': lastStudiedAt,
        'updatedAt': updatedAt,
      };
}

class CloudServerHealth {
  const CloudServerHealth({
    required this.status,
    required this.version,
    required this.allowRegister,
    required this.inviteCodeRequired,
  });

  final String status;
  final String version;
  final bool allowRegister;
  final bool inviteCodeRequired;

  factory CloudServerHealth.fromJson(Map<String, dynamic> json) {
    return CloudServerHealth(
      status: (json['status'] as String?) ?? 'ok',
      version: (json['version'] as String?) ?? '2.0.0',
      allowRegister: json['allowRegister'] != false,
      inviteCodeRequired: json['inviteCodeRequired'] == true,
    );
  }
}

class CloudAccountStatus {
  const CloudAccountStatus({
    required this.episodeCount,
    required this.storageUsageBytes,
    required this.storageQuotaBytes,
    required this.articleCount,
    required this.savedWordCount,
    this.lastBackupUploadedAt,
  });

  final int episodeCount;
  final int storageUsageBytes;
  final int storageQuotaBytes;
  final int articleCount;
  final int savedWordCount;
  final String? lastBackupUploadedAt;

  factory CloudAccountStatus.fromJson(Map<String, dynamic> json) {
    final backup = json['backup'];
    return CloudAccountStatus(
      episodeCount: (json['episodeCount'] as num?)?.toInt() ?? 0,
      storageUsageBytes: (json['storageUsageBytes'] as num?)?.toInt() ?? 0,
      storageQuotaBytes: (json['storageQuotaBytes'] as num?)?.toInt() ?? 300 * 1024 * 1024,
      articleCount: (json['articleCount'] as num?)?.toInt() ?? 0,
      savedWordCount: (json['savedWordCount'] as num?)?.toInt() ?? 0,
      lastBackupUploadedAt: backup is Map
          ? backup['uploadedAt'] as String?
          : json['lastBackupUploadedAt'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'episodeCount': episodeCount,
        'storageUsageBytes': storageUsageBytes,
        'storageQuotaBytes': storageQuotaBytes,
        'articleCount': articleCount,
        'savedWordCount': savedWordCount,
        'lastBackupUploadedAt': lastBackupUploadedAt,
      };
}

class CloudSessionInfo {
  const CloudSessionInfo({
    required this.id,
    required this.deviceName,
    required this.createdAt,
    required this.lastSeenAt,
    required this.expiresAt,
    required this.isCurrent,
  });

  final String id;
  final String deviceName;
  final String createdAt;
  final String lastSeenAt;
  final String expiresAt;
  final bool isCurrent;

  factory CloudSessionInfo.fromJson(Map<String, dynamic> json) {
    return CloudSessionInfo(
      id: (json['id'] as String?) ?? '',
      deviceName: (json['deviceName'] as String?) ?? '未知设备',
      createdAt: (json['createdAt'] as String?) ?? '',
      lastSeenAt: (json['lastSeenAt'] as String?) ?? '',
      expiresAt: (json['expiresAt'] as String?) ?? '',
      isCurrent: json['isCurrent'] == true,
    );
  }
}

class WrongBookExplanation {
  const WrongBookExplanation({
    required this.cacheKey,
    required this.kind,
    required this.modelName,
    required this.contentMarkdown,
    this.suggestedScore,
    required this.createdAt,
  });

  final String cacheKey;
  final String kind;
  final String modelName;
  final String contentMarkdown;
  final double? suggestedScore;
  final int createdAt;

  factory WrongBookExplanation.fromJson(Map<String, dynamic> json) {
    return WrongBookExplanation(
      cacheKey: (json['cacheKey'] as String?) ?? '',
      kind: (json['kind'] as String?) ?? '',
      modelName: (json['modelName'] as String?) ?? '',
      contentMarkdown: (json['contentMarkdown'] as String?) ?? '',
      suggestedScore: (json['suggestedScore'] as num?)?.toDouble(),
      createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
    );
  }
}

class WrongBookItem {
  const WrongBookItem({
    required this.questionKey,
    required this.paperId,
    required this.unitId,
    required this.examType,
    this.year,
    required this.sectionKind,
    this.questionNumber,
    required this.wrongCount,
    required this.lastWrongAnswer,
    required this.lastWrongAt,
    required this.status,
    required this.userNote,
    this.explanations = const [],
  });

  final String questionKey;
  final String paperId;
  final String unitId;
  final String examType;
  final int? year;
  final String sectionKind;
  final int? questionNumber;
  final int wrongCount;
  final String lastWrongAnswer;
  final int lastWrongAt;
  final String status;
  final String userNote;
  final List<WrongBookExplanation> explanations;

  factory WrongBookItem.fromJson(Map<String, dynamic> json) {
    final rawExps = json['explanations'];
    return WrongBookItem(
      questionKey: (json['questionKey'] as String?) ?? '',
      paperId: (json['paperId'] as String?) ?? '',
      unitId: (json['unitId'] as String?) ?? '',
      examType: (json['examType'] as String?) ?? '',
      year: (json['year'] as num?)?.toInt(),
      sectionKind: (json['sectionKind'] as String?) ?? '',
      questionNumber: (json['questionNumber'] as num?)?.toInt(),
      wrongCount: (json['wrongCount'] as num?)?.toInt() ?? 1,
      lastWrongAnswer: (json['lastWrongAnswer'] as String?) ?? '',
      lastWrongAt: (json['lastWrongAt'] as num?)?.toInt() ?? 0,
      status: (json['status'] as String?) ?? 'active',
      userNote: (json['userNote'] as String?) ?? '',
      explanations: rawExps is List
          ? [
              for (final e in rawExps)
                if (e is Map)
                  WrongBookExplanation.fromJson(Map<String, dynamic>.from(e)),
            ]
          : const [],
    );
  }
}

class WrongBookResponse {
  const WrongBookResponse({
    required this.items,
    required this.totalCount,
    required this.activeCount,
  });

  final List<WrongBookItem> items;
  final int totalCount;
  final int activeCount;

  factory WrongBookResponse.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    return WrongBookResponse(
      items: rawItems is List
          ? [
              for (final e in rawItems)
                if (e is Map)
                  WrongBookItem.fromJson(Map<String, dynamic>.from(e)),
            ]
          : const [],
      totalCount: (json['totalCount'] as num?)?.toInt() ?? 0,
      activeCount: (json['activeCount'] as num?)?.toInt() ?? 0,
    );
  }
}
