import '../data/mobile_local_store.dart';
import 'mobile_audio_cache.dart';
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
    this.audioCache,
  });

  final MobileCloudClient client;
  final MobileLocalStore store;
  final String serverUrl;
  final String accessToken;
  final MobileAudioCache? audioCache;

  Future<SyncSummary> syncAll({bool forceFullReading = false}) async {
    // 1. Reading bidirectional LWW sync (dirty-row + monotonic serverSeq incremental)
    final readingSince = forceFullReading
        ? null
        : await store.getSyncCursor('reading_since');
    final readingSinceSeq = forceFullReading
        ? null
        : int.tryParse(await store.getSyncCursor('reading_since_seq') ?? '');
    final readingPayload = await store.exportDirtyReadingPayload(
      readingSince,
      sinceSeq: readingSinceSeq,
      includeAll: forceFullReading,
    );
    final readingResponse = await client.syncReading(
      serverUrl: serverUrl,
      token: accessToken,
      payload: readingPayload,
    );
    await store.markReadingPayloadSynced(readingPayload);
    await store.applyRemoteReadingSync(readingResponse);

    // 2. Listening progress bidirectional LWW sync
    final listeningSince = forceFullReading
        ? null
        : await store.getSyncCursor('listening_since');
    final listeningSinceSeq = forceFullReading
        ? null
        : int.tryParse(await store.getSyncCursor('listening_since_seq') ?? '');
    final listeningPayload = await store.exportListeningProgressPayload(
      listeningSince,
      sinceSeq: listeningSinceSeq,
      includeAll: forceFullReading,
    );
    final listeningResponse = await client.syncListening(
      serverUrl: serverUrl,
      token: accessToken,
      payload: listeningPayload,
    );
    await store.markListeningPayloadSynced(listeningPayload);
    await store.applyRemoteListeningSync(listeningResponse);

    // 3. Refresh episodes catalog and prune orphaned local audio caches
    final episodes = await client.listEpisodes(
      serverUrl: serverUrl,
      token: accessToken,
    );
    final removedEpisodeIds = await store.upsertEpisodes(episodes);
    if (audioCache != null) {
      for (final removedId in removedEpisodeIds) {
        await audioCache!.deleteForEpisode(removedId);
      }
    }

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
