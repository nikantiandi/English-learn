import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

class TaskHistoryEntry {
  const TaskHistoryEntry({
    required this.id,
    required this.title,
    required this.source,
    required this.status,
    required this.startedAt,
    this.finishedAt,
    this.error,
    this.clipStartSeconds,
    this.clipEndSeconds,
  });

  final String id;
  final String title;
  final String source;
  final String status;
  final DateTime startedAt;
  final DateTime? finishedAt;
  final String? error;
  final double? clipStartSeconds;
  final double? clipEndSeconds;

  TaskHistoryEntry copyWith({
    String? status,
    DateTime? finishedAt,
    String? error,
  }) {
    return TaskHistoryEntry(
      id: id,
      title: title,
      source: source,
      status: status ?? this.status,
      startedAt: startedAt,
      finishedAt: finishedAt ?? this.finishedAt,
      error: error ?? this.error,
      clipStartSeconds: clipStartSeconds,
      clipEndSeconds: clipEndSeconds,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'source': source,
    'status': status,
    'startedAt': startedAt.toIso8601String(),
    if (finishedAt != null) 'finishedAt': finishedAt!.toIso8601String(),
    if (error != null && error!.isNotEmpty) 'error': error,
    if (clipStartSeconds != null) 'clipStartSeconds': clipStartSeconds,
    if (clipEndSeconds != null) 'clipEndSeconds': clipEndSeconds,
  };

  static TaskHistoryEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString().trim() ?? '';
    final title = raw['title']?.toString().trim() ?? '';
    final source = raw['source']?.toString().trim() ?? '';
    final status = raw['status']?.toString().trim() ?? '';
    final startedAt = DateTime.tryParse(raw['startedAt']?.toString() ?? '');
    if (id.isEmpty ||
        title.isEmpty ||
        source.isEmpty ||
        status.isEmpty ||
        startedAt == null) {
      return null;
    }
    double? readDouble(String key) {
      final value = raw[key];
      return value is num && value.isFinite ? value.toDouble() : null;
    }

    return TaskHistoryEntry(
      id: id,
      title: title,
      source: source,
      status: status,
      startedAt: startedAt,
      finishedAt: DateTime.tryParse(raw['finishedAt']?.toString() ?? ''),
      error: raw['error']?.toString(),
      clipStartSeconds: readDouble('clipStartSeconds'),
      clipEndSeconds: readDouble('clipEndSeconds'),
    );
  }
}

class TaskHistoryService {
  TaskHistoryService({this.baseDir});

  final String? baseDir;

  String get _directory =>
      baseDir ??
      p.join(
        Platform.environment['APPDATA'] ?? Directory.current.path,
        'English-learn',
      );

  File get _file => File(p.join(_directory, 'task_history.json'));

  bool get _isTestDefault =>
      baseDir == null && Platform.environment.containsKey('FLUTTER_TEST');

  Future<List<TaskHistoryEntry>> load() async {
    if (_isTestDefault) return const [];
    try {
      if (!await _file.exists()) return const [];
      final decoded = jsonDecode(await _file.readAsString(encoding: utf8));
      if (decoded is! List) return const [];
      final entries = <TaskHistoryEntry>[];
      for (final item in decoded) {
        final entry = TaskHistoryEntry.fromJson(item);
        if (entry != null) entries.add(entry);
      }
      entries.sort((a, b) => b.startedAt.compareTo(a.startedAt));
      return List<TaskHistoryEntry>.unmodifiable(entries.take(50));
    } catch (_) {
      return const [];
    }
  }

  Future<void> save(List<TaskHistoryEntry> entries) async {
    if (_isTestDefault) return;
    await _file.parent.create(recursive: true);
    await _file.writeAsString(
      const JsonEncoder.withIndent('  ')
          .convert(entries.take(50).map((entry) => entry.toJson()).toList()),
      encoding: utf8,
      flush: true,
    );
  }
}
