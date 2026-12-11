import 'dart:convert';
import 'dart:io';

import 'package:bilisub_studio/services/library_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('bilisub_lib_');
  });

  tearDown(() async {
    if (await temp.exists()) {
      await temp.delete(recursive: true);
    }
  });

  test('扫描系列与分集，优先采用中文覆盖率更高的句子文件', () async {
    final root = p.join(temp.path, 'output');
    final episodeDir = Directory(p.join(root, 'Podcast', 'Episode 1'))
      ..createSync(recursive: true);

    File(p.join(episodeDir.path, 'sentences.json')).writeAsStringSync(
      jsonEncode([
        {'start': 0, 'end': 2.5, 'text': 'Hello', 'zh': '', 'index': 1},
        {'start': 2.5, 'end': 4.0, 'text': 'World', 'zh': '', 'index': 2},
      ]),
    );
    File(p.join(episodeDir.path, 'translated.json')).writeAsStringSync(
      jsonEncode([
        {'start': 0, 'end': 2.5, 'text': 'Hello', 'zh': '你好', 'index': 1},
        {'start': 2.5, 'end': 4.0, 'text': 'World', 'zh': '世界', 'index': 2},
      ]),
    );
    File(p.join(episodeDir.path, 'audio.m4a')).writeAsBytesSync([0, 1, 2]);
    File(p.join(episodeDir.path, 'index.html'))
        .writeAsStringSync('<title>Demo</title>');

    final service = LibraryService(outputRoot: root);
    final episodes = await service.scan();

    expect(episodes, hasLength(1));
    expect(episodes.first.series, 'Podcast');
    expect(episodes.first.folder, 'Episode 1');
    expect(episodes.first.audioPath, endsWith('audio.m4a'));

    final sentences = await episodes.first.loadSentences();
    expect(sentences, hasLength(2));
    expect(sentences.first.zh, '你好');
    expect(sentences.last.zh, '世界');
    expect(episodes.first.updatedAt.year, greaterThan(2000));
  });

  test('输出目录不存在时抛出可读异常', () async {
    final service = LibraryService(outputRoot: p.join(temp.path, 'missing'));
    await expectLater(service.scan(), throwsA(isA<LibraryScanException>()));
  });

  test('扫描时读取 meta.json 的 url 和 guid，缺失或损坏时回退 null', () async {
    final root = p.join(temp.path, 'output_meta');
    final ep1 = Directory(p.join(root, '6 Minute English', 'Ep1'))
      ..createSync(recursive: true);
    File(p.join(ep1.path, 'sentences.json')).writeAsStringSync('[]');
    File(p.join(ep1.path, 'meta.json')).writeAsStringSync(
      jsonEncode({
        'source_type': 'podcast',
        'url': 'https://cdn.example.com/ep1.mp3',
        'guid': 'bbc-6min-001',
      }),
    );

    final ep2 = Directory(p.join(root, 'Broken', 'Ep2'))
      ..createSync(recursive: true);
    File(p.join(ep2.path, 'sentences.json')).writeAsStringSync('[]');
    File(p.join(ep2.path, 'meta.json')).writeAsStringSync('{not valid json');

    final service = LibraryService(outputRoot: root);
    final episodes = await service.scan();
    final found1 = episodes.firstWhere((e) => e.folder == 'Ep1');
    final found2 = episodes.firstWhere((e) => e.folder == 'Ep2');

    expect(found1.sourceUrl, 'https://cdn.example.com/ep1.mp3');
    expect(found1.sourceGuid, 'bbc-6min-001');
    expect(found2.sourceUrl, isNull);
    expect(found2.sourceGuid, isNull);
  });

  test('扫描时忽略临时音频残留文件并支持读取本地 source_path', () async {
    final root = p.join(temp.path, 'output_local');
    final ep = Directory(p.join(root, '本地导入', 'Lesson 1'))
      ..createSync(recursive: true);
    File(p.join(ep.path, 'sentences.json')).writeAsStringSync('[]');
    File(p.join(ep.path, 'audio.converting.m4a')).writeAsBytesSync([0]);
    File(p.join(ep.path, 'audio.m4a.part')).writeAsBytesSync([0]);
    File(p.join(ep.path, 'audio.ytdl')).writeAsBytesSync([0]);
    File(p.join(ep.path, 'audio.m4a')).writeAsBytesSync([1, 2, 3]);
    File(p.join(ep.path, 'meta.json')).writeAsStringSync(
      jsonEncode({
        'source_type': 'local',
        'source_path': r'D:\Media\lesson1.mp4',
      }),
    );

    final service = LibraryService(outputRoot: root);
    final episodes = await service.scan();

    expect(episodes, hasLength(1));
    expect(episodes.first.audioPath, endsWith('audio.m4a'));
    expect(episodes.first.sourceUrl, r'D:\Media\lesson1.mp4');
  });
}
