import 'dart:convert';
import 'dart:io';

import 'package:bilisub_studio/services/json_state_file.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory directory;
  late File file;
  late JsonStateFile state;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('json-state-');
    file = File(p.join(directory.path, 'state.json'));
    state = JsonStateFile(file.path);
  });

  tearDown(() async {
    await directory.delete(recursive: true);
  });

  test(
    'writes atomically and keeps the previous valid version as backup',
    () async {
      await state.write({'value': 1});
      await state.write({'value': 2});

      expect(jsonDecode(await file.readAsString()), {'value': 2});
      final backup = File('${file.path}.bak');
      expect(await backup.exists(), isTrue);
      expect(jsonDecode(await backup.readAsString()), {'value': 1});
    },
  );

  test(
    'recovers a corrupt primary file from backup and quarantines it',
    () async {
      await state.write({'value': 1});
      await state.write({'value': 2});
      await file.writeAsString('{broken', encoding: utf8);

      final restored = await state.read();
      expect(restored, {'value': 1});
      expect(jsonDecode(await file.readAsString()), {'value': 1});
      final quarantined = directory
          .listSync()
          .whereType<File>()
          .where((item) => p.basename(item.path).contains('.corrupt-'))
          .toList();
      expect(quarantined, hasLength(1));
    },
  );

  test(
    'quarantines an unrecoverable corrupt file instead of overwriting it',
    () async {
      await file.writeAsString('{broken', encoding: utf8);

      expect(await state.read(), isNull);
      expect(await file.exists(), isFalse);
      final quarantined = directory
          .listSync()
          .whereType<File>()
          .where((item) => p.basename(item.path).contains('.corrupt-'))
          .toList();
      expect(quarantined, hasLength(1));
    },
  );

  test('serializes concurrent updates without losing fields', () async {
    await state.write({'a': 0, 'b': 0});
    await Future.wait([
      state.update((current) async {
        final map = Map<String, dynamic>.from(current! as Map);
        await Future<void>.delayed(const Duration(milliseconds: 10));
        map['a'] = 1;
        return map;
      }),
      state.update((current) async {
        final map = Map<String, dynamic>.from(current! as Map);
        map['b'] = 2;
        return map;
      }),
    ]);

    expect(jsonDecode(await file.readAsString()), {'a': 1, 'b': 2});
  });

  test('serializes read() behind in-flight updates', () async {
    await state.write({'value': 1});
    final updateFuture = state.update((current) async {
      await Future<void>.delayed(const Duration(milliseconds: 25));
      return {'value': 2};
    });
    final readFuture = state.read();

    final results = await Future.wait([updateFuture, readFuture]);
    expect(results[1], {'value': 2});
  });

  test('retries transient FileSystemException without quarantining live file', () async {
    await state.write({'value': 1});
    await state.write({'value': 2});

    var attempts = 0;
    final flaky = JsonStateFile(
      file.path,
      readBytesOverride: (target) async {
        attempts += 1;
        if (attempts == 1) {
          throw const FileSystemException('sharing violation');
        }
        return target.readAsBytes();
      },
    );

    expect(await flaky.read(), {'value': 2});
    expect(attempts, 2);
    final quarantined = directory
        .listSync()
        .whereType<File>()
        .where((item) => p.basename(item.path).contains('.corrupt-'))
        .toList();
    expect(quarantined, isEmpty);
  });

  test('persistent FileSystemException rethrows without quarantining live file', () async {
    await state.write({'value': 1});
    await state.write({'value': 2});

    final locked = JsonStateFile(
      file.path,
      readBytesOverride: (_) async {
        throw const FileSystemException('locked by antivirus');
      },
    );

    await expectLater(locked.read(), throwsA(isA<FileSystemException>()));
    expect(jsonDecode(await file.readAsString()), {'value': 2});
    final quarantined = directory
        .listSync()
        .whereType<File>()
        .where((item) => p.basename(item.path).contains('.corrupt-'))
        .toList();
    expect(quarantined, isEmpty);
  });
}
