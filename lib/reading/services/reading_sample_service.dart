import 'dart:convert';

import 'package:flutter/services.dart';

import '../domain/models.dart';

class ReadingSample {
  const ReadingSample({
    required this.id,
    required this.title,
    required this.content,
    required this.difficulty,
    required this.folder,
    required this.tags,
  });

  final String id;
  final String title;
  final String content;
  final ArticleDifficulty difficulty;
  final String folder;
  final List<String> tags;
}

class ReadingSampleService {
  ReadingSampleService({Future<String> Function(String assetPath)? loadString})
    : _loadString = loadString ?? rootBundle.loadString;

  final Future<String> Function(String assetPath) _loadString;

  Future<List<ReadingSample>> loadSamples() async {
    final raw = await _loadString('assets/reading/samples/manifest.json');
    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      throw const FormatException('示范文章清单格式无效');
    }
    final samples = <ReadingSample>[];
    for (final entry in decoded) {
      if (entry is! Map) continue;
      final id = entry['id']?.toString().trim() ?? '';
      final file = entry['file']?.toString().trim() ?? '';
      if (id.isEmpty || file.isEmpty) continue;
      final content = await _loadString('assets/reading/samples/$file');
      samples.add(
        ReadingSample(
          id: id,
          title: entry['title']?.toString().trim() ?? id,
          content: content,
          difficulty: ArticleDifficultyLabel.fromCode(
            entry['difficulty']?.toString(),
          ),
          folder: entry['folder']?.toString().trim() ?? '示范文章',
          tags: (entry['tags'] as List<dynamic>? ?? const [])
              .map((tag) => tag.toString().trim())
              .where((tag) => tag.isNotEmpty)
              .toList(growable: false),
        ),
      );
    }
    return List<ReadingSample>.unmodifiable(samples);
  }
}
