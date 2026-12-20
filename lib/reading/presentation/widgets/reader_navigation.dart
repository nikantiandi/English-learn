import 'dart:math' as math;

import 'reader_toc_panel.dart';

typedef ReaderSearchMatch = ({int paragraphIndex, int occurrenceIndex});

/// 根据视口上半区阅读锚点与可视占比计算当前聚焦段落，避免上一段末尾残留一行仍占焦点。
int resolveFocusedParagraphIndex({
  required double viewportTop,
  required double viewportHeight,
  required Map<int, double> offsets,
  required Map<int, double> extents,
  required int fallback,
}) {
  if (offsets.isEmpty || extents.isEmpty) return fallback;
  final effectiveHeight = viewportHeight > 0 ? viewportHeight : 0.0;
  final anchorY = viewportTop + math.min(120.0, effectiveHeight * 0.25);
  final viewportBottom = viewportTop + effectiveHeight;

  final indices = offsets.keys.toList()..sort();
  if (viewportTop <= 0.5) {
    for (final index in indices) {
      final offset = offsets[index];
      final extent = extents[index];
      if (offset == null || extent == null || extent <= 0) continue;
      if (offset < viewportBottom && offset + extent > viewportTop) {
        return index;
      }
    }
  }

  for (final index in indices) {
    final offset = offsets[index];
    final extent = extents[index];
    if (offset == null || extent == null || extent <= 0) continue;
    if (offset <= anchorY && offset + extent > anchorY) {
      return index;
    }
  }

  for (final index in indices) {
    final offset = offsets[index];
    final extent = extents[index];
    if (offset == null || extent == null || extent <= 0) continue;
    if (offset >= anchorY && offset < viewportBottom) {
      return index;
    }
  }

  int? bestIndex;
  var bestOverlap = 0.0;
  for (final index in indices) {
    final offset = offsets[index];
    final extent = extents[index];
    if (offset == null || extent == null || extent <= 0) continue;
    final overlapStart = math.max(offset, viewportTop);
    final overlapEnd = math.min(offset + extent, viewportBottom);
    final overlap = overlapEnd - overlapStart;
    if (overlap > bestOverlap) {
      bestOverlap = overlap;
      bestIndex = index;
    }
  }
  return bestIndex ?? fallback;
}

List<ReaderSearchMatch> findReaderSearchMatches(
  List<String> paragraphs,
  String query,
) {
  final matches = <ReaderSearchMatch>[];
  if (query.isEmpty) return matches;
  final needle = query.toLowerCase();
  for (
    var paragraphIndex = 0;
    paragraphIndex < paragraphs.length;
    paragraphIndex++
  ) {
    final source = paragraphs[paragraphIndex].toLowerCase();
    var offset = 0;
    var occurrenceIndex = 0;
    while (true) {
      final start = source.indexOf(needle, offset);
      if (start < 0) break;
      matches.add((
        paragraphIndex: paragraphIndex,
        occurrenceIndex: occurrenceIndex,
      ));
      occurrenceIndex++;
      offset = start + needle.length;
    }
  }
  return matches;
}

List<ReaderTocEntry> buildReaderTocEntries(List<String> paragraphs) {
  final entries = <ReaderTocEntry>[];
  final headingPattern = RegExp(r'^\s{0,3}(#{1,4})\s+(.+)$');
  for (
    var paragraphIndex = 0;
    paragraphIndex < paragraphs.length;
    paragraphIndex++
  ) {
    for (final line in paragraphs[paragraphIndex].split('\n')) {
      final match = headingPattern.firstMatch(line);
      if (match == null) continue;
      final title = match.group(2)!.trim();
      if (title.isNotEmpty) {
        entries.add(
          ReaderTocEntry(
            paragraphIndex: paragraphIndex,
            title: title,
            level: match.group(1)!.length,
          ),
        );
      }
    }
  }
  return List<ReaderTocEntry>.unmodifiable(entries);
}
