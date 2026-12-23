import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:bilisub_studio/services/offline_dictionary_service.dart';
import 'package:bilisub_studio/services/word_lookup_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sqlite;

sqlite.Database _createTestDb() {
  final db = sqlite.sqlite3.openInMemory();
  db.execute('''
    CREATE TABLE entries (
      key TEXT PRIMARY KEY,
      word TEXT NOT NULL,
      phonetic TEXT,
      translation TEXT NOT NULL,
      en_definition TEXT,
      tags TEXT,
      collins INTEGER NOT NULL DEFAULT 0,
      oxford INTEGER NOT NULL DEFAULT 0,
      exchange TEXT,
      example TEXT,
      example_zh TEXT
    ) WITHOUT ROWID
  ''');
  db.execute('''
    CREATE TABLE lemmas (
      inflected TEXT PRIMARY KEY,
      lemma TEXT NOT NULL
    ) WITHOUT ROWID
  ''');
  db.execute(
    'INSERT INTO entries '
    '(key, word, phonetic, translation, en_definition, tags, collins, oxford, exchange, example, example_zh) '
    'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
    [
      'open',
      'open',
      'ˈəupən',
      'v. 打开\\nadj. 开着的',
      'v. cause to open or to become open',
      'zk gk',
      5,
      1,
      'p:opened/d:opened/i:opening/3:opens',
      'Open the window, please.',
      '请打开窗户。',
    ],
  );
  db.execute(
    'INSERT INTO entries '
    '(key, word, phonetic, translation, en_definition, tags, collins, oxford, exchange, example, example_zh) '
    'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
    [
      'opens',
      'opens',
      null,
      'open的第三人称单数',
      null,
      null,
      0,
      0,
      '0:open/1:3',
      null,
      null,
    ],
  );
  db.execute(
    'INSERT INTO entries '
    '(key, word, phonetic, translation, en_definition, tags, collins, oxford, exchange, example, example_zh) '
    'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
    [
      'combination',
      'combination',
      '/ˌkɒmbɪˈneɪʃn/',
      'n. 组合',
      null,
      'cet4 cet6 ky toefl',
      3,
      1,
      's:combinations',
      null,
      null,
    ],
  );
  db.execute(
    'INSERT INTO lemmas (inflected, lemma) VALUES (?, ?)',
    ['opens', 'open'],
  );
  return db;
}

Uint8List _buildGzippedTestDbBytes(
  Directory tempDir, {
  String version = 'v1',
}) {
  final file = File(p.join(tempDir.path, 'src_fixture.sqlite'));
  if (file.existsSync()) file.deleteSync();
  final db = sqlite.sqlite3.open(file.path);
  db.execute('''
    CREATE TABLE entries (
      key TEXT PRIMARY KEY,
      word TEXT NOT NULL,
      phonetic TEXT,
      translation TEXT NOT NULL,
      en_definition TEXT,
      tags TEXT,
      collins INTEGER NOT NULL DEFAULT 0,
      oxford INTEGER NOT NULL DEFAULT 0,
      exchange TEXT,
      example TEXT,
      example_zh TEXT
    ) WITHOUT ROWID
  ''');
  db.execute('''
    CREATE TABLE lemmas (
      inflected TEXT PRIMARY KEY,
      lemma TEXT NOT NULL
    ) WITHOUT ROWID
  ''');
  db.execute('''
    CREATE TABLE examples (
      id INTEGER PRIMARY KEY,
      entry_key TEXT NOT NULL,
      pos TEXT,
      sense TEXT,
      en TEXT NOT NULL,
      zh TEXT,
      source TEXT NOT NULL DEFAULT 'tatoeba',
      sort_order INTEGER NOT NULL DEFAULT 0
    )
  ''');
  db.execute('''
    CREATE TABLE meta (
      key TEXT PRIMARY KEY,
      value TEXT NOT NULL
    ) WITHOUT ROWID
  ''');
  db.execute(
    'INSERT INTO meta (key, value) VALUES (?, ?), (?, ?)',
    ['version', version, 'schema_version', '4'],
  );
  db.execute(
    'INSERT INTO entries '
    '(key, word, phonetic, translation, en_definition, tags, collins, oxford, exchange, example, example_zh) '
    'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
    [
      'open',
      'open',
      'ˈoʊpən',
      'v. 打开\\nadj. 开着的',
      'v. move to permit access',
      'zk gk',
      5,
      1,
      'p:opened/d:opened/i:opening/3:opens',
      'The shop opens at nine.',
      '商店九点开门。',
    ],
  );
  db.execute(
    'INSERT INTO lemmas (inflected, lemma) VALUES (?, ?)',
    ['opens', 'open'],
  );
  db.close();
  return Uint8List.fromList(gzip.encode(file.readAsBytesSync()));
}

