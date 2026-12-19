import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/practice/domain/models.dart';
import 'package:bilisub_studio/practice/services/practice_ai_service.dart';
import 'package:bilisub_studio/practice/services/pdf_launcher_service.dart';
import 'package:bilisub_studio/reading/domain/article_organization.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/services/reading_ai_service.dart';
import 'package:bilisub_studio/services/app_http_client.dart';
import 'package:bilisub_studio/services/secret_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../support/memory_secret_store.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('practice_ai_test_');
  });

  tearDown(() async {
    await tempDir.delete(recursive: true);
  });

  Future<String> writeConfig(Map<String, dynamic> data) async {
    final file = File(p.join(tempDir.path, 'config.json'));
    await file.writeAsString(jsonEncode(data));
    return file.path;
  }

  test(
    'explains objective question and grades subjective JSON with 0.5 clamping',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      var requestCount = 0;
      server.listen((req) async {
        requestCount++;
        final body = await utf8.decoder.bind(req).join();
        final decoded = jsonDecode(body) as Map<String, dynamic>;
        final messages = decoded['messages'] as List<dynamic>;
        final userPrompt =
            (messages.last as Map<String, dynamic>)['content'] as String;

        req.response.headers.contentType = ContentType.json;
        if (requestCount == 1) {
          expect(userPrompt, contains('21'));
          req.response.write(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': '### 考点定位\n选 B，依据原文第一段。'},
                },
              ],
            }),
          );
        } else {
          expect(userPrompt, contains('2024'));
          req.response.write(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'content': '''```json
{
  "suggested_score": 16.3,
  "summary": "切题且结构清晰。",
  "strengths": ["句式多样", "过渡自然"],
  "issues": ["第二段有轻微用词重复"],
  "polished_version": "Sample polished essay."
}
```''',
                  },
                },
              ],
            }),
          );
        }
        await req.response.close();
      });

      final cfgPath = await writeConfig({
        'ai_models': {
          'active_provider': 'p1',
          'providers': [
            {
              'id': 'p1',
              'name': 'MockAI',
              'base_url': 'http://127.0.0.1:${server.port}/v1',
              'model': 'mock-chat',
              'api_key': 'secret-token-xyz',
            },
          ],
        },
      });

      final service = OpenAiPracticeAiService(
        configPath: cfgPath,
        secretStore: MemorySecretStore(),
      );
      addTearDown(service.dispose);

      expect(await service.activeModelName(), 'mock-chat');

      final exp = await service.explainObjective(
        const ObjectiveExplainRequest(
          questionKey: 'english1_2024:21',
          examTitle: '2024 英语一',
          sectionTitle: 'Reading Text 1',
          contextParagraphs: ['Nearly 2,000 years ago...'],
          questionNumber: 21,
          stem: 'The Romans buried the nails probably for ____.',
          options: [
            OptionItem(label: 'A', text: 'A'),
            OptionItem(label: 'B', text: 'B'),
          ],
          correctOption: 'B',
          userOption: 'A',
        ),
      );
      expect(exp.modelName, 'mock-chat');
      expect(exp.contentMarkdown, contains('考点定位'));

      final grade = await service.gradeSubjective(
        const SubjectiveGradeRequest(
          questionKey: 'english1_2024:52',
          examTitle: '2024 英语一',
          sectionTitle: 'Writing Part B',
          directions: 'Write an essay of 160-200 words.',
          promptText: 'Based on the picture...',
          visualContext: null,
          wordTargetMin: 160,
          wordTargetMax: 200,
          maxScore: 20.0,
          userAnswer: 'Nowadays more and more people...',
        ),
      );
      expect(grade.suggestedScore, 16.5);
      expect(grade.contentMarkdown, contains('切题且结构清晰'));
      expect(grade.contentMarkdown, contains('Sample polished essay.'));
    },
  );

  test('falls back gracefully on non-JSON subjective reply and supports legacy deepseek key', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));

    server.listen((req) async {
      req.response.headers.contentType = ContentType.json;
      req.response.write(
        jsonEncode({
          'choices': [
            {
              'message': {'content': '这是一段纯文本批改建议，没有返回 JSON。'},
            },
          ],
        }),
      );
      await req.response.close();
    });

    final cfgPath = await writeConfig({
      'deepseek': {
        'base_url': 'http://127.0.0.1:${server.port}/v1',
        'model': 'deepseek-chat',
        'api_key': 'legacy-secret-key',
      },
    });

    final service = OpenAiPracticeAiService(
      configPath: cfgPath,
      secretStore: MemorySecretStore(),
    );
    addTearDown(service.dispose);

    final grade = await service.gradeSubjective(
      const SubjectiveGradeRequest(
        questionKey: 'english2_2024:46',
        examTitle: '2024 英语二',
        sectionTitle: 'Translation',
        directions: 'Translate into Chinese.',
        promptText: 'With the smell of coffee...',
        maxScore: 15.0,
        userAnswer: '空气中弥漫着咖啡和新鲜面包的香气……',
      ),
    );
    expect(grade.modelName, 'deepseek-chat');
    expect(grade.suggestedScore, isNull);
    expect(grade.contentMarkdown, contains('纯文本批改建议'));
  });

  test('missing api key on remote provider throws isConfigMissing=true and HTTP 500 never leaks apiKey', () async {
    final emptyCfg = await writeConfig({
      'ai_models': {
        'active_provider': 'p1',
        'providers': [
          {
            'id': 'p1',
            'name': 'NoKey',
            'base_url': 'https://api.deepseek.com/v1',
            'model': 'deepseek-chat',
            'api_key': '',
          },
        ],
      },
    });
    final noKeyService = OpenAiPracticeAiService(
      configPath: emptyCfg,
      secretStore: MemorySecretStore(),
    );
    addTearDown(noKeyService.dispose);

    await expectLater(
      noKeyService.explainObjective(
        const ObjectiveExplainRequest(
          questionKey: 'english1_2024:1',
          examTitle: '2024 英语一',
          sectionTitle: 'Cloze',
          contextParagraphs: ['Text'],
          questionNumber: 1,
          stem: '',
          options: [],
          correctOption: 'A',
          userOption: 'B',
        ),
      ),
      throwsA(
        isA<PracticeAiException>().having(
          (e) => e.isConfigMissing,
          'isConfigMissing',
          isTrue,
        ),
      ),
    );

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((req) async {
      req.response.statusCode = 500;
      req.response.write('Internal error for token sk-super-secret-leak');
      await req.response.close();
    });

    final errCfg = await writeConfig({
      'ai_models': {
        'active_provider': 'p1',
        'providers': [
          {
            'id': 'p1',
            'name': 'Broken',
            'base_url': 'http://127.0.0.1:${server.port}/v1',
            'model': 'deepseek-chat',
            'api_key': 'sk-super-secret-leak',
          },
        ],
      },
    });
    final errService = OpenAiPracticeAiService(
      configPath: errCfg,
      secretStore: MemorySecretStore(),
    );
    addTearDown(errService.dispose);

    try {
      await errService.explainObjective(
        const ObjectiveExplainRequest(
          questionKey: 'english1_2024:1',
          examTitle: '2024 英语一',
          sectionTitle: 'Cloze',
          contextParagraphs: ['Text'],
          questionNumber: 1,
          stem: '',
          options: [],
          correctOption: 'A',
          userOption: 'B',
        ),
      );
      fail('Expected PracticeAiException');
    } on PracticeAiException catch (e) {
      expect(e.message, isNot(contains('sk-super-secret-leak')));
      expect(e.message, contains('500'));
    }
  });

  test(
    'reads API key from secure storage when config has no plaintext key',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      String? authorization;
      server.listen((req) async {
        authorization = req.headers.value(HttpHeaders.authorizationHeader);
        req.response.headers.contentType = ContentType.json;
        req.response.write(
          jsonEncode({
            'choices': [
              {
                'message': {'content': 'ok'},
              },
            ],
          }),
        );
        await req.response.close();
      });

      final cfgPath = await writeConfig({
        'ai_models': {
          'active_provider': 'p1',
          'providers': [
            {
              'id': 'p1',
              'name': 'Secure',
              'base_url': 'http://127.0.0.1:${server.port}/v1',
              'model': 'secure-chat',
              'has_key': true,
            },
          ],
        },
      });
      final secrets = MemorySecretStore();
      await secrets.write(aiProviderSecretKey('p1'), 'secure-token');
      final service = OpenAiPracticeAiService(
        configPath: cfgPath,
        secretStore: secrets,
      );
      addTearDown(service.dispose);

      await service.explainObjective(
        const ObjectiveExplainRequest(
          questionKey: 'q1',
          examTitle: 'Exam',
          sectionTitle: 'Reading',
          contextParagraphs: ['Text'],
          questionNumber: 1,
          stem: 'Stem',
          options: [],
          correctOption: 'A',
          userOption: 'A',
        ),
      );
      expect(authorization, 'Bearer secure-token');
    },
  );

  test(
    'allows keyless local AI server and omits Authorization header',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      String? authorization;
      server.listen((req) async {
        authorization = req.headers.value(HttpHeaders.authorizationHeader);
        req.response.headers.contentType = ContentType.json;
        req.response.write(
          jsonEncode({
            'choices': [
              {
                'message': {'content': 'local-ok'},
              },
            ],
          }),
        );
        await req.response.close();
      });

      final cfgPath = await writeConfig({
        'ai_models': {
          'active_provider': 'local',
          'providers': [
            {
              'id': 'local',
              'name': 'Ollama',
              'base_url': 'http://127.0.0.1:${server.port}/v1',
              'model': 'qwen2.5:7b',
              'has_key': false,
            },
          ],
        },
      });
      final service = OpenAiPracticeAiService(
        configPath: cfgPath,
        secretStore: MemorySecretStore(),
      );
      addTearDown(service.dispose);

      final response = await service.explainObjective(
        const ObjectiveExplainRequest(
          questionKey: 'q1',
          examTitle: 'Exam',
          sectionTitle: 'Reading',
          contextParagraphs: ['Text'],
          questionNumber: 1,
          stem: 'Stem',
          options: [],
          correctOption: 'A',
          userOption: 'A',
        ),
      );
      expect(response.contentMarkdown, 'local-ok');
      expect(authorization, isNull);
    },
  );

  test('整理只发送一次原稿，不设置输出上限，也不因 finish_reason length 拒绝结果', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final requests = <Map<String, dynamic>>[];
    server.listen((req) async {
      requests.add(
        jsonDecode(await utf8.decoder.bind(req).join()) as Map<String, dynamic>,
      );
      req.response.headers.contentType = ContentType.json;
      req.response.write(
        jsonEncode({
          'choices': [
            {
              'finish_reason': requests.length == 1 ? 'stop' : 'length',
              'message': {'content': 'UNCHANGED'},
            },
          ],
        }),
      );
      await req.response.close();
    });
    final config = await writeConfig({
      'ai_models': {
        'active_provider': 'p1',
        'providers': [
          {
            'id': 'p1',
            'name': 'Test',
            'model': 'mock',
            'api_key': 'k',
            'base_url': 'http://127.0.0.1:${server.port}/v1',
          },
        ],
      },
    });
    final ai = OpenAiReadingAiService(
      delegate: OpenAiPracticeAiService(
        configPath: config,
        secretStore: MemorySecretStore(),
      ),
    );
    addTearDown(ai.dispose);
    const text = 'The city opened the park.';
    expect(await ai.organizeArticle(text), 'UNCHANGED');
    expect(requests.single.containsKey('max_tokens'), isFalse);
    expect((requests.single['messages'] as List).last['content'], text);
    expect(await ai.organizeArticle('word ' * 3000), 'UNCHANGED');
    expect(requests.last.containsKey('max_tokens'), isFalse);
    expect(requests, hasLength(2));
  });

  test('WindowsPdfLauncherService reports missing PDF cleanly', () async {
    final launcher = WindowsPdfLauncherService();
    final res = await launcher.openPdf(
      sourceRootDir: tempDir.path,
      relativePath: r'英语一\不存在的试卷.pdf',
    );
    expect(res.opened, isFalse);
    expect(res.errorMessage, isNotNull);
  });

  test(
    'streams SSE delta chunks, includes section focus prompt, and supports JSON fallback',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      var callIndex = 0;
      String? capturedPrompt;
      bool? capturedStreamFlag;
      server.listen((req) async {
        callIndex++;
        final body = await utf8.decoder.bind(req).join();
        final decoded = jsonDecode(body) as Map<String, dynamic>;
        capturedStreamFlag = decoded['stream'] as bool?;
        final messages = decoded['messages'] as List<dynamic>;
        capturedPrompt =
            (messages.last as Map<String, dynamic>)['content'] as String;

        if (callIndex == 1) {
          req.response.headers.contentType = ContentType(
            'text',
            'event-stream',
            charset: 'utf-8',
          );
          req.response.write(': keep-alive\n\n');
          req.response.write(
            'data: ${jsonEncode({'choices': [{'delta': {'content': '1. 原文定位：'}}]})}\n\n',
          );
          req.response.write(
            'data: ${jsonEncode({'choices': [{'delta': {'content': 'The author argues...'}}]})}\n\n',
          );
          req.response.write('data: [DONE]\n\n');
          await req.response.close();
        } else {
          // 模拟不支持 SSE 的兼容代理：虽请求 stream=true，仍直接返回 JSON
          req.response.headers.contentType = ContentType.json;
          req.response.write(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': '兼容 JSON 回退译文'},
                },
              ],
            }),
          );
          await req.response.close();
        }
      });

      final cfgPath = await writeConfig({
        'ai_models': {
          'active_provider': 'p1',
          'providers': [
            {
              'id': 'p1',
              'name': 'StreamAI',
              'base_url': 'http://127.0.0.1:${server.port}/v1',
              'model': 'mock-stream',
              'api_key': 'k',
            },
          ],
        },
      });

      final service = OpenAiPracticeAiService(
        configPath: cfgPath,
        secretStore: MemorySecretStore(),
      );
      addTearDown(service.dispose);

      final partials = <String>[];
      final res = await service.explainObjective(
        const ObjectiveExplainRequest(
          questionKey: 'english1_2024:1',
          examTitle: '2024 英语一',
          sectionTitle: 'Section I Use of English',
          sectionKind: SectionKind.cloze,
          contextParagraphs: ['The author argues for simplicity.'],
          questionNumber: 1,
          stem: '',
          options: [OptionItem(label: 'A', text: 'for')],
          correctOption: 'A',
          userOption: 'B',
        ),
        onPartial: partials.add,
      );

      expect(capturedStreamFlag, isTrue);
      expect(capturedPrompt, contains('原文定位'));
      expect(capturedPrompt, contains('固定搭配与近义词辨析'));
      expect(partials, ['1. 原文定位：', '1. 原文定位：The author argues...']);
      expect(res.contentMarkdown, '1. 原文定位：The author argues...');

      final readingService = OpenAiReadingAiService(delegate: service);
      final readingPartials = <String>[];
      final translated = await readingService.translate(
        'It changed everything.',
        articleTitle: 'Quiet Revolutions',
        previousContext: 'The printing press arrived in 1440.',
        onPartial: readingPartials.add,
      );
      expect(capturedPrompt, contains('文章标题：Quiet Revolutions'));
      expect(capturedPrompt, contains('上文：The printing press arrived in 1440.'));
      expect(capturedPrompt, contains('It changed everything.'));
      expect(readingPartials, ['兼容 JSON 回退译文']);
      expect(translated, '兼容 JSON 回退译文');
    },
  );

  test(
    'parses string-encoded suggested_score and omits visual notice on text-only prompts',
    () async {
      String? capturedPrompt;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((req) async {
        final rawBody = await utf8.decoder.bind(req).join();
        final decoded = jsonDecode(rawBody) as Map<String, dynamic>;
        final msgs = decoded['messages'] as List<dynamic>;
        capturedPrompt = (msgs.last as Map<String, dynamic>)['content'] as String;
        req.response.headers.contentType = ContentType.json;
        req.response.write(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content': jsonEncode({
                    'suggested_score': '14.5 分',
                    'summary': '整体准确流畅。',
                    'strengths': ['长难句拆分清晰'],
                    'issues': ['原句：A → 问题：B → 改写：C'],
                    'polished_version': 'Polished translation.',
                  }),
                },
              },
            ],
          }),
        );
        await req.response.close();
      });

      final cfgPath = await writeConfig({
        'ai_models': {
          'active_provider': 'p1',
          'providers': [
            {
              'id': 'p1',
              'name': 'LocalMock',
              'base_url': 'http://127.0.0.1:${server.port}/v1',
              'model': 'test-model',
              'api_key': '',
            },
          ],
        },
      });
      final service = OpenAiPracticeAiService(
        configPath: cfgPath,
        secretStore: MemorySecretStore(),
      );
      addTearDown(service.dispose);

      final res = await service.gradeSubjective(
        const SubjectiveGradeRequest(
          questionKey: 'english1_2024:46',
          examTitle: '2024 英语一',
          sectionTitle: 'Translation',
          directions: 'Translate into Chinese.',
          promptText: 'Sample translation sentence.',
          hasImagePrompt: false,
          maxScore: 20.0,
          userAnswer: '示例译文。',
        ),
      );
      expect(res.suggestedScore, 14.5);
      expect(capturedPrompt, isNot(contains('未附原图视觉信息')));
    },
  );

  test(
    'rejects truncated SSE stream on finish_reason length and supports AiCancelToken',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      var requestCount = 0;
      server.listen((req) async {
        requestCount++;
        await utf8.decoder.bind(req).join();
        req.response.headers.contentType = ContentType('text', 'event-stream');
        if (requestCount == 1) {
          req.response.write(
            'data: ${jsonEncode({'choices': [{'delta': {'content': 'Half sentence'}}]})}\n\n',
          );
          req.response.write(
            'data: ${jsonEncode({'choices': [{'delta': {}, 'finish_reason': 'length'}]})}\n\n',
          );
          req.response.write('data: [DONE]\n\n');
          await req.response.close();
          return;
        }
        // Second request: slow multi-chunk stream so client can cancel mid-stream.
        req.response.write(
          'data: ${jsonEncode({'choices': [{'delta': {'content': 'First chunk '}}]})}\n\n',
        );
        await req.response.flush();
        await Future<void>.delayed(const Duration(milliseconds: 120));
        try {
          req.response.write(
            'data: ${jsonEncode({'choices': [{'delta': {'content': 'second chunk'}}]})}\n\n',
          );
          req.response.write('data: [DONE]\n\n');
          await req.response.close();
        } catch (_) {}
      });

      final cfgPath = await writeConfig({
        'ai_models': {
          'active_provider': 'p1',
          'providers': [
            {
              'id': 'p1',
              'name': 'LocalMock',
              'base_url': 'http://127.0.0.1:${server.port}/v1',
              'model': 'stream-model',
              'api_key': '',
            },
          ],
        },
      });
      final service = OpenAiPracticeAiService(
        configPath: cfgPath,
        secretStore: MemorySecretStore(),
      );
      addTearDown(service.dispose);

      await expectLater(
        service.completeText(
          systemPrompt: 'sys',
          userPrompt: 'usr',
          maxTokens: 200,
          onPartial: (_) {},
        ),
        throwsA(
          isA<PracticeAiException>().having(
            (e) => e.message,
            'message',
            contains('达到上限'),
          ),
        ),
      );

      final preCancelled = AiCancelToken()..cancel();
      await expectLater(
        service.completeText(
          systemPrompt: 'sys',
          userPrompt: 'usr',
          cancelToken: preCancelled,
        ),
        throwsA(isA<AiCancelledException>()),
      );
      expect(requestCount, 1);

      final midToken = AiCancelToken();
      final received = <String>[];
      await expectLater(
        service.completeText(
          systemPrompt: 'sys',
          userPrompt: 'usr',
          cancelToken: midToken,
          onPartial: (partial) {
            received.add(partial);
            midToken.cancel();
          },
        ),
        throwsA(isA<AiCancelledException>()),
      );
      expect(received, ['First chunk ']);
    },
  );

  test(
    'OpenAiReadingAiService checks availability and sends mode-aware streaming organize requests',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      final capturedPayloads = <Map<String, dynamic>>[];
      server.listen((req) async {
        final rawBody = await utf8.decoder.bind(req).join();
        capturedPayloads.add(jsonDecode(rawBody) as Map<String, dynamic>);
        req.response.headers.contentType = ContentType('text', 'event-stream');
        req.response.write(
          'data: ${jsonEncode({'choices': [{'delta': {'content': 'Clean paragraph.'}}]})}\n\n',
        );
        req.response.write('data: [DONE]\n\n');
        await req.response.close();
      });

      // 1. Missing providers
      final emptyCfg = await writeConfig({});
      final emptyReading = OpenAiReadingAiService(
        delegate: OpenAiPracticeAiService(
          configPath: emptyCfg,
          secretStore: MemorySecretStore(),
        ),
      );
      addTearDown(emptyReading.dispose);
      final emptyAvail = await emptyReading.checkAvailability();
      expect(emptyAvail.available, isFalse);
      expect(emptyAvail.issue, contains('尚未配置'));

      // 2. HTTPS provider missing API key
      final noKeyCfg = await writeConfig({
        'ai_models': {
          'active_provider': 'p1',
          'providers': [
            {
              'id': 'p1',
              'base_url': 'https://api.example.com/v1',
              'model': 'remote-model',
              'api_key': '',
            },
          ],
        },
      });
      final noKeyReading = OpenAiReadingAiService(
        delegate: OpenAiPracticeAiService(
          configPath: noKeyCfg,
          secretStore: MemorySecretStore(),
        ),
      );
      addTearDown(noKeyReading.dispose);
      final noKeyAvail = await noKeyReading.checkAvailability();
      expect(noKeyAvail.available, isFalse);
      expect(noKeyAvail.issue, contains('API Key'));

      // 3. Ready local provider + streaming mode prompts
      final okCfg = await writeConfig({
        'ai_models': {
          'active_provider': 'p1',
          'providers': [
            {
              'id': 'p1',
              'base_url': 'http://127.0.0.1:${server.port}/v1',
              'model': 'mock-chat',
              'api_key': '',
            },
          ],
        },
      });
      final okReading = OpenAiReadingAiService(
        delegate: OpenAiPracticeAiService(
          configPath: okCfg,
          secretStore: MemorySecretStore(),
        ),
      );
      addTearDown(okReading.dispose);
      final okAvail = await okReading.checkAvailability();
      expect(okAvail.available, isTrue);
      expect(okAvail.modelName, 'mock-chat');
      expect(okAvail.issue, isNull);

      final partials = <String>[];
      final out = await okReading.organizeArticle(
        'infor-\nmation',
        mode: ArticleOrganizationMode.layoutOnly,
        sourceType: ReadingSourceType.pdf,
        manual: true,
        onPartial: partials.add,
      );
      expect(out, 'Clean paragraph.');
      expect(partials, ['Clean paragraph.']);
      expect(capturedPayloads.last['stream'], isTrue);
      expect(capturedPayloads.last.containsKey('max_tokens'), isFalse);
      final sysPrompt =
          ((capturedPayloads.last['messages'] as List).first
              as Map<String, dynamic>)['content'] as String;
      expect(sysPrompt, contains('PDF 文档'));
      expect(sysPrompt, contains('连字符'));
      expect(sysPrompt, contains('仅当原文'));
    },
  );

  test('redacts apiKey in SSE stream error payloads', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));

    server.listen((req) async {
      await utf8.decoder.bind(req).join();
      req.response.headers.contentType = ContentType('text', 'event-stream');
      req.response.write(
        'data: ${jsonEncode({'error': {'message': 'Invalid key secret-sse-key-999'}})}\n\n',
      );
      await req.response.close();
    });

    final cfgPath = await writeConfig({
      'ai_models': {
        'active_provider': 'p1',
        'providers': [
          {
            'id': 'p1',
            'base_url': 'http://127.0.0.1:${server.port}/v1',
            'model': 'mock-chat',
            'api_key': 'secret-sse-key-999',
          },
        ],
      },
    });
    final service = OpenAiPracticeAiService(
      configPath: cfgPath,
      secretStore: MemorySecretStore(),
    );
    addTearDown(service.dispose);

    await expectLater(
      service.completeText(
        systemPrompt: 'sys',
        userPrompt: 'usr',
        onPartial: (_) {},
      ),
      throwsA(
        isA<PracticeAiException>()
            .having((e) => e.message, 'message', isNot(contains('secret-sse-key-999')))
            .having((e) => e.message, 'message', contains('***')),
      ),
    );
  });

  test('aborting HttpClientRequest on postUrl cancel race leaks no unhandled async error', () async {
    final cfgPath = await writeConfig({
      'ai_models': {
        'active_provider': 'p1',
        'providers': [
          {
            'id': 'p1',
            'base_url': 'http://127.0.0.1:9999/v1',
            'model': 'mock-chat',
            'api_key': '',
          },
        ],
      },
    });
    final postUrlCompleter = Completer<HttpClientRequest>();
    final fakeClient = _DelayedPostUrlHttpClient(postUrlCompleter.future);
    final service = OpenAiPracticeAiService(
      configPath: cfgPath,
      secretStore: MemorySecretStore(),
      client: fakeClient,
    );
    addTearDown(service.dispose);

    final unhandled = <Object>[];
    final token = AiCancelToken();
    await runZonedGuarded(
      () async {
        final future = service.completeText(
          systemPrompt: 'sys',
          userPrompt: 'usr',
          cancelToken: token,
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));
        token.cancel();
        postUrlCompleter.complete(_AbortableFakeRequest());
        await expectLater(future, throwsA(isA<AiCancelledException>()));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      },
      (error, stack) {
        unhandled.add(error);
      },
    );
    expect(unhandled, isEmpty);
  });

  test(
    'reuses pooled HttpClient across requests when proxy config is unchanged and recreates on change',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      var requestCount = 0;
      server.listen((req) async {
        requestCount++;
        await utf8.decoder.bind(req).join();
        req.response.headers.contentType = ContentType('text', 'event-stream');
        if (requestCount == 2) {
          req.response.write(
            'data: ${jsonEncode({'choices': [{'delta': {'content': 'partial'}}]})}\n\n',
          );
          await req.response.flush();
          await Future<void>.delayed(const Duration(milliseconds: 120));
          try {
            req.response.write('data: [DONE]\n\n');
            await req.response.close();
          } catch (_) {}
          return;
        }
        req.response.write(
          'data: ${jsonEncode({'choices': [{'delta': {'content': 'reply-$requestCount'}}]})}\n\n',
        );
        req.response.write('data: [DONE]\n\n');
        await req.response.close();
      });

      final cfgPath = await writeConfig({
        'ai_models': {
          'active_provider': 'p1',
          'providers': [
            {
              'id': 'p1',
              'name': 'LocalMock',
              'base_url': 'http://127.0.0.1:${server.port}/v1',
              'model': 'mock-chat',
              'api_key': '',
            },
          ],
        },
      });

      var currentSettings = const DownloadSettings(proxyMode: ProxyMode.none);
      final factory = _CountingHttpClientFactory(
        downloadSettingsLoader: () async => currentSettings,
        rawProxyUrlLoader: () async => '',
      );
      final service = OpenAiPracticeAiService(
        configPath: cfgPath,
        secretStore: MemorySecretStore(),
        httpClientFactory: factory,
      );
      addTearDown(service.dispose);

      // 1. 首次请求创建连接池客户端
      final r1 = await service.completeText(
        systemPrompt: 'sys',
        userPrompt: 'usr1',
        onPartial: (_) {},
      );
      expect(r1, 'reply-1');
      expect(factory.createdCount, 1);

      // 2. 中途取消请求不会销毁或破坏共享连接池
      final cancelToken = AiCancelToken();
      await expectLater(
        service.completeText(
          systemPrompt: 'sys',
          userPrompt: 'usr2',
          cancelToken: cancelToken,
          onPartial: (_) => cancelToken.cancel(),
        ),
        throwsA(isA<AiCancelledException>()),
      );
      expect(factory.createdCount, 1);

      // 3. 代理未变化时继续复用同一个 HttpClient
      final r3 = await service.completeText(
        systemPrompt: 'sys',
        userPrompt: 'usr3',
        onPartial: (_) {},
      );
      expect(r3, 'reply-3');
      expect(factory.createdCount, 1);

      // 4. 代理配置变化时自动重建 HttpClient
      currentSettings = const DownloadSettings(proxyMode: ProxyMode.system);
      final r4 = await service.completeText(
        systemPrompt: 'sys',
        userPrompt: 'usr4',
        onPartial: (_) {},
      );
      expect(r4, 'reply-4');
      expect(factory.createdCount, 2);
    },
  );
}

class _CountingHttpClientFactory extends AppHttpClientFactory {
  _CountingHttpClientFactory({
    required super.downloadSettingsLoader,
    required super.rawProxyUrlLoader,
  });

  int createdCount = 0;

  @override
  HttpClient createFromSnapshot(
    HttpProxyConfigSnapshot snapshot, {
    Duration connectionTimeout = const Duration(seconds: 15),
  }) {
    createdCount++;
    return super.createFromSnapshot(
      snapshot,
      connectionTimeout: connectionTimeout,
    );
  }
}

class _DelayedPostUrlHttpClient implements HttpClient {
  _DelayedPostUrlHttpClient(this._requestFuture);

  final Future<HttpClientRequest> _requestFuture;

  @override
  Future<HttpClientRequest> postUrl(Uri url) => _requestFuture;

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _AbortableFakeRequest implements HttpClientRequest {
  final _done = Completer<HttpClientResponse>();

  @override
  Future<HttpClientResponse> get done => _done.future;

  @override
  void abort([Object? exception, StackTrace? stackTrace]) {
    if (!_done.isCompleted) {
      _done.completeError(exception ?? Exception('aborted'), stackTrace);
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
