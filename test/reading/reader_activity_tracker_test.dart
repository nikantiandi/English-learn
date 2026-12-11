import 'package:bilisub_studio/reading/application/reader_activity_tracker.dart';
import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeReadingController extends ReadingController {
  _FakeReadingController()
    : super(db: ReadingDatabase(NativeDatabase.memory()));

  int saveCalls = 0;
  bool failFirstSave = false;
  final activityCalls =
      <({int activeSeconds, int wordsRead, int articlesCompleted})>[];

  @override
  Future<void> saveProgress({
    required String articleId,
    required int paragraphIndex,
    required double percent,
  }) async {
    saveCalls++;
    if (failFirstSave && saveCalls == 1) {
      throw StateError('simulated save failure');
    }
  }

  @override
  Future<void> recordReadingActivity({
    required int activeSeconds,
    required int wordsRead,
    required int articlesCompleted,
  }) async {
    activityCalls.add((
      activeSeconds: activeSeconds,
      wordsRead: wordsRead,
      articlesCompleted: articlesCompleted,
    ));
  }
}

void main() {
  test('failed progress save is retried on the next flush', () async {
    final controller = _FakeReadingController();
    addTearDown(controller.dispose);
    final notifier = ValueNotifier<double>(0);
    addTearDown(notifier.dispose);
    final tracker = ReaderActivityTracker(
      controller: controller,
      articleId: 'article-1',
      paragraphs: const ['First paragraph.', 'Second paragraph.'],
      progress: null,
      progressNotifier: notifier,
    );
    addTearDown(tracker.dispose);

    controller.failFirstSave = true;
    tracker.updatePosition(1, 0.5);
    await tracker.flush();
    expect(controller.saveCalls, 1);

    tracker.updatePosition(1, 0.6);
    await tracker.flush();
    expect(controller.saveCalls, 2);
  });

  test('flush after dispose still records the final activity tick', () async {
    final controller = _FakeReadingController();
    addTearDown(controller.dispose);
    final notifier = ValueNotifier<double>(0);
    addTearDown(notifier.dispose);
    var now = DateTime(2026, 12, 6, 9);
    final tracker = ReaderActivityTracker(
      controller: controller,
      articleId: 'article-1',
      paragraphs: const ['First paragraph.', 'Second paragraph.'],
      progress: null,
      progressNotifier: notifier,
      clock: () => now,
    );

    tracker.updatePosition(1, 0.5);
    now = now.add(const Duration(seconds: 60));
    tracker.dispose();
    await tracker.flush();

    expect(controller.saveCalls, 1);
    expect(controller.activityCalls.single.activeSeconds, 60);
  });

  test('setAppActive(false) settles active seconds before going inactive', () async {
    final controller = _FakeReadingController();
    addTearDown(controller.dispose);
    final notifier = ValueNotifier<double>(0);
    addTearDown(notifier.dispose);
    var now = DateTime(2026, 12, 6, 9, 0, 0);
    final tracker = ReaderActivityTracker(
      controller: controller,
      articleId: 'article-1',
      paragraphs: const ['First paragraph.', 'Second paragraph.'],
      progress: null,
      progressNotifier: notifier,
      clock: () => now,
    );
    addTearDown(tracker.dispose);

    now = now.add(const Duration(seconds: 25));
    tracker.setAppActive(false);
    await Future<void>.delayed(Duration.zero);

    expect(controller.activityCalls, hasLength(1));
    expect(controller.activityCalls.single.activeSeconds, 25);

    // 非活跃期间再过 40 秒后恢复前台，不应计入离线时段
    now = now.add(const Duration(seconds: 40));
    tracker.setAppActive(true);
    now = now.add(const Duration(seconds: 10));
    await tracker.flush();

    expect(controller.activityCalls, hasLength(2));
    expect(controller.activityCalls.last.activeSeconds, 10);
  });

  test('completing an article records articlesCompleted even after saveProgress sets completedAt', () async {
    final db = ReadingDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    var checkInCalls = 0;
    final controller = ReadingController(
      db: db,
      onReadingCheckIn: (_) async => checkInCalls++,
    );
    addTearDown(controller.dispose);
    await controller.init();
    final article = await controller.importText(
      title: 'Short Article',
      content: 'First paragraph.\n\nSecond paragraph.',
    );
    await controller.openArticle(article.id);

    final notifier = ValueNotifier<double>(0);
    addTearDown(notifier.dispose);
    var now = DateTime(2026, 12, 6, 9, 0, 0);
    final tracker = ReaderActivityTracker(
      controller: controller,
      articleId: article.id,
      paragraphs: const ['First paragraph.', 'Second paragraph.'],
      progress: controller.activeProgress,
      progressNotifier: notifier,
      clock: () => now,
    );
    addTearDown(tracker.dispose);

    now = now.add(const Duration(seconds: 20));
    tracker.updatePosition(1, 0.98);
    await tracker.flush();

    expect(controller.todayReadingStats.articlesCompleted, 1);
    expect(checkInCalls, 1);
  });
}
