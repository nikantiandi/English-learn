import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../models.dart';

class LibraryScanException implements Exception {
  LibraryScanException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 扫描 BiliSub 的输出目录：output/系列/分集/{sentences.json,audio.*,index.html}
class LibraryService {
  LibraryService({required this.outputRoot});

  final String outputRoot;

  Future<List<Episode>> scan() async {
    final root = Directory(outputRoot);
    if (!await root.exists()) {
      throw LibraryScanException('输出目录不存在：$outputRoot');
    }

    final episodes = <Episode>[];
    await for (final seriesEntity in root.list(followLinks: false)) {
      if (seriesEntity is! Directory) continue;
      final seriesName = p.basename(seriesEntity.path);

      // 兼容把 sentences.json 直接放在系列目录下的情况。
      if (await _hasSentences(seriesEntity.path)) {
        episodes.add(await _build(seriesEntity, seriesName, seriesName));
        continue;
      }

      await for (final episodeEntity in seriesEntity.list(followLinks: false)) {
        if (episodeEntity is! Directory) continue;
        if (!await _hasSentences(episodeEntity.path)) continue;
        episodes.add(
          await _build(
            episodeEntity,
            seriesName,
            p.basename(episodeEntity.path),
          ),
        );
      }
    }

    episodes.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return episodes;
  }

  Future<bool> _hasSentences(String dirPath) {
    return File(p.join(dirPath, 'sentences.json')).exists();
  }

  static const List<String> _tempAudioMarkers = [
    '.part',
    '.ytdl',
    '.tmp',
    '.converting',
    '.trimming',
  ];

  static const Set<String> _readyAudioExts = {
    '.m4a',
    '.mp3',
    '.wav',
    '.flac',
    '.aac',
    '.ogg',
    '.opus',
    '.wma',
    '.webm',
    '.mp4',
    '.mkv',
    '.mov',
  };

  bool _isReadyAudioFileName(String lowerName) {
    if (!lowerName.startsWith('audio.')) return false;
    for (final marker in _tempAudioMarkers) {
      if (lowerName.contains(marker)) return false;
    }
    return _readyAudioExts.contains(p.extension(lowerName));
  }

  Future<Episode> _build(Directory dir, String series, String folder) async {
    final sentencesPath = p.join(dir.path, 'sentences.json');
    final translatedPath = p.join(dir.path, 'translated.json');

    final audioCandidates = <String>[];
    var updated = DateTime.fromMillisecondsSinceEpoch(0);

    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path).toLowerCase();
      final isReadyAudio = _isReadyAudioFileName(name);
      if (isReadyAudio) {
        audioCandidates.add(entity.path);
      }
      if (name == 'sentences.json' ||
          name == 'translated.json' ||
          name == 'index.html' ||
          isReadyAudio) {
        try {
          final stat = await entity.stat();
          if (stat.modified.isAfter(updated)) updated = stat.modified;
        } catch (_) {
          // 文件在扫描时被删除时忽略。
        }
      }
    }
    audioCandidates.sort();
    final audioPath = audioCandidates.isNotEmpty ? audioCandidates.first : null;

    String? sourceUrl;
    String? sourceGuid;
    double? clipStartSeconds;
    double? clipEndSeconds;
    final metaFile = File(p.join(dir.path, 'meta.json'));
    if (await metaFile.exists()) {
      try {
        final decoded = jsonDecode(await metaFile.readAsString(encoding: utf8));
        if (decoded is Map) {
          final rawUrl = decoded['url'] ?? decoded['source_path'];
          if (rawUrl is String && rawUrl.trim().isNotEmpty) {
            sourceUrl = rawUrl.trim();
          }
          final rawGuid = decoded['guid'];
          if (rawGuid is String && rawGuid.trim().isNotEmpty) {
            sourceGuid = rawGuid.trim();
          }
          final rawClipStart = decoded['clip_start'];
          if (rawClipStart is num) {
            clipStartSeconds = rawClipStart.toDouble();
          }
          final rawClipEnd = decoded['clip_end'];
          if (rawClipEnd is num) {
            clipEndSeconds = rawClipEnd.toDouble();
          }
        }
      } catch (_) {
        // meta.json 损坏时忽略，不影响本地素材扫描。
      }
    }

    return Episode(
      dirPath: dir.path,
      series: series,
      folder: folder,
      sentencesPath: sentencesPath,
      translatedPath: translatedPath,
      audioPath: audioPath,
      updatedAt: updated,
      sourceUrl: sourceUrl,
      sourceGuid: sourceGuid,
      clipStartSeconds: clipStartSeconds,
      clipEndSeconds: clipEndSeconds,
    );
  }
}
