import 'dart:io';

import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/services/library_view_service.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

class _MemoryLibraryViewService extends LibraryViewService {
  LibraryViewPreferences stored = const LibraryViewPreferences();

  @override
  Future<LibraryViewPreferences> load() async => stored;

  @override
  Future<void> save(LibraryViewPreferences preferences) async {
    stored = preferences;
  }
}

void main() {
  late Directory outputRoot;
  late AppState state;
  late _MemoryLibraryViewService viewService;

  setUp(() async {
    outputRoot = await Directory.systemTemp.createTemp('english_learn_rename_');
    final episodeDir = Directory(
      p.join(outputRoot.path, 'Series', 'Episode 1'),
    );
    await episodeDir.create(recursive: true);
    await File(p.join(episodeDir.path, 'sentences.json')).writeAsString('[]');

    viewService = _MemoryLibraryViewService();
    state = AppState(
      AppConfig(
        bilisubRoot: AppConfig.defaultRoot,
        outputDir: outputRoot.path,
        whisperModel: 'large-v3',
        chatModel: 'deepseek-chat',
      ),
      libraryViewService: viewService,
    );
    await state.refreshLibrary();
  });

  tearDown(() async {
    if (await outputRoot.exists()) {
      await outputRoot.delete(recursive: true);
    }
  });

  test('重命名会修改磁盘文件夹并刷新列表', () async {
    final episode = state.episodes.single;

    final error = await state.renameEpisode(episode, 'Episode 10');

    expect(error, isNull);
    expect(await Directory(episode.dirPath).exists(), isFalse);
    final renamed = Directory(p.join(outputRoot.path, 'Series', 'Episode 10'));
    expect(await renamed.exists(), isTrue);
    final entries = await Directory(p.join(outputRoot.path, 'Series'))
        .list()
        .map((entity) => p.basename(entity.path))
        .toList();
    expect(entries, contains('Episode 10'));
    expect(await File(p.join(renamed.path, 'sentences.json')).exists(), isTrue);
    expect(state.episodes.single.folder, 'Episode 10');
    expect(state.episodes.single.title, 'Episode 10');
    expect(state.episodes.single.dirPath, renamed.path);
  });

  test('重命名系列会更新系列目录和所有分集', () async {
    final second = Directory(p.join(outputRoot.path, 'Series', 'Episode 2'));
    await second.create();
    await File(p.join(second.path, 'sentences.json')).writeAsString('[]');
    await state.refreshLibrary();
    expect(state.episodes, hasLength(2));

    final error = await state.renameSeries(state.episodes, 'New Series');

    expect(error, isNull);
    expect(
      await Directory(p.join(outputRoot.path, 'New Series')).exists(),
      isTrue,
    );
    expect(
      await Directory(p.join(outputRoot.path, 'Series')).exists(),
      isFalse,
    );
    expect(state.episodes, hasLength(2));
    expect(state.episodes.map((episode) => episode.series).toSet(), {
      'New Series',
    });
    expect(state.episodes.map((episode) => episode.folder).toSet(), {
      'Episode 1',
      'Episode 2',
    });
  });

  test('重命名系列后自定义排序跟随到新路径', () async {
    final second = Directory(p.join(outputRoot.path, 'Series', 'Episode 2'));
    await second.create();
    await File(p.join(second.path, 'sentences.json')).writeAsString('[]');
    await state.refreshLibrary();

    final byFolder = {
      for (final episode in state.episodes) episode.folder: episode,
    };
    await state.setCustomEpisodeOrder('Series', [
      byFolder['Episode 2']!.dirPath,
      byFolder['Episode 1']!.dirPath,
    ]);

    final error = await state.renameSeries(state.episodes, 'New Series');

    expect(error, isNull);
    final updated = viewService.stored.episodeOrder['New Series'];
    expect(updated, isNotNull);
    expect(updated!.map(p.basename).toList(), ['Episode 2', 'Episode 1']);
    expect(viewService.stored.episodeOrder.containsKey('Series'), isFalse);
    final newSeriesDir = p.join(outputRoot.path, 'New Series');
    expect(
      updated.every((path) => p.isWithin(newSeriesDir, path)),
      isTrue,
    );
    expect(state.libraryView.sortMode, LibrarySortMode.custom);
  });

  test('正在精听的系列不能重命名', () async {
    final episode = state.episodes.single;
    state.activeEpisode = episode;
    state.view = AppView.study;

    final error = await state.renameSeries(state.episodes, 'New Series');

    expect(error, contains('正在精听'));
    expect(await Directory(episode.dirPath).exists(), isTrue);
  });

  test('拒绝非法名称和已存在的同名文件夹', () async {
    final episode = state.episodes.single;

    expect(await state.renameEpisode(episode, 'bad/name'), contains('不能包含'));
    expect(await state.renameEpisode(episode, 'CON'), contains('保留名'));
    expect(await Directory(episode.dirPath).exists(), isTrue);

    await Directory(p.join(outputRoot.path, 'Series', 'Episode 2')).create();
    final error = await state.renameEpisode(episode, 'Episode 2');
    expect(error, contains('同名'));
    expect(await Directory(episode.dirPath).exists(), isTrue);
  });

  test('正在精听的分集不能重命名', () async {
    final episode = state.episodes.single;
    state.activeEpisode = episode;
    state.view = AppView.study;

    final error = await state.renameEpisode(episode, 'Episode 10');

    expect(error, contains('正在精听'));
    expect(await Directory(episode.dirPath).exists(), isTrue);
  });

  test('拒绝重命名输出目录之外的文件夹', () async {
    final outside = await Directory.systemTemp.createTemp(
      'english_learn_rename_outside_',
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

    final error = await state.renameEpisode(episode, 'Renamed');

    expect(error, contains('不在输出目录'));
    expect(await outside.exists(), isTrue);
  });
}
