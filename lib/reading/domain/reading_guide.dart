/// 文章段落主旨与结构角色。
class ReadingParagraphSummary {
  const ReadingParagraphSummary({
    required this.paragraphIndex,
    required this.mainIdea,
    this.structureRole,
  });

  final int paragraphIndex;
  final String mainIdea;
  final String? structureRole;

  factory ReadingParagraphSummary.fromJson(Map<String, dynamic> json) {
    return ReadingParagraphSummary(
      paragraphIndex: (json['paragraph_index'] as num?)?.toInt() ?? 0,
      mainIdea: (json['main_idea'] as String? ?? '').trim(),
      structureRole: (json['structure_role'] as String?)?.trim(),
    );
  }

  Map<String, dynamic> toJson() => {
    'paragraph_index': paragraphIndex,
    'main_idea': mainIdea,
    if (structureRole?.isNotEmpty == true) 'structure_role': structureRole,
  };
}

/// 文章中的高频地道表达。
class ReadingCollocation {
  const ReadingCollocation({
    required this.phrase,
    required this.meaning,
    this.example,
  });

  final String phrase;
  final String meaning;
  final String? example;

  factory ReadingCollocation.fromJson(Map<String, dynamic> json) {
    return ReadingCollocation(
      phrase: (json['phrase'] as String? ?? '').trim(),
      meaning: (json['meaning'] as String? ?? '').trim(),
      example: (json['example'] as String?)?.trim(),
    );
  }

  Map<String, dynamic> toJson() => {
    'phrase': phrase,
    'meaning': meaning,
    if (example?.isNotEmpty == true) 'example': example,
  };
}

/// 阅读理解自测题。
class ReadingComprehensionQuestion {
  const ReadingComprehensionQuestion({
    required this.question,
    required this.options,
    required this.correctOptionIndex,
    required this.answer,
    required this.explanation,
  });

  final String question;
  final List<String> options;
  final int correctOptionIndex;
  final String answer;
  final String explanation;

  factory ReadingComprehensionQuestion.fromJson(Map<String, dynamic> json) {
    final rawIndex = (json['correct_option_index'] as num?)?.toInt() ?? 0;
    final options = (json['options'] as List<dynamic>? ?? const [])
        .map((option) => option.toString().trim())
        .where((option) => option.isNotEmpty)
        .toList(growable: false);
    return ReadingComprehensionQuestion(
      question: (json['question'] as String? ?? '').trim(),
      options: options,
      correctOptionIndex: rawIndex.clamp(
        0,
        options.isEmpty ? 0 : options.length - 1,
      ),
      answer: (json['answer'] as String? ?? '').trim(),
      explanation: (json['explanation'] as String? ?? '').trim(),
    );
  }

  Map<String, dynamic> toJson() => {
    'question': question,
    'options': options,
    'correct_option_index': correctOptionIndex,
    'answer': answer,
    'explanation': explanation,
  };
}

/// 全文导读、表达积累与理解自测结果。
class ReadingArticleGuide {
  const ReadingArticleGuide({
    required this.paragraphSummaries,
    required this.collocations,
    required this.questions,
  });

  final List<ReadingParagraphSummary> paragraphSummaries;
  final List<ReadingCollocation> collocations;
  final List<ReadingComprehensionQuestion> questions;

  bool get isEmpty =>
      paragraphSummaries.isEmpty && collocations.isEmpty && questions.isEmpty;

  factory ReadingArticleGuide.fromJson(Map<String, dynamic> json) {
    final summaries =
        (json['paragraph_summaries'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(ReadingParagraphSummary.fromJson)
            .where((summary) => summary.mainIdea.isNotEmpty)
            .toList(growable: false);
    final collocations = (json['collocations'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ReadingCollocation.fromJson)
        .where((item) => item.phrase.isNotEmpty && item.meaning.isNotEmpty)
        .toList(growable: false);
    final questions = (json['questions'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ReadingComprehensionQuestion.fromJson)
        .where((item) => item.question.isNotEmpty)
        .toList(growable: false);
    return ReadingArticleGuide(
      paragraphSummaries: summaries,
      collocations: collocations,
      questions: questions,
    );
  }

  Map<String, dynamic> toJson() => {
    'paragraph_summaries': [
      for (final summary in paragraphSummaries) summary.toJson(),
    ],
    'collocations': [for (final item in collocations) item.toJson()],
    'questions': [for (final question in questions) question.toJson()],
  };
}
