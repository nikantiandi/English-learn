import 'dart:convert';
import 'dart:io';

import 'package:bilisub_studio/practice/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('parses generated manifest.json and all 34 real Kaoyan papers', () async {
    final root = Directory.current.path;
    final manifestFile = File(p.join(root, 'assets', 'practice', 'kaoyan', 'manifest.json'));
    expect(manifestFile.existsSync(), isTrue);

    final manifest = KaoyanManifest.fromJson(
      jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>,
    );
    expect(manifest.papers.length, 34);

    for (final summary in manifest.papers) {
      expect(summary.units.length, 9);
      expect(summary.objectiveCount, 45);
      expect(summary.objectiveMaxScore, 60.0);
      expect(summary.subjectiveMaxScore, 40.0);

      final paperFile = File(p.join(root, summary.paperAssetPath));
      expect(paperFile.existsSync(), isTrue, reason: 'Missing ${summary.paperAssetPath}');
      final paper = ExamPaper.fromJson(
        jsonDecode(await paperFile.readAsString()) as Map<String, dynamic>,
      );

      expect(paper.paperId, summary.paperId);
      expect(paper.units.length, 9);

      final objTotal = paper.units
          .expand((u) => u.questions)
          .fold<double>(0, (sum, q) => sum + q.points);
      final subjTotal = paper.units
          .expand((u) => u.subjectiveItems)
          .fold<double>(0, (sum, s) => sum + s.maxScore);
      expect(objTotal, 60.0, reason: '${paper.paperId} objective points');
      expect(subjTotal, 40.0, reason: '${paper.paperId} subjective points');

      for (final unit in paper.units) {
        if (unit.sectionKind == SectionKind.cloze) {
          final text = unit.paragraphs.join('\n');
          final blanks = RegExp(r'\[\[(\d+)\]\]')
              .allMatches(text)
              .map((m) => int.parse(m.group(1)!))
              .toList();
          expect(
            blanks,
            List<int>.generate(20, (i) => i + 1),
            reason: '${paper.paperId} cloze blanks must be unique 1..20 in order',
          );
        } else if (unit.sectionKind == SectionKind.partB &&
            unit.partBSubtype == PartBSubtype.gapFilling) {
          final text = unit.paragraphs.join('\n');
          final blanks = RegExp(r'\[\[(\d+)\]\]')
              .allMatches(text)
              .map((m) => int.parse(m.group(1)!))
              .toList();
          expect(
            blanks,
            [41, 42, 43, 44, 45],
            reason: '${paper.paperId} gapFilling blanks must be unique 41..45 in order',
          );
        }
        for (final item in unit.subjectiveItems) {
          if (item.imageAssetPath != null) {
            final imgFile = File(p.join(root, item.imageAssetPath!));
            expect(imgFile.existsSync(), isTrue, reason: 'Missing ${item.imageAssetPath}');
          }
        }
      }
    }
  });
}
