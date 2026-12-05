import 'dart:io';

import 'package:bilisub_studio/services/check_in_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('bilisub-checkin-');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('保存并读取打卡日期，忽略具体时间', () async {
    final store = CheckInStore(baseDir: tempDir.path);

    await store.save({
      DateTime(2026, 11, 20, 18, 30),
      DateTime(2026, 11, 21, 7, 5),
    });

    final loaded = await store.load();
    expect(loaded.length, 2);
    expect(loaded.contains(DateTime(2026, 11, 20)), isTrue);
    expect(loaded.contains(DateTime(2026, 11, 21)), isTrue);
  });

  test('保存并读取带行为来源的 v2 打卡记录', () async {
    final store = CheckInStore(baseDir: tempDir.path);

    await store.saveRecords({
      DateTime(2026, 12, 1, 21, 15): {
        CheckInSource.practice,
        CheckInSource.listening,
      },
      DateTime(2026, 12, 2, 9, 0): {CheckInSource.vocabulary},
    });

    final loaded = await store.loadRecords();
    expect(loaded.keys.toSet(), {
      DateTime(2026, 12, 1),
      DateTime(2026, 12, 2),
    });
    expect(loaded[DateTime(2026, 12, 1)], {
      CheckInSource.listening,
      CheckInSource.practice,
    });
    expect(loaded[DateTime(2026, 12, 2)], {CheckInSource.vocabulary});
  });

  test('向后兼容读取旧版纯日期数组，并保留为空来源集合', () async {
    final store = CheckInStore(baseDir: tempDir.path);
    await File(
      store.filePath,
    ).writeAsString('["2026-11-20","2026-11-20","bad-date",12]');

    final records = await store.loadRecords();
    expect(records.keys.toSet(), {DateTime(2026, 11, 20)});
    expect(records[DateTime(2026, 11, 20)], isEmpty);
  });

  test('v2 记录忽略未知来源字符串', () async {
    final store = CheckInStore(baseDir: tempDir.path);
    await File(store.filePath).writeAsString(
      '{"version":2,"days":{"2026-12-01":["listening","unknown_src",123],"bad":["manual"]}}',
    );

    final records = await store.loadRecords();
    expect(records.keys.toSet(), {DateTime(2026, 12, 1)});
    expect(records[DateTime(2026, 12, 1)], {CheckInSource.listening});
  });

  test('文件损坏时回退为空记录', () async {
    final store = CheckInStore(baseDir: tempDir.path);
    await File(store.filePath).writeAsString('not json');

    expect(await store.load(), isEmpty);
    expect(await store.loadRecords(), isEmpty);
  });

  test('忽略无效日期和重复项', () async {
    final store = CheckInStore(baseDir: tempDir.path);
    await File(
      store.filePath,
    ).writeAsString('["2026-11-20","2026-11-20","bad-date",12]');

    final loaded = await store.load();
    expect(loaded, {DateTime(2026, 11, 20)});
  });

  test('formatCheckInSources 按固定模块顺序拼接文案', () {
    expect(formatCheckInSources(const <CheckInSource>{}), '');
    expect(
      formatCheckInSources({
        CheckInSource.manual,
        CheckInSource.practice,
        CheckInSource.listening,
      }),
      '听力精听、题目练习、手动补打',
    );
  });
}
