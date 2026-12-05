import 'models.dart';

String buildQuestionKey(String paperId, int questionNumber) =>
    '$paperId:$questionNumber';

({String paperId, int questionNumber}) parseQuestionKey(String key) {
  final idx = key.lastIndexOf(':');
  if (idx <= 0 || idx >= key.length - 1) {
    throw FormatException('Invalid questionKey: $key');
  }
  final paperId = key.substring(0, idx);
  final numVal = int.parse(key.substring(idx + 1));
  return (paperId: paperId, questionNumber: numVal);
}

class WrongBookDelta {
  const WrongBookDelta({required this.entry});

  final WrongBookEntry entry;
}

typedef WrongBookOutcomeInput = ({
  String questionKey,
  String paperId,
  String unitId,
  ExamType examType,
  int year,
  SectionKind sectionKind,
  int questionNumber,
  String selectedOption,
  bool isCorrect,
});

/// 根据作答结果计算错题本变更：
/// - 套卷/专项：答错或未作答一律记入错题或累加错次并激活；
/// - 错题重练：仅更新用户实际作答的题目（答对标为已掌握，答错累加错次），未作答题目维持原状。
List<WrongBookDelta> computeWrongBookDeltas({
  required AttemptMode mode,
  required List<WrongBookOutcomeInput> outcomes,
  required Map<String, WrongBookEntry> existing,
  required DateTime nowUtc,
}) {
  final deltas = <WrongBookDelta>[];

  for (final item in outcomes) {
    final prev = existing[item.questionKey];
    if (mode == AttemptMode.wrongRetry) {
      if (item.selectedOption.trim().isEmpty) continue;
      if (item.isCorrect) {
        if (prev != null) {
          deltas.add(
            WrongBookDelta(
              entry: WrongBookEntry(
                questionKey: prev.questionKey,
                paperId: prev.paperId,
                unitId: prev.unitId,
                examType: prev.examType,
                year: prev.year,
                sectionKind: prev.sectionKind,
                questionNumber: prev.questionNumber,
                wrongCount: prev.wrongCount,
                lastWrongAnswer: prev.lastWrongAnswer,
                lastWrongAtUtc: prev.lastWrongAtUtc,
                status: WrongEntryStatus.mastered,
                masteredAtUtc: nowUtc,
                userNote: prev.userNote,
              ),
            ),
          );
        }
        continue;
      }
    } else if (item.isCorrect) {
      continue;
    }

    deltas.add(
      WrongBookDelta(
        entry: WrongBookEntry(
          questionKey: item.questionKey,
          paperId: item.paperId,
          unitId: item.unitId,
          examType: item.examType,
          year: item.year,
          sectionKind: item.sectionKind,
          questionNumber: item.questionNumber,
          wrongCount: (prev?.wrongCount ?? 0) + 1,
          lastWrongAnswer: item.selectedOption,
          lastWrongAtUtc: nowUtc,
          status: WrongEntryStatus.active,
          masteredAtUtc: null,
          userNote: prev?.userNote ?? '',
        ),
      ),
    );
  }

  return deltas;
}
