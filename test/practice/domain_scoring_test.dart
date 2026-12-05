import 'package:bilisub_studio/practice/domain/models.dart';
import 'package:bilisub_studio/practice/domain/scoring.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('sha256Hex', () {
    test('matches standard NIST test vectors', () {
      expect(
        sha256Hex(''),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
      expect(
        sha256Hex('abc'),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
      expect(
        sha256Hex('中文作文测试 essay content'),
        sha256Hex('中文作文测试 essay content'),
      );
    });
  });

  group('rounding and text counters', () {
    test('roundToHalfPoint and clampSubjectiveScore clamp 0..max in 0.5 steps', () {
      expect(roundToHalfPoint(7.24), 7.0);
      expect(roundToHalfPoint(7.25), 7.5);
      expect(roundToHalfPoint(7.74), 7.5);
      expect(roundToHalfPoint(7.75), 8.0);
      expect(clampSubjectiveScore(-2.0, 15.0), 0.0);
      expect(clampSubjectiveScore(18.6, 15.0), 15.0);
      expect(clampSubjectiveScore(13.3, 20.0), 13.5);
    });

    test('countEnglishWords and countChineseChars ignore surrounding whitespace', () {
      expect(countEnglishWords('   '), 0);
      expect(countEnglishWords('Dear Li Ming,\nI am writing to invite you.'), 9);
      expect(countChineseChars('Hello 世界！这是测试123。'), 6);
    });
  });

  group('gradeObjectiveQuestions', () {
    test('scores cloze (0.5), reading (2.0), and partB (2.0) including trueFalse', () {
      final questions = <({String unitId, ObjectiveQuestion question})>[
        (
          unitId: 'cloze',
          question: const ObjectiveQuestion(
            number: 1,
            stem: '',
            options: [OptionItem(label: 'A', text: 'optA')],
            correctOption: 'A',
            points: 0.5,
          ),
        ),
        (
          unitId: 'cloze',
          question: const ObjectiveQuestion(
            number: 2,
            stem: '',
            options: [OptionItem(label: 'B', text: 'optB')],
            correctOption: 'B',
            points: 0.5,
          ),
        ),
        (
          unitId: 'reading_1',
          question: const ObjectiveQuestion(
            number: 21,
            stem: 'Q21',
            options: [OptionItem(label: 'C', text: 'optC')],
            correctOption: 'C',
            points: 2.0,
          ),
        ),
        (
          unitId: 'part_b',
          question: const ObjectiveQuestion(
            number: 41,
            stem: 'Q41',
            options: [],
            correctOption: 'T',
            points: 2.0,
          ),
        ),
      ];

      final result = gradeObjectiveQuestions(
        paperId: 'english2_2010',
        questions: questions,
        answersByQuestionKey: {
          'english2_2010:1': 'a',
          'english2_2010:2': 'C',
          'english2_2010:21': 'C',
          'english2_2010:41': 'T',
        },
      );

      expect(result.earnedScore, 4.5);
      expect(result.maxScore, 5.0);
      expect(result.correctCount, 3);
      expect(result.totalCount, 4);
      expect(result.outcomes[0].isCorrect, isTrue);
      expect(result.outcomes[1].isCorrect, isFalse);
      expect(result.outcomes[3].isCorrect, isTrue);
    });
  });
}
