import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/podcast/podcast_controller.dart';
import 'package:bilisub_studio/podcast/podcast_models.dart';
import 'package:bilisub_studio/podcast/podcast_service.dart';
import 'package:bilisub_studio/podcast/podcast_subscription_store.dart';
import 'package:bilisub_studio/practice/data/database.dart';
import 'package:bilisub_studio/practice/data/practice_repository.dart';
import 'package:bilisub_studio/practice/domain/models.dart';
import 'package:bilisub_studio/reading/data/database.dart' hide ReadingArticle;
import 'package:bilisub_studio/reading/data/reading_repository.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/services/ai_usage_store.dart';
import 'package:bilisub_studio/services/app_backup_service.dart';
import 'package:bilisub_studio/services/check_in_store.dart';
import 'package:bilisub_studio/services/listening_progress_service.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('全量 .zip 备份与恢复覆盖阅读、积累本、考研练习与 JSON 状态', () async {
    final sourceDir = await Directory.systemTemp.createTemp('backup-src-');
    final targetDir = await Directory.systemTemp.createTemp('backup-dst-');
    addTearDown(() async {
      await sourceDir.delete(recursive: true);
      await targetDir.delete(recursive: true);
    });

    final srcReadingDb = ReadingDatabase(NativeDatabase.memory());
    final srcPracticeDb = PracticeDatabase(NativeDatabase.memory());
    addTearDown(() async {
      await srcReadingDb.close();
      await srcPracticeDb.close();
    });
    final srcReadingRepo = ReadingRepository(srcReadingDb);
    final srcPracticeRepo = PracticeRepository(srcPracticeDb);

    // 写入阅读文章 + 跨模块生词（含空例句，验证备份不因空串失败）
    final article = ReadingArticle(
      id: 'article-backup-1',
      title: 'Backup Article',
      content: 'This is a backup test paragraph.',
      sourceType: ReadingSourceType.paste,
      createdAt: DateTime.utc(2026, 12, 6),
      updatedAt: DateTime.utc(2026, 12, 6),
    );
    await srcReadingRepo.insertArticle(article);
    await srcReadingRepo.upsertSavedWord(
      SavedWordContext(
        id: 'sw-reading',
        articleId: article.id,
        sourceType: SavedWordSourceType.reading,
        sourceId: article.id,
        sourceTitle: article.title,
        lemma: 'paragraph',
        definition: 'n. 段落',
        sentence: 'This is a backup test paragraph.',
        paragraphIndex: 0,
        createdAt: DateTime.utc(2026, 12, 6),
      ),
    );
    await srcReadingRepo.upsertSavedWord(
      SavedWordContext(
        id: 'sw-listening',
        sourceType: SavedWordSourceType.listening,
        sourceId: r'D:\BiliSub\output\Pod\Ep1',
        sourceTitle: 'Pod · Ep1',
        lemma: 'resilient',
        definition: 'adj. 有韧性的',
        sentence: '',
        sentenceTranslation: '她非常有韧性。',
        paragraphIndex: 2,
        createdAt: DateTime.utc(2026, 12, 6, 1),
      ),
    );

    // 写入考研练习与错题
    final attempt = await srcPracticeRepo.createAttempt(
      mode: AttemptMode.singleUnit,
      paperId: 'english1_2025',
      unitId: 'reading_1',
      timerMode: TimerMode.stopwatch,
      objectiveMaxScore: 10.0,
      subjectiveMaxScore: 0.0,
      totalObjectiveCount: 5,
      nowUtc: DateTime.utc(2026, 12, 6, 2),
    );
    await srcPracticeRepo.submitAttempt(
      attemptId: attempt.id,
      elapsedSeconds: 120,
      objectiveScore: 0.0,
      correctObjectiveCount: 0,
      gradedAnswers: [
        AttemptAnswer(
          attemptId: attempt.id,
          questionKey: 'english1_2025:reading_1:21',
          unitId: 'reading_1',
          answerText: 'A',
          isFlagged: false,
          isCorrect: false,
          awardedScore: 0,
          scoreSource: ScoreSource.auto,
          updatedAtUtc: DateTime.utc(2026, 12, 6, 2, 1),
        ),
      ],
      nowUtc: DateTime.utc(2026, 12, 6, 2, 1),
    );
    await srcPracticeRepo.upsertWrongBookEntries([
      WrongBookEntry(
        questionKey: 'english1_2025:reading_1:21',
        paperId: 'english1_2025',
        unitId: 'reading_1',
        examType: ExamType.english1,
        year: 2025,
        sectionKind: SectionKind.reading,
        questionNumber: 21,
        wrongCount: 1,
        lastWrongAnswer: 'A',
        lastWrongAtUtc: DateTime.utc(2026, 12, 6, 2, 1),
        status: WrongEntryStatus.active,
        userNote: '',
      ),
    ]);

    // 写入打卡与精听进度 JSON
    final srcCheckIn = CheckInStore(baseDir: sourceDir.path);
    await srcCheckIn.saveRecords({
      DateTime(2026, 12, 6): {CheckInSource.listening, CheckInSource.reading},
    });
    final srcListening = ListeningProgressService(baseDir: sourceDir.path);
    await srcListening.save(
      const ListeningProgressData(
        dailySeconds: {'2026-12-06': 720},
      ),
    );

    final srcBackup = AppBackupService(baseDir: sourceDir.path);
    final zipBytes = await srcBackup.createBackupBytes(
      exportReading: srcReadingRepo.exportAllData,
      exportPractice: srcPracticeRepo.exportAllData,
    );

    // 恢复到全新的目标环境
    final dstReadingDb = ReadingDatabase(NativeDatabase.memory());
    final dstPracticeDb = PracticeDatabase(NativeDatabase.memory());
    addTearDown(() async {
      await dstReadingDb.close();
      await dstPracticeDb.close();
    });
    final dstReadingRepo = ReadingRepository(dstReadingDb);
    final dstPracticeRepo = PracticeRepository(dstPracticeDb);
    final dstBackup = AppBackupService(baseDir: targetDir.path);

    await dstBackup.restoreBackupBytes(
      zipBytes,
      importReading: dstReadingRepo.importAllData,
      importPractice: dstPracticeRepo.importAllData,
    );

    final restoredWords = await dstReadingRepo.listAllSavedWords();
    expect(restoredWords, hasLength(2));
    expect(
      restoredWords.any(
        (e) =>
            e.word.lemma == 'resilient' &&
            e.word.sourceType == SavedWordSourceType.listening &&
            e.word.sentenceTranslation == '她非常有韧性。',
      ),
      isTrue,
    );

    final restoredWrong = await dstPracticeRepo.loadWrongBookEntries();
    expect(restoredWrong, hasLength(1));
    expect(restoredWrong.single.questionKey, 'english1_2025:reading_1:21');

    final restoredCheckIns = await CheckInStore(
      baseDir: targetDir.path,
    ).loadRecords();
    expect(restoredCheckIns[DateTime(2026, 12, 6)], {
      CheckInSource.listening,
      CheckInSource.reading,
    });

    final restoredProgress = await ListeningProgressService(
      baseDir: targetDir.path,
    ).load();
    expect(restoredProgress.dailySeconds['2026-12-06'], 720);
  });

  test('拒绝路径穿越与非法的备份压缩包', () async {
    final dir = await Directory.systemTemp.createTemp('backup-invalid-');
    addTearDown(() => dir.delete(recursive: true));
    final service = AppBackupService(baseDir: dir.path);

    final evil = Archive()
      ..addFile(ArchiveFile('../escape.json', 2, utf8.encode('{}')));
    final evilBytes = Uint8List.fromList(ZipEncoder().encode(evil));

    await expectLater(
      service.restoreBackupBytes(evilBytes),
      throwsA(isA<AppBackupException>()),
    );
  });

  test('损坏的 practice.json 在写入阅读库前即被拦截，不产生半恢复状态', () async {
    final dir = await Directory.systemTemp.createTemp('backup-malformed-');
    addTearDown(() => dir.delete(recursive: true));
    final service = AppBackupService(baseDir: dir.path);

    final archive = Archive();
    void addJson(String name, Object payload) {
      final bytes = utf8.encode(jsonEncode(payload));
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    addJson('manifest.json', {
      'format': AppBackupService.format,
      'version': AppBackupService.version,
      'exportedAt': DateTime.utc(2026, 12, 10).toIso8601String(),
      'files': ['reading.json', 'practice.json'],
    });
    addJson('reading.json', {
      'format': 'english-learn-reading',
      'version': 1,
      'exportedAt': DateTime.utc(2026, 12, 10).toIso8601String(),
      'articles': const [],
      'progress': const [],
      'annotations': const [],
      'savedWords': const [],
      'dailyStats': const [],
      'aiCache': const [],
      'settings': const [],
      'customFeeds': const [],
    });
    addJson('practice.json', {
      'format': 'english-learn-practice',
      'version': 1,
      'attempts': [
        {'id': 'not-an-int', 'mode': 'single_unit'},
      ],
      'answers': const [],
      'wrongBook': const [],
      'aiExplanations': const [],
      'settings': const [],
    });

    var readingImported = false;
    var practiceImported = false;
    final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
    await expectLater(
      service.restoreBackupBytes(
        bytes,
        importReading: (_) async => readingImported = true,
        importPractice: (_) async => practiceImported = true,
      ),
      throwsA(isA<AppBackupException>()),
    );
    expect(readingImported, isFalse);
    expect(practiceImported, isFalse);
  });

  test('恢复不含可选状态文件的备份时会清理旧残留，并正确重载播客与打卡状态', () async {
    final sourceDir = await Directory.systemTemp.createTemp('backup-reload-src-');
    final targetDir = await Directory.systemTemp.createTemp('backup-reload-dst-');
    addTearDown(() async {
      await sourceDir.delete(recursive: true);
      await targetDir.delete(recursive: true);
    });

    // 源目录仅包含 12-06 打卡与 1 个播客订阅
    final srcCheckIn = CheckInStore(baseDir: sourceDir.path);
    await srcCheckIn.saveRecords({
      DateTime(2026, 12, 6): {CheckInSource.reading},
    });
    final srcSubStore = FilePodcastSubscriptionStore(baseDir: sourceDir.path);
    const restoredShow = PodcastShow(
      id: 'show-restored',
      title: 'Restored Show',
      author: 'BBC',
      description: 'desc',
      feedUrl: 'https://example.com/restored.xml',
      artworkUrl: '',
      category: PodcastCategory.news,
    );
    await srcSubStore.save([restoredShow]);
    await srcSubStore.saveSeenEpisodes({
      'https://example.com/restored.xml': {'ep-1'},
    });

    final zipBytes = await AppBackupService(baseDir: sourceDir.path)
        .createBackupBytes();

    // 目标目录恢复前有另一天的打卡、旧精听进度和另一个已加载的播客订阅
    final dstCheckIn = CheckInStore(baseDir: targetDir.path);
    await dstCheckIn.saveRecords({
      DateTime(2026, 12, 9): {CheckInSource.practice},
    });
    final dstListening = ListeningProgressService(baseDir: targetDir.path);
    await dstListening.save(
      const ListeningProgressData(dailySeconds: {'2026-12-09': 300}),
    );
    final dstSubStore = FilePodcastSubscriptionStore(baseDir: targetDir.path);
    await dstSubStore.save(const [
      PodcastShow(
        id: 'show-old',
        title: 'Old Show',
        author: 'Old',
        description: '',
        feedUrl: 'https://example.com/old.xml',
        artworkUrl: '',
        category: PodcastCategory.techCulture,
      ),
    ]);

    final app = AppState(
      AppConfig(
        bilisubRoot: targetDir.path,
        outputDir: targetDir.path,
        whisperModel: 'large-v3',
        chatModel: 'deepseek-chat',
      ),
      checkInStore: dstCheckIn,
      listeningProgressService: dstListening,
    );
    addTearDown(app.dispose);
    await app.init();
    expect(app.checkedDays, {DateTime(2026, 12, 9)});

    final podcast = PodcastController(
      service: _StubPodcastService(),
      subscriptionStore: dstSubStore,
    );
    addTearDown(podcast.dispose);
    await podcast.init();
    expect(podcast.subscriptions.map((s) => s.id), ['show-old']);

    // 执行恢复并重载内存
    await app.flushPendingUserDataSaves();
    await AppBackupService(baseDir: targetDir.path).restoreBackupBytes(zipBytes);
    await app.reloadUserData();
    await podcast.reloadUserData();

    // 打卡必须被完全替换为 12-06，不能残留 12-09
    expect(app.checkedDays, {DateTime(2026, 12, 6)});
    expect(
      (await dstCheckIn.loadRecords()).keys.toSet(),
      {DateTime(2026, 12, 6)},
    );
    // 备份中未包含 listening_progress.json，目标残留应被清理
    expect(app.listeningProgress.dailySeconds, isEmpty);
    // 播客控制器必须刷新为恢复后的订阅
    expect(podcast.subscriptions.map((s) => s.id), ['show-restored']);
  });

  test('恢复不含 knownStateFiles 的旧版备份时保留本地已有 JSON 状态文件', () async {
    final targetDir = await Directory.systemTemp.createTemp('backup-legacy-');
    addTearDown(() => targetDir.delete(recursive: true));

    final listening = ListeningProgressService(baseDir: targetDir.path);
    await listening.save(
      const ListeningProgressData(dailySeconds: {'2026-12-20': 420}),
    );

    final archive = Archive();
    final manifestBytes = utf8.encode(
      jsonEncode({
        'format': AppBackupService.format,
        'version': AppBackupService.version,
        'exportedAt': DateTime.utc(2026, 12, 1).toIso8601String(),
        'files': const <String>[],
      }),
    );
    archive.addFile(ArchiveFile('manifest.json', manifestBytes.length, manifestBytes));
    final legacyZip = Uint8List.fromList(ZipEncoder().encode(archive));

    await AppBackupService(baseDir: targetDir.path).restoreBackupBytes(legacyZip);
    final preserved = await listening.load();
    expect(preserved.dailySeconds['2026-12-20'], 420);
  });

  test('全量备份包含并恢复 ai_usage.json 用量记录', () async {
    final srcDir = await Directory.systemTemp.createTemp('backup-aiusage-src-');
    final dstDir = await Directory.systemTemp.createTemp('backup-aiusage-dst-');
    addTearDown(() async {
      await srcDir.delete(recursive: true);
      await dstDir.delete(recursive: true);
    });

    final srcUsage = AiUsageStore(baseDir: srcDir.path);
    addTearDown(srcUsage.dispose);
    await srcUsage.record(
      model: 'deepseek-chat',
      usage: const AiTokenUsage(
        promptTokens: 120,
        completionTokens: 80,
        totalTokens: 200,
      ),
      now: DateTime(2026, 12, 26),
    );

    final zipBytes = await AppBackupService(
      baseDir: srcDir.path,
    ).createBackupBytes();
    await AppBackupService(baseDir: dstDir.path).restoreBackupBytes(zipBytes);

    final dstUsage = AiUsageStore(baseDir: dstDir.path);
    addTearDown(dstUsage.dispose);
    final restored = await dstUsage.load();
    expect(restored.total.requestCount, 1);
    expect(restored.total.totalTokens, 200);
    expect(restored.byModel['deepseek-chat']?.totalTokens, 200);
  });

  test('runAutoBackupIfDue respects interval and rotates old snapshots', () async {
    final tempDir = await Directory.systemTemp.createTemp('auto-backup-test-');
    addTearDown(() async {
      if (tempDir.existsSync()) await tempDir.delete(recursive: true);
    });

    final service = AppBackupService(baseDir: tempDir.path);
    final t1 = DateTime.utc(2026, 12, 1, 10, 0, 0);
    final first = await service.runAutoBackupIfDue(
      interval: const Duration(days: 7),
      keep: 2,
      now: t1,
      exportReading: () async => '{}',
      exportPractice: () async => '{}',
    );
    expect(first, isNotNull);
    expect(first!.existsSync(), isTrue);

    // 1 天内再次调用应直接跳过。
    final skipped = await service.runAutoBackupIfDue(
      interval: const Duration(days: 7),
      keep: 2,
      now: t1.add(const Duration(days: 1)),
    );
    expect(skipped, isNull);

    // 强制间隔为 0 生成多份快照，验证只保留最近 keep 份。
    await service.runAutoBackupIfDue(
      interval: Duration.zero,
      keep: 2,
      now: t1.add(const Duration(days: 8)),
    );
    await service.runAutoBackupIfDue(
      interval: Duration.zero,
      keep: 2,
      now: t1.add(const Duration(days: 16)),
    );

    final remaining = Directory(service.autoBackupDirectory)
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.zip'))
        .toList();
    expect(remaining.length, 2);
  });

  test('损坏的 zip 字节流抛出 AppBackupException 且不改动现有状态文件', () async {
    final dir = await Directory.systemTemp.createTemp('backup-corrupt-zip-');
    addTearDown(() => dir.delete(recursive: true));

    final listening = ListeningProgressService(baseDir: dir.path);
    await listening.save(
      const ListeningProgressData(dailySeconds: {'2026-12-27': 900}),
    );

    final corrupt = Uint8List.fromList([0x50, 0x4B, 0x03, 0x04, 0xFF, 0x00]);
    await expectLater(
      AppBackupService(baseDir: dir.path).restoreBackupBytes(corrupt),
      throwsA(isA<AppBackupException>()),
    );

    final preserved = await listening.load();
    expect(preserved.dailySeconds['2026-12-27'], 900);
  });

  test('恢复中途抛错时原子回滚原有 JSON 状态文件', () async {
    final srcDir = await Directory.systemTemp.createTemp('backup-rb-src-');
    final dstDir = await Directory.systemTemp.createTemp('backup-rb-dst-');
    addTearDown(() async {
      await srcDir.delete(recursive: true);
      await dstDir.delete(recursive: true);
    });

    await ListeningProgressService(baseDir: srcDir.path).save(
      const ListeningProgressData(dailySeconds: {'2026-12-27': 111}),
    );
    final zipBytes = await AppBackupService(
      baseDir: srcDir.path,
    ).createBackupBytes(exportReading: () async => '{"format":"english-learn-reading","version":1,"exportedAt":"2026-12-27T00:00:00.000Z","articles":[],"progress":[],"annotations":[],"savedWords":[],"dailyStats":[],"aiCache":[],"settings":[],"customFeeds":[]}');

    final dstListening = ListeningProgressService(baseDir: dstDir.path);
    await dstListening.save(
      const ListeningProgressData(dailySeconds: {'2026-12-27': 999}),
    );

    await expectLater(
      AppBackupService(baseDir: dstDir.path).restoreBackupBytes(
        zipBytes,
        importReading: (_) async => throw StateError('simulated import failure'),
      ),
      throwsA(isA<StateError>()),
    );

    final rolledBack = await dstListening.load();
    expect(rolledBack.dailySeconds['2026-12-27'], 999);
    // 确保未残留回滚临时文件。
    final leftovers = Directory(dstDir.path)
        .listSync()
        .where((e) => e.path.endsWith('.tmp'));
    expect(leftovers, isEmpty);
  });
}

class _StubPodcastService extends PodcastService {
  @override
  Future<PodcastFeedResult> fetchFeed(
    String url, {
    bool forceRefresh = false,
  }) => throw UnimplementedError();

  @override
  Future<ProbeEpisodesResult> listEpisodes(String url) =>
      throw UnimplementedError();

  @override
  Future<List<PodcastShow>> searchPodcasts(String query) =>
      throw UnimplementedError();
}
