import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

import '../practice/data/practice_backup.dart';
import '../reading/data/reading_backup.dart';
import 'app_paths.dart';
import 'atomic_file_writer.dart';
import 'json_state_file.dart';

Uint8List _encodeBackupZip(Map<String, String> entries) {
  final archive = Archive();
  for (final entry in entries.entries) {
    final bytes = utf8.encode(entry.value);
    archive.addFile(ArchiveFile(entry.key, bytes.length, bytes));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

typedef _ValidatedBackupPayload = ({
  String? readingRaw,
  String? practiceRaw,
  Map<String, Object> statePayloads,
  Set<String>? knownStateFiles,
});

_ValidatedBackupPayload _decodeAndValidateBackupZip(Uint8List bytes) {
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes, verify: true);
  } catch (_) {
    throw const AppBackupException('无法读取备份压缩包，文件可能已损坏。');
  }

  final filesByName = <String, ArchiveFile>{};
  for (final file in archive.files) {
    if (!file.isFile) continue;
    final name = file.name.replaceAll('\\', '/');
    if (name.startsWith('/') || name.contains('..')) {
      throw const AppBackupException('备份压缩包包含非法路径。');
    }
    if (file.size > AppBackupService.maxEntryBytes) {
      throw AppBackupException('备份条目 $name 超过大小限制。');
    }
    filesByName[name] = file;
  }

  String decodeEntry(ArchiveFile file) => utf8.decode(file.content);

  final manifestEntry = filesByName['manifest.json'];
  if (manifestEntry == null) {
    throw const AppBackupException('不是有效的 English-learn 全量备份文件（缺少 manifest.json）。');
  }
  final dynamic manifest;
  try {
    manifest = jsonDecode(decodeEntry(manifestEntry));
  } catch (_) {
    throw const AppBackupException('备份清单 manifest.json 格式无效。');
  }
  if (manifest is! Map ||
      manifest['format'] != AppBackupService.format ||
      manifest['version'] != AppBackupService.version) {
    throw const AppBackupException('不支持的备份格式或版本。');
  }

  // 先校验所有待恢复内容，避免只恢复一半。
  String? readingRaw;
  if (filesByName['reading.json'] case final entry?) {
    readingRaw = decodeEntry(entry);
    try {
      ReadingBackupDocument.fromRaw(readingRaw);
    } on ReadingBackupException catch (error) {
      throw AppBackupException(error.message);
    }
  }

  String? practiceRaw;
  if (filesByName['practice.json'] case final entry?) {
    practiceRaw = decodeEntry(entry);
    try {
      PracticeBackupDocument.fromRaw(practiceRaw);
    } on FormatException catch (error) {
      throw AppBackupException(error.message);
    }
  }

  final statePayloads = <String, Object>{};
  for (final fileName in AppBackupService.jsonStateFiles) {
    final entry = filesByName['state/$fileName'];
    if (entry == null) continue;
    try {
      final decoded = jsonDecode(decodeEntry(entry));
      if (decoded == null) {
        throw AppBackupException('状态文件 $fileName 内容为空。');
      }
      statePayloads[fileName] = decoded;
    } on AppBackupException {
      rethrow;
    } catch (_) {
      throw AppBackupException('状态文件 $fileName 格式无效。');
    }
  }

  final rawKnownState = manifest['knownStateFiles'];
  final Set<String>? knownStateFiles = rawKnownState is List
      ? {
          for (final item in rawKnownState)
            if (item is String && item.isNotEmpty) item,
        }
      : null;

  return (
    readingRaw: readingRaw,
    practiceRaw: practiceRaw,
    statePayloads: statePayloads,
    knownStateFiles: knownStateFiles,
  );
}

class AppBackupException implements Exception {
  const AppBackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 统一全量学习数据备份与恢复服务（`.zip`）。
///
/// 覆盖：
/// - `reading.json`（文章、进度、标注、统一积累本生词、阅读统计、AI 缓存、订阅源）
/// - `practice.json`（考研练习记录、作答详情、错题本、AI 讲解与练习设置）
/// - JSON 状态文件（精听进度、打卡记录、精听偏好、书架排序、任务历史、播客订阅）
class AppBackupService {
  AppBackupService({this.baseDir});

