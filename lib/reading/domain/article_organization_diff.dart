import 'text_utils.dart';

enum OrganizationDiffKind { unchanged, removed, modified, added }

class OrganizationDiffBlock {
  const OrganizationDiffBlock({
    required this.kind,
    this.originalParagraphs = const [],
    this.organizedParagraphs = const [],
    this.originalIndices = const [],
    this.organizedIndices = const [],
  });

  final OrganizationDiffKind kind;
  final List<String> originalParagraphs;
  final List<String> organizedParagraphs;
  final List<int> originalIndices;
  final List<int> organizedIndices;
}

class OrganizationDiffSummary {
  const OrganizationDiffSummary({
    required this.blocks,
    required this.originalParagraphCount,
    required this.organizedParagraphCount,
    required this.originalWordCount,
    required this.organizedWordCount,
    required this.removedParagraphCount,
    required this.modifiedBlockCount,
    required this.addedParagraphCount,
  });

  final List<OrganizationDiffBlock> blocks;
  final int originalParagraphCount;
  final int organizedParagraphCount;
  final int originalWordCount;
  final int organizedWordCount;
  final int removedParagraphCount;
  final int modifiedBlockCount;
  final int addedParagraphCount;

  int get wordDelta => organizedWordCount - originalWordCount;

  double get wordDeltaPercent =>
      originalWordCount == 0 ? 0 : (wordDelta / originalWordCount) * 100;
}

final _diffWordPattern = RegExp('[a-z0-9]+');

String _normParagraphKey(String text) {
  return text
      .trim()
      .replaceAll('’', "'")
      .replaceAll('‘', "'")
      .replaceAll('“', '"')
      .replaceAll('”', '"')
      .replaceAll('–', '-')
      .replaceAll('—', '-')
      .replaceAll(RegExp(r'\s+'), ' ');
}

Map<String, int> _wordBag(Iterable<String> paragraphs) {
  final bag = <String, int>{};
  for (final paragraph in paragraphs) {
    for (final match in _diffWordPattern.allMatches(paragraph.toLowerCase())) {
      final token = match[0]!;
      bag[token] = (bag[token] ?? 0) + 1;
    }
  }
  return bag;
}

double _overlapRatio(String paragraph, Map<String, int> targetBag) {
  var total = 0;
  var matched = 0;
  final remaining = Map<String, int>.from(targetBag);
  for (final match in _diffWordPattern.allMatches(paragraph.toLowerCase())) {
    total++;
    final token = match[0]!;
    final count = remaining[token] ?? 0;
    if (count > 0) {
      remaining[token] = count - 1;
      matched++;
    }
  }
  if (total == 0) return 0;
  return matched / total;
}

List<(int, int)> _lcsAnchors(List<String> a, List<String> b) {
  final m = a.length;
  final n = b.length;
  final dp = List.generate(m + 1, (_) => List<int>.filled(n + 1, 0));
  for (var i = m - 1; i >= 0; i--) {
    for (var j = n - 1; j >= 0; j--) {
      if (a[i] == b[j]) {
        dp[i][j] = dp[i + 1][j + 1] + 1;
      } else {
        final down = dp[i + 1][j];
        final right = dp[i][j + 1];
        dp[i][j] = down >= right ? down : right;
      }
    }
  }
  final anchors = <(int, int)>[];
  var i = 0;
  var j = 0;
  while (i < m && j < n) {
    if (a[i] == b[j]) {
      anchors.add((i, j));
      i++;
      j++;
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      i++;
    } else {
      j++;
    }
  }
  return anchors;
}

