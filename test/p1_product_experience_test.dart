import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bilisub_studio/practice/domain/models.dart';
import 'package:bilisub_studio/practice/services/practice_ai_service.dart';
import 'package:bilisub_studio/reading/application/reading_tts_controller.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/domain/vocab_review.dart';
import 'package:bilisub_studio/reading/presentation/vocab_flashcard_dialog.dart';
import 'package:bilisub_studio/reading/services/reading_markdown_exporter.dart';
import 'package:bilisub_studio/reading/services/reading_tts_service.dart';
import 'package:bilisub_studio/reading/services/vocab_review_store.dart';
import 'package:bilisub_studio/services/ai_usage_store.dart';
import 'package:bilisub_studio/services/preferences_service.dart';
import 'package:bilisub_studio/services/pronunciation_service.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import 'support/memory_secret_store.dart';

class _SilentPronunciation implements PronunciationService {
  final List<String> spoken = [];

  @override
  Future<void> speak(String text) async => spoken.add(text);

  @override
  Future<void> stop() async {}

  @override
  void dispose() {}
}

class _ControllableTtsService implements ReadingTtsService {
  final List<({String text, double rate, PronunciationAccent accent})> calls =
      [];
  final List<Completer<ReadingTtsPlaybackResult>> _pending = [];
  int stopCalls = 0;

  @override
  Future<ReadingTtsPlaybackResult> speak(String text, {required double rate}) {
    calls.add((
      text: text,
      rate: rate,
      accent: PronunciationAccentPreference.current,
    ));
    final completer = Completer<ReadingTtsPlaybackResult>();
    _pending.add(completer);
    return completer.future;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    for (final c in _pending) {
      if (!c.isCompleted) c.complete(ReadingTtsPlaybackResult.stopped);
    }
    _pending.clear();
  }

  @override
  void dispose() {}
}

