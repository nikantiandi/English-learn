import 'dart:io';

import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/services/trash_service.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

class _FakeTrashService extends TrashService {
  String? deletedPath;

  @override
  Future<void> moveDirectoryToRecycleBin(String path) async {
    deletedPath = path;
    await Directory(path).delete(recursive: true);
  }
}

void main() {
  late Directory outputRoot;
  late _FakeTrashService trash;
  late AppState state;

  setUp(() async {
    outputRoot = await Directory.systemTemp.createTemp('english_learn_output_');
    final episodeDir = Directory(
      p.join(outputRoot.path, 'Series', 'Episode 1'),
    );
    await episodeDir.create(recursive: true);
    await File(p.join(episodeDir.path, 'sentences.json'))
        .writeAsString('[{"start":0,"end":1,"text":"hello"}]');

    trash = _FakeTrashService();
    state = AppState(
      AppConfig(
        bilisubRoot: AppConfig.defaultRoot,
        outputDir: outputRoot.path,
        whisperModel: 'large-v3',
        chatModel: 'deepseek-chat',
      ),
      trashService: trash,
    );
  });

  tearDown(() async {
    if (await outputRoot.exists()) {
      await outputRoot.delete(recursive: true);
    }
  });

  test('删除分集时移到回收站并刷新列表', () async {
    await state.refreshLibrary();
    expect(state.episodes, hasLength(1));

    final episode = state.episodes.first;
    final episodeDir = Directory(episode.dirPath);
    state.activeEpisode = episode;
    state.view = AppView.study;

    final error = await state.deleteEpisode(episode);

    expect(error, isNull);
    expect(trash.deletedPath, p.canonicalize(episode.dirPath));
    expect(await episodeDir.exists(), isFalse);
    expect(state.view, AppView.home);
    expect(state.activeEpisode, isNull);
    expect(state.episodes, isEmpty);
  });

  test('删除整个系列会移动目录并刷新列表', () async {
    await state.refreshLibrary();
    final second = Directory(p.join(outputRoot.path, 'Series', 'Episode 2'));
    await second.create();
    await File(p.join(second.path, 'sentences.json')).writeAsString('[]');
    await state.refreshLibrary();
    expect(state.episodes, hasLength(2));
    final seriesDir = Directory(p.join(outputRoot.path, 'Series'));

    final error = await state.deleteSeries(state.episodes);

    expect(error, isNull);
    expect(trash.deletedPath, isNotNull);
    expect(p.equals(trash.deletedPath!, seriesDir.path), isTrue);
    expect(await seriesDir.exists(), isFalse);
    expect(state.episodes, isEmpty);
  });

  test('删除整个系列时会退出正在播放的分集', () async {
    await state.refreshLibrary();
    final episode = state.episodes.single;
    state.activeEpisode = episode;
    state.view = AppView.study;

    final error = await state.deleteSeries(state.episodes);

    expect(error, isNull);
    expect(state.view, AppView.home);
    expect(state.activeEpisode, isNull);
    expect(state.episodes, isEmpty);
  });

  test('拒绝删除输出目录之外的文件夹', () async {
    final outside = await Directory.systemTemp.createTemp(
      'english_learn_outside_',
    );
    addTearDown(() async {
      if (await outside.exists()) {
        await outside.delete(recursive: true);
      }
    });

    final episode = Episode(
      dirPath: outside.path,
      series: 'Other',
      folder: 'Outside',
      sentencesPath: p.join(outside.path, 'sentences.json'),
      translatedPath: p.join(outside.path, 'translated.json'),
      audioPath: null,
      updatedAt: DateTime.now(),
    );

    final error = await state.deleteEpisode(episode);

    expect(error, contains('不在输出目录'));
    expect(trash.deletedPath, isNull);
    expect(await outside.exists(), isTrue);
  });
}