/// 生成段落级变更对比视图数据，突出被删噪音、合并调整与新增段落。
OrganizationDiffSummary buildOrganizationDiff(
  String original,
  String organized,
) {
  final origParagraphs = splitReadingParagraphs(original);
  final orgParagraphs = splitReadingParagraphs(organized);
  final origKeys = [for (final p in origParagraphs) _normParagraphKey(p)];
  final orgKeys = [for (final p in orgParagraphs) _normParagraphKey(p)];
  final anchors = _lcsAnchors(origKeys, orgKeys);

  final blocks = <OrganizationDiffBlock>[];
  var removedCount = 0;
  var modifiedCount = 0;
  var addedCount = 0;

  void emitGap(int origStart, int origEnd, int orgStart, int orgEnd) {
    final origIndices = [for (var i = origStart; i < origEnd; i++) i];
    final orgIndices = [for (var j = orgStart; j < orgEnd; j++) j];
    if (origIndices.isEmpty && orgIndices.isEmpty) return;

    if (orgIndices.isEmpty) {
      for (final i in origIndices) {
        blocks.add(
          OrganizationDiffBlock(
            kind: OrganizationDiffKind.removed,
            originalParagraphs: [origParagraphs[i]],
            originalIndices: [i],
          ),
        );
        removedCount++;
      }
      return;
    }

    if (origIndices.isEmpty) {
      for (final j in orgIndices) {
        blocks.add(
          OrganizationDiffBlock(
            kind: OrganizationDiffKind.added,
            organizedParagraphs: [orgParagraphs[j]],
            organizedIndices: [j],
          ),
        );
        addedCount++;
      }
      return;
    }

    final orgSliceBag = _wordBag([for (final j in orgIndices) orgParagraphs[j]]);
    final removedOrig = <int>[];
    final keptOrig = <int>[];
    for (final i in origIndices) {
      if (_overlapRatio(origParagraphs[i], orgSliceBag) < 0.35) {
        removedOrig.add(i);
      } else {
        keptOrig.add(i);
      }
    }

    final keptOrigBag = _wordBag([for (final i in keptOrig) origParagraphs[i]]);
    final addedOrg = <int>[];
    final keptOrg = <int>[];
    for (final j in orgIndices) {
      if (keptOrig.isEmpty ||
          _overlapRatio(orgParagraphs[j], keptOrigBag) < 0.25) {
        addedOrg.add(j);
      } else {
        keptOrg.add(j);
      }
    }

    for (final i in removedOrig) {
      blocks.add(
        OrganizationDiffBlock(
          kind: OrganizationDiffKind.removed,
          originalParagraphs: [origParagraphs[i]],
          originalIndices: [i],
        ),
      );
      removedCount++;
    }

    if (keptOrig.isNotEmpty && keptOrg.isNotEmpty) {
      blocks.add(
        OrganizationDiffBlock(
          kind: OrganizationDiffKind.modified,
          originalParagraphs: [for (final i in keptOrig) origParagraphs[i]],
          organizedParagraphs: [for (final j in keptOrg) orgParagraphs[j]],
          originalIndices: keptOrig,
          organizedIndices: keptOrg,
        ),
      );
      modifiedCount++;
    } else {
      for (final i in keptOrig) {
        blocks.add(
          OrganizationDiffBlock(
            kind: OrganizationDiffKind.removed,
            originalParagraphs: [origParagraphs[i]],
            originalIndices: [i],
          ),
        );
        removedCount++;
      }
      for (final j in keptOrg) {
        blocks.add(
          OrganizationDiffBlock(
            kind: OrganizationDiffKind.added,
            organizedParagraphs: [orgParagraphs[j]],
            organizedIndices: [j],
          ),
        );
        addedCount++;
      }
    }

    for (final j in addedOrg) {
      blocks.add(
        OrganizationDiffBlock(
          kind: OrganizationDiffKind.added,
          organizedParagraphs: [orgParagraphs[j]],
          organizedIndices: [j],
        ),
      );
      addedCount++;
    }
  }

  var origCursor = 0;
  var orgCursor = 0;
  for (final (origAnchor, orgAnchor) in anchors) {
    emitGap(origCursor, origAnchor, orgCursor, orgAnchor);
    blocks.add(
      OrganizationDiffBlock(
        kind: OrganizationDiffKind.unchanged,
        originalParagraphs: [origParagraphs[origAnchor]],
        organizedParagraphs: [orgParagraphs[orgAnchor]],
        originalIndices: [origAnchor],
        organizedIndices: [orgAnchor],
      ),
    );
    origCursor = origAnchor + 1;
    orgCursor = orgAnchor + 1;
  }
  emitGap(origCursor, origParagraphs.length, orgCursor, orgParagraphs.length);

  return OrganizationDiffSummary(
    blocks: List<OrganizationDiffBlock>.unmodifiable(blocks),
    originalParagraphCount: origParagraphs.length,
    organizedParagraphCount: orgParagraphs.length,
    originalWordCount: countEnglishWords(original),
    organizedWordCount: countEnglishWords(organized),
    removedParagraphCount: removedCount,
    modifiedBlockCount: modifiedCount,
    addedParagraphCount: addedCount,
  );
}