void main() {
  group('ECDICT 字段格式化', () {
    test('parseEcdictTags 按固定顺序去重并映射中文标签', () {
      expect(
        parseEcdictTags('gre cet4 unknown zk cet4 ielts ky'),
        ['中考', '四级', '考研', '雅思', 'GRE'],
      );
      expect(parseEcdictTags(null), isEmpty);
      expect(parseEcdictTags('   '), isEmpty);
    });

    test('parseEcdictWordForms 合并相同过去式与过去分词并忽略 0/1 标记', () {
      expect(
        parseEcdictWordForms('0:open/1:3/p:opened/d:opened/i:opening/3:opens'),
        ['三单 opens', '过去式/分词 opened', '现在分词 opening'],
      );
      expect(
        parseEcdictWordForms('p:went/d:gone/i:going/3:goes'),
        ['三单 goes', '过去式 went', '过去分词 gone', '现在分词 going'],
      );
      expect(
        parseEcdictWordForms('s:books/r:bigger/t:biggest'),
        ['复数 books', '比较级 bigger', '最高级 biggest'],
      );
      expect(
        parseEcdictWordForms('s:frescoes/f:frescos'),
        ['复数 frescoes', '复数 frescos'],
      );
      expect(
        parseEcdictWordForms('s:yens/f:yen'),
        ['复数 yens', '复数 yen'],
      );
      expect(parseEcdictWordForms('s:frescoes/f:frescoes'), ['复数 frescoes']);
      expect(parseEcdictWordForms(null), isEmpty);
    });

    test('formatIpa 统一包裹斜杠且不重复包裹', () {
      expect(formatIpa('ˈəupən'), '/ˈəupən/');
      expect(formatIpa('/ˌkɒmbɪˈneɪʃn/'), '/ˌkɒmbɪˈneɪʃn/');
      expect(formatIpa('[test]'), '[test]');
      expect(formatIpa('   '), '');
    });
  });

  group('OfflineDictionary (SQLite)', () {
    test('fromDatabase 支持词形重定向、音标格式化与完整元数据', () {
      final db = _createTestDb();
      final dict = OfflineDictionary.fromDatabase(db);
      addTearDown(() {
        dict.dispose();
        db.close();
      });

      expect(dict.isLoaded, isTrue);

      final open = dict.lookupSync(['open']);
      expect(open, isNotNull);
      expect(open!.lemma, 'open');
      expect(open.pronunciation, '/ˈəupən/');
      expect(open.definition, 'v. 打开\nadj. 开着的');
      expect(open.englishDefinition, 'v. cause to open or to become open');
      expect(open.examTags, ['中考', '高考']);
      expect(open.collinsStars, 5);
      expect(open.isOxford3000, isTrue);
      expect(open.wordForms, ['三单 opens', '过去式/分词 opened', '现在分词 opening']);
      expect(open.example, 'Open the window, please.');
      expect(open.exampleTranslation, '请打开窗户。');

      // 重定向应优先于存根词条
      final opens = dict.lookupSync(['opens']);
      expect(opens, isNotNull);
      expect(opens!.lemma, 'open');
      expect(opens.collinsStars, 5);

      // 已有斜杠的音标不重复包裹
      final combo = dict.lookupSync(['combination']);
      expect(combo?.pronunciation, '/ˌkɒmbɪˈneɪʃn/');
    });

    test('解压 gzipped SQLite、清理旧版本并自愈损坏文件', () async {
      final tempDir = await Directory.systemTemp.createTemp('offline-dict-');
      final dictDir = Directory(p.join(tempDir.path, 'dictionary'))
        ..createSync(recursive: true);
      final staleFile = File(p.join(dictDir.path, 'offline_dict_v0.sqlite'))
        ..writeAsStringSync('stale');
      final activeDbFile = File(p.join(dictDir.path, 'offline_dict_v1.sqlite'))
        ..writeAsStringSync('corrupted-not-sqlite');
      final gzBytes = _buildGzippedTestDbBytes(tempDir);

      final dict = OfflineDictionary(
        assetLoader: () async => gzBytes,
        storageDirectory: tempDir.path,
        versionTag: 'v1',
      );
      addTearDown(() async {
        dict.dispose();
        await tempDir.delete(recursive: true);
      });

      expect(dict.isLoaded, isFalse);
      final opens = await dict.lookup(['opens']);
      expect(opens, isNotNull);
      expect(opens!.lemma, 'open');
      expect(opens.example, 'The shop opens at nine.');
      expect(opens.exampleTranslation, '商店九点开门。');
      expect(dict.isLoaded, isTrue);
      expect(staleFile.existsSync(), isFalse);
      expect(activeDbFile.existsSync(), isTrue);
    });

    test('资源缺失或损坏时静默降级为不可用状态', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'offline-dict-err-',
      );
      final dict = OfflineDictionary(
        assetLoader: () async => throw Exception('missing asset'),
        storageDirectory: tempDir.path,
      );
      addTearDown(() async {
        dict.dispose();
        await tempDir.delete(recursive: true);
      });

      final hit = await dict.lookup(['open']);
      expect(hit, isNull);
      expect(dict.isLoaded, isFalse);
    });

    test('加载失败进入退避冷却，冷却结束后资源恢复可重试成功', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'offline-dict-retry-',
      );
      final gzBytes = _buildGzippedTestDbBytes(tempDir);
      var now = DateTime(2026, 1, 1, 12, 0, 0);
      final logs = <String>[];
      var attempts = 0;
      final dict = OfflineDictionary(
        assetLoader: () async {
          attempts++;
          if (attempts == 1) throw Exception('transient failure');
          return gzBytes;
        },
        storageDirectory: tempDir.path,
        versionTag: 'v1',
        clock: () => now,
        logger: logs.add,
        initialRetryBackoff: const Duration(seconds: 5),
        maxRetryBackoff: const Duration(seconds: 30),
      );
      addTearDown(() async {
        dict.dispose();
        await tempDir.delete(recursive: true);
      });

      expect(await dict.lookup(['open']), isNull);
      expect(dict.isLoaded, isFalse);
      expect(attempts, 1);
      expect(dict.debugConsecutiveFailures, 1);
      expect(dict.debugNextRetryAt, now.add(const Duration(seconds: 5)));
      expect(logs, isNotEmpty);

      // 退避窗口内再次查词或 warmUp 不应重复触发解压/读资源
      now = now.add(const Duration(seconds: 4));
      dict.warmUp();
      expect(await dict.lookup(['open']), isNull);
      expect(attempts, 1);

      // 超过退避窗口后重试成功并清空失败计数
      now = now.add(const Duration(seconds: 2));
      final hit = await dict.lookup(['open']);
      expect(hit, isNotNull);
      expect(hit!.lemma, 'open');
      expect(dict.isLoaded, isTrue);
      expect(attempts, 2);
      expect(dict.debugConsecutiveFailures, 0);
      expect(dict.debugNextRetryAt, isNull);
    });

    test('连续加载失败按指数退避并在上限处封顶，且输出诊断日志', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'offline-dict-backoff-',
      );
      var now = DateTime(2026, 1, 1, 12, 0, 0);
      final logs = <String>[];
      var attempts = 0;
      final dict = OfflineDictionary(
        assetLoader: () async {
          attempts++;
          throw Exception('load error #$attempts');
        },
        storageDirectory: tempDir.path,
        versionTag: 'v1',
        clock: () => now,
        logger: logs.add,
        initialRetryBackoff: const Duration(seconds: 5),
        maxRetryBackoff: const Duration(seconds: 15),
      );
      addTearDown(() async {
        dict.dispose();
        await tempDir.delete(recursive: true);
      });

      // 第 1 次失败：退避 5s
      expect(await dict.lookup(['open']), isNull);
      expect(attempts, 1);
      expect(dict.debugNextRetryAt, now.add(const Duration(seconds: 5)));

      // 第 2 次失败（t+5s）：退避 10s
      now = now.add(const Duration(seconds: 5));
      expect(await dict.lookup(['open']), isNull);
      expect(attempts, 2);
      expect(dict.debugNextRetryAt, now.add(const Duration(seconds: 10)));

      // t+14s 仍在退避窗口内
      now = now.add(const Duration(seconds: 9));
      expect(await dict.lookup(['open']), isNull);
      expect(attempts, 2);

      // 第 3 次失败（t+15s）：理论 20s，封顶 15s
      now = now.add(const Duration(seconds: 1));
      expect(await dict.lookup(['open']), isNull);
      expect(attempts, 3);
      expect(dict.debugNextRetryAt, now.add(const Duration(seconds: 15)));

      // 第 4 次失败（t+30s）：继续封顶 15s
      now = now.add(const Duration(seconds: 15));
      expect(await dict.lookup(['open']), isNull);
      expect(attempts, 4);
      expect(dict.debugNextRetryAt, now.add(const Duration(seconds: 15)));

      expect(
        logs.where((line) => line.contains('backing off')),
        hasLength(4),
      );
    });

    test('并发加载期间调用 dispose 不会泄露数据库或预编译语句句柄', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'offline-dict-dispose-race-',
      );
      final gzBytes = _buildGzippedTestDbBytes(tempDir, version: 'v1');
      final loaderCompleter = Completer<Uint8List>();
      final logs = <String>[];
      final dict = OfflineDictionary(
        assetLoader: () => loaderCompleter.future,
        storageDirectory: tempDir.path,
        versionTag: 'v1',
        logger: logs.add,
      );

      final lookupFuture = dict.lookup(['open']);
      dict.dispose();
      loaderCompleter.complete(gzBytes);

      expect(await lookupFuture, isNull);
      expect(dict.isLoaded, isFalse);
      expect(logs.where((m) => m.contains('SQLITE_BUSY')), isEmpty);

      // 二次场景：先让 DB 落盘，再触发从已解压库并发加载并立刻 dispose，
      // 随后删除整个临时目录验证 Windows 下无未释放 SQLite 文件句柄。
      final dict2 = OfflineDictionary(
        assetLoader: () async => gzBytes,
        storageDirectory: tempDir.path,
        versionTag: 'v1',
        logger: logs.add,
      );
      expect(await dict2.lookup(['open']), isNotNull);
      dict2.dispose();

      final dict3 = OfflineDictionary(
        assetLoader: () async => gzBytes,
        storageDirectory: tempDir.path,
        versionTag: 'v1',
        logger: logs.add,
      );
      final warmFuture = dict3.lookup(['open']);
      dict3.dispose();
      await warmFuture;
      expect(dict3.isLoaded, isFalse);

      await tempDir.delete(recursive: true);
      expect(tempDir.existsSync(), isFalse);
    });

    test('多跳 lemmas 链可解析至目标词条，并在跳数上限与环路处安全停止', () {
      final db = _createTestDb();
      db.execute(
        'INSERT INTO entries '
        '(key, word, phonetic, translation, collins, oxford) '
        'VALUES (?, ?, ?, ?, ?, ?)',
        ['hop5', 'hop5', 'hɒp', 'n. 第五跳目标', 0, 0],
      );
      db.execute(
        'INSERT INTO entries '
        '(key, word, phonetic, translation, collins, oxford) '
        'VALUES (?, ?, ?, ?, ?, ?)',
        ['hop6', 'hop6', 'hɒp', 'n. 第六跳目标', 0, 0],
      );
      db.execute(
        'INSERT INTO entries '
        '(key, word, phonetic, translation, collins, oxford) '
        'VALUES (?, ?, ?, ?, ?, ?)',
        ['fallback_mid', 'fallback_mid', null, 'n. 中间回退词条', 0, 0],
      );
      db.execute(
        'INSERT INTO entries '
        '(key, word, phonetic, translation, collins, oxford) '
        'VALUES (?, ?, ?, ?, ?, ?)',
        ['self_entry', 'self_entry', null, 'n. 自环词条', 0, 0],
      );
      db.execute(
        'INSERT INTO entries '
        '(key, word, phonetic, translation, collins, oxford) '
        'VALUES (?, ?, ?, ?, ?, ?)',
        ['cycle_b', 'cycle_b', null, 'n. 环上有效词条', 0, 0],
      );

      // 3 跳链：multi1 -> multi2 -> opens -> open
      db.execute(
        'INSERT INTO lemmas (inflected, lemma) VALUES '
        "('multi1', 'multi2'), ('multi2', 'opens')",
      );
      // 恰好达到上限（5 跳）：h0 -> h1 -> h2 -> h3 -> h4 -> hop5
      db.execute(
        'INSERT INTO lemmas (inflected, lemma) VALUES '
        "('h0', 'h1'), ('h1', 'h2'), ('h2', 'h3'), ('h3', 'h4'), ('h4', 'hop5')",
      );
      // 超出上限（6 跳）：o0 -> o1 -> o2 -> o3 -> o4 -> o5 -> hop6
      db.execute(
        'INSERT INTO lemmas (inflected, lemma) VALUES '
        "('o0', 'o1'), ('o1', 'o2'), ('o2', 'o3'), ('o3', 'o4'), ('o4', 'o5'), ('o5', 'hop6')",
      );
      // 悬空终点回退到中间有效词条：dangle_start -> fallback_mid -> missing_leaf
      db.execute(
        'INSERT INTO lemmas (inflected, lemma) VALUES '
        "('dangle_start', 'fallback_mid'), ('fallback_mid', 'missing_leaf')",
      );
      // 自环、双节点环、套索环
      db.execute(
        'INSERT INTO lemmas (inflected, lemma) VALUES '
        "('self_entry', 'self_entry'), "
        "('self_empty', 'self_empty'), "
        "('cycle_a', 'cycle_b'), ('cycle_b', 'cycle_a'), "
        "('dead_a', 'dead_b'), ('dead_b', 'dead_a'), "
        "('lasso', 'loop1'), ('loop1', 'loop2'), ('loop2', 'loop1')",
      );

      final dict = OfflineDictionary.fromDatabase(db);
      addTearDown(() {
        dict.dispose();
        db.close();
      });

      expect(dict.lookupSync(['multi1'])?.lemma, 'open');
      expect(dict.lookupSync(['h0'])?.lemma, 'hop5');
      expect(dict.lookupSync(['o0']), isNull);
      expect(dict.lookupSync(['dangle_start'])?.lemma, 'fallback_mid');
      expect(dict.lookupSync(['self_entry'])?.lemma, 'self_entry');
      expect(dict.lookupSync(['self_empty']), isNull);
      expect(dict.lookupSync(['cycle_a'])?.lemma, 'cycle_b');
      expect(dict.lookupSync(['dead_a']), isNull);
      expect(dict.lookupSync(['lasso']), isNull);
    });

    test('首次解压执行 PRAGMA quick_check，热启动跳过 quick_check', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'offline-dict-warm-',
      );
      final gzBytes = _buildGzippedTestDbBytes(tempDir, version: 'v1');
      final dict1 = OfflineDictionary(
        assetLoader: () async => gzBytes,
        storageDirectory: tempDir.path,
        versionTag: 'v1',
      );
      addTearDown(() async {
        dict1.dispose();
        await tempDir.delete(recursive: true);
      });

      expect(await dict1.lookup(['open']), isNotNull);
      expect(dict1.debugIntegrityCheckCount, 1);
      dict1.dispose();

      // 热启动打开同一本地库：跳过 PRAGMA quick_check
      final dict2 = OfflineDictionary(
        assetLoader: () async => throw StateError('warm start should not extract'),
        storageDirectory: tempDir.path,
        versionTag: 'v1',
      );
      addTearDown(dict2.dispose);

      final hit = await dict2.lookup(['open']);
      expect(hit?.lemma, 'open');
      expect(dict2.isLoaded, isTrue);
      expect(dict2.debugIntegrityCheckCount, 0);
    });

    test('分块流式解压大体积 gzip 词库（走 Isolate 路径）并安全处理损坏流', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'offline-dict-stream-',
      );
      addTearDown(() async => tempDir.delete(recursive: true));

      // 构造压缩后 > 64KB 的真实 SQLite 词库，验证分块流式解压与 Isolate.run 路径
      final srcPath = p.join(tempDir.path, 'large_src.sqlite');
      final db = sqlite.sqlite3.open(srcPath);
      db.execute('''
        CREATE TABLE entries (
          key TEXT PRIMARY KEY,
          word TEXT NOT NULL,
          phonetic TEXT,
          translation TEXT NOT NULL,
          en_definition TEXT,
          tags TEXT,
          collins INTEGER NOT NULL DEFAULT 0,
          oxford INTEGER NOT NULL DEFAULT 0,
          exchange TEXT,
          example TEXT,
          example_zh TEXT
        ) WITHOUT ROWID
      ''');
      db.execute('''
        CREATE TABLE lemmas (
          inflected TEXT PRIMARY KEY,
          lemma TEXT NOT NULL
        ) WITHOUT ROWID
      ''');
      db.execute('''
        CREATE TABLE examples (
          id INTEGER PRIMARY KEY,
          entry_key TEXT NOT NULL,
          pos TEXT,
          sense TEXT,
          en TEXT NOT NULL,
          zh TEXT,
          source TEXT NOT NULL DEFAULT 'tatoeba',
          sort_order INTEGER NOT NULL DEFAULT 0
        )
      ''');
      db.execute('''
        CREATE TABLE meta (
          key TEXT PRIMARY KEY,
          value TEXT NOT NULL
        ) WITHOUT ROWID
      ''');
      db.execute(
        'INSERT INTO meta (key, value) VALUES (?, ?), (?, ?)',
        ['version', 'v1', 'schema_version', '4'],
      );
      final rng = Random(42);
      final insert = db.prepare(
        'INSERT INTO entries (key, word, phonetic, translation) VALUES (?, ?, ?, ?)',
      );
      db.execute('BEGIN');
      for (var i = 0; i < 1600; i++) {
        final payload = List<int>.generate(
          64,
          (_) => 97 + rng.nextInt(26),
        );
        final token = String.fromCharCodes(payload);
        insert.execute(['w$i', 'w$i', 't$i', 'n. $token']);
      }
      db.execute('COMMIT');
      insert.close();
      db.close();

      final rawBytes = File(srcPath).readAsBytesSync();
      final gzBytes = Uint8List.fromList(gzip.encode(rawBytes));
      expect(gzBytes.length, greaterThanOrEqualTo(64 * 1024));

      // 直接验证流式解压与整包解压逐字节一致
      final streamOut = p.join(tempDir.path, 'stream_out.sqlite');
      extractGzippedToTempFile(gzBytes, streamOut);
      expect(File(streamOut).readAsBytesSync(), orderedEquals(rawBytes));

      // 通过 OfflineDictionary 走 Isolate.run 解压路径查词
      final dict = OfflineDictionary(
        assetLoader: () async => gzBytes,
        storageDirectory: tempDir.path,
        versionTag: 'v1',
      );
      addTearDown(dict.dispose);

      final hit = await dict.lookup(['w1599']);
      expect(hit?.lemma, 'w1599');
      expect(dict.isLoaded, isTrue);

      // 损坏/截断 gzip 数据不应残留 .tmp 文件
      final corruptDir = await Directory.systemTemp.createTemp(
        'offline-dict-corrupt-gz-',
      );
      addTearDown(() async => corruptDir.delete(recursive: true));
      final logs = <String>[];
      final badDict = OfflineDictionary(
        assetLoader: () async => Uint8List.fromList(gzBytes.sublist(0, 128)),
        storageDirectory: corruptDir.path,
        versionTag: 'v1',
        logger: logs.add,
      );
      addTearDown(badDict.dispose);

      expect(await badDict.lookup(['w0']), isNull);
      expect(badDict.isLoaded, isFalse);
      expect(logs, isNotEmpty);
      final dictSubDir = Directory(p.join(corruptDir.path, 'dictionary'));
      if (dictSubDir.existsSync()) {
        final leftovers = dictSubDir
            .listSync()
            .where((e) => e.path.endsWith('.tmp'))
            .toList();
        expect(leftovers, isEmpty);
      }
    });

    test('replaceDatabaseFile 替换失败时回滚保留旧词库，成功时清理临时备份', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'offline-dict-replace-',
      );
      addTearDown(() async => tempDir.delete(recursive: true));

      final dbPath = p.join(tempDir.path, 'offline_dict_v1.sqlite');
      final targetFile = File(dbPath)..writeAsStringSync('old-db-content');
      final tempFile = File('$dbPath.new.tmp')
        ..writeAsStringSync('new-db-content');

      // 模拟 target -> backup 成功，但 temp -> target 失败
      final logs = <String>[];
      expect(
        () => replaceDatabaseFile(
          tempFile: tempFile,
          targetFile: targetFile,
          dbPath: dbPath,
          log: logs.add,
          renameFile: (file, newPath) {
            if (file.path == tempFile.path && newPath == dbPath) {
              throw const FileSystemException('simulated lock on replace');
            }
            file.renameSync(newPath);
          },
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(targetFile.existsSync(), isTrue);
      expect(targetFile.readAsStringSync(), 'old-db-content');
      expect(
        tempDir.listSync().where((e) => e.path.endsWith('.bak')),
        isEmpty,
      );
      expect(logs, isNotEmpty);

      // 正常替换应原子落位新内容并删除 .bak
      replaceDatabaseFile(
        tempFile: tempFile,
        targetFile: targetFile,
        dbPath: dbPath,
        log: logs.add,
      );
      expect(targetFile.readAsStringSync(), 'new-db-content');
      expect(tempFile.existsSync(), isFalse);
      expect(
        tempDir.listSync().where((e) => e.path.endsWith('.bak')),
        isEmpty,
      );
    });

    test('cleanupOldDictionaryFiles 清理旧库与过期锁/临时文件，不误删活跃解压文件', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'offline-dict-cleanup-',
      );
      addTearDown(() async => tempDir.delete(recursive: true));

      final now = DateTime.now();
      File makeFile(String name, Duration age) {
        final f = File(p.join(tempDir.path, name))..writeAsStringSync('x');
        f.setLastModifiedSync(now.subtract(age));
        return f;
      }

      final activeDb = makeFile(
        'offline_dict_v7.sqlite',
        const Duration(days: 1),
      );
      final oldDb = makeFile(
        'offline_dict_v6.sqlite',
        const Duration(seconds: 1),
      );
      final activeLock = makeFile(
        'offline_dict_v7.sqlite.lock',
        const Duration(hours: 1),
      );
      final freshOldLock = makeFile(
        'offline_dict_v6.sqlite.lock',
        const Duration(seconds: 5),
      );
      final staleOldLock = makeFile(
        'offline_dict_v5.sqlite.lock',
        const Duration(minutes: 5),
      );
      final freshTmp = makeFile(
        'offline_dict_v7.sqlite.123.456.tmp',
        const Duration(seconds: 10),
      );
      final staleTmp = makeFile(
        'offline_dict_v7.sqlite.999.111.tmp',
        const Duration(minutes: 10),
      );
      final freshBak = makeFile(
        'offline_dict_v7.sqlite.123.333.bak',
        const Duration(seconds: 10),
      );
      final staleBak = makeFile(
        'offline_dict_v7.sqlite.999.222.bak',
        const Duration(minutes: 10),
      );
      final unrelated = makeFile('unrelated.tmp', const Duration(days: 10));

      cleanupOldDictionaryFiles(
        tempDir.path,
        'offline_dict_v7.sqlite',
        now: now,
      );

      expect(activeDb.existsSync(), isTrue);
      expect(oldDb.existsSync(), isFalse);
      expect(activeLock.existsSync(), isTrue);
      expect(freshOldLock.existsSync(), isTrue);
      expect(staleOldLock.existsSync(), isFalse);
      expect(freshTmp.existsSync(), isTrue);
      expect(staleTmp.existsSync(), isFalse);
      expect(freshBak.existsSync(), isTrue);
      expect(staleBak.existsSync(), isFalse);
      expect(unrelated.existsSync(), isTrue);
    });

    test('v7 兼容：冗余 phonetic/example/example_zh 为空时回退双音标与 examples 表', () {
      final db = sqlite.sqlite3.openInMemory();
      db.execute('''
        CREATE TABLE entries (
          key TEXT PRIMARY KEY,
          word TEXT NOT NULL,
          phonetic TEXT,
          phonetic_uk TEXT,
          phonetic_us TEXT,
          translation TEXT NOT NULL,
          en_definition TEXT,
          tags TEXT,
          collins INTEGER NOT NULL DEFAULT 0,
          oxford INTEGER NOT NULL DEFAULT 0,
          exchange TEXT,
          example TEXT,
          example_zh TEXT
        ) WITHOUT ROWID
      ''');
      db.execute('''
        CREATE TABLE lemmas (
          inflected TEXT PRIMARY KEY,
          lemma TEXT NOT NULL
        ) WITHOUT ROWID
      ''');
      db.execute('''
        CREATE TABLE examples (
          id INTEGER PRIMARY KEY,
          entry_key TEXT NOT NULL,
          pos TEXT,
          sense TEXT,
          en TEXT NOT NULL,
          zh TEXT,
          source TEXT NOT NULL DEFAULT 'tatoeba',
          sort_order INTEGER NOT NULL DEFAULT 0
        )
      ''');
      db.execute(
        'INSERT INTO entries '
        '(key, word, phonetic, phonetic_uk, phonetic_us, translation, example, example_zh) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        [
          'schedule',
          'schedule',
          '',
          'ˈʃedjuːl',
          'ˈskedʒuːl',
          'n. 时间表；日程安排',
          '',
          '',
        ],
      );
      db.execute(
        'INSERT INTO entries '
        '(key, word, phonetic, phonetic_uk, phonetic_us, translation, example, example_zh) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        [
          'usonly',
          'usonly',
          null,
          '',
          'ˈjuːɛs',
          'n. 仅美式音标测试词',
          null,
          null,
        ],
      );
      db.execute(
        'INSERT INTO entries '
        '(key, word, phonetic, phonetic_uk, phonetic_us, translation, example, example_zh) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        [
          'legacy',
          'legacy',
          'ˈleɡəsi',
          '',
          '',
          'n. 遗产',
          'A lasting legacy.',
          '持久的遗产。',
        ],
      );
      db.execute(
        'INSERT INTO examples (entry_key, pos, sense, en, zh, source, sort_order) VALUES '
        "('schedule', 'n.', '日程', 'Everything is on schedule.', '一切按计划进行。', 'curated', 0), "
        "('schedule', 'v.', '安排', 'We scheduled a meeting.', '我们安排了一场会议。', 'curated', 1), "
        "('usonly', 'n.', null, 'Only US IPA here.', '这里只有美式音标。', 'tatoeba', 0)",
      );

      final dict = OfflineDictionary.fromDatabase(db);
      addTearDown(() {
        dict.dispose();
        db.close();
      });

      final schedule = dict.lookupSync(['schedule']);
      expect(schedule, isNotNull);
      expect(schedule!.pronunciation, '/ˈʃedjuːl/');
      expect(schedule.pronunciationUk, '/ˈʃedjuːl/');
      expect(schedule.pronunciationUs, '/ˈskedʒuːl/');
      expect(schedule.examples, hasLength(2));
      expect(schedule.example, 'Everything is on schedule.');
      expect(schedule.exampleTranslation, '一切按计划进行。');
      expect(schedule.examples.first.senseLabel, 'n. 日程');

      final usOnly = dict.lookupSync(['usonly']);
      expect(usOnly, isNotNull);
      expect(usOnly!.pronunciation, '/ˈjuːɛs/');
      expect(usOnly.pronunciationUk, isNull);
      expect(usOnly.pronunciationUs, '/ˈjuːɛs/');
      expect(usOnly.example, 'Only US IPA here.');
      expect(usOnly.exampleTranslation, '这里只有美式音标。');

      final legacy = dict.lookupSync(['legacy']);
      expect(legacy, isNotNull);
      expect(legacy!.pronunciation, '/ˈleɡəsi/');
      expect(legacy.example, 'A lasting legacy.');
      expect(legacy.exampleTranslation, '持久的遗产。');
      expect(legacy.examples, hasLength(1));
    });

    test('meta.version 与 versionTag 不一致时重新解压替换本地库', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'offline-dict-version-',
      );
      final dictDir = Directory(p.join(tempDir.path, 'dictionary'))
        ..createSync(recursive: true);
      final staleFile = File(p.join(dictDir.path, 'offline_dict_v1.sqlite'));
      final staleBytes = _buildGzippedTestDbBytes(tempDir, version: 'v0');
      staleFile.writeAsBytesSync(gzip.decode(staleBytes));
      final gzBytes = _buildGzippedTestDbBytes(tempDir, version: 'v1');

      final dict = OfflineDictionary(
        assetLoader: () async => gzBytes,
        storageDirectory: tempDir.path,
        versionTag: 'v1',
      );
      addTearDown(() async {
        dict.dispose();
        await tempDir.delete(recursive: true);
      });

      final hit = await dict.lookup(['open']);
      expect(hit?.lemma, 'open');
      expect(dict.isLoaded, isTrue);
      expect(staleFile.existsSync(), isTrue);
    });

    test('缺少 lemmas/examples 表的数据库被判定无效并重新解压', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'offline-dict-tables-',
      );
      final dictDir = Directory(p.join(tempDir.path, 'dictionary'))
        ..createSync(recursive: true);
      final brokenPath = p.join(dictDir.path, 'offline_dict_v1.sqlite');
      final brokenDb = sqlite.sqlite3.open(brokenPath);
      brokenDb.execute('''
        CREATE TABLE entries (
          key TEXT PRIMARY KEY,
          word TEXT NOT NULL,
          translation TEXT NOT NULL
        ) WITHOUT ROWID
      ''');
      brokenDb.execute('''
        CREATE TABLE meta (
          key TEXT PRIMARY KEY,
          value TEXT NOT NULL
        ) WITHOUT ROWID
      ''');
      brokenDb.execute(
        "INSERT INTO meta (key, value) VALUES ('version', 'v1')",
      );
      brokenDb.close();
      final gzBytes = _buildGzippedTestDbBytes(tempDir, version: 'v1');

      final dict = OfflineDictionary(
        assetLoader: () async => gzBytes,
        storageDirectory: tempDir.path,
        versionTag: 'v1',
      );
      addTearDown(() async {
        dict.dispose();
        await tempDir.delete(recursive: true);
      });

      final hit = await dict.lookup(['opens']);
      expect(hit?.lemma, 'open');
      expect(dict.isLoaded, isTrue);
    });

    test('entries 表缺少必需列时重新解压替换', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'offline-dict-columns-',
      );
      final dictDir = Directory(p.join(tempDir.path, 'dictionary'))
        ..createSync(recursive: true);
      final brokenPath = p.join(dictDir.path, 'offline_dict_v1.sqlite');
      final brokenDb = sqlite.sqlite3.open(brokenPath);
      brokenDb.execute(
        'CREATE TABLE entries (key TEXT PRIMARY KEY, word TEXT NOT NULL) WITHOUT ROWID',
      );
      brokenDb.execute('''
        CREATE TABLE lemmas (
          inflected TEXT PRIMARY KEY,
          lemma TEXT NOT NULL
        ) WITHOUT ROWID
      ''');
      brokenDb.execute('''
        CREATE TABLE examples (
          id INTEGER PRIMARY KEY,
          entry_key TEXT NOT NULL,
          pos TEXT,
          sense TEXT,
          en TEXT NOT NULL,
          zh TEXT,
          source TEXT NOT NULL DEFAULT 'tatoeba',
          sort_order INTEGER NOT NULL DEFAULT 0
        )
      ''');
      brokenDb.execute('''
        CREATE TABLE meta (
          key TEXT PRIMARY KEY,
          value TEXT NOT NULL
        ) WITHOUT ROWID
      ''');
      brokenDb.execute(
        "INSERT INTO meta (key, value) VALUES ('version', 'v1')",
      );
      brokenDb.close();
      final gzBytes = _buildGzippedTestDbBytes(tempDir, version: 'v1');

      final dict = OfflineDictionary(
        assetLoader: () async => gzBytes,
        storageDirectory: tempDir.path,
        versionTag: 'v1',
      );
      addTearDown(() async {
        dict.dispose();
        await tempDir.delete(recursive: true);
      });

      final hit = await dict.lookup(['open']);
      expect(hit?.lemma, 'open');
      expect(dict.isLoaded, isTrue);
    });

    test('陈旧解压锁会被清理且不阻塞首次加载', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'offline-dict-lock-',
      );
      final dictDir = Directory(p.join(tempDir.path, 'dictionary'))
        ..createSync(recursive: true);
      final lockFile = File(p.join(dictDir.path, 'offline_dict_v1.sqlite.lock'))
        ..writeAsStringSync('999999 0');
      lockFile.setLastModifiedSync(
        DateTime.now().subtract(const Duration(minutes: 5)),
      );
      final gzBytes = _buildGzippedTestDbBytes(tempDir, version: 'v1');

      final dict = OfflineDictionary(
        assetLoader: () async => gzBytes,
        storageDirectory: tempDir.path,
        versionTag: 'v1',
      );
      addTearDown(() async {
        dict.dispose();
        await tempDir.delete(recursive: true);
      });

      final hit = await dict.lookup(['open']);
      expect(hit?.lemma, 'open');
      expect(dict.isLoaded, isTrue);
      expect(lockFile.existsSync(), isFalse);
    });

    test('真实内置词库 meta.version 与 defaultVersionTag 保持一致', () async {
      final file = File('assets/dictionary/offline_dict.sqlite.gz');
      expect(file.existsSync(), isTrue);
      final tempDir = await Directory.systemTemp.createTemp(
        'offline-dict-meta-',
      );
      addTearDown(() async => tempDir.delete(recursive: true));
      final dbPath = p.join(tempDir.path, 'meta.sqlite');
      await File(dbPath).writeAsBytes(gzip.decode(await file.readAsBytes()));
      final db = sqlite.sqlite3.open(dbPath, mode: sqlite.OpenMode.readOnly);
      addTearDown(db.close);

      String metaValue(String key) =>
          db.select('SELECT value FROM meta WHERE key = ?', [key]).first['value']
              as String;
      expect(metaValue('version'), OfflineDictionary.defaultVersionTag);
      expect(metaValue('schema_version'), '4');
      final tables = db
          .select("SELECT name FROM sqlite_master WHERE type = 'table'")
          .map((row) => row['name'])
          .toSet();
      expect(tables, containsAll(['entries', 'lemmas', 'examples', 'meta']));
      expect(db.select('PRAGMA quick_check(1)').first.values.first, 'ok');
    });

    test('真实内置 offline_dict.sqlite.gz 冒烟测试', () async {
      final file = File('assets/dictionary/offline_dict.sqlite.gz');
      expect(file.existsSync(), isTrue);
      final tempDir = await Directory.systemTemp.createTemp(
        'offline-dict-real-',
      );
      final bytes = await file.readAsBytes();
      final dict = OfflineDictionary(
        assetLoader: () async => bytes,
        storageDirectory: tempDir.path,
      );
      addTearDown(() async {
        dict.dispose();
        await tempDir.delete(recursive: true);
      });

      final opens = await dict.lookup(buildWordLookupCandidates('opens'));
      expect(opens, isNotNull);
      expect(opens!.lemma.toLowerCase(), 'open');
      expect(opens.pronunciation, isNotNull);
      expect(opens.definition, isNotEmpty);
      expect(opens.englishDefinition, isNotEmpty);
      expect(opens.examTags, isNotEmpty);
      expect(opens.wordForms, isNotEmpty);
      expect(opens.example, isNotEmpty);
      expect(opens.exampleTranslation, isNotEmpty);

      final worn = await dict.lookup(buildWordLookupCandidates('worn'));
      expect(worn, isNotNull);
      expect(worn!.definition, isNotEmpty);
      expect(worn.englishDefinition, isNotEmpty);
      expect(worn.examTags, isNotEmpty);
      expect(worn.wordForms, isNotEmpty);

      final combination = await dict.lookup(
        buildWordLookupCandidates('combination'),
      );
      expect(combination, isNotNull);
      expect(combination!.lemma.toLowerCase(), 'combination');
      expect(combination.englishDefinition, isNotEmpty);
      expect(combination.examTags, isNotEmpty);
      expect(combination.wordForms, isNotEmpty);
      expect(combination.example, isNotEmpty);
      expect(combination.exampleTranslation, isNotEmpty);

      final dials = await dict.lookup(buildWordLookupCandidates('dials'));
      expect(dials, isNotNull);
      expect(dials!.lemma.toLowerCase(), 'dial');
      expect(dials.englishDefinition, isNotEmpty);
      expect(dials.examTags, isNotEmpty);
      expect(dials.wordForms, isNotEmpty);

      final guarantee = await dict.lookup(
        buildWordLookupCandidates('guarantee'),
      );
      expect(guarantee, isNotNull);
      expect(guarantee!.lemma.toLowerCase(), 'guarantee');
      expect(guarantee.englishDefinition, isNotEmpty);
      expect(guarantee.examTags, isNotEmpty);
      expect(guarantee.wordForms, isNotEmpty);
      expect(guarantee.example, isNotEmpty);
      expect(guarantee.exampleTranslation, isNotEmpty);

      final mitigate = await dict.lookup(buildWordLookupCandidates('mitigate'));
      expect(mitigate, isNotNull);
      expect(mitigate!.lemma.toLowerCase(), 'mitigate');
      expect(mitigate.englishDefinition, isNotEmpty);
      expect(mitigate.examTags, isNotEmpty);
      expect(mitigate.wordForms, isNotEmpty);

      final resilient = await dict.lookup(
        buildWordLookupCandidates('resilient'),
      );
      expect(resilient, isNotNull);
      expect(resilient!.lemma.toLowerCase(), 'resilient');
      expect(resilient.englishDefinition, isNotEmpty);
      expect(resilient.examTags, isNotEmpty);

      // v2 清洗与增补回归断言
      final aEntry = await dict.lookup(buildWordLookupCandidates('a'));
      expect(aEntry, isNotNull);
      expect(aEntry!.definition, isNot(contains(r'\r')));
      expect(aEntry.definition, isNot(contains('[计]')));
      expect(aEntry.definition, contains('不定冠词'));

      final being = await dict.lookup(buildWordLookupCandidates('being'));
      expect(being, isNotNull);
      expect(being!.lemma.toLowerCase(), 'being');
      expect(being.definition, contains('生物'));

      final abbreviate = await dict.lookup(
        buildWordLookupCandidates('abbreviate'),
      );
      expect(abbreviate?.exampleTranslation, contains('科学幻想'));
      expect(abbreviate?.exampleTranslation, isNot(contains('科學')));

      final lockdown = await dict.lookup(buildWordLookupCandidates('lockdown'));
      expect(lockdown?.pronunciation, contains('ˈlɒkdaʊn'));
      expect(lockdown?.definition, contains('封控'));

      final smartphone = await dict.lookup(
        buildWordLookupCandidates('smartphone'),
      );
      expect(smartphone?.definition, contains('智能手机'));
      expect(smartphone?.example, isNotEmpty);

      final emoji = await dict.lookup(buildWordLookupCandidates('emoji'));
      expect(emoji?.definition, contains('表情符号'));

      final ai = await dict.lookup(buildWordLookupCandidates('ai'));
      expect(ai?.definition, contains('人工智能'));
      expect(ai?.definition, isNot(contains('[化]')));
      expect(ai?.example, contains('AI'));

      final accss = await dict.lookup(buildWordLookupCandidates('accss'));
      expect(accss, isNull);

      // v3 第二优先级：高频短语、补全例句与音标、去噪与破除重复例句
      final takeOff = await dict.lookup(buildWordLookupCandidates('take   off'));
      expect(takeOff, isNotNull);
      expect(takeOff!.lemma, 'take off');
      expect(takeOff.definition, contains('起飞'));
      expect(takeOff.pronunciation, isNotNull);
      expect(takeOff.example, isNotEmpty);

      final inTermsOf = await dict.lookup(
        buildWordLookupCandidates('in terms of'),
      );
      expect(inTermsOf?.definition, contains('就……而言'));

      final lookForwardTo = await dict.lookup(
        buildWordLookupCandidates('look forward to'),
      );
      expect(lookForwardTo?.definition, contains('期待'));

      final ml = await dict.lookup(
        buildWordLookupCandidates('machine learning'),
      );
      expect(ml?.definition, contains('机器学习'));

      final download = await dict.lookup(buildWordLookupCandidates('download'));
      expect(download?.definition, contains('下载'));
      expect(download?.definition, isNot(contains('下栽')));
      expect(download?.pronunciation, isNotNull);

      final flowers = await dict.lookup(buildWordLookupCandidates('flowers'));
      expect(flowers?.definition, contains('花朵'));
      expect(flowers?.definition, isNot(contains('月经')));
      expect(flowers?.pronunciation, isNotNull);

      final laptop = await dict.lookup(buildWordLookupCandidates('laptop'));
      expect(laptop?.definition, contains('笔记本电脑'));
      expect(laptop?.pronunciation, isNotNull);

      final online = await dict.lookup(buildWordLookupCandidates('online'));
      expect(online?.definition, contains('在线的'));
      expect(online?.pronunciation, isNotNull);

      final stressful = await dict.lookup(
        buildWordLookupCandidates('stressful'),
      );
      expect(stressful?.definition, contains('充满压力的'));
      expect(stressful?.pronunciation, isNotNull);

      final baruch = await dict.lookup(buildWordLookupCandidates('baruch'));
      expect(baruch?.definition, isNot(startsWith('n. n.')));

      final cluttered = await dict.lookup(
        buildWordLookupCandidates('cluttered'),
      );
      expect(cluttered?.example, isNot(contains('Tom and Mary')));

      final acceptable = await dict.lookup(
        buildWordLookupCandidates('acceptable'),
      );
      expect(acceptable?.example, isNotEmpty);
      expect(acceptable?.exampleTranslation, isNotEmpty);

      final dvd = await dict.lookup(buildWordLookupCandidates('dvd'));
      expect(dvd?.pronunciation, contains('diː'));
      expect(dvd?.example, isNotEmpty);

      final isEntry = await dict.lookup(buildWordLookupCandidates('is'));
      expect(isEntry?.example, isNot(contains('Muiriel')));

      final theEntry = await dict.lookup(buildWordLookupCandidates('the'));
      expect(theEntry?.example, isNot(contains('long term')));

      // v4 第三优先级：英/美双音标、多义项例句表、a. -> adj. 统一、IPA 规范与修错
      final schedule = await dict.lookup(buildWordLookupCandidates('schedule'));
      expect(schedule?.pronunciationUk, '/ˈʃedjuːl/');
      expect(schedule?.pronunciationUs, '/ˈskedʒuːl/');

      final ask = await dict.lookup(buildWordLookupCandidates('ask'));
      expect(ask?.pronunciationUk, '/ɑːsk/');
      expect(ask?.pronunciationUs, '/æsk/');

      final takeOffDual = await dict.lookup(
        buildWordLookupCandidates('take off'),
      );
      expect(takeOffDual?.pronunciationUk, '/teɪk ɒf/');
      expect(takeOffDual?.pronunciationUs, '/teɪk ɔːf/');

      final bank = await dict.lookup(buildWordLookupCandidates('bank'));
      expect(bank?.examples.length, greaterThanOrEqualTo(3));
      expect(bank?.examples.first.senseLabel, 'n. 银行');
      expect(bank?.examples[1].senseLabel, 'n. 河岸');
      expect(bank?.example, bank?.examples.first.en);

      final able = await dict.lookup(buildWordLookupCandidates('able'));
      expect(able?.definition, startsWith('adj. '));
      expect(able?.definition, isNot(startsWith('a. ')));

      final abhor = await dict.lookup(buildWordLookupCandidates('abhor'));
      expect(abhor?.pronunciation, '/əbˈhɔː/');
      expect(abhor?.pronunciation, isNot(contains('ɒː')));

      final damosel = await dict.lookup(buildWordLookupCandidates('damosel'));
      expect(damosel?.pronunciation, isNot(contains('?')));

      final circumrotation = await dict.lookup(
        buildWordLookupCandidates('circumrotation'),
      );
      expect(circumrotation?.pronunciation, isNot(contains(r'\')));
      expect(circumrotation?.pronunciationUk, '/ˌsɜːkəmrəʊˈteɪʃən/');
      expect(circumrotation?.pronunciationUs, '/ˌsɜːrkəmroʊˈteɪʃən/');

      // v5 P0：同形词不再被词形重定向遮蔽
      final leaves = await dict.lookup(buildWordLookupCandidates('leaves'));
      expect(leaves?.lemma, 'leaves');
      expect(leaves?.definition, contains('leaf 的复数'));
      expect(leaves?.definition, contains('leave 的第三人称单数'));
      expect(leaves?.pronunciationUk, '/liːvz/');

      final lives = await dict.lookup(buildWordLookupCandidates('lives'));
      expect(lives?.lemma, 'lives');
      expect(lives?.definition, contains('life 的复数'));
      expect(lives?.definition, contains('live 的第三人称单数'));

      final axes = await dict.lookup(buildWordLookupCandidates('axes'));
      expect(axes?.lemma, 'axes');
      expect(axes?.definition, contains('axis 的复数'));

      final abode = await dict.lookup(buildWordLookupCandidates('abode'));
      expect(abode?.lemma, 'abode');
      expect(abode?.definition, contains('住所'));

      final known = await dict.lookup(buildWordLookupCandidates('known'));
      expect(known?.lemma, 'known');
      expect(known?.definition, contains('已知的'));

      final spent = await dict.lookup(buildWordLookupCandidates('spent'));
      expect(spent?.lemma, 'spent');
      expect(spent?.definition, contains('精疲力竭'));

      final analyses = await dict.lookup(buildWordLookupCandidates('analyses'));
      expect(analyses?.lemma, 'analyses');
      expect(analyses?.definition, contains('analysis 的复数'));

      final bathed = await dict.lookup(buildWordLookupCandidates('bathed'));
      expect(bathed?.lemma, 'bathe');
      final feeding = await dict.lookup(buildWordLookupCandidates('feeding'));
      expect(feeding?.lemma, 'feed');

      // v5 P0：核心词条与音标修复
      final affordable = await dict.lookup(
        buildWordLookupCandidates('affordable'),
      );
      expect(affordable?.definition, contains('买得起的'));
      expect(affordable?.pronunciationUk, '/əˈfɔːdəbl/');
      expect(affordable?.pronunciationUs, '/əˈfɔːrdəbl/');

      final mills = await dict.lookup(buildWordLookupCandidates('mills'));
      expect(mills?.definition, contains('磨坊'));
      expect(mills?.definition, contains('米尔斯'));

      final rivers = await dict.lookup(buildWordLookupCandidates('rivers'));
      expect(rivers?.definition, contains('河流'));
      expect(rivers?.pronunciationUk, '/ˈrɪvəz/');

      final tours = await dict.lookup(buildWordLookupCandidates('tours'));
      expect(tours?.definition, contains('旅行'));

      final discography = await dict.lookup(
        buildWordLookupCandidates('discography'),
      );
      expect(discography?.definition, contains('唱片目录'));
      expect(discography?.definition, isNot(startsWith('[医]')));

      final overriding = await dict.lookup(
        buildWordLookupCandidates('overriding'),
      );
      expect(overriding?.definition, contains('首要的'));

      final genre = await dict.lookup(buildWordLookupCandidates('genre'));
      expect(genre?.pronunciationUk, '/ˈʒɒnrə/');
      expect(genre?.pronunciationUs, '/ˈʒɑːnrə/');

      final squirrel = await dict.lookup(
        buildWordLookupCandidates('squirrel'),
      );
      expect(squirrel?.pronunciationUk, '/ˈskwɪrəl/');
      expect(squirrel?.pronunciationUs, '/ˈskwɜːrəl/');

      final colonel = await dict.lookup(buildWordLookupCandidates('colonel'));
      expect(colonel?.pronunciationUk, '/ˈkɜːnəl/');
      expect(colonel?.pronunciationUs, '/ˈkɜːrnəl/');

      final unsubstantiated = await dict.lookup(
        buildWordLookupCandidates('unsubstantiated'),
      );
      expect(unsubstantiated?.pronunciationUk, '/ˌʌnsəbˈstænʃieɪtɪd/');

      // v5 P0：格式与重复清理
      final wifi = await dict.lookup(buildWordLookupCandidates('wifi'));
      expect(wifi?.lemma, 'Wi-Fi');
      expect(wifi?.examples.length, greaterThanOrEqualTo(2));

      final noPain = await dict.lookup(
        buildWordLookupCandidates('no pain, no gain'),
      );
      expect(noPain?.lemma, 'no pain, no gain');
      expect(noPain?.definition, contains('没有付出就没有收获'));
      final noPainAlias = await dict.lookup(
        buildWordLookupCandidates('no pain no gain'),
      );
      expect(noPainAlias?.lemma, 'no pain, no gain');

      final courtMartial = await dict.lookup(
        buildWordLookupCandidates('court-martial'),
      );
      expect(courtMartial?.wordForms, contains('复数 courts-martial'));

      final asdf = await dict.lookup(buildWordLookupCandidates('asdfghjkl'));
      expect(asdf?.englishDefinition, isNot(contains(r'\r')));

      final cover = await dict.lookup(buildWordLookupCandidates('cover'));
      expect(cover?.definition, contains('借口'));
      expect(cover?.definition, isNot(contains('藉口')));

      final arrant = await dict.lookup(buildWordLookupCandidates('arrant'));
      expect(arrant?.definition, contains('声名狼藉'));

      final amin = await dict.lookup(buildWordLookupCandidates('amin'));
      expect(amin?.definition, contains('乌干达'));

      // v6 P2：现代词与缩写
      final threeD = await dict.lookup(buildWordLookupCandidates('3D'));
      expect(threeD?.lemma, '3D');
      expect(threeD?.definition, contains('三维'));
      expect(threeD?.pronunciationUk, '/ˌθriː ˈdiː/');
      expect(threeD?.examples, isNotEmpty);

      final mp3 = await dict.lookup(buildWordLookupCandidates('MP3'));
      expect(mp3?.lemma, 'MP3');
      expect(mp3?.definition, contains('MP3 音频格式'));

      final covid = await dict.lookup(buildWordLookupCandidates('COVID-19'));
      expect(covid?.lemma, 'COVID-19');
      expect(covid?.definition, contains('冠状病毒'));
      expect(covid?.pronunciationUs, '/ˌkoʊvɪd naɪnˈtiːn/');

      final fiveG = await dict.lookup(buildWordLookupCandidates('5G'));
      expect(fiveG?.lemma, '5G');
      expect(fiveG?.definition, contains('第五代移动通信'));

      final us = await dict.lookup(buildWordLookupCandidates('U.S.'));
      expect(us?.lemma, 'U.S.');
      expect(us?.definition, contains('美国'));

      final eg = await dict.lookup(buildWordLookupCandidates('e.g.'));
      expect(eg?.lemma, 'e.g.');
      expect(eg?.definition, contains('例如'));

      // v6 P2：缩略词
      final mustnt = await dict.lookup(buildWordLookupCandidates("mustn't"));
      expect(mustnt?.lemma, "mustn't");
      expect(mustnt?.definition, contains('不可以'));
      expect(mustnt?.pronunciationUk, '/ˈmʌsnt/');

      final neednt = await dict.lookup(buildWordLookupCandidates("needn't"));
      expect(neednt?.lemma, "needn't");
      expect(neednt?.definition, contains('不必'));

      final theres = await dict.lookup(buildWordLookupCandidates("there's"));
      expect(theres?.lemma, "there's");
      expect(theres?.definition, contains('有'));

      final its = await dict.lookup(buildWordLookupCandidates("it's"));
      expect(its?.lemma, "it's");
      expect(its?.definition, contains('it is'));

      // v6 P2：纯变形词形补全与现有词条现代义
      final accidents = await dict.lookup(
        buildWordLookupCandidates('accidents'),
      );
      expect(accidents?.lemma, 'accident');

      final abandoned = await dict.lookup(
        buildWordLookupCandidates('abandoned'),
      );
      expect(abandoned?.lemma, 'abandoned');
      expect(abandoned?.definition, contains('被抛弃'));

      final startup = await dict.lookup(buildWordLookupCandidates('startup'));
      expect(startup?.definition, contains('初创公司'));
      expect(startup?.pronunciationUk, '/ˈstɑːtʌp/');

      final offline = await dict.lookup(buildWordLookupCandidates('offline'));
      expect(offline?.definition, contains('离线'));
      expect(offline?.pronunciationUk, '/ˌɒfˈlaɪn/');

      final python = await dict.lookup(buildWordLookupCandidates('python'));
      expect(python?.definition, contains('Python'));

      final vr = await dict.lookup(buildWordLookupCandidates('vr'));
      expect(vr?.pronunciationUk, '/ˌviːˈɑː(r)/');

      final email = await dict.lookup(buildWordLookupCandidates('e-mail'));
      expect(email?.lemma, 'email');
      expect(email?.examples.length, greaterThanOrEqualTo(2));

      // v6 P2：核心例句与多义例句
      final inspire = await dict.lookup(buildWordLookupCandidates('inspire'));
      expect(inspire?.example, contains('inspired'));
      expect(inspire?.exampleTranslation, contains('激励'));

      final take = await dict.lookup(buildWordLookupCandidates('take'));
      expect(take?.examples.length, greaterThanOrEqualTo(3));
      expect(take?.examples.first.pos, 'v.');
      expect(take?.examples.first.sense, '拿/取');
      expect(take?.examples.first.en, contains('take a pen'));
    });
  });
}
