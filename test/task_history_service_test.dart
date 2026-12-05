import 'dart:io';

import 'package:bilisub_studio/services/task_history_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('任务历史保存后可按时间倒序读取并保留片段信息', () async {
    final dir = await Directory.systemTemp.createTemp('task_history_');
    addTearDown(() => dir.delete(recursive: true));
    final service = TaskHistoryService(baseDir: dir.path);
    final older = TaskHistoryEntry(
      id: '1',
      title: 'Old task',
      source: 'https://example.com/1',
      status: 'success',
      startedAt: DateTime(2026, 12, 1, 10),
      finishedAt: DateTime(2026, 12, 1, 10, 5),
    );
    final newer = TaskHistoryEntry(
      id: '2',
      title: 'New task',
      source: 'https://example.com/2',
      status: 'failure',
      startedAt: DateTime(2026, 12, 1, 11),
      finishedAt: DateTime(2026, 12, 1, 11, 1),
      error: 'network',
      clipStartSeconds: 10,
      clipEndSeconds: 20,
    );

    await service.save([older, newer]);
    final loaded = await service.load();

    expect(loaded.map((entry) => entry.id), ['2', '1']);
    expect(loaded.first.clipStartSeconds, 10);
    expect(loaded.first.clipEndSeconds, 20);
    expect(loaded.first.error, 'network');
    expect(File(p.join(dir.path, 'task_history.json')).existsSync(), isTrue);
  });
}