  static const format = 'english-learn-full-backup';
  static const version = 1;
  static const maxArchiveBytes = 150 * 1024 * 1024;
  static const maxEntryBytes = 100 * 1024 * 1024;

  static const jsonStateFiles = <String>[
    'listening_progress.json',
    'check_ins.json',
    'preferences.json',
    'profile.json',
    'library_view.json',
    'task_history.json',
    'local_source_history.json',
    'podcast_subscriptions.json',
    'vocab_review_state.json',
    'ai_usage.json',
  ];

  final String? baseDir;

  String get dataDirectory => AppPaths.resolveDataDirectory(override: baseDir);

  String get autoBackupDirectory => p.join(dataDirectory, 'auto_backups');

  /// 在把本地备份文件读入内存前先校验体积上限，避免超大文件导致内存峰值或 OOM。
  static Future<Uint8List> readBackupFileBytes(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw const AppBackupException('找不到所选的备份文件。');
    }
    final length = await file.length();
    if (length > maxArchiveBytes) {
      throw const AppBackupException('备份文件超过 150MB，无法导入。');
    }
    return file.readAsBytes();
  }

  /// 若距离上次自动快照已超过 [interval]，则生成新的全量 `.zip` 备份并仅保留最近 [keep] 份。
  Future<File?> runAutoBackupIfDue({
    Duration interval = const Duration(days: 7),
    int keep = 3,
    Future<String> Function()? exportReading,
    Future<String> Function()? exportPractice,
    DateTime? now,
  }) async {
    final timestamp = (now ?? DateTime.now()).toUtc();
    final dir = Directory(autoBackupDirectory);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final existing = <File>[];
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (name.startsWith('auto-backup-') && name.endsWith('.zip')) {
        existing.add(entity);
      }
    }
    existing.sort((a, b) => b.path.compareTo(a.path));

    if (existing.isNotEmpty && interval > Duration.zero) {
      final stat = await existing.first.stat();
      if (timestamp.difference(stat.modified.toUtc()) < interval) {
        return null;
      }
    }

    final bytes = await createBackupBytes(
      exportReading: exportReading,
      exportPractice: exportPractice,
    );
    final stamp =
        '${timestamp.year}'
        '${timestamp.month.toString().padLeft(2, '0')}'
        '${timestamp.day.toString().padLeft(2, '0')}-'
        '${timestamp.hour.toString().padLeft(2, '0')}'
        '${timestamp.minute.toString().padLeft(2, '0')}'
        '${timestamp.second.toString().padLeft(2, '0')}';
    final targetPath = p.join(dir.path, 'auto-backup-$stamp.zip');
    final tempFile = File('$targetPath.tmp');
    try {
      await tempFile.writeAsBytes(bytes, flush: true);
      await atomicReplaceFile(tempFile.path, targetPath);
    } catch (_) {
      try {
        if (await tempFile.exists()) await tempFile.delete();
      } catch (_) {}
      rethrow;
    }
    final targetFile = File(targetPath);

