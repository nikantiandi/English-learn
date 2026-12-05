/// 考研英语真题练习领域模型。
enum ExamType {
  english1('english1', '英语一'),
  english2('english2', '英语二');

  const ExamType(this.code, this.displayName);

  final String code;
  final String displayName;

  static ExamType fromCode(String raw) {
    return ExamType.values.firstWhere(
      (e) => e.code == raw,
      orElse: () => ExamType.english1,
    );
  }
}

enum SectionKind {
  cloze('cloze', '完形填空', true),
  reading('reading', '阅读理解', true),
  partB('partB', '新题型', true),
  translation('translation', '翻译', false),
  writingA('writingA', '小作文', false),
  writingB('writingB', '大作文', false);

  const SectionKind(this.jsonKey, this.displayName, this.isObjective);

  final String jsonKey;
  final String displayName;
  final bool isObjective;

  static SectionKind fromJsonKey(String raw) {
    return SectionKind.values.firstWhere(
      (e) => e.jsonKey == raw,
      orElse: () => SectionKind.reading,
    );
  }
}

enum PartBSubtype {
  gapFilling('gapFilling', '七选五填空'),
  paragraphOrdering('paragraphOrdering', '段落排序'),
  headingMatching('headingMatching', '小标题匹配'),
  informationMatching('informationMatching', '多项对应'),
  trueFalse('trueFalse', '判断正误');

  const PartBSubtype(this.jsonKey, this.displayName);

  final String jsonKey;
  final String displayName;

  static PartBSubtype? fromJsonKey(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    for (final v in PartBSubtype.values) {
      if (v.jsonKey == raw) return v;
    }
    return null;
  }
}

enum AttemptMode {
  fullPaper('fullPaper', '套卷模考'),
  singleUnit('singleUnit', '专项练习'),
  wrongRetry('wrongRetry', '错题重练');

  const AttemptMode(this.code, this.displayName);

  final String code;
  final String displayName;

  static AttemptMode fromCode(String raw) {
    return AttemptMode.values.firstWhere(
      (e) => e.code == raw,
      orElse: () => AttemptMode.fullPaper,
    );
  }
}

enum AttemptStatus {
  inProgress('inProgress'),
  submitted('submitted');

  const AttemptStatus(this.code);

  final String code;

  static AttemptStatus fromCode(String raw) {
    return AttemptStatus.values.firstWhere(
      (e) => e.code == raw,
      orElse: () => AttemptStatus.inProgress,
    );
  }
}

enum TimerMode {
  countdown('countdown', '倒计时'),
  stopwatch('stopwatch', '正计时'),
  none('none', '无计时');

  const TimerMode(this.code, this.displayName);

  final String code;
  final String displayName;

  static TimerMode fromCode(String raw) {
    return TimerMode.values.firstWhere(
      (e) => e.code == raw,
      orElse: () => TimerMode.countdown,
    );
  }
}

enum ScoreSource {
  auto('auto'),
  self('self'),
  ai('ai');

  const ScoreSource(this.code);

  final String code;

  static ScoreSource? fromCode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    for (final v in ScoreSource.values) {
      if (v.code == raw) return v;
    }
    return null;
  }
}

enum WrongEntryStatus {
  active('active', '待攻克'),
  mastered('mastered', '已掌握');

  const WrongEntryStatus(this.code, this.displayName);

  final String code;
  final String displayName;

  static WrongEntryStatus fromCode(String raw) {
    return WrongEntryStatus.values.firstWhere(
      (e) => e.code == raw,
      orElse: () => WrongEntryStatus.active,
    );
  }
}

class KaoyanManifest {
  const KaoyanManifest({
    required this.schemaVersion,
    required this.generatedAt,
    required this.papers,
  });

  final int schemaVersion;
  final DateTime generatedAt;
  final List<ExamPaperSummary> papers;

