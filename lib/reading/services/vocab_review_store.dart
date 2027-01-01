import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../services/app_paths.dart';
import '../../services/json_state_file.dart';
import '../domain/vocab_review.dart';

/// 持久化桌面端生词间隔重复复习状态（`vocab_review_state.json`）。
///
/// 所有写入通过 `_writeChain` 串行化，避免快速连续翻卡或后台云同步产生并发读写覆盖。
class VocabReviewStore extends ChangeNotifier {
  VocabReviewStore({this.baseDir});

  static const fileName = 'vocab_review_state.json';

  final String? baseDir;
  Map<String, VocabReviewState> _cached = const {};
  bool _loaded = false;
  bool _disposed = false;
  int _syncRevision = 0;
  Future<void> _writeChain = Future<void>.value();

  Map<String, VocabReviewState> get states => _cached;
  int get syncRevision => _syncRevision;

  String get _directory => AppPaths.resolveDataDirectory(override: baseDir);

  String get filePath => p.join(_directory, fileName);

  late final JsonStateFile _state = JsonStateFile(filePath);

  Future<Map<String, VocabReviewState>> _readFromDisk() async {
    final decoded = await _state.read();
    if (decoded is! Map) return const {};
    final items = decoded['items'];
    final source = items is Map ? items : decoded;
    final result = <String, VocabReviewState>{};
    for (final entry in source.entries) {
      final key = entry.key.toString().trim();
      final value = entry.value;
      if (key.isEmpty || value is! Map) continue;
      result[key] = VocabReviewState.fromJson(
        Map<String, dynamic>.from(value),
        fallbackWordId: key,
      );
    }
    return Map<String, VocabReviewState>.unmodifiable(result);
  }

  Future<Map<String, VocabReviewState>> load() async {
    await _writeChain.catchError((_) {});
    final result = await _readFromDisk();
    _cached = result;
    _loaded = true;
    _safeNotify();
    return result;
  }

  Future<Map<String, VocabReviewState>> reload() => load();

  Future<void> saveAll(
    Map<String, VocabReviewState> states, {
    bool bumpSyncRevision = false,
  }) {
    final next = _writeChain.catchError((_) {}).then((_) async {
      final frozen = Map<String, VocabReviewState>.unmodifiable(states);
      await _persist(frozen);
      _cached = frozen;
      _loaded = true;
      if (bumpSyncRevision) _syncRevision++;
      _safeNotify();
    });
    _writeChain = next;
    return next;
  }

  Future<VocabReviewState> recordReview(
    String wordId, {
    required bool mastered,
    DateTime? now,
  }) {
    final completer = Completer<VocabReviewState>();
    final next = _writeChain.catchError((_) {}).then((_) async {
      try {
        final base = _loaded ? _cached : await _readFromDisk();
        final current = Map<String, VocabReviewState>.of(base);
        final updated = computeNextVocabReview(
          current[wordId],
          wordId: wordId,
          mastered: mastered,
          now: now,
        );
        current[wordId] = updated;
        final frozen = Map<String, VocabReviewState>.unmodifiable(current);
        await _persist(frozen);
        _cached = frozen;
        _loaded = true;
        _syncRevision++;
        _safeNotify();
        completer.complete(updated);
      } catch (error, stack) {
        completer.completeError(error, stack);
      }
    });
    _writeChain = next;
    return completer.future;
  }

  /// 按 LWW（`updatedAt` / `lastReviewedAt`，同时间取更高 `reviewCount`）合并云端复习状态。
  Future<bool> mergeRemoteStates(List<Map<String, dynamic>> remoteItems) {
    final completer = Completer<bool>();
    final next = _writeChain.catchError((_) {}).then((_) async {
      try {
        if (remoteItems.isEmpty) {
          completer.complete(false);
          return;
        }
        final base = _loaded ? _cached : await _readFromDisk();
        final merged = Map<String, VocabReviewState>.of(base);
        var changed = false;
        for (final raw in remoteItems) {
          final wid = (raw['wordId'] as String?)?.trim() ?? '';
          if (wid.isEmpty) continue;
          final remote = VocabReviewState.fromJson(raw, fallbackWordId: wid);
          final local = merged[wid];
          if (local == null || _shouldRemoteWin(local, remote)) {
            if (local == null || !_sameReviewState(local, remote)) {
              merged[wid] = remote;
              changed = true;
            }
          }
        }
        if (changed) {
          final frozen = Map<String, VocabReviewState>.unmodifiable(merged);
          await _persist(frozen);
          _cached = frozen;
          _loaded = true;
          _safeNotify();
        }
        completer.complete(changed);
      } catch (error, stack) {
        completer.completeError(error, stack);
      }
    });
    _writeChain = next;
    return completer.future;
  }

  Future<void> flushPendingWrites() => _writeChain.catchError((_) {});

  Future<void> _persist(Map<String, VocabReviewState> states) async {
    await _state.write({
      'version': 1,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
      'items': {
        for (final entry in states.entries) entry.key: entry.value.toJson(),
      },
    });
  }

  static DateTime _parseUtc(String raw) {
    final parsed = DateTime.tryParse(raw.trim());
    return parsed?.toUtc() ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  }

  static bool _shouldRemoteWin(VocabReviewState local, VocabReviewState remote) {
    final localTs = _parseUtc(
      local.updatedAt.isNotEmpty ? local.updatedAt : local.lastReviewedAt,
    );
    final remoteTs = _parseUtc(
      remote.updatedAt.isNotEmpty ? remote.updatedAt : remote.lastReviewedAt,
    );
    if (remoteTs.isAfter(localTs)) return true;
    if (remoteTs.isBefore(localTs)) return false;
    return remote.reviewCount > local.reviewCount;
  }

  static bool _sameReviewState(VocabReviewState a, VocabReviewState b) {
    return a.wordId == b.wordId &&
        a.repetitions == b.repetitions &&
        a.intervalDays == b.intervalDays &&
        (a.easeFactor - b.easeFactor).abs() < 1e-6 &&
        a.nextReviewAt == b.nextReviewAt &&
        a.lastReviewedAt == b.lastReviewedAt &&
        a.reviewCount == b.reviewCount &&
        a.lapseCount == b.lapseCount &&
        a.updatedAt == b.updatedAt;
  }

  /// 等待在途复习状态写入落盘，供退出或备份前调用。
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

  static bool isWordDue(
    String wordId,
    Map<String, VocabReviewState> states, {
    DateTime? now,
  }) {
    final state = states[wordId];
    if (state == null) return true;
    return state.isDueAt((now ?? DateTime.now()).toUtc());
  }

  static int countDue(
    Iterable<String> wordIds,
    Map<String, VocabReviewState> states, {
    DateTime? now,
  }) {
    final ts = (now ?? DateTime.now()).toUtc();
    var count = 0;
    for (final id in wordIds) {
      final state = states[id];
      if (state == null || state.isDueAt(ts)) {
        count++;
      }
    }
    return count;
  }
}