    final kept = [targetFile, ...existing];
    if (kept.length > keep) {
      for (final obsolete in kept.skip(keep)) {
        try {
          if (await obsolete.exists()) await obsolete.delete();
        } catch (_) {
          // 清理旧快照失败不影响本次新快照的完整性。
        }
      }
    }
    return targetFile;
  }

  Future<Uint8List> createBackupBytes({
    Future<String> Function()? exportReading,
    Future<String> Function()? exportPractice,
  }) async {
    final entries = <String, String>{};
    final included = <String>[];

    void addUtf8File(String name, String content) {
      entries[name] = content;
      included.add(name);
    }

    if (exportReading != null) {
      addUtf8File('reading.json', await exportReading());
    }
    if (exportPractice != null) {
      addUtf8File('practice.json', await exportPractice());
    }

    for (final fileName in jsonStateFiles) {
      final path = p.join(dataDirectory, fileName);
      final file = File(path);
      if (!await file.exists()) continue;
      final decoded = await JsonStateFile(path).read();
      if (decoded == null) continue;
      addUtf8File(
        'state/$fileName',
        const JsonEncoder.withIndent('  ').convert(decoded),
      );
    }

    entries['manifest.json'] = const JsonEncoder.withIndent('  ').convert({
      'format': format,
      'version': version,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'files': included,
      'knownStateFiles': jsonStateFiles,
    });

    return Isolate.run(() => _encodeBackupZip(entries));
  }

  Future<void> restoreBackupBytes(
    Uint8List bytes, {
    Future<void> Function(String raw)? importReading,
    Future<void> Function(String raw)? importPractice,
    Future<String> Function()? exportReading,
    Future<String> Function()? exportPractice,
  }) async {
    if (bytes.length > maxArchiveBytes) {
      throw const AppBackupException('备份文件超过 150MB，无法导入。');
    }
    final validated = await Isolate.run(
      () => _decodeAndValidateBackupZip(bytes),
    );

    final readingRaw = validated.readingRaw;
    final practiceRaw = validated.practiceRaw;
    final statePayloads = validated.statePayloads;
    final knownStateFiles = validated.knownStateFiles;

    // 恢复前快照现有数据库与 JSON 状态文件，发生异常时原子回滚，避免留下半恢复状态。
    final stateSnapshots = <String, Uint8List?>{};
    for (final fileName in jsonStateFiles) {
      final target = File(p.join(dataDirectory, fileName));
      stateSnapshots[fileName] =
          await target.exists() ? await target.readAsBytes() : null;
    }
    String? readingSnapshot;
    if (readingRaw != null && importReading != null && exportReading != null) {
      readingSnapshot = await exportReading();
    }
    String? practiceSnapshot;
    if (practiceRaw != null &&
        importPractice != null &&
        exportPractice != null) {
      practiceSnapshot = await exportPractice();
    }

    var readingMutated = false;
    var practiceMutated = false;

    try {
      if (readingRaw != null && importReading != null) {
        readingMutated = true;
        await importReading(readingRaw);
      }
      if (practiceRaw != null && importPractice != null) {
        practiceMutated = true;
        await importPractice(practiceRaw);
      }
      for (final fileName in jsonStateFiles) {
        final target = p.join(dataDirectory, fileName);
        final payload = statePayloads[fileName];
        if (payload != null) {
          await JsonStateFile(target).write(payload);
        } else if (knownStateFiles != null &&
            knownStateFiles.contains(fileName)) {
          // 仅清理备份明确声明已知且为空的状态文件；旧版备份未知的新文件予以保留。
          await JsonStateFile(target).delete();
        }
      }
    } catch (_) {
      if (practiceMutated &&
          practiceSnapshot != null &&
          importPractice != null) {
        try {
          await importPractice(practiceSnapshot);
        } catch (_) {
          // Best-effort rollback for practice DB.
        }
      }
      if (readingMutated && readingSnapshot != null && importReading != null) {
        try {
          await importReading(readingSnapshot);
        } catch (_) {
          // Best-effort rollback for reading DB.
        }
      }
      for (final entry in stateSnapshots.entries) {
        final target = File(p.join(dataDirectory, entry.key));
        try {
          final original = entry.value;
          if (original != null) {
            await target.parent.create(recursive: true);
            final rollbackTmp = File('${target.path}.rollback.tmp');
            try {
              await rollbackTmp.writeAsBytes(original, flush: true);
              await atomicReplaceFile(rollbackTmp.path, target.path);
            } catch (_) {
              if (await rollbackTmp.exists()) {
                await rollbackTmp.delete();
              }
              rethrow;
            }
          } else if (await target.exists()) {
            await target.delete();
          }
        } catch (_) {
          // Best-effort rollback for remaining files.
        }
      }
      rethrow;
    }
  }
}
