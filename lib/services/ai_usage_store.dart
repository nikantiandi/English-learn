import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'app_logger.dart';
import 'app_paths.dart';
import 'json_state_file.dart';

class AiTokenUsage {
  const AiTokenUsage({
    required this.promptTokens,
    required this.completionTokens,
    required this.totalTokens,
    this.estimated = false,
  });

  final int promptTokens;
  final int completionTokens;
  final int totalTokens;
  final bool estimated;

  /// 当服务商（如部分流式兼容接口）未返回 `usage` 字段时，按字符数保守估算 Token。
  static AiTokenUsage estimateFromText({
    required String promptText,
    required String completionText,
  }) {
    int estimateChars(String raw) {
      final len = raw.trim().length;
      if (len == 0) return 0;
      return (len / 3.5).ceil().clamp(1, 1000000);
    }

    final prompt = estimateChars(promptText);
    final completion = estimateChars(completionText);
    return AiTokenUsage(
      promptTokens: prompt,
      completionTokens: completion,
      totalTokens: prompt + completion,
      estimated: true,
    );
  }
}

class AiUsageBucket {
  const AiUsageBucket({
    this.requestCount = 0,
    this.promptTokens = 0,
    this.completionTokens = 0,
    this.totalTokens = 0,
    this.estimatedRequestCount = 0,
  });

  final int requestCount;
  final int promptTokens;
  final int completionTokens;
  final int totalTokens;
  final int estimatedRequestCount;

  AiUsageBucket add(AiTokenUsage usage) {
    return AiUsageBucket(
      requestCount: requestCount + 1,
      promptTokens: promptTokens + usage.promptTokens,
      completionTokens: completionTokens + usage.completionTokens,
      totalTokens: totalTokens + usage.totalTokens,
      estimatedRequestCount: estimatedRequestCount + (usage.estimated ? 1 : 0),
    );
  }

  factory AiUsageBucket.fromJson(Object? raw) {
    if (raw is! Map) return const AiUsageBucket();
    int readInt(String key) => ((raw[key] as num?)?.toInt() ?? 0).clamp(0, 1 << 60);
    return AiUsageBucket(
      requestCount: readInt('requestCount'),
      promptTokens: readInt('promptTokens'),
      completionTokens: readInt('completionTokens'),
      totalTokens: readInt('totalTokens'),
      estimatedRequestCount: readInt('estimatedRequestCount'),
    );
  }

  Map<String, dynamic> toJson() => {
    'requestCount': requestCount,
    'promptTokens': promptTokens,
    'completionTokens': completionTokens,
    'totalTokens': totalTokens,
    'estimatedRequestCount': estimatedRequestCount,
  };
}

class AiUsageSnapshot {
  const AiUsageSnapshot({
    this.todayKey = '',
    this.today = const AiUsageBucket(),
    this.total = const AiUsageBucket(),
    this.byModel = const {},
  });

  final String todayKey;
  final AiUsageBucket today;
  final AiUsageBucket total;
  final Map<String, AiUsageBucket> byModel;

  AiUsageBucket todayFor(DateTime now) {
    return todayKey == formatAiUsageDateKey(now) ? today : const AiUsageBucket();
  }
}

String formatAiUsageDateKey(DateTime dt) {
  final local = dt.toLocal();
  final y = local.year.toString().padLeft(4, '0');
  final m = local.month.toString().padLeft(2, '0');
  final d = local.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// 轻量本机 BYOK AI Token 用量统计（持久化于 `ai_usage.json`，零网络开销）。
class AiUsageStore extends ChangeNotifier {
  AiUsageStore({this.baseDir});

  static const fileName = 'ai_usage.json';

  final String? baseDir;
  AiUsageSnapshot _snapshot = const AiUsageSnapshot();
  bool _loaded = false;
  bool _disposed = false;
  Future<void> _writeChain = Future<void>.value();

  AiUsageSnapshot get snapshot => _snapshot;

  String get _directory => AppPaths.resolveDataDirectory(override: baseDir);

  String get filePath => p.join(_directory, fileName);

  late final JsonStateFile _state = JsonStateFile(filePath);

  Future<AiUsageSnapshot> load() async {
    final decoded = await _state.read();
    if (decoded is Map) {
      final rawModels = decoded['byModel'];
      final byModel = <String, AiUsageBucket>{};
      if (rawModels is Map) {
        for (final entry in rawModels.entries) {
          final key = entry.key.toString().trim();
          if (key.isEmpty) continue;
          byModel[key] = AiUsageBucket.fromJson(entry.value);
        }
      }
      _snapshot = AiUsageSnapshot(
        todayKey: (decoded['todayKey'] as String?) ?? '',
        today: AiUsageBucket.fromJson(decoded['today']),
        total: AiUsageBucket.fromJson(decoded['total']),
        byModel: Map.unmodifiable(byModel),
      );
    } else {
      _snapshot = const AiUsageSnapshot();
    }
    _loaded = true;
    _safeNotify();
    return _snapshot;
  }

  Future<void> record({
    required String model,
    required AiTokenUsage usage,
    DateTime? now,
  }) {
    final next = _writeChain
        .catchError((_) {})
        .then((_) => _recordInternal(model: model, usage: usage, now: now));
    _writeChain = next;
    return next;
  }

  Future<void> _recordInternal({
    required String model,
    required AiTokenUsage usage,
    DateTime? now,
  }) async {
    if (!_loaded) {
      try {
        await load();
      } catch (error, stack) {
        AppLogger.write('AiUsageStore.load', error, stack);
      }
    }
    final ts = now ?? DateTime.now();
    final key = formatAiUsageDateKey(ts);
    final prevToday = _snapshot.todayKey == key
        ? _snapshot.today
        : const AiUsageBucket();
    final normalizedModel = model.trim().isEmpty ? 'unknown' : model.trim();
    final nextByModel = Map<String, AiUsageBucket>.of(_snapshot.byModel);
    nextByModel[normalizedModel] = (nextByModel[normalizedModel] ??
            const AiUsageBucket())
        .add(usage);

    _snapshot = AiUsageSnapshot(
      todayKey: key,
      today: prevToday.add(usage),
      total: _snapshot.total.add(usage),
      byModel: Map.unmodifiable(nextByModel),
    );
    _safeNotify();
    await _persist();
  }

  Future<void> reset() {
    final next = _writeChain.catchError((_) {}).then((_) async {
      _snapshot = const AiUsageSnapshot();
      _loaded = true;
      _safeNotify();
      await _persist();
    });
    _writeChain = next;
    return next;
  }

  /// 等待在途用量统计写入落盘，供退出或备份前调用。
  Future<void> flushPendingSaves() => _writeChain.catchError((_) {});

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> _persist() async {
    await _state.write({
      'version': 1,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
      'todayKey': _snapshot.todayKey,
      'today': _snapshot.today.toJson(),
      'total': _snapshot.total.toJson(),
      'byModel': {
        for (final entry in _snapshot.byModel.entries)
          entry.key: entry.value.toJson(),
      },
    });
  }
}