ArticleListItem _article(String id, String title) {
  final now = DateTime.utc(2026, 12, 26, 9);
  return ArticleListItem(
    article: ReadingArticle(
      id: id,
      title: title,
      content: 'Content',
      sourceType: ReadingSourceType.paste,
      createdAt: now,
      updatedAt: now,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    PronunciationAccentPreference.set(PronunciationAccent.us);
    tempDir = await Directory.systemTemp.createTemp('p1_product_exp_');
  });

  tearDown(() async {
    PronunciationAccentPreference.set(PronunciationAccent.us);
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Vocabulary Anki TSV & Excel CSV export', () {
    test('exports Anki TSV with headers, flattened context, and sanitized tabs',
        () {
      final art = _article('art-1', 'Economics\tDaily');
      final now = DateTime.utc(2026, 12, 26, 10);
      final words = [
        SavedWordEntry(
          article: art,
          occurrenceCount: 3,
          word: SavedWordContext(
            id: 'w1',
            articleId: art.article.id,
            lemma: 'resilient',
            definition: 'adj. 有韧性的\n能迅速恢复的',
            pronunciation: '/rɪˈzɪliənt/',
            contextMeaning:
                '{"items":[{"term":"resilient","meaning":"抗压的","note":"形容经济体抗冲击。","detail":null}]}',
            note: '重点\t高频词',
            sentence: 'The economy remained resilient.\nEven under pressure.',
            sentenceTranslation: '经济保持了韧性。',
            paragraphIndex: 2,
            createdAt: now,
          ),
        ),
        SavedWordEntry(
          word: SavedWordContext(
            id: 'w2',
            sourceType: SavedWordSourceType.listening,
            sourceTitle: 'BBC Ep1',
            lemma: 'nuance',
            definition: 'n. 细微差别',
            sentence: 'Notice the nuance.',
            paragraphIndex: 5,
            createdAt: now,
          ),
        ),
      ];

      final tsv = ReadingMarkdownExporter.buildAnkiTsv(
        words: words,
        sourceFilter: SavedWordSourceType.reading,
      );
      final lines = tsv.trim().split('\n');
      expect(lines[0], '#separator:tab');
      expect(lines[1], '#html:false');
      expect(lines[2], startsWith('#columns:Front\tBack\t'));
      expect(lines, hasLength(4));
      final cols = lines[3].split('\t');
      expect(cols, hasLength(9));
      expect(cols[0], 'resilient');
      expect(cols[1], contains('adj. 有韧性的 能迅速恢复的'));
      expect(cols[1], contains('语境义：抗压的：形容经济体抗冲击。'));
      expect(cols[2], '/rɪˈzɪliənt/');
      expect(cols[6], '重点 高频词');
      expect(cols[8], 'english-learn english-learn::reading');
    });

    test('exports Excel CSV with UTF-8 BOM, quoting, and formula neutralization',
        () {
      final now = DateTime.utc(2026, 12, 26, 10);
      final words = [
        SavedWordEntry(
          word: SavedWordContext(
            id: 'w1',
            sourceType: SavedWordSourceType.practice,
            sourceTitle: '2025 英语一',
            lemma: '=HYPERLINK("bad")',
            definition: 'v. 缓解, "减轻"',
            note: '+cmd|calc',
            sentence: 'Risks, however small, persist.',
            paragraphIndex: 0,
            createdAt: now,
          ),
        ),
      ];

      final csv = ReadingMarkdownExporter.buildCsv(words: words);
      expect(csv.startsWith('\uFEFF'), isTrue);
      expect(csv, contains('"\'=HYPERLINK(""bad"")"'));
      expect(csv, contains('"v. 缓解, ""减轻"""'));
      expect(csv, contains("'+cmd|calc"));
      expect(csv, contains('"Risks, however small, persist."'));
    });
  });

  group('Desktop SM-2 VocabReviewStore & VocabFlashcardDialog', () {
    test('computes SM-2 schedule and persists to disk', () async {
      final store = VocabReviewStore(baseDir: tempDir.path);
      final t0 = DateTime.utc(2026, 12, 26, 8);

      final s1 = await store.recordReview('w1', mastered: true, now: t0);
      expect(s1.repetitions, 1);
      expect(s1.intervalDays, 1);

      final s2 = await store.recordReview(
        'w1',
        mastered: true,
        now: t0.add(const Duration(days: 1)),
      );
      expect(s2.repetitions, 2);
      expect(s2.intervalDays, 3);

      final s3 = await store.recordReview(
        'w1',
        mastered: true,
        now: t0.add(const Duration(days: 4)),
      );
      expect(s3.repetitions, 3);
      expect(s3.intervalDays, 7);

      final loaded = await store.load();
      expect(loaded['w1']?.intervalDays, 7);
      expect(
        VocabReviewStore.isWordDue(
          'w1',
          loaded,
          now: t0.add(const Duration(days: 5)),
        ),
        isFalse,
      );
      expect(
        VocabReviewStore.isWordDue(
          'w1',
          loaded,
          now: t0.add(const Duration(days: 12)),
        ),
        isTrue,
      );

      final lapsed = await store.recordReview(
        'w1',
        mastered: false,
        now: t0.add(const Duration(days: 12)),
      );
      expect(lapsed.repetitions, 0);
      expect(lapsed.intervalDays, 0);
      expect(lapsed.lapseCount, 1);
    });

    testWidgets('VocabFlashcardDialog reveals card, records mastery, completes',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 760));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final now = DateTime.utc(2026, 12, 26, 9);
      final recorded = <String, VocabReviewState>{};
      final pron = _SilentPronunciation();
      final words = [
        SavedWordEntry(
          word: SavedWordContext(
            id: 'w1',
            lemma: 'mitigate',
            definition: 'v. 缓解；减轻',
            pronunciation: '/ˈmɪtɪɡeɪt/',
            sentence: 'Policies aim to mitigate risks.',
            paragraphIndex: 0,
            createdAt: now,
          ),
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: VocabFlashcardDialog(
              words: words,
              initialReviewStates: const {},
              pronunciation: pron,
              onRecordReview: (id, {required mastered}) async {
                final next = computeNextVocabReview(
                  recorded[id],
                  wordId: id,
                  mastered: mastered,
                  now: now,
                );
                recorded[id] = next;
                return next;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('mitigate'), findsOneWidget);
      expect(find.text('v. 缓解；减轻'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('flashcard-reveal')));
      await tester.pumpAndSettle();
      expect(find.text('v. 缓解；减轻'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('flashcard-mastered')));
      await tester.pumpAndSettle();
      expect(find.text('本轮闪卡复习完成'), findsOneWidget);

      expect(recorded['w1']?.repetitions, 1);
      expect(recorded['w1']?.intervalDays, 1);
    });
  });

  group('UK/US pronunciation & TTS accent', () {
    test('SystemPronunciationService sends en-GB locale when UK accent active',
        () async {
      if (!Platform.isWindows) return;
      const channel = MethodChannel('bilisub_studio/pronunciation_accent_test');
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return true;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final service = SystemPronunciationService(
        forceDisabled: false,
        channel: channel,
        allowProcessFallback: false,
      );
      addTearDown(service.dispose);

      await service.speak('color');
      await service.speak('colour', accent: PronunciationAccent.uk);
      PronunciationAccentPreference.set(PronunciationAccent.uk);
      await service.speak('schedule');

      expect(calls[0].arguments, 'color');
      expect(calls[1].arguments, {'text': 'colour', 'locale': 'en-GB'});
      expect(calls[2].arguments, {'text': 'schedule', 'locale': 'en-GB'});
    });

    test('ReadingTtsController.setAccent syncs global accent and restarts',
        () async {
      final tts = _ControllableTtsService();
      final controller = ReadingTtsController(
        paragraphs: const ['First sentence. Second sentence.'],
        service: tts,
      );
      addTearDown(controller.dispose);

      await controller.playFrom(0, 0);
      expect(tts.calls.last.accent, PronunciationAccent.us);

      await controller.setAccent(PronunciationAccent.uk);
      expect(controller.accent, PronunciationAccent.uk);
      expect(PronunciationAccentPreference.current, PronunciationAccent.uk);
      expect(tts.calls.last.accent, PronunciationAccent.uk);
    });

    test('PreferencesService persists pronunciationAccent', () async {
      final prefsService = PreferencesService(baseDir: tempDir.path);
      await prefsService.save(
        const StudyPreferences(pronunciationAccent: PronunciationAccent.uk),
      );
      final loaded = await prefsService.load();
      expect(loaded.pronunciationAccent, PronunciationAccent.uk);
    });
  });

  group('BYOK AI retry, max_tokens, and usage tracking', () {
    HttpOverrides? previousHttpOverrides;

    setUp(() {
      previousHttpOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
    });

    tearDown(() {
      HttpOverrides.global = previousHttpOverrides;
    });

    Future<String> writeAiConfig(int port) async {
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
                'api_key': 'sk-test-secret',
              },
            ],
          },
        }),
      );
      return file.path;
    }

    test('retries 429 (with Retry-After) and 503, sends max_tokens, tracks usage',
        () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      var attempts = 0;
      int? capturedMaxTokens;
      server.listen((req) async {
        attempts++;
        final body = await utf8.decoder.bind(req).join();
        final decoded = jsonDecode(body) as Map<String, dynamic>;
        capturedMaxTokens = (decoded['max_tokens'] as num?)?.toInt();

        if (attempts == 1) {
          req.response.statusCode = 429;
          req.response.headers.set('Retry-After', '2');
          req.response.write('rate limited');
        } else if (attempts == 2) {
          req.response.statusCode = 503;
          req.response.write('temporarily unavailable');
        } else {
          req.response.headers.contentType = ContentType.json;
          req.response.write(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': '讲解完成：选 B。'},
                },
              ],
              'usage': {
                'prompt_tokens': 120,
                'completion_tokens': 45,
                'total_tokens': 165,
              },
            }),
          );
        }
        await req.response.close();
      });

      final delays = <Duration>[];
      final usageStore = AiUsageStore(baseDir: tempDir.path);
      final cfgPath = await writeAiConfig(server.port);
      final service = OpenAiPracticeAiService(
        configPath: cfgPath,
        secretStore: MemorySecretStore(),
        usageStore: usageStore,
        retryDelay: (d) async => delays.add(d),
      );
      addTearDown(service.dispose);

      final result = await service.explainObjective(
        const ObjectiveExplainRequest(
          questionKey: 'english1_2025:21',
          examTitle: '2025 英语一',
          sectionTitle: 'Reading Text 1',
          contextParagraphs: ['Sample paragraph.'],
          questionNumber: 21,
          stem: 'Question stem?',
          options: [OptionItem(label: 'B', text: 'Answer B')],
          correctOption: 'B',
          userOption: 'B',
        ),
      );

      expect(attempts, 3);
      expect(delays, [const Duration(seconds: 2), const Duration(seconds: 2)]);
      expect(capturedMaxTokens, 1200);
      expect(result.contentMarkdown, '讲解完成：选 B。');

      // Allow async usage persistence to flush
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final reloadedStore = AiUsageStore(baseDir: tempDir.path);
      final snap = await reloadedStore.load();
      expect(snap.total.requestCount, 1);
      expect(snap.total.promptTokens, 120);
      expect(snap.total.completionTokens, 45);
      expect(snap.total.totalTokens, 165);
      expect(snap.total.estimatedRequestCount, 0);

      await reloadedStore.reset();
      expect(reloadedStore.snapshot.total.requestCount, 0);
    });

    test('cancelling during retry backoff aborts immediately', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      var attempts = 0;
      server.listen((req) async {
        attempts++;
        req.response.statusCode = 429;
        req.response.write('busy');
        await req.response.close();
      });

      final cfgPath = await writeAiConfig(server.port);
      final cancelToken = AiCancelToken();
      final delayEntered = Completer<void>();
      final neverFinish = Completer<void>();

      final service = OpenAiPracticeAiService(
        configPath: cfgPath,
        secretStore: MemorySecretStore(),
        retryDelay: (_) {
          if (!delayEntered.isCompleted) delayEntered.complete();
          return neverFinish.future;
        },
      );
      addTearDown(service.dispose);

      final future = service.completeText(
        systemPrompt: 'sys',
        userPrompt: 'hello',
        cancelToken: cancelToken,
      );
      await delayEntered.future;
      cancelToken.cancel();

      await expectLater(future, throwsA(isA<AiCancelledException>()));
      expect(attempts, 1);
    });

    test('estimates tokens when provider omits usage field', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((req) async {
        req.response.headers.contentType = ContentType.json;
        req.response.write(
          jsonEncode({
            'choices': [
              {
                'message': {'content': 'Estimated reply content.'},
              },
            ],
          }),
        );
        await req.response.close();
      });

      final usageStore = AiUsageStore(baseDir: tempDir.path);
      final cfgPath = await writeAiConfig(server.port);
      final service = OpenAiPracticeAiService(
        configPath: cfgPath,
        secretStore: MemorySecretStore(),
        usageStore: usageStore,
      );
      addTearDown(service.dispose);

      final text = await service.completeText(
        systemPrompt: 'You are a helper.',
        userPrompt: 'Explain this English sentence.',
      );
      expect(text, 'Estimated reply content.');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(usageStore.snapshot.total.requestCount, 1);
      expect(usageStore.snapshot.total.estimatedRequestCount, 1);
      expect(usageStore.snapshot.total.totalTokens, greaterThan(0));
    });
  });
}
