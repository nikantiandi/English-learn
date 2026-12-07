import 'dart:convert';
import 'dart:io';

import 'package:bilisub_studio/services/config_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory directory;
  late File file;
  late ConfigRepository repository;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('config-repository-');
    file = File(p.join(directory.path, 'config.json'));
    await file.writeAsString(jsonEncode({'a': 0, 'b': 0}), encoding: utf8);
    repository = ConfigRepository(file.path);
  });

  tearDown(() async {
    await directory.delete(recursive: true);
  });

  test(
    'serializes concurrent read-modify-write operations without lost updates',
    () async {
      await Future.wait([
        repository.update((raw) async {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          raw['a'] = 1;
        }),
        repository.update((raw) async {
          raw['b'] = 2;
        }),
      ]);

      final decoded =
          jsonDecode(await file.readAsString(encoding: utf8)) as Map;
      expect(decoded['a'], 1);
      expect(decoded['b'], 2);
    },
  );

  test('a failed update does not block later writes', () async {
    await expectLater(
      repository.update<void>((_) async => throw StateError('failed')),
      throwsStateError,
    );

    await repository.update((raw) async {
      raw['a'] = 3;
    });
    final decoded = jsonDecode(await file.readAsString(encoding: utf8)) as Map;
    expect(decoded['a'], 3);
  });
}
