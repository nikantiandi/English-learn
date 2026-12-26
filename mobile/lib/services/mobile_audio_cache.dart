import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../models/models.dart';

class AudioCacheIntegrityException implements Exception {
  const AudioCacheIntegrityException(this.message);

  final String message;

  @override
  String toString() => message;
}

typedef AudioDownloadFn = Future<void> Function(
  File destPartFile,
  void Function(int received, int total)? onProgress,
);

class MobileAudioCache {
  MobileAudioCache(this.cacheRoot);

  final Directory cacheRoot;

  Directory get _episodesDir => Directory(p.join(cacheRoot.path, 'episodes'));

  String _safeSegment(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return cleaned.isEmpty ? 'ep' : cleaned;
  }

  String _cacheFilename(String episodeId, String sha256Hex, String ext) {
    final safeId = _safeSegment(episodeId);
    final shaPrefix = sha256Hex.length >= 8
        ? sha256Hex.substring(0, 8).toLowerCase()
        : (sha256Hex.isEmpty ? 'local' : sha256Hex.toLowerCase());
    final cleanExt = ext.startsWith('.') ? ext.toLowerCase() : '.$ext';
    return '${safeId}_$shaPrefix$cleanExt';
  }

  File? getCachedFile(String episodeId, String sha256Hex, String ext) {
    final file = File(
      p.join(_episodesDir.path, _cacheFilename(episodeId, sha256Hex, ext)),
    );
    if (file.existsSync() && file.lengthSync() > 0) {
      return file;
    }
    return null;
  }

  Future<File?> getCachedFileAsync(
    String episodeId,
    String sha256Hex,
    String ext,
  ) async {
    final file = File(
      p.join(_episodesDir.path, _cacheFilename(episodeId, sha256Hex, ext)),
    );
    if (await file.exists() && await file.length() > 0) {
      return file;
    }
    return null;
  }

  Future<File> ensureCached(
    MobileListeningEpisode episode,
    AudioDownloadFn downloadFn, {
    void Function(int received, int total)? onProgress,
  }) async {
    final existing = await getCachedFileAsync(
      episode.id,
      episode.audioSha256,
      episode.audioExt,
    );
    if (existing != null) {
      return existing;
    }

    await _episodesDir.create(recursive: true);
    final finalPath = p.join(
      _episodesDir.path,
      _cacheFilename(episode.id, episode.audioSha256, episode.audioExt),
    );
    final partFile = File(
      '$finalPath.${DateTime.now().microsecondsSinceEpoch}.part',
    );

    try {
      await downloadFn(partFile, onProgress);
      if (!await partFile.exists() || await partFile.length() == 0) {
        throw const AudioCacheIntegrityException('下载的音频文件为空。');
      }
      if (episode.audioSha256.trim().isNotEmpty) {
        final digest = await sha256.bind(partFile.openRead()).first;
        final actual = digest.toString().toLowerCase();
        final expected = episode.audioSha256.trim().toLowerCase();
        if (actual != expected) {
          throw AudioCacheIntegrityException(
            '音频校验失败（期望 $expected，实际 $actual），已自动清理损坏文件。',
          );
        }
      }
      // Remove any older hash versions of the same episode (never the active partFile)
      await deleteForEpisode(episode.id, excludePath: partFile.path);
      return await partFile.rename(finalPath);
    } catch (_) {
      try {
        if (await partFile.exists()) {
          await partFile.delete();
        }
      } catch (_) {}
      rethrow;
    }
  }

  Future<Set<String>> computeCachedEpisodeIds(
    List<MobileListeningEpisode> episodes,
  ) async {
    if (episodes.isEmpty || !await _episodesDir.exists()) return const {};
    final existingNames = <String>{};
    await for (final entity in _episodesDir.list()) {
      if (entity is File) {
        try {
          if (await entity.length() > 0) {
            existingNames.add(p.basename(entity.path));
          }
        } catch (_) {}
      }
    }
    if (existingNames.isEmpty) return const {};
    return {
      for (final ep in episodes)
        if (existingNames.contains(
          _cacheFilename(ep.id, ep.audioSha256, ep.audioExt),
        ))
          ep.id,
    };
  }

  Future<int> totalCacheBytes() async {
    if (!await _episodesDir.exists()) return 0;
    var total = 0;
    await for (final entity in _episodesDir.list(recursive: true)) {
      if (entity is File) {
        try {
          total += await entity.length();
        } catch (_) {}
      }
    }
    return total;
  }

  Future<void> deleteForEpisode(
    String episodeId, {
    String? excludePath,
  }) async {
    if (!await _episodesDir.exists()) return;
    final prefix = '${_safeSegment(episodeId)}_';
    await for (final entity in _episodesDir.list()) {
      if (entity is File &&
          entity.path != excludePath &&
          p.basename(entity.path).startsWith(prefix)) {
        try {
          await entity.delete();
        } catch (_) {}
      }
    }
  }

  Future<void> clearAll() async {
    if (await _episodesDir.exists()) {
      await _episodesDir.delete(recursive: true);
    }
  }
}
