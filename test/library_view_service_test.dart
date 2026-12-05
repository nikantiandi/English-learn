import 'dart:io';

import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/services/library_view_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory baseDir;
  late LibraryViewService service;

  setUp(() async {
    baseDir = await Directory.systemTemp.createTemp('english_learn_view_');
    service = LibraryViewService(baseDir: baseDir.path);
  });

  tearDown(() async {
    if (await baseDir.exists()) {
      await baseDir.delete(recursive: true);
    }
  });

  test('没有文件时使用时间排序', () async {
    final loaded = await service.load();

    expect(loaded.sortMode, LibrarySortMode.time);
    expect(loaded.episodeOrder, isEmpty);
  });

  test('保存并读取排序方式和自定义顺序', () async {
    const saved = LibraryViewPreferences(
      sortMode: LibrarySortMode.custom,
      episodeOrder: {
        'Series A': [
          'D:\\output\\Series A\\Episode 2',
          'D:\\output\\Series A\\Episode 1',
        ],
        'Series B': ['D:\\output\\Series B\\Episode 1'],
      },
    );

    await service.save(saved);
    final loaded = await service.load();

    expect(loaded.sortMode, LibrarySortMode.custom);
    expect(loaded.episodeOrder, saved.episodeOrder);
  });

  test('损坏文件回退到默认排序', () async {
    final file = File(service.filePath);
    await file.parent.create(recursive: true);
    await file.writeAsString('not json');

    final loaded = await service.load();

    expect(loaded.sortMode, LibrarySortMode.time);
    expect(loaded.episodeOrder, isEmpty);
  });
}
