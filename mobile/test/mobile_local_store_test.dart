import 'dart:io';

import 'package:english_learn_mobile/data/mobile_local_store.dart';
import 'package:english_learn_mobile/models/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('per-user database isolation prevents cross-account leakage', () async {
    final tempDir = await Directory.systemTemp.createTemp('el_mobile_iso_');
    try {
      final storeA = await MobileLocalStore.openForUser(tempDir.path, 'user-a');
      await storeA.upsertArticle(
        const MobileReadingArticle(
          id: 'art-a1',
          title: 'User A Secret Article',
          content: 'Only user A should see this.',
          sourceType: 'manual',
          wordCount: 6,
          createdAt: '2026-12-24T01:00:00Z',
          updatedAt: '2026-12-24T01:00:00Z',
        ),
      );
      await storeA.upsertSavedWord(
        const MobileSavedWord(
          id: 'word-a1',
          articleId: 'art-a1',
          sourceType: 'reading',
          lemma: 'ephemeral',
          definition: 'lasting for a very short time',
          createdAt: '2026-12-24T01:00:00Z',
          updatedAt: '2026-12-24T01:00:00Z',
        ),
      );
      await storeA.close();

      // Open store for User B — must see 0 articles and 0 saved words
      final storeB = await MobileLocalStore.openForUser(tempDir.path, 'user-b');
      expect(await storeB.listArticles(), isEmpty);
      expect(await storeB.listSavedWords(), isEmpty);
      await storeB.close();

      // Reopen store for User A — records must remain intact
      final storeAReopen = await MobileLocalStore.openForUser(
        tempDir.path,
        'user-a',
      );
      final articlesA = await storeAReopen.listArticles();
      final wordsA = await storeAReopen.listSavedWords();
      expect(articlesA.length, 1);
      expect(articlesA.first.id, 'art-a1');
      expect(wordsA.length, 1);
      expect(wordsA.first.lemma, 'ephemeral');
      await storeAReopen.close();
    } finally {
      await tempDir.delete(recursive: true);
    }
  });

  test('LWW applyRemoteReadingSync preserves newer local edits and tombstones', () async {
    final tempDir = await Directory.systemTemp.createTemp('el_mobile_lww_');
    try {
      final store = await MobileLocalStore.openForUser(tempDir.path, 'user-sync');
      await store.upsertArticle(
        const MobileReadingArticle(
          id: 'art-1',
          title: 'Local Newer Title',
          content: 'Local body.',
          sourceType: 'manual',
          wordCount: 2,
          createdAt: '2026-12-24T01:00:00Z',
          updatedAt: '2026-12-24T03:00:00Z',
        ),
      );
      await store.upsertSavedWord(
        const MobileSavedWord(
          id: 'word-1',
          articleId: 'art-1',
          sourceType: 'reading',
          lemma: 'lucid',
          definition: 'clear',
          createdAt: '2026-12-24T01:00:00Z',
          updatedAt: '2026-12-24T01:00:00Z',
        ),
      );

      // Remote sends stale art-1 (02:00 < 03:00) and a newer tombstone for word-1 (04:00)
      await store.applyRemoteReadingSync({
        'articles': [
          {
            'id': 'art-1',
            'title': 'Stale Remote Title',
            'content': 'Old body',
            'sourceType': 'manual',
            'wordCount': 2,
            'createdAt': '2026-12-24T01:00:00Z',
            'updatedAt': '2026-12-24T02:00:00Z',
            'deletedAt': null,
          },
          {
            'id': 'art-remote',
            'title': 'Remote Fresh Article',
            'content': 'Fresh body from PC.',
            'sourceType': 'url',
            'wordCount': 4,
            'createdAt': '2026-12-24T04:00:00Z',
            'updatedAt': '2026-12-24T04:00:00Z',
            'deletedAt': null,
          },
        ],
        'savedWords': [
          {
            'id': 'word-1',
            'articleId': 'art-1',
            'sourceType': 'reading',
            'lemma': 'lucid',
            'definition': 'clear',
            'createdAt': '2026-12-24T01:00:00Z',
            'updatedAt': '2026-12-24T04:00:00Z',
            'deletedAt': '2026-12-24T04:00:00Z',
          },
        ],
        'progress': [],
        'annotations': [],
        'aiCache': [],
        'serverTime': '2026-12-24T04:05:00Z',
      });

      final activeArticles = await store.listArticles();
      expect(activeArticles.length, 2);
      final art1 = activeArticles.firstWhere((a) => a.id == 'art-1');
      expect(art1.title, 'Local Newer Title');

      // Tombstoned word must be hidden from active list
      expect(await store.listSavedWords(), isEmpty);
      expect(await store.getSyncCursor('reading_since'), '2026-12-24T04:05:00Z');
      await store.close();
    } finally {
      await tempDir.delete(recursive: true);
    }
  });

  test('listening progress roundtrip and episode subtitles storage', () async {
    final tempDir = await Directory.systemTemp.createTemp('el_mobile_ep_');
    try {
      final store = await MobileLocalStore.openForUser(tempDir.path, 'user-ep');
      await store.upsertEpisodes(const [
        MobileListeningEpisode(
          id: 'demo-welcome',
          series: '精选示例',
          title: 'Welcome',
          duration: 44.0,
          sentenceCount: 2,
          audioFile: 'audio.mp3',
          audioExt: '.mp3',
          audioSizeBytes: 123456,
          audioSha256: 'abc12345',
          isDemo: true,
          pushedAt: '2026-01-01T00:00:00Z',
        ),
      ]);
      await store.saveEpisodeSubtitles('demo-welcome', const [
        MobileSubtitleItem(
          index: 1,
          start: 0.0,
          end: 4.5,
          text: 'Welcome to English Learn.',
          zh: '欢迎使用 English Learn。',
        ),
        MobileSubtitleItem(
          index: 2,
          start: 4.8,
          end: 9.2,
          text: 'Tap any word to look it up.',
          zh: '点击任意单词即可查词。',
        ),
      ]);
      await store.upsertEpisodeProgress(
        const MobileEpisodeProgress(
          episodeId: 'demo-welcome',
          positionMs: 5200,
          durationMs: 44000,
          activeSentenceIndex: 1,
          totalSentences: 2,
          maxReachedIndex: 1,
          starredIndices: [0, 1],
          listenedSeconds: 30,
          completed: false,
          lastStudiedAt: '2026-12-24T02:00:00Z',
          updatedAt: '2026-12-24T02:00:00Z',
        ),
      );

      final eps = await store.listEpisodes();
      expect(eps.length, 1);
      expect(eps.first.isDemo, isTrue);

      final subs = await store.getEpisodeSubtitles('demo-welcome');
      expect(subs.length, 2);
      expect(subs[1].text, 'Tap any word to look it up.');

      final prog = await store.getEpisodeProgress('demo-welcome');
      expect(prog, isNotNull);
      expect(prog!.starredIndices, [0, 1]);
      expect(prog.positionMs, 5200);
      await store.close();
    } finally {
      await tempDir.delete(recursive: true);
    }
  });

  test('exportDirtyReadingPayload still includes local edits when phone clock is behind server', () async {
    final tempDir = await Directory.systemTemp.createTemp('el_mobile_skew_');
    try {
      final store = await MobileLocalStore.openForUser(tempDir.path, 'user-skew');
      // Server cursor is ahead of phone clock by 10 minutes
      const serverCursor = '2026-12-24T05:10:00Z';
      await store.upsertArticle(
        const MobileReadingArticle(
          id: 'skew-art-1',
          title: 'Skewed Clock Article',
          content: 'Created when phone clock lagged behind server.',
          sourceType: 'manual',
          wordCount: 7,
          createdAt: '2026-12-24T05:00:00Z',
          updatedAt: '2026-12-24T05:00:00Z',
        ),
      );
      await store.upsertSavedWord(
        const MobileSavedWord(
          id: 'skew-word-1',
          lemma: 'skewed',
          definition: 'not aligned',
          createdAt: '2026-12-24T05:00:00Z',
          updatedAt: '2026-12-24T05:01:00Z',
          deletedAt: '2026-12-24T05:01:00Z',
        ),
      );

      final payload = await store.exportDirtyReadingPayload(serverCursor);
      final articles = payload['articles'] as List;
      final words = payload['savedWords'] as List;
      expect(articles.any((a) => a['id'] == 'skew-art-1'), isTrue);
      expect(words.any((w) => w['id'] == 'skew-word-1'), isTrue);

      // Once marked synced, unchanged rows are NOT re-uploaded on next incremental sync
      await store.markReadingPayloadSynced(payload);
      final nextPayload = await store.exportDirtyReadingPayload(serverCursor);
      expect(nextPayload['articles'] as List, isEmpty);
      expect(nextPayload['savedWords'] as List, isEmpty);

      // Force-full export still includes all rows
      final fullPayload = await store.exportDirtyReadingPayload(
        null,
        includeAll: true,
      );
      expect((fullPayload['articles'] as List).length, 1);

      // Concurrent edit while sync is in flight stays dirty even after older payload is marked synced
      await store.upsertArticle(
        const MobileReadingArticle(
          id: 'skew-art-1',
          title: 'Edited Locally Again',
          content: 'Updated body',
          sourceType: 'manual',
          wordCount: 2,
          createdAt: '2026-12-24T05:00:00Z',
          updatedAt: '2026-12-24T05:05:00Z',
        ),
      );
      await store.markReadingPayloadSynced(payload); // older updatedAt (05:00)
      final afterConcurrent =
          await store.exportDirtyReadingPayload(serverCursor);
      expect(
        (afterConcurrent['articles'] as List)
            .any((a) => a['id'] == 'skew-art-1'),
        isTrue,
      );
      await store.close();
    } finally {
      await tempDir.delete(recursive: true);
    }
  });

  test('listAiCacheForArticle matches desktop guide, translate, paragraph-study, analyze, and context-v2 keys', () async {
    final tempDir = await Directory.systemTemp.createTemp('el_mobile_ai_');
    try {
      final store = await MobileLocalStore.openForUser(tempDir.path, 'user-ai');
      const para0 =
          'Sleep consolidates fragile memories into lasting neural networks.';
      const para1 =
          'Learners remain remarkably resilient when they practice deliberately.';
      const sent0 =
          'Sleep consolidates fragile memories into lasting neural networks.';
      const sent1 =
          'Learners remain remarkably resilient when they practice deliberately.';

      await store.applyRemoteReadingSync({
        'articles': [],
        'progress': [],
        'annotations': [],
        'savedWords': [],
        'aiCache': [
          {
            'key': 'guide|art-ai-1|2026-12-24T01:00:00Z',
            'kind': 'guide',
            'content': '{"paragraph_summaries":[{"paragraph_index":0,"main_idea":"Old guide"}]}',
            'createdAt': '2026-12-24T01:00:00Z',
          },
          {
            'key': 'guide|art-ai-1|2026-12-24T02:00:00Z',
            'kind': 'guide',
            'content': '{"paragraph_summaries":[{"paragraph_index":0,"main_idea":"Latest guide"}]}',
            'createdAt': '2026-12-24T02:00:00Z',
          },
          {
            'key': 'translate|$para0',
            'kind': 'translate',
            'content': '睡眠会将脆弱的记忆巩固为持久的神经网络。',
            'createdAt': '2026-12-24T02:01:00Z',
          },
          {
            'key': 'paragraph-study-v1|$para1',
            'kind': 'paragraph-study-v1',
            'content': '{"logic_summary":"强调刻意练习塑造韧性","discourse_role":"例证段"}',
            'createdAt': '2026-12-24T02:02:00Z',
          },
          {
            'key': 'analyze|$sent0',
            'kind': 'analyze',
            'content': '主干：Sleep consolidates memories。',
            'createdAt': '2026-12-24T02:03:00Z',
          },
          {
            'key': 'context-v2|resilient|$sent1',
            'kind': 'context-v2',
            'content': '此处 resilient 意为“有韧性的、能迅速恢复的”。',
            'createdAt': '2026-12-24T02:04:00Z',
          },
          {
            'key': 'translate|Some totally unrelated paragraph from another article.',
            'kind': 'translate',
            'content': '无关译文',
            'createdAt': '2026-12-24T02:05:00Z',
          },
          {
            'key': 'organize-v2|standard|auto|art-ai-1-hash',
            'kind': 'organize-v2',
            'content': 'UNCHANGED',
            'createdAt': '2026-12-24T02:06:00Z',
          },
        ],
        'serverTime': '2026-12-24T02:10:00Z',
      });

      final entries = await store.listAiCacheForArticle(
        'art-ai-1',
        paragraphs: const [para0, para1],
      );
      final kinds = entries.map((e) => e.kind).toList();
      expect(kinds, containsAll(['guide', 'translate', 'paragraph-study-v1', 'analyze', 'context-v2']));
      expect(entries.where((e) => e.kind == 'guide').length, 1);
      expect(entries.firstWhere((e) => e.kind == 'guide').content, contains('Latest guide'));
      expect(entries.any((e) => e.content.contains('无关译文')), isFalse);
      expect(entries.any((e) => e.kind == 'organize-v2'), isFalse);

      await store.close();
    } finally {
      await tempDir.delete(recursive: true);
    }
  });

  test('local vocab SRS review state persists across store restarts without polluting cloud sync payload', () async {
    final tempDir = await Directory.systemTemp.createTemp('el_vocab_srs_');
    try {
      final now = DateTime.utc(2026, 12, 24, 12, 0, 0);
      final s1 = computeNextVocabReview(
        null,
        wordId: 'w-srs-1',
        mastered: true,
        now: now,
      );
      expect(s1.repetitions, 1);
      expect(s1.intervalDays, 1);
      expect(s1.isDueAt(now), isFalse);
      expect(s1.isDueAt(now.add(const Duration(days: 1))), isTrue);

      final s2 = computeNextVocabReview(
        s1,
        wordId: 'w-srs-1',
        mastered: true,
        now: now.add(const Duration(days: 1)),
      );
      expect(s2.repetitions, 2);
      expect(s2.intervalDays, 3);

      final lapsed = computeNextVocabReview(
        s2,
        wordId: 'w-srs-1',
        mastered: false,
        now: now.add(const Duration(days: 4)),
      );
      expect(lapsed.repetitions, 0);
      expect(lapsed.intervalDays, 0);
      expect(lapsed.lapseCount, 1);
      expect(lapsed.isDueAt(now.add(const Duration(days: 4))), isTrue);

      final store1 = await MobileLocalStore.openForUser(tempDir.path, 'u-srs');
      await store1.upsertVocabReviewState(s2);
      // Local review table must NOT alter cloud sync schema or mark cloud rows dirty
      final syncPayload = await store1.exportDirtyReadingPayload(null);
      expect(syncPayload.containsKey('vocabReviewStates'), isFalse);
      await store1.close();

      final store2 = await MobileLocalStore.openForUser(tempDir.path, 'u-srs');
      final loaded = await store2.getAllVocabReviewStates();
      expect(loaded.containsKey('w-srs-1'), isTrue);
      expect(loaded['w-srs-1']!.repetitions, 2);
      expect(loaded['w-srs-1']!.intervalDays, 3);
      await store2.close();
    } finally {
      await tempDir.delete(recursive: true);
    }
  });

  test('countPendingDirtyItems aggregates unsynced rows across reading and listening tables', () async {
    final tempDir = await Directory.systemTemp.createTemp('el_dirty_cnt_');
    try {
      final store = await MobileLocalStore.openForUser(tempDir.path, 'u-dirty');
      expect(await store.countPendingDirtyItems(), 0);

      await store.upsertArticle(
        const MobileReadingArticle(
          id: 'd-art-1',
          title: 'Dirty Art',
          content: 'Body',
          createdAt: '2026-12-24T01:00:00Z',
          updatedAt: '2026-12-24T01:00:00Z',
        ),
      );
      await store.upsertSavedWord(
        const MobileSavedWord(
          id: 'd-word-1',
          lemma: 'vivid',
          definition: 'adj. 生动的',
          createdAt: '2026-12-24T01:00:00Z',
          updatedAt: '2026-12-24T01:00:00Z',
        ),
      );
      await store.upsertEpisodeProgress(
        const MobileEpisodeProgress(
          episodeId: 'ep-1',
          positionMs: 1000,
          updatedAt: '2026-12-24T01:00:00Z',
        ),
      );
      expect(await store.countPendingDirtyItems(), 3);

      final readingPayload = await store.exportDirtyReadingPayload(null);
      await store.markReadingPayloadSynced(readingPayload);
      expect(await store.countPendingDirtyItems(), 1);

      final listenPayload = await store.exportListeningProgressPayload(null);
      await store.markListeningPayloadSynced(listenPayload);
      expect(await store.countPendingDirtyItems(), 0);
      await store.close();
    } finally {
      await tempDir.delete(recursive: true);
    }
  });

  test('applyRemoteListeningSync unions starredIndices and stores serverSeq cursor', () async {
    final tempDir = await Directory.systemTemp.createTemp('el_star_union_');
    try {
      final store = await MobileLocalStore.openForUser(tempDir.path, 'u-star');
      await store.upsertEpisodeProgress(
        const MobileEpisodeProgress(
          episodeId: 'ep-union',
          positionMs: 2000,
          durationMs: 20000,
          activeSentenceIndex: 1,
          totalSentences: 10,
          maxReachedIndex: 2,
          starredIndices: [1, 3],
          listenedSeconds: 30,
          completed: false,
          lastStudiedAt: '2026-12-24T01:00:00Z',
          updatedAt: '2026-12-24T01:00:00Z',
        ),
      );
      await store.applyRemoteListeningSync({
        'progress': [
          {
            'episodeId': 'ep-union',
            'positionMs': 8000,
            'durationMs': 20000,
            'activeSentenceIndex': 4,
            'totalSentences': 10,
            'maxReachedIndex': 4,
            'starredIndices': [1, 5],
            'listenedSeconds': 60,
            'completed': false,
            'lastStudiedAt': '2026-12-24T02:00:00Z',
            'updatedAt': '2026-12-24T02:00:00Z',
          },
        ],
        'serverTime': '2026-12-24T02:01:00Z',
        'serverSeq': 7,
      });

      final merged = await store.getEpisodeProgress('ep-union');
      expect(merged, isNotNull);
      expect(merged!.positionMs, 8000);
      expect(merged.starredIndices, [1, 3, 5]);
      // Local-only star 3 must keep row dirty so it gets uploaded back to server.
      expect(await store.countPendingDirtyItems(), 1);
      expect(await store.getSyncCursor('listening_since_seq'), '7');

      await store.applyRemoteReadingSync({
        'articles': [],
        'progress': [],
        'annotations': [],
        'savedWords': [],
        'aiCache': [],
        'serverTime': '2026-12-24T02:02:00Z',
        'serverSeq': 12,
      });
      expect(await store.getSyncCursor('reading_since_seq'), '12');
      await store.close();
    } finally {
      await tempDir.delete(recursive: true);
    }
  });

  test('SQL-pushed listArticles and listSavedWords escape LIKE wildcards accurately', () async {
    final tempDir = await Directory.systemTemp.createTemp('el_sql_filter_');
    try {
      final store = await MobileLocalStore.openForUser(tempDir.path, 'u-filter');
      await store.upsertArticle(
        const MobileReadingArticle(
          id: 'a-pct',
          title: 'Growth 50% Report',
          content: 'Detailed economic analysis.',
          createdAt: '2026-12-24T01:00:00Z',
          updatedAt: '2026-12-24T01:00:00Z',
        ),
      );
      await store.upsertArticle(
        const MobileReadingArticle(
          id: 'a-other',
          title: 'Growth 500 Report',
          content: 'Different headline.',
          createdAt: '2026-12-24T02:00:00Z',
          updatedAt: '2026-12-24T02:00:00Z',
        ),
      );
      final matchedArticles = await store.listArticles(query: '50%');
      expect(matchedArticles.map((a) => a.id).toList(), ['a-pct']);

      await store.upsertSavedWord(
        const MobileSavedWord(
          id: 'w-read',
          sourceType: 'reading',
          lemma: 'under_score',
          definition: 'literal underscore term',
          createdAt: '2026-12-24T01:00:00Z',
          updatedAt: '2026-12-24T01:00:00Z',
        ),
      );
      await store.upsertSavedWord(
        const MobileSavedWord(
          id: 'w-listen',
          sourceType: 'listening',
          lemma: 'underXscore',
          definition: 'should not match underscore wildcard',
          createdAt: '2026-12-24T02:00:00Z',
          updatedAt: '2026-12-24T02:00:00Z',
        ),
      );

      final exactUnderscore = await store.listSavedWords(query: 'under_score');
      expect(exactUnderscore.map((w) => w.id).toList(), ['w-read']);

      final listeningOnly = await store.listSavedWords(sourceType: 'listening');
      expect(listeningOnly.map((w) => w.id).toList(), ['w-listen']);
      await store.close();
    } finally {
      await tempDir.delete(recursive: true);
    }
  });

  test('sync propagates explicit unstar, explicit completed clear, and SM-2 vocab reviews', () async {
    final tempDir = await Directory.systemTemp.createTemp('el_sync_p0_');
    try {
      final store = await MobileLocalStore.openForUser(tempDir.path, 'u-p0');

      // 1. Explicit completed clear via completedUpdatedAt
      await store.upsertProgress(
        const MobileReadingProgress(
          articleId: 'art-c',
          paragraphIndex: 4,
          percent: 1.0,
          updatedAt: '2026-12-26T01:00:00Z',
          completedAt: '2026-12-26T01:00:00Z',
          completedUpdatedAt: '2026-12-26T01:00:00Z',
        ),
      );
      await store.applyRemoteReadingSync({
        'articles': [],
        'progress': [
          {
            'articleId': 'art-c',
            'paragraphIndex': 1,
            'percent': 0.25,
            'updatedAt': '2026-12-26T02:00:00Z',
            'completedAt': null,
            'completedUpdatedAt': '2026-12-26T02:00:00Z',
          },
        ],
        'annotations': [],
        'savedWords': [],
        'aiCache': [],
        'vocabReviews': [
          {
            'wordId': 'w-1',
            'repetitions': 2,
            'intervalDays': 3,
            'easeFactor': 2.7,
            'nextReviewAt': '2026-12-29T02:00:00Z',
            'lastReviewedAt': '2026-12-26T02:00:00Z',
            'reviewCount': 2,
            'lapseCount': 0,
            'updatedAt': '2026-12-26T02:00:00Z',
          },
        ],
        'serverTime': '2026-12-26T02:01:00Z',
        'serverSeq': 5,
      });
      final clearedProg = await store.getProgress('art-c');
      expect(clearedProg?.completedAt, isNull);
      expect(clearedProg?.completedUpdatedAt, '2026-12-26T02:00:00Z');

      // 2. Vocab SM-2 review dirty export + sync acknowledgement + LWW
      final reviewsAfterPull = await store.getAllVocabReviewStates();
      expect(reviewsAfterPull['w-1']?.repetitions, 2);

      await store.upsertVocabReviewState(
        const MobileVocabReviewState(
          wordId: 'w-2',
          repetitions: 1,
          intervalDays: 1,
          easeFactor: 2.6,
          nextReviewAt: '2026-12-27T03:00:00Z',
          lastReviewedAt: '2026-12-26T03:00:00Z',
          reviewCount: 1,
          lapseCount: 0,
          updatedAt: '2026-12-26T03:00:00Z',
        ),
      );
      expect(await store.countPendingDirtyItems(), 1);
      final dirtyPayload = await store.exportDirtyReadingPayload(null);
      final exportedReviews = dirtyPayload['vocabReviews'] as List;
      expect(exportedReviews.map((e) => (e as Map)['wordId']), ['w-2']);
      await store.markReadingPayloadSynced(dirtyPayload);
      expect(await store.countPendingDirtyItems(), 0);

      // 3. Explicit unstar removes sentence 3 while preserving offline addition 4
      await store.upsertEpisodeProgress(
        const MobileEpisodeProgress(
          episodeId: 'ep-unstar',
          positionMs: 1000,
          durationMs: 20000,
          activeSentenceIndex: 1,
          totalSentences: 10,
          maxReachedIndex: 2,
          starredIndices: [1, 3],
          starredChanges: {
            1: MobileStarredChange(starred: true, updatedAt: '2026-12-26T01:00:00Z'),
            3: MobileStarredChange(starred: true, updatedAt: '2026-12-26T01:00:00Z'),
          },
          listenedSeconds: 20,
          completed: false,
          lastStudiedAt: '2026-12-26T01:00:00Z',
          updatedAt: '2026-12-26T01:00:00Z',
        ),
      );
      await store.applyRemoteListeningSync({
        'progress': [
          {
            'episodeId': 'ep-unstar',
            'positionMs': 4000,
            'durationMs': 20000,
            'activeSentenceIndex': 2,
            'totalSentences': 10,
            'maxReachedIndex': 3,
            'starredIndices': [1, 4],
            'starredChanges': {
              '3': {'starred': false, 'updatedAt': '2026-12-26T02:00:00Z'},
              '4': {'starred': true, 'updatedAt': '2026-12-26T02:00:00Z'},
            },
            'listenedSeconds': 40,
            'completed': false,
            'lastStudiedAt': '2026-12-26T02:00:00Z',
            'updatedAt': '2026-12-26T02:00:00Z',
          },
        ],
        'serverTime': '2026-12-26T02:01:00Z',
        'serverSeq': 9,
      });
      final unstarred = await store.getEpisodeProgress('ep-unstar');
      expect(unstarred?.starredIndices, [1, 4]);
      expect(unstarred?.starredChanges[3]?.starred, isFalse);

      await store.close();
    } finally {
      await tempDir.delete(recursive: true);
    }
  });
}
