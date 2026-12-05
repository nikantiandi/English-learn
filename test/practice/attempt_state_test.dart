import 'package:bilisub_studio/practice/domain/attempt_state.dart';
import 'package:bilisub_studio/practice/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 1, 12, 0);

  test('buildQuestionKey and parseQuestionKey round-trip cleanly', () {
    final key = buildQuestionKey('english1_2024', 21);
    expect(key, 'english1_2024:21');
    final parsed = parseQuestionKey(key);
    expect(parsed.paperId, 'english1_2024');
    expect(parsed.questionNumber, 21);
  });

  test('fullPaper creates active entry on wrong/unanswered and reactivates mastered entry', () {
    final existing = {
      'english1_2024:22': WrongBookEntry(
        questionKey: 'english1_2024:22',
        paperId: 'english1_2024',
        unitId: 'reading_1',
        examType: ExamType.english1,
        year: 2024,
        sectionKind: SectionKind.reading,
        questionNumber: 22,
        wrongCount: 2,
        lastWrongAnswer: 'A',
        lastWrongAtUtc: DateTime.utc(2026, 11, 1),
        status: WrongEntryStatus.mastered,
        masteredAtUtc: DateTime.utc(2026, 11, 10),
        userNote: 'old note',
      ),
    };

    final deltas = computeWrongBookDeltas(
      mode: AttemptMode.fullPaper,
      outcomes: const [
        (
          questionKey: 'english1_2024:21',
          paperId: 'english1_2024',
          unitId: 'reading_1',
          examType: ExamType.english1,
          year: 2024,
          sectionKind: SectionKind.reading,
          questionNumber: 21,
          selectedOption: '',
          isCorrect: false,
        ),
        (
          questionKey: 'english1_2024:22',
          paperId: 'english1_2024',
          unitId: 'reading_1',
          examType: ExamType.english1,
          year: 2024,
          sectionKind: SectionKind.reading,
          questionNumber: 22,
          selectedOption: 'D',
          isCorrect: false,
        ),
        (
          questionKey: 'english1_2024:23',
          paperId: 'english1_2024',
          unitId: 'reading_1',
          examType: ExamType.english1,
          year: 2024,
          sectionKind: SectionKind.reading,
          questionNumber: 23,
          selectedOption: 'B',
          isCorrect: true,
        ),
      ],
      existing: existing,
      nowUtc: now,
    );

    expect(deltas.length, 2);
    expect(deltas[0].entry.questionKey, 'english1_2024:21');
    expect(deltas[0].entry.wrongCount, 1);
    expect(deltas[0].entry.status, WrongEntryStatus.active);

    expect(deltas[1].entry.questionKey, 'english1_2024:22');
    expect(deltas[1].entry.wrongCount, 3);
    expect(deltas[1].entry.lastWrongAnswer, 'D');
    expect(deltas[1].entry.status, WrongEntryStatus.active);
    expect(deltas[1].entry.masteredAtUtc, isNull);
    expect(deltas[1].entry.userNote, 'old note');
  });

  test('wrongRetry only updates answered questions and preserves unanswered ones as active', () {
    final existing = {
      'english1_2024:21': WrongBookEntry(
        questionKey: 'english1_2024:21',
        paperId: 'english1_2024',
        unitId: 'reading_1',
        examType: ExamType.english1,
        year: 2024,
        sectionKind: SectionKind.reading,
        questionNumber: 21,
        wrongCount: 1,
        lastWrongAnswer: 'A',
        lastWrongAtUtc: DateTime.utc(2026, 11, 1),
        status: WrongEntryStatus.active,
        userNote: '',
      ),
      'english1_2024:22': WrongBookEntry(
        questionKey: 'english1_2024:22',
        paperId: 'english1_2024',
        unitId: 'reading_1',
        examType: ExamType.english1,
        year: 2024,
        sectionKind: SectionKind.reading,
        questionNumber: 22,
        wrongCount: 2,
        lastWrongAnswer: 'B',
        lastWrongAtUtc: DateTime.utc(2026, 11, 1),
        status: WrongEntryStatus.active,
        userNote: '',
      ),
      'english1_2024:23': WrongBookEntry(
        questionKey: 'english1_2024:23',
        paperId: 'english1_2024',
        unitId: 'reading_1',
        examType: ExamType.english1,
        year: 2024,
        sectionKind: SectionKind.reading,
        questionNumber: 23,
        wrongCount: 1,
        lastWrongAnswer: 'C',
        lastWrongAtUtc: DateTime.utc(2026, 11, 1),
        status: WrongEntryStatus.active,
        userNote: '',
      ),
    };

    final deltas = computeWrongBookDeltas(
      mode: AttemptMode.wrongRetry,
      outcomes: const [
        (
          questionKey: 'english1_2024:21',
          paperId: 'english1_2024',
          unitId: 'reading_1',
          examType: ExamType.english1,
          year: 2024,
          sectionKind: SectionKind.reading,
          questionNumber: 21,
          selectedOption: 'C',
          isCorrect: true,
        ),
        (
          questionKey: 'english1_2024:22',
          paperId: 'english1_2024',
          unitId: 'reading_1',
          examType: ExamType.english1,
          year: 2024,
          sectionKind: SectionKind.reading,
          questionNumber: 22,
          selectedOption: 'D',
          isCorrect: false,
        ),
        (
          questionKey: 'english1_2024:23',
          paperId: 'english1_2024',
          unitId: 'reading_1',
          examType: ExamType.english1,
          year: 2024,
          sectionKind: SectionKind.reading,
          questionNumber: 23,
          selectedOption: '',
          isCorrect: false,
        ),
      ],
      existing: existing,
      nowUtc: now,
    );

    // Unanswered 23 is NOT touched!
    expect(deltas.map((d) => d.entry.questionKey).toList(), [
      'english1_2024:21',
      'english1_2024:22',
    ]);
    expect(deltas[0].entry.status, WrongEntryStatus.mastered);
    expect(deltas[0].entry.masteredAtUtc, now);
    expect(deltas[1].entry.status, WrongEntryStatus.active);
    expect(deltas[1].entry.wrongCount, 3);
  });
}
