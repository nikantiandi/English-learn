import '../data/mobile_local_store.dart';
import 'mobile_cloud_client.dart';

class SyncSummary {
  const SyncSummary({
    required this.articleCount,
    required this.savedWordCount,
    required this.episodeCount,
    required this.syncedAt,
  });

  final int articleCount;
  final int savedWordCount;
  final int episodeCount;
  final String syncedAt;
}

class MobileSyncCoordinator {
  MobileSyncCoordinator({
    required this.client,
    required this.store,
    required this.serverUrl,
    required this.accessToken,
  });

  final MobileCloudClient client;
  final MobileLocalStore store;
  final String serverUrl;
  final String accessToken;

  Future<SyncSummary> syncAll({bool forceFullReading = false}) async {
    // 1. Reading bidirectional LWW sync
    final readingSince = forceFullReading
        ? null
        : await store.getSyncCursor('reading_since');
    final readingPayload = await store.exportDirtyReadingPayload(readingSince);
    final readingResponse = await client.syncReading(
      serverUrl: serverUrl,
      token: accessToken,
      payload: readingPayload,
    );
    await store.applyRemoteReadingSync(readingResponse);

    // 2. Listening progress bidirectional LWW sync
    final listeningSince = await store.getSyncCursor('listening_since');
    final listeningPayload = await store.exportListeningProgressPayload(
      listeningSince,
    );
    final listeningResponse = await client.syncListening(
      serverUrl: serverUrl,
      token: accessToken,
      payload: listeningPayload,
    );
    await store.applyRemoteListeningSync(listeningResponse);

    // 3. Refresh episodes catalog
    final episodes = await client.listEpisodes(
      serverUrl: serverUrl,
      token: accessToken,
    );
    await store.upsertEpisodes(episodes);

    final nowIso = DateTime.now().toUtc().toIso8601String();
    await store.setSyncCursor('last_sync_at', nowIso);

    final activeArticles = await store.listArticles();
    final activeWords = await store.listSavedWords();
    return SyncSummary(
      articleCount: activeArticles.length,
      savedWordCount: activeWords.length,
      episodeCount: episodes.length,
      syncedAt: nowIso,
    );
  }
}
