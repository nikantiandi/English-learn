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
}
