import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:bilisub_studio/practice/data/database.dart';
import 'package:bilisub_studio/practice/data/practice_repository.dart';
import 'package:bilisub_studio/practice/domain/models.dart';
import 'package:bilisub_studio/reading/data/database.dart' hide ReadingArticle;
import 'package:bilisub_studio/reading/data/reading_repository.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/services/app_backup_service.dart';
import 'package:bilisub_studio/services/check_in_store.dart';
import 'package:bilisub_studio/services/listening_progress_service.dart';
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
}