  factory KaoyanManifest.fromJson(Map<String, dynamic> json) {
    final rawPapers = (json['papers'] as List<dynamic>? ?? const []);
    return KaoyanManifest(
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
      generatedAt: DateTime.tryParse(json['generatedAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      papers: rawPapers
          .map((e) => ExamPaperSummary.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
    );
  }
}

class ExamPaperSummary {
  const ExamPaperSummary({
    required this.paperId,
    required this.examType,
    required this.year,
    required this.title,
    required this.paperAssetPath,
    required this.sourcePdfRelPath,
    this.analysisPdfRelPath,
    required this.hasAnalysisPdf,
    required this.sourceQuality,
    required this.qualityNote,
    required this.objectiveCount,
    required this.objectiveMaxScore,
    required this.subjectiveMaxScore,
    required this.units,
  });

  final String paperId;
  final ExamType examType;
  final int year;
  final String title;
  final String paperAssetPath;
  final String sourcePdfRelPath;
  final String? analysisPdfRelPath;
  final bool hasAnalysisPdf;
  final String sourceQuality;
  final String qualityNote;
  final int objectiveCount;
  final double objectiveMaxScore;
  final double subjectiveMaxScore;
  final List<UnitSummary> units;

  factory ExamPaperSummary.fromJson(Map<String, dynamic> json) {
    final rawUnits = (json['units'] as List<dynamic>? ?? const []);
    return ExamPaperSummary(
      paperId: json['paperId'] as String,
      examType: ExamType.fromCode(json['examType'] as String? ?? 'english1'),
      year: (json['year'] as num).toInt(),
      title: json['title'] as String,
      paperAssetPath: json['paperAssetPath'] as String,
      sourcePdfRelPath: json['sourcePdfRelPath'] as String,
      analysisPdfRelPath: json['analysisPdfRelPath'] as String?,
      hasAnalysisPdf: json['hasAnalysisPdf'] as bool? ?? false,
      sourceQuality: json['sourceQuality'] as String? ?? 'digital',
      qualityNote: json['qualityNote'] as String? ?? '',
      objectiveCount: (json['objectiveCount'] as num?)?.toInt() ?? 45,
      objectiveMaxScore:
          (json['objectiveMaxScore'] as num?)?.toDouble() ?? 60.0,
      subjectiveMaxScore:
          (json['subjectiveMaxScore'] as num?)?.toDouble() ?? 40.0,
      units: rawUnits
          .map((e) => UnitSummary.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
    );
  }
}

class UnitSummary {
  const UnitSummary({
    required this.unitId,
    required this.sectionKind,
    required this.title,
    required this.questionCount,
    required this.maxScore,
    required this.isObjective,
  });

  final String unitId;
  final SectionKind sectionKind;
  final String title;
  final int questionCount;
  final double maxScore;
  final bool isObjective;

  factory UnitSummary.fromJson(Map<String, dynamic> json) {
    return UnitSummary(
      unitId: json['unitId'] as String,
      sectionKind:
          SectionKind.fromJsonKey(json['sectionKind'] as String? ?? 'reading'),
      title: json['title'] as String,
      questionCount: (json['questionCount'] as num?)?.toInt() ?? 0,
      maxScore: (json['maxScore'] as num?)?.toDouble() ?? 0.0,
      isObjective: json['isObjective'] as bool? ?? true,
    );
  }
}

class ExamPaper {
  const ExamPaper({
    required this.schemaVersion,
    required this.paperId,
    required this.examType,
    required this.year,
    required this.title,
    required this.sourceQuality,
    required this.units,
  });

  final int schemaVersion;
  final String paperId;
  final ExamType examType;
  final int year;
  final String title;
  final String sourceQuality;
  final List<PracticeUnit> units;

  PracticeUnit? unitById(String unitId) {
    for (final u in units) {
      if (u.unitId == unitId) return u;
    }
    return null;
  }

  factory ExamPaper.fromJson(Map<String, dynamic> json) {
    final rawUnits = (json['units'] as List<dynamic>? ?? const []);
    return ExamPaper(
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
      paperId: json['paperId'] as String,
      examType: ExamType.fromCode(json['examType'] as String? ?? 'english1'),
      year: (json['year'] as num).toInt(),
      title: json['title'] as String,
      sourceQuality: json['sourceQuality'] as String? ?? 'digital',
      units: rawUnits
          .map((e) => PracticeUnit.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
    );
  }
}

class PracticeUnit {
  const PracticeUnit({
    required this.unitId,
    required this.sectionKind,
    required this.title,
    required this.directions,
    required this.paragraphs,
    this.questions = const [],
    this.partBSubtype,
    this.sequenceSlots = const [],
    this.optionPool = const [],
    this.subjectiveItems = const [],
  });

  final String unitId;
  final SectionKind sectionKind;
  final String title;
  final String directions;
  final List<String> paragraphs;
  final List<ObjectiveQuestion> questions;
  final PartBSubtype? partBSubtype;
  final List<SequenceSlot> sequenceSlots;
  final List<OptionItem> optionPool;
  final List<SubjectiveItem> subjectiveItems;

  bool get isObjective => sectionKind.isObjective;

  factory PracticeUnit.fromJson(Map<String, dynamic> json) {
    final rawParagraphs = (json['paragraphs'] as List<dynamic>? ?? const []);
    final rawQuestions = (json['questions'] as List<dynamic>? ?? const []);
    final rawSlots = (json['sequenceSlots'] as List<dynamic>? ?? const []);
    final rawPool = (json['optionPool'] as List<dynamic>? ?? const []);
    final rawSubj = (json['subjectiveItems'] as List<dynamic>? ?? const []);
    return PracticeUnit(
      unitId: json['unitId'] as String,
      sectionKind:
          SectionKind.fromJsonKey(json['sectionKind'] as String? ?? 'reading'),
      title: json['title'] as String? ?? '',
      directions: json['directions'] as String? ?? '',
      paragraphs: rawParagraphs.map((e) => e.toString()).toList(growable: false),
      questions: rawQuestions
          .map((e) => ObjectiveQuestion.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      partBSubtype: PartBSubtype.fromJsonKey(json['partBSubtype'] as String?),
      sequenceSlots: rawSlots
          .map((e) => SequenceSlot.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      optionPool: rawPool
          .map((e) => OptionItem.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      subjectiveItems: rawSubj
          .map((e) => SubjectiveItem.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
    );
  }
}

class OptionItem {
  const OptionItem({required this.label, required this.text});

  final String label;
  final String text;

  factory OptionItem.fromJson(Map<String, dynamic> json) {
    return OptionItem(
      label: json['label'] as String,
      text: json['text'] as String? ?? '',
    );
  }
}

class ObjectiveQuestion {
  const ObjectiveQuestion({
    required this.number,
    required this.stem,
    required this.options,
    required this.correctOption,
    required this.points,
  });

  final int number;
  final String stem;
  final List<OptionItem> options;
  final String correctOption;
  final double points;

  factory ObjectiveQuestion.fromJson(Map<String, dynamic> json) {
    final rawOpts = (json['options'] as List<dynamic>? ?? const []);
    return ObjectiveQuestion(
      number: (json['number'] as num).toInt(),
      stem: json['stem'] as String? ?? '',
      options: rawOpts
          .map((e) => OptionItem.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      correctOption: json['correctOption'] as String? ?? '',
      points: (json['points'] as num?)?.toDouble() ?? 2.0,
    );
  }
}

class SequenceSlot {
  const SequenceSlot({
    required this.isFixed,
    this.fixedLabel,
    this.questionNumber,
  });

  final bool isFixed;
  final String? fixedLabel;
  final int? questionNumber;

  factory SequenceSlot.fromJson(Map<String, dynamic> json) {
    return SequenceSlot(
      isFixed: json['isFixed'] as bool? ?? false,
      fixedLabel: json['fixedLabel'] as String?,
      questionNumber: (json['questionNumber'] as num?)?.toInt(),
    );
  }
}

class SubjectiveItem {
  const SubjectiveItem({
    required this.number,
    required this.promptText,
    this.wordTargetMin,
    this.wordTargetMax,
    this.imageAssetPath,
    this.visualContext,
    required this.maxScore,
  });

  final int number;
  final String promptText;
  final int? wordTargetMin;
  final int? wordTargetMax;
  final String? imageAssetPath;
  final String? visualContext;
  final double maxScore;

  factory SubjectiveItem.fromJson(Map<String, dynamic> json) {
    return SubjectiveItem(
      number: (json['number'] as num).toInt(),
      promptText: json['promptText'] as String? ?? '',
      wordTargetMin: (json['wordTargetMin'] as num?)?.toInt(),
      wordTargetMax: (json['wordTargetMax'] as num?)?.toInt(),
      imageAssetPath: json['imageAssetPath'] as String?,
      visualContext: json['visualContext'] as String?,
      maxScore: (json['maxScore'] as num?)?.toDouble() ?? 10.0,
    );
  }
}

class PracticeAttempt {
  const PracticeAttempt({
    required this.id,
    required this.mode,
    required this.paperId,
    this.unitId,
    required this.status,
    required this.timerMode,
    this.timeLimitSeconds,
    required this.elapsedSeconds,
    this.objectiveScore,
    required this.objectiveMaxScore,
    this.subjectiveScore,
    required this.subjectiveMaxScore,
    required this.totalObjectiveCount,
    required this.correctObjectiveCount,
    required this.startedAtUtc,
    required this.updatedAtUtc,
    this.submittedAtUtc,
  });

  final int id;
  final AttemptMode mode;
  final String paperId;
  final String? unitId;
  final AttemptStatus status;
  final TimerMode timerMode;
  final int? timeLimitSeconds;
  final int elapsedSeconds;
  final double? objectiveScore;
  final double objectiveMaxScore;
  final double? subjectiveScore;
  final double subjectiveMaxScore;
  final int totalObjectiveCount;
  final int correctObjectiveCount;
  final DateTime startedAtUtc;
  final DateTime updatedAtUtc;
  final DateTime? submittedAtUtc;

  double? get totalScore {
    if (objectiveScore == null && subjectiveScore == null) return null;
    return (objectiveScore ?? 0.0) + (subjectiveScore ?? 0.0);
  }
}

class AttemptAnswer {
  const AttemptAnswer({
    required this.attemptId,
    required this.questionKey,
    required this.unitId,
    required this.answerText,
    required this.isFlagged,
    this.isCorrect,
    this.awardedScore,
    this.scoreSource,
    required this.updatedAtUtc,
  });

  final int attemptId;
  final String questionKey;
  final String unitId;
  final String answerText;
  final bool isFlagged;
  final bool? isCorrect;
  final double? awardedScore;
  final ScoreSource? scoreSource;
  final DateTime updatedAtUtc;
}

class WrongBookEntry {
  const WrongBookEntry({
    required this.questionKey,
    required this.paperId,
    required this.unitId,
    required this.examType,
    required this.year,
    required this.sectionKind,
    required this.questionNumber,
    required this.wrongCount,
    required this.lastWrongAnswer,
    required this.lastWrongAtUtc,
    required this.status,
    this.masteredAtUtc,
    required this.userNote,
  });

  final String questionKey;
  final String paperId;
  final String unitId;
  final ExamType examType;
  final int year;
  final SectionKind sectionKind;
  final int questionNumber;
  final int wrongCount;
  final String lastWrongAnswer;
  final DateTime lastWrongAtUtc;
  final WrongEntryStatus status;
  final DateTime? masteredAtUtc;
  final String userNote;
}

class AiExplanationRecord {
  const AiExplanationRecord({
    required this.cacheKey,
    required this.kind,
    required this.questionKey,
    required this.modelName,
    required this.contentMarkdown,
    this.suggestedScore,
    required this.createdAtUtc,
  });

  final String cacheKey;
  final String kind;
  final String questionKey;
  final String modelName;
  final String contentMarkdown;
  final double? suggestedScore;
  final DateTime createdAtUtc;
}

class PracticeSettings {
  const PracticeSettings({
    this.sourcePdfDir = defaultSourcePdfDir,
    this.defaultExamType = ExamType.english1,
    this.defaultTimerMode = TimerMode.countdown,
    this.readingFontSize = 15.0,
    this.lookupInUnitMode = false,
    this.lookupInReviewMode = true,
  });

  static const String defaultSourcePdfDir = r'D:\5E\历年考研英语真题';

  final String sourcePdfDir;
  final ExamType defaultExamType;
  final TimerMode defaultTimerMode;
  final double readingFontSize;
  final bool lookupInUnitMode;
  final bool lookupInReviewMode;

  PracticeSettings copyWith({
    String? sourcePdfDir,
    ExamType? defaultExamType,
    TimerMode? defaultTimerMode,
    double? readingFontSize,
    bool? lookupInUnitMode,
    bool? lookupInReviewMode,
  }) {
    return PracticeSettings(
      sourcePdfDir: sourcePdfDir ?? this.sourcePdfDir,
      defaultExamType: defaultExamType ?? this.defaultExamType,
      defaultTimerMode: defaultTimerMode ?? this.defaultTimerMode,
      readingFontSize: readingFontSize ?? this.readingFontSize,
      lookupInUnitMode: lookupInUnitMode ?? this.lookupInUnitMode,
      lookupInReviewMode: lookupInReviewMode ?? this.lookupInReviewMode,
    );
  }
}

class SectionAccuracyStat {
  const SectionAccuracyStat({
    required this.sectionKind,
    required this.totalAnswered,
    required this.correctCount,
  });

  final SectionKind sectionKind;
  final int totalAnswered;
  final int correctCount;

  double get accuracy => totalAnswered == 0 ? 0.0 : correctCount / totalAnswered;
}

class PaperProgressSummary {
  const PaperProgressSummary({
    required this.paperId,
    this.latestStatus,
    this.bestObjectiveScore,
    this.bestTotalScore,
    required this.activeWrongCount,
    this.latestAttemptId,
    this.draftAttemptId,
  });

  final String paperId;
  final AttemptStatus? latestStatus;
  final double? bestObjectiveScore;
  final double? bestTotalScore;
  final int activeWrongCount;
  final int? latestAttemptId;
  final int? draftAttemptId;
}
