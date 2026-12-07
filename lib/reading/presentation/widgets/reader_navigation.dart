import 'reader_toc_panel.dart';

typedef ReaderSearchMatch = ({int paragraphIndex, int occurrenceIndex});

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
