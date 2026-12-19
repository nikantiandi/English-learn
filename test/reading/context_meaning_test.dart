import 'dart:convert';
import 'dart:io';

import 'package:bilisub_studio/practice/services/practice_ai_service.dart';
import 'package:bilisub_studio/reading/domain/context_meaning.dart';
import 'package:bilisub_studio/reading/services/reading_ai_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../support/memory_secret_store.dart';

void main() {
  group('ContextMeaningResult.parse', () {
    test('解析多条目 JSON 并保留 0–6 等正常标点与数字区间', () {
      const raw = '''
{
  "items": [
    {
      "term": "combination lock",
      "meaning": "转盘密码锁",
      "note": "固定词组，指靠转动拨盘对数字开锁的密码锁。",
      "detail": null
    },
    {
      "term": "dials",
      "meaning": "拨盘 / 转轮",
      "note": "本义“表盘”，此处指锁上带 0–6 数字、可旋转对位的圆形轮。",
      "detail": null
    }
  ]
}
''';
      final result = ContextMeaningResult.parse(raw);

      expect(result.hasItems, isTrue);
      expect(result.fallbackText, isNull);
      expect(result.items, hasLength(2));
      expect(result.items[0].term, 'combination lock');
      expect(result.items[0].meaning, '转盘密码锁');
      expect(result.items[0].note, '固定词组，指靠转动拨盘对数字开锁的密码锁。');
      expect(result.items[0].detail, isNull);
      expect(result.items[0].hasDetail, isFalse);
      expect(result.items[1].term, 'dials');
      expect(result.items[1].meaning, '拨盘 / 转轮');
      expect(result.items[1].note, contains('0–6'));
      expect(result.items[1].detail, isNull);
    });

    test('支持非空 detail 并将字符串 null 或空白归一化为 null', () {
      const raw = '''
{
  "items": [
    {
      "term": "red herring",
      "meaning": "转移注意力的线索",
      "note": "指故意抛出以干扰判断的无关信息。",
      "detail": "源自 19 世纪用熏鲱鱼气味干扰猎犬追踪的说法。"
    },
    {
      "term": "alpha",
      "meaning": "首位",
      "note": "表示处于主导地位。",
      "detail": "null"
    },
    {
      "term": "beta",
      "meaning": "测试版",
      "note": "尚未正式发布。",
      "detail": "   "
    }
  ]
}
''';
      final result = ContextMeaningResult.parse(raw);

      expect(result.items, hasLength(3));
      expect(result.items[0].hasDetail, isTrue);
      expect(result.items[0].detail, contains('熏鲱鱼'));
      expect(result.items[1].detail, isNull);
      expect(result.items[2].detail, isNull);
    });

    test('兼容代码块包裹和前后说明文本中的 JSON', () {
      const raw = '''
以下是解析结果：
```json
{
  "items": [
    {
      "term": "dial",
      "meaning": "拨盘",
      "note": "指带刻度的旋钮。",
      "detail": null
    }
  ]
}
```
希望能帮到你。
''';
      final result = ContextMeaningResult.parse(raw);

      expect(result.hasItems, isTrue);
      expect(result.items.single.term, 'dial');
      expect(result.items.single.meaning, '拨盘');
    });

    test('兼容无 items 包装的单对象 JSON', () {
      const raw =
          '{"term":"anchor","meaning":"固定住","note":"比喻稳固情绪或论点。","detail":null}';
      final result = ContextMeaningResult.parse(raw);

      expect(result.hasItems, isTrue);
      expect(result.items, hasLength(1));
      expect(result.items.single.term, 'anchor');
      expect(result.items.single.meaning, '固定住');
    });

    test('清理 JSON 字段内偶发的 Markdown 符号', () {
      const raw = '''
{
  "items": [
    {
      "term": "**combination lock**",
      "meaning": "`转盘密码锁`",
      "note": "### 解释 *固定*词组，不要出现*星号。",
      "detail": "**补充**\\n> 常见搭配 __open a lock__。"
    }
  ]
}
''';
      final result = ContextMeaningResult.parse(raw);

      expect(result.hasItems, isTrue);
      final item = result.items.single;
      expect(item.term, 'combination lock');
      expect(item.meaning, '转盘密码锁');
      expect(item.note, '解释 固定词组，不要出现星号。');
      expect(item.detail, '补充\n常见搭配 open a lock。');
      expect(item.term, isNot(contains('*')));
      expect(item.meaning, isNot(contains('`')));
      expect(item.note, isNot(contains('*')));
      expect(item.note, isNot(contains('#')));
      expect(item.detail, isNot(contains('*')));
    });

    test('非 JSON 旧格式纯文本回退时彻底移除星号与 Markdown 符号', () {
      const legacy = '''
### 语境义
* **combination lock**：转盘密码锁。
* **dials**：锁上带 0–6 数字的拨盘。
''';
      final result = ContextMeaningResult.parse(legacy);

      expect(result.hasItems, isFalse);
      expect(result.fallbackText, isNotNull);
      expect(result.fallbackText, isNot(contains('*')));
      expect(result.fallbackText, isNot(contains('#')));
      expect(result.fallbackText, contains('combination lock'));
      expect(result.fallbackText, contains('0–6'));
    });
  });

  group('formatContextMeaningPlainText', () {
    test('格式化单条、多条 JSON 及旧纯文本', () {
      const single =
          '{"items":[{"term":"dials","meaning":"拨盘","note":"带数字的转轮。","detail":null}]}';
      expect(formatContextMeaningPlainText(single), '拨盘：带数字的转轮。');

      const multi =
          '{"items":[{"term":"combination lock","meaning":"转盘密码锁","note":"转动拨盘开锁。","detail":null},{"term":"dials","meaning":"拨盘","note":"带 0–6 数字。","detail":null}]}';
      expect(
        formatContextMeaningPlainText(multi),
        'combination lock（转盘密码锁）：转动拨盘开锁。；dials（拨盘）：带 0–6 数字。',
      );

      expect(
        formatContextMeaningPlainText('**dials**：拨盘 *转轮*'),
        'dials：拨盘 转轮',
      );
    });
  });

  group('OpenAiReadingAiService.explainWordInContext', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('context_meaning_ai_');
    });

    tearDown(() async {
      await tempDir.delete(recursive: true);
    });

    Future<String> writeConfig(int port) async {
      final file = File(p.join(tempDir.path, 'config.json'));
      await file.writeAsString(
        jsonEncode({
          'ai_models': {
            'active_provider': 'p1',
            'providers': [
              {
                'id': 'p1',
                'name': 'MockAI',
                'base_url': 'http://127.0.0.1:$port/v1',
                'model': 'mock-chat',
                'api_key': 'secret-token-xyz',
              },
            ],
          },
        }),
      );
      return file.path;
    }

    test('发送 JSON/禁 Markdown Prompt 并归一化代码块 JSON 与纯文本兜底', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      final capturedPrompts = <Map<String, String>>[];
      var requestIndex = 0;
      server.listen((req) async {
        requestIndex++;
        final body = await utf8.decoder.bind(req).join();
        final decoded = jsonDecode(body) as Map<String, dynamic>;
        final messages = decoded['messages'] as List<dynamic>;
        capturedPrompts.add({
          'system': (messages.first as Map<String, dynamic>)['content'] as String,
          'user': (messages.last as Map<String, dynamic>)['content'] as String,
        });

        req.response.headers.contentType = ContentType.json;
        if (requestIndex == 1) {
          req.response.write(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'content': '''```json
{
  "items": [
    {
      "term": "**combination lock**",
      "meaning": "转盘密码锁",
      "note": "靠转动拨盘对数字开锁。",
      "detail": null
    }
  ]
}
```''',
                  },
                },
              ],
            }),
          );
        } else {
          req.response.write(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'content': '**dials**：锁上的 *拨盘*，标有 0–6 数字。',
                  },
                },
              ],
            }),
          );
        }
        await req.response.close();
      });

      final cfgPath = await writeConfig(server.port);
      final practiceAi = OpenAiPracticeAiService(
        configPath: cfgPath,
        secretStore: MemorySecretStore(),
      );
      final readingAi = OpenAiReadingAiService(delegate: practiceAi);
      addTearDown(readingAi.dispose);

      final first = await readingAi.explainWordInContext(
        word: 'Combination lock',
        sentence: 'The combination lock has three dials.',
      );
      expect(capturedPrompts.first['system'], contains('严格返回合法 JSON'));
      expect(capturedPrompts.first['system'], contains('禁止使用 **、*、#'));
      expect(capturedPrompts.first['system'], contains('"items"'));
      expect(
        capturedPrompts.first['user'],
        '选中文本：Combination lock\n所在句子：The combination lock has three dials.',
      );
      expect(first, isNot(contains('```')));
      expect(first, isNot(contains('*')));
      final decodedFirst = jsonDecode(first) as Map<String, dynamic>;
      final items = decodedFirst['items'] as List<dynamic>;
      expect((items.single as Map<String, dynamic>)['term'], 'combination lock');

      final second = await readingAi.explainWordInContext(
        word: 'dials',
        sentence: 'Turn the dials to 0–6.',
      );
      expect(second, 'dials：锁上的 拨盘，标有 0–6 数字。');
      expect(second, isNot(contains('*')));
    });

    test('传入 onPartial 时以 SSE 流式返回并在中途取消时抛出 AiCancelledException', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      final capturedStreams = <bool?>[];
      var requestIndex = 0;
      server.listen((req) async {
        requestIndex++;
        final body = await utf8.decoder.bind(req).join();
        final decoded = jsonDecode(body) as Map<String, dynamic>;
        capturedStreams.add(decoded['stream'] as bool?);

        req.response.headers.contentType = ContentType(
          'text',
          'event-stream',
          charset: 'utf-8',
        );
        if (requestIndex == 1) {
          final chunks = [
            '{"items":[{"term":"fewer than",',
            '"meaning":"少于 / 不足",',
            '"note":"修饰可数名词复数 guesses，表示不到九次。",',
            '"detail":"与 less than 区分，可数复数通常用 fewer than。"}]}',
          ];
          for (final chunk in chunks) {
            req.response.write(
              'data: ${jsonEncode({'choices': [{'delta': {'content': chunk}}]})}\n\n',
            );
            await req.response.flush();
          }
          req.response.write('data: [DONE]\n\n');
          await req.response.close();
          return;
        }

        // 第二次请求：慢流，供中途取消验证
        req.response.write(
          'data: ${jsonEncode({'choices': [{'delta': {'content': '{"items":[{"term":"hint","meaning":"提示"'}}]})}\n\n',
        );
        await req.response.flush();
        await Future<void>.delayed(const Duration(milliseconds: 120));
        try {
          req.response.write('data: [DONE]\n\n');
          await req.response.close();
        } catch (_) {}
      });

      final cfgPath = await writeConfig(server.port);
      final practiceAi = OpenAiPracticeAiService(
        configPath: cfgPath,
        secretStore: MemorySecretStore(),
      );
      final readingAi = OpenAiReadingAiService(delegate: practiceAi);
      addTearDown(readingAi.dispose);

      final partials = <String>[];
      final full = await readingAi.explainWordInContext(
        word: 'fewer than nine guesses',
        sentence: 'Hint: you can do it in fewer than nine guesses.',
        onPartial: partials.add,
      );

      expect(capturedStreams.first, isTrue);
      expect(partials.length, greaterThanOrEqualTo(3));
      final parsedFull = ContextMeaningResult.parse(full);
      expect(parsedFull.hasItems, isTrue);
      expect(parsedFull.items.single.term, 'fewer than');
      expect(parsedFull.items.single.meaning, '少于 / 不足');
      expect(parsedFull.items.single.hasDetail, isTrue);

      final cancelToken = AiCancelToken();
      await expectLater(
        readingAi.explainWordInContext(
          word: 'hint',
          sentence: 'Hint: you can do it.',
          cancelToken: cancelToken,
          onPartial: (_) => cancelToken.cancel(),
        ),
        throwsA(isA<AiCancelledException>()),
      );
    });
  });

  group('ContextMeaningResult.parsePartial', () {
    test('未吐出有效释义前返回空条目且不暴露半截 JSON', () {
      expect(ContextMeaningResult.parsePartial('{"items":').hasItems, isFalse);
      expect(
        ContextMeaningResult.parsePartial('{"items":[{"term":"di').hasItems,
        isFalse,
      );
      expect(
        ContextMeaningResult.parsePartial('{"items":[{"term":"dials"').hasItems,
        isFalse,
      );
      expect(
        ContextMeaningResult.parsePartial('{"items":[{"term":"di').fallbackText,
        isNull,
      );
    });

    test('流式增量吐出 meaning、note 与多条目时实时解析并兼容转义与代码块', () {
      final step1 = ContextMeaningResult.parsePartial(
        '{"items":[{"term":"combination lock","meaning":"转盘密',
      );
      expect(step1.items, hasLength(1));
      expect(step1.items[0].term, 'combination lock');
      expect(step1.items[0].meaning, '转盘密');
      expect(step1.items[0].note, isEmpty);

      final step2 = ContextMeaningResult.parsePartial(
        '```json\n{"items":[{"term":"combination lock","meaning":"转盘密码锁","note":"固定词组，含\\"转盘\\"与换行\\n且末尾有未完转义\\u00',
      );
      expect(step2.items, hasLength(1));
      expect(step2.items[0].meaning, '转盘密码锁');
      expect(step2.items[0].note, '固定词组，含"转盘"与换行\n且末尾有未完转义');

      final step3 = ContextMeaningResult.parsePartial(
        '{"items":[{"term":"combination lock","meaning":"转盘密码锁","note":"靠拨盘开锁。","detail":"可旋转对位。"},{"term":"dials","meaning":"拨盘","note":"带 0–6 数字的转',
      );
      expect(step3.items, hasLength(2));
      expect(step3.items[0].hasDetail, isTrue);
      expect(step3.items[0].detail, '可旋转对位。');
      expect(step3.items[1].term, 'dials');
      expect(step3.items[1].meaning, '拨盘');
      expect(step3.items[1].note, '带 0–6 数字的转');
    });
  });
}
