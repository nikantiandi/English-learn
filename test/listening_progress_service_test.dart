import 'dart:io';

import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/services/listening_progress_service.dart';
import 'package:bilisub_studio/services/trash_service.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

class _FakeTrashService extends TrashService {
  @override
  Future<void> moveDirectoryToRecycleBin(String path) async {
    await Directory(path).delete(recursive: true);
  }
}

void main() {
  late Directory tempDir;
  late Directory outputRoot;
  late ListeningProgressService service;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('english_learn_progress_');
    outputRoot = Directory(p.join(tempDir.path, 'output'))..createSync();
    service = ListeningProgressService(baseDir: tempDir.path);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('没有进度文件时返回空记录', () async {
    final loaded = await service.load();
    expect(loaded.episodes, isEmpty);
    expect(loaded.dailySeconds, isEmpty);
    expect(loaded.totalListenedSeconds, 0);
  });

  test('保存并读取单集断点、难句收藏与每日时长', () async {
    final epPath = p.join(outputRoot.path, 'Podcast', 'Episode 1');
    final data = ListeningProgressData(
      episodes: {
        epPath: EpisodeProgress(
          positionMs: 42500,
          durationMs: 120000,
          activeSentenceIndex: 7,
          totalSentences: 20,
          maxReachedIndex: 9,
          starredIndices: const {2, 7},
          listenedSeconds: 95,
          completed: false,
          lastStudiedAt: DateTime(2026, 11, 27, 15, 30),
        ),
      },
      dailySeconds: const {'2026-11-27': 95},
    );

    await service.save(data);
    final loaded = await service.load();
    final progress = loaded.forEpisode(epPath);

    expect(progress, isNotNull);
    expect(progress!.positionMs, 42500);
    expect(progress.activeSentenceIndex, 7);
    expect(progress.maxReachedIndex, 9);
    expect(progress.starredIndices, {2, 7});
    expect(progress.progressPercent, 50);
    expect(loaded.todayListenedSeconds(DateTime(2026, 11, 27)), 95);
    expect(loaded.totalStarredCount, 2);
  });

  test('损坏文件安全回退', () async {
    final file = File(service.filePath);
    await file.parent.create(recursive: true);
    await file.writeAsString('{broken json');

    final loaded = await service.load();
    expect(loaded.episodes, isEmpty);
    expect(loaded.dailySeconds, isEmpty);
  });

  test('AppState 保存、重置以及重命名/删除同步更新进度', () async {
    final ep1Dir = Directory(p.join(outputRoot.path, 'Series', 'Episode 1'))
      ..createSync(recursive: true);
    File(p.join(ep1Dir.path, 'sentences.json')).writeAsStringSync('[]');
    final ep2Dir = Directory(p.join(outputRoot.path, 'Series', 'Episode 2'))
      ..createSync(recursive: true);
    File(p.join(ep2Dir.path, 'sentences.json')).writeAsStringSync('[]');

    final state = AppState(
      AppConfig(
        bilisubRoot: AppConfig.defaultRoot,
        outputDir: outputRoot.path,
        whisperModel: 'large-v3',
        chatModel: 'deepseek-chat',
      ),
      listeningProgressService: service,
      trashService: _FakeTrashService(),
    );
    await state.refreshLibrary();

    final ep1 = state.episodes.firstWhere((e) => e.folder == 'Episode 1');
    await state.saveEpisodeProgress(
      ep1.dirPath,
      const EpisodeProgress(
        positionMs: 12000,
        durationMs: 30000,
        activeSentenceIndex: 3,
        totalSentences: 10,
        maxReachedIndex: 4,
        starredIndices: {1, 3},
        listenedSeconds: 35,
      ),
      addListenedSeconds: 35,
      now: DateTime(2026, 11, 27, 16),
    );

    expect(state.progressForEpisode(ep1.dirPath)?.progressPercent, 50);
    expect(
      state.listeningProgress.todayListenedSeconds(DateTime(2026, 11, 27)),
      35,
    );

    // 重命名分集后进度路径随之迁移
    expect(await state.renameEpisode(ep1, 'Episode 10'), isNull);
    expect(state.progressForEpisode(ep1.dirPath), isNull);
    final renamedEp1 = state.episodes.firstWhere(
      (e) => e.folder == 'Episode 10',
    );
    expect(state.progressForEpisode(renamedEp1.dirPath)?.starredIndices, {1, 3});

    // 重命名系列后进度路径迁移
    expect(await state.renameSeries(state.episodes, 'Series B'), isNull);
    final movedEp1 = state.episodes.firstWhere((e) => e.folder == 'Episode 10');
    expect(movedEp1.series, 'Series B');
    expect(state.progressForEpisode(movedEp1.dirPath)?.positionMs, 12000);

    // 重置进度保留难句收藏和已累计听音时长
    await state.resetEpisodeProgress(movedEp1.dirPath);
    final afterReset = state.progressForEpisode(movedEp1.dirPath);
    expect(afterReset?.positionMs, 0);
    expect(afterReset?.maxReachedIndex, 0);
    expect(afterReset?.starredIndices, {1, 3});
    expect(afterReset?.listenedSeconds, 35);

    // 删除分集后移除对应进度记录
    expect(await state.deleteEpisode(movedEp1), isNull);
    expect(state.progressForEpisode(movedEp1.dirPath), isNull);

    // 确认已落盘
    final reloaded = await service.load();
    expect(reloaded.todayListenedSeconds(DateTime(2026, 11, 27)), 35);
    expect(reloaded.episodes, isEmpty);
  });
}
