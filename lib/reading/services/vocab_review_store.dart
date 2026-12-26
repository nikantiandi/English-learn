import 'package:path/path.dart' as p;

import '../../services/app_paths.dart';
import '../../services/json_state_file.dart';
import '../domain/vocab_review.dart';

/// 持久化桌面端生词间隔重复复习状态（`vocab_review_state.json`）。
class VocabReviewStore {
  VocabReviewStore({this.baseDir});

  static const fileName = 'vocab_review_state.json';

  final String? baseDir;

  String get _directory => AppPaths.resolveDataDirectory(override: baseDir);

  String get filePath => p.join(_directory, fileName);

  late final JsonStateFile _state = JsonStateFile(filePath);

  Future<Map<String, VocabReviewState>> load() async {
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
        key,
        Map<String, dynamic>.from(value),
      );
    }
    return result;
  }

  Future<void> saveAll(Map<String, VocabReviewState> states) async {
    await _state.write({
      'version': 1,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
      'items': {
        for (final entry in states.entries) entry.key: entry.value.toJson(),
      },
    });
  }

  Future<VocabReviewState> recordReview(
    String wordId, {
    required bool mastered,
    DateTime? now,
  }) async {
    final current = Map<String, VocabReviewState>.of(await load());
    final next = computeNextVocabReview(
      current[wordId],
      wordId: wordId,
      mastered: mastered,
      now: now,
    );
    current[wordId] = next;
    await saveAll(current);
    return next;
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
