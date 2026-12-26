import 'dart:io';

import 'package:bilisub_studio/services/local_source_history_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  group('LocalSourceHistoryStore', () {
    test('按归一化 URL / GUID 匹配并优先返回完整版', () {
      var entries = <LocalSourceHistoryEntry>[];
      entries = upsertLocalSourceHistory(
        entries,
        LocalSourceHistoryEntry(
          url: 'https://cdn.example.com/ep1.mp3?utm_source=rss',
          guid: 'guid-1',
          title: 'Clip version',
          processedAt: DateTime(2026, 12, 20),
          isClip: true,
        ),
      );
      entries = upsertLocalSourceHistory(
        entries,
        LocalSourceHistoryEntry(
          url: 'https://cdn.example.com/ep1.mp3',
          guid: 'guid-1',
          title: 'Full version',
          processedAt: DateTime(2026, 12, 19),
        ),
      );

      final preferred = findLocalSourceHistoryEntry(
        entries,
        sourceUrl: 'https://cdn.example.com/ep1.mp3/?fbclid=abc',
      );
      expect(preferred, isNotNull);
      expect(preferred!.isClip, isFalse);
      expect(preferred.title, 'Full version');

      final clipOnly = findLocalSourceHistoryEntry(
        entries,
        sourceGuid: 'guid-1',
        preferClip: true,
      );
      expect(clipOnly, isNotNull);
      expect(clipOnly!.isClip, isTrue);
    });

    test('支持 B 站分 P 归一化匹配，不会跨分 P 误命中', () {
      final entries = upsertLocalSourceHistory(
        const [],
        LocalSourceHistoryEntry(
          url: 'https://www.bilibili.com/video/BV1xx411c7mD?p=2',
          title: 'Part 2',
          processedAt: DateTime(2026, 12, 26),
        ),
      );

      expect(
        findLocalSourceHistoryEntry(
          entries,
          sourceUrl: 'https://www.bilibili.com/video/BV1xx411c7mD',
          page: 1,
        ),
        isNull,
      );
      expect(
        findLocalSourceHistoryEntry(
          entries,
          sourceUrl: 'https://www.bilibili.com/video/BV1xx411c7mD',
          page: 2,
        )?.title,
        'Part 2',
      );
    });

    test('同来源重复写入会去重并保留最新时间，超出上限会裁剪', () {
      var entries = <LocalSourceHistoryEntry>[];
      entries = upsertLocalSourceHistory(
        entries,
        LocalSourceHistoryEntry(
          url: 'https://aeon.co/videos/gatorville',
          title: 'Old',
          processedAt: DateTime(2026, 12, 1),
        ),
      );
      entries = upsertLocalSourceHistory(
        entries,
        LocalSourceHistoryEntry(
          url: 'https://aeon.co/videos/gatorville/?utm_medium=feed',
          title: 'New',
          processedAt: DateTime(2026, 12, 26),
        ),
      );
      expect(entries, hasLength(1));
      expect(entries.single.title, 'New');

      for (var i = 0; i < 5; i++) {
        entries = upsertLocalSourceHistory(
          entries,
          LocalSourceHistoryEntry(
            url: 'https://example.com/$i',
            processedAt: DateTime(2026, 12, 27 + i),
          ),
          maxEntries: 3,
        );
      }
      expect(entries, hasLength(3));
      expect(entries.first.url, 'https://example.com/4');
    });

    test('可持久化保存并重新加载', () async {
      final dir = await Directory.systemTemp.createTemp('source_history_test_');
      addTearDown(() => dir.delete(recursive: true));

      final store = LocalSourceHistoryStore(baseDir: dir.path);
      final saved = [
        LocalSourceHistoryEntry(
          url: 'https://example.com/a.mp3',
          guid: 'guid-a',
          title: 'Episode A',
          processedAt: DateTime.utc(2026, 12, 26, 5, 30),
        ),
      ];
      await store.save(saved);
      expect(
        File(p.join(dir.path, 'local_source_history.json')).existsSync(),
        isTrue,
      );

      final loaded = await store.load();
      expect(loaded, hasLength(1));
      expect(loaded.single.url, 'https://example.com/a.mp3');
      expect(loaded.single.guid, 'guid-a');
      expect(loaded.single.title, 'Episode A');
    });

    test('formatSourceHistoryDate 同年显示月日，跨年显示年月日', () {
      final ref = DateTime(2026, 12, 26);
      expect(formatSourceHistoryDate(DateTime(2026, 12, 5), now: ref), '12月5日');
      expect(
        formatSourceHistoryDate(DateTime(2025, 3, 9), now: ref),
        '2025-03-09',
      );
    });
  });
}
