import 'package:bilisub_studio/reading/domain/article_organization.dart';
import 'package:bilisub_studio/reading/domain/article_organization_diff.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

ArticleImportPreview _preview(
  String content, {
  ReadingSourceType sourceType = ReadingSourceType.web,
  bool listBased = false,
}) => ArticleImportPreview(
  title: 'Sample',
  content: content,
  sourceUrl: 'https://example.com/article',
  wordCount: content.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).length,
  difficulty: ArticleDifficulty.intermediate,
  warnings: const [],
  sourceType: sourceType,
  listBased: listBased,
);

void main() {
  group('sanitizeOrganizedDraft', () {
    test('strips outer fenced code blocks while keeping inline backticks', () {
      const raw = '```text\nUse `npm` to install packages.\n\nIt works well.\n```';
      expect(
        sanitizeOrganizedDraft(raw),
        'Use `npm` to install packages.\n\nIt works well.',
      );
    });

    test('strips common single-line AI preamble before blank line', () {
      const enRaw =
          'Here is the organized article:\n\nThe city opened a park today.';
      expect(sanitizeOrganizedDraft(enRaw), 'The city opened a park today.');

      const zhRaw = '以下是整理后的英文正文：\n\nThe city opened a park today.';
      expect(sanitizeOrganizedDraft(zhRaw), 'The city opened a park today.');
    });

    test('keeps stray internal code fences so validation can reject them', () {
      const raw = 'First paragraph.\n\n```python\nprint(1)\n```\n\nSecond.';
      expect(sanitizeOrganizedDraft(raw), contains('```'));
    });
  });

  group('evaluateOrganizedDraft', () {
    test('passes clean reorganization preserving numbers and vocabulary', () {
      const original =
          '10:32 GMT The town opened a new park.\n\n10:45 GMT The mayor spoke at the gate.';
      const draft =
          'At 10:32 GMT, the town opened a new park. At 10:45 GMT, the mayor spoke at the gate.';

      final result = evaluateOrganizedDraft(original, draft);
      expect(result.status, OrganizationValidationStatus.passed);
      expect(result.reasons, isEmpty);
      expect(result.addedNumbers, isEmpty);
      expect(result.removedNumbers, isEmpty);
      expect(preservesArticle(original, draft), isTrue);
    });

    test('marks removed noise numbers as needsReview instead of rejecting', () {
      const original =
          '1. The city council approved the library budget on Monday.\n\n'
          '2. Construction starts next spring across the central district.\n\n'
          '12 comments · Share 42 · Page 3 of 8';
      const draft =
          'The city council approved the library budget on Monday. '
          'Construction starts next spring across the central district.';

      final result = evaluateOrganizedDraft(original, draft);
      expect(result.status, OrganizationValidationStatus.needsReview);
      expect(result.addedNumbers, isEmpty);
      expect(result.removedNumbers, containsAll(['1', '2', '12', '42', '3', '8']));
      expect(result.reasons, isNotEmpty);
      expect(result.reasons.first, contains('数字'));
      expect(preservesArticle(original, draft), isFalse);
    });

    test('rejects simultaneous removed and added numbers (factual rewrite)', () {
      const original =
          '10:32 GMT The town opened a park.\n\n10:45 GMT The mayor spoke.';
      const draft =
          '12:12 GMT The town opened a park.\n\n10:45 GMT The mayor spoke.';

      final result = evaluateOrganizedDraft(original, draft);
      expect(result.status, OrganizationValidationStatus.rejected);
      expect(result.addedNumbers, contains('12:12'));
      expect(result.reasons.join(' '), contains('12:12'));
    });

    test('rejects empty draft, residual fences, Chinese translation, and severe truncation', () {
      const original =
          'The city council approved the new library project after months of public debate and careful review by local residents.';

      expect(
        evaluateOrganizedDraft(original, '').status,
        OrganizationValidationStatus.rejected,
      );
      expect(
        evaluateOrganizedDraft(original, '```text\n$original').status,
        OrganizationValidationStatus.rejected,
      );
      expect(
        evaluateOrganizedDraft(
          original,
          '市议会在经过数月的公开辩论和当地居民的仔细审查后，正式批准了新的图书馆建设项目并公布了详细预算方案。',
        ).status,
        OrganizationValidationStatus.rejected,
      );
      expect(
        evaluateOrganizedDraft(original, 'The council approved it.').status,
        OrganizationValidationStatus.rejected,
      );
    });

    test('applies stricter retention threshold in layoutOnly mode', () {
      const original =
          'one two three four five six seven eight nine ten '
          'eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen twenty';
      // 16 of 20 words retained = 0.80 (passes standard >= 0.75, needsReview in layoutOnly < 0.88)
      const draft =
          'one two three four five six seven eight nine ten '
          'eleven twelve thirteen fourteen fifteen sixteen';

      expect(
        evaluateOrganizedDraft(
          original,
          draft,
          mode: ArticleOrganizationMode.standard,
        ).status,
        OrganizationValidationStatus.passed,
      );
      expect(
        evaluateOrganizedDraft(
          original,
          draft,
          mode: ArticleOrganizationMode.layoutOnly,
        ).status,
        OrganizationValidationStatus.needsReview,
      );
    });

    test('does not penalize PDF cross-line de-hyphenation in layoutOnly mode', () {
      const original =
          'Broken PDF\nline with infor-\nmation and com-\nmunication here.';
      const draft =
          'Broken PDF line with information and communication here.';

      final result = evaluateOrganizedDraft(
        original,
        draft,
        mode: ArticleOrganizationMode.layoutOnly,
      );
      expect(result.status, OrganizationValidationStatus.passed);
      expect(result.reasons, isEmpty);
    });
  });

  group('defaultOrganizationMode', () {
    test('selects layoutOnly for PDF, fragmented for fragmented web, standard otherwise', () {
      expect(
        defaultOrganizationMode(
          _preview('A broken pdf\nline here', sourceType: ReadingSourceType.pdf),
        ),
        ArticleOrganizationMode.layoutOnly,
      );
      expect(
        defaultOrganizationMode(
          _preview(
            '10:32 GMT The town opened a park.\n\n10:45 GMT The mayor spoke.',
            sourceType: ReadingSourceType.web,
          ),
        ),
        ArticleOrganizationMode.fragmented,
      );
      expect(
        defaultOrganizationMode(
          _preview(
            'A clean paragraph.',
            sourceType: ReadingSourceType.web,
            listBased: true,
          ),
        ),
        ArticleOrganizationMode.fragmented,
      );
      expect(
        defaultOrganizationMode(
          _preview(
            'The city opened a library today.\n\nIt welcomes visitors daily.',
            sourceType: ReadingSourceType.web,
          ),
        ),
        ArticleOrganizationMode.standard,
      );
      expect(
        defaultOrganizationMode(
          _preview(
            'The city opened a library today.\n\nIt welcomes visitors daily.',
            sourceType: ReadingSourceType.paste,
          ),
        ),
        ArticleOrganizationMode.standard,
      );
    });
  });

  group('buildOrganizationDiff', () {
    test('classifies unchanged, removed noise, merged fragments, and added paragraphs', () {
      const original =
          'Subscribe to our newsletter for daily deals.\n\n'
          '10:32 GMT The town opened a park.\n\n'
          '10:45 GMT The mayor spoke to visitors.\n\n'
          'The library remains open every weekday.';
      const organized =
          'At 10:32 GMT, the town opened a park. At 10:45 GMT, the mayor spoke to visitors.\n\n'
          'The library remains open every weekday.\n\n'
          'Completely unrelated extra closing sentence.';

      final summary = buildOrganizationDiff(original, organized);
      expect(summary.originalParagraphCount, 4);
      expect(summary.organizedParagraphCount, 3);
      expect(summary.removedParagraphCount, 1);
      expect(summary.modifiedBlockCount, 1);
      expect(summary.addedParagraphCount, 1);

      expect(
        summary.blocks.map((b) => b.kind).toList(),
        [
          OrganizationDiffKind.removed,
          OrganizationDiffKind.modified,
          OrganizationDiffKind.unchanged,
          OrganizationDiffKind.added,
        ],
      );
      expect(summary.blocks[0].originalIndices, [0]);
      expect(summary.blocks[1].originalIndices, [1, 2]);
      expect(summary.blocks[1].organizedIndices, [0]);
      expect(summary.blocks[2].originalIndices, [3]);
      expect(summary.blocks[2].organizedIndices, [1]);
      expect(summary.blocks[3].organizedIndices, [2]);
    });
  });

  group('ReadingSettings.compactAiOrganizeConfirm', () {
    test('defaults to false and round-trips through toValues and fromValues', () {
      const defaults = ReadingSettings();
      expect(defaults.compactAiOrganizeConfirm, isFalse);

      final updated = defaults.copyWith(compactAiOrganizeConfirm: true);
      expect(updated.compactAiOrganizeConfirm, isTrue);

      final restored = ReadingSettings.fromValues(updated.toValues());
      expect(restored.compactAiOrganizeConfirm, isTrue);

      final restoredFalse = ReadingSettings.fromValues(defaults.toValues());
      expect(restoredFalse.compactAiOrganizeConfirm, isFalse);
    });
  });
}
