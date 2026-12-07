import 'dart:convert';
import 'dart:io';

import 'package:bilisub_studio/practice/domain/models.dart';
import 'package:bilisub_studio/practice/services/practice_ai_service.dart';
import 'package:bilisub_studio/practice/services/pdf_launcher_service.dart';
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

  test('WindowsPdfLauncherService reports missing PDF cleanly', () async {
    final launcher = WindowsPdfLauncherService();
    final res = await launcher.openPdf(
      sourceRootDir: tempDir.path,
      relativePath: r'英语一\不存在的试卷.pdf',
    );
    expect(res.opened, isFalse);
    expect(res.errorMessage, isNotNull);
  });
}
