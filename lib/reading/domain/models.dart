enum ReadingSourceType {
  paste('paste', '粘贴文本'),
  web('web', '在线文章'),
  txt('txt', 'TXT 文件'),
  markdown('markdown', 'Markdown 文件'),
  epub('epub', 'EPUB 电子书'),
  pdf('pdf', 'PDF 文档'),
  transcript('transcript', '精听字幕'),
  practice('practice', '真题文章');

  const ReadingSourceType(this.code, this.label);

  final String code;
  final String label;

  static ReadingSourceType fromCode(String? value) {
    for (final type in values) {
      if (type.code == value) return type;
    }
    return ReadingSourceType.paste;
  }
}

enum ArticleDifficulty { unknown, elementary, intermediate, advanced, expert }

extension ArticleDifficultyLabel on ArticleDifficulty {
  String get label => switch (this) {
    ArticleDifficulty.unknown => '难度待评估',
    ArticleDifficulty.elementary => '基础',
    ArticleDifficulty.intermediate => '中级',
    ArticleDifficulty.advanced => '高级',
    ArticleDifficulty.expert => '挑战',
  };

  String get examLabel => switch (this) {
    ArticleDifficulty.unknown => '待评估',
    ArticleDifficulty.elementary => '四级基础',
    ArticleDifficulty.intermediate => '四级 / 六级',
    ArticleDifficulty.advanced => '六级 / 考研',
    ArticleDifficulty.expert => '考研 / 雅思',
  };

  static ArticleDifficulty fromCode(String? value) {
    for (final difficulty in ArticleDifficulty.values) {
      if (difficulty.name == value) return difficulty;
    }
    return ArticleDifficulty.unknown;
  }
}

class ReadingArticle {
  const ReadingArticle({
    required this.id,
    required this.title,
    required this.content,
    required this.sourceType,
    required this.createdAt,
    required this.updatedAt,
    this.sourceName,
    this.author,
    this.publishedAt,
    this.summary,
    this.siteName,
    this.wordCount = 0,
    this.difficulty = ArticleDifficulty.unknown,
    this.folder,
    this.tags = const [],
    this.deletedAt,
  });

  final String id;
  final String title;
  final String content;
  final ReadingSourceType sourceType;
  final String? sourceName;
  final String? author;
  final DateTime? publishedAt;
  final String? summary;
  final String? siteName;
  final int wordCount;
  final ArticleDifficulty difficulty;
  final String? folder;
  final List<String> tags;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
}

class ReadingDailyStats {
  const ReadingDailyStats({
    required this.date,
    this.activeSeconds = 0,
    this.wordsRead = 0,
    this.articlesCompleted = 0,
    this.updatedAt,
  });

  final DateTime date;
  final int activeSeconds;
  final int wordsRead;
  final int articlesCompleted;
  final DateTime? updatedAt;

  int get activeMinutes => (activeSeconds / 60).floor();
}

class ReadingProgress {
  const ReadingProgress({
    required this.articleId,
    required this.paragraphIndex,
    required this.percent,
    required this.updatedAt,
    this.completedAt,
  });

  final String articleId;
  final int paragraphIndex;
  final double percent;
  final DateTime updatedAt;
  final DateTime? completedAt;

  bool get isCompleted => completedAt != null || percent >= 0.95;
}

class ArticleListItem {
  const ArticleListItem({
    required this.article,
    this.progress,
    this.annotationCount = 0,
    this.savedWordCount = 0,
    this.contentPreview = '',
  });

  final ReadingArticle article;
  final ReadingProgress? progress;
  final int annotationCount;
  final int savedWordCount;
  final String contentPreview;

  String get searchText =>
      '${article.title} ${article.author ?? ''} ${article.siteName ?? ''} '
              '${article.folder ?? ''} ${article.tags.join(' ')} '
              '${article.summary ?? ''} $contentPreview'
          .toLowerCase();

  bool get isStarted => progress != null && progress!.percent > 0;
  bool get isCompleted => progress?.isCompleted ?? false;
  double get percent => progress?.percent ?? 0;
  DateTime get lastReadAt => progress?.updatedAt ?? article.updatedAt;
}

enum ReadingAnnotationKind {
  bookmark('bookmark', '书签'),
  note('note', '笔记'),
  phrase('phrase', '短语/句子');

  const ReadingAnnotationKind(this.code, this.label);

  final String code;
  final String label;

  static ReadingAnnotationKind fromCode(String? value) {
    for (final kind in values) {
      if (kind.code == value) return kind;
    }
    return ReadingAnnotationKind.note;
  }
}

class ReadingAnnotation {
  const ReadingAnnotation({
    required this.id,
    required this.articleId,
    required this.paragraphIndex,
    required this.kind,
    required this.createdAt,
    required this.updatedAt,
    this.selectedText,
    this.note,
    this.meaning,
    this.startOffset,
    this.endOffset,
  });

  final String id;
  final String articleId;
  final int paragraphIndex;
  final ReadingAnnotationKind kind;
  final String? selectedText;
  final String? note;
  final String? meaning;
  final int? startOffset;
  final int? endOffset;
  final DateTime createdAt;
  final DateTime updatedAt;
}

enum SavedWordSourceType {
  reading('reading', '文本阅读'),
  listening('listening', '听力精听'),
  practice('practice', '考研练习');

  const SavedWordSourceType(this.code, this.label);

  final String code;
  final String label;

  static SavedWordSourceType fromCode(String? value) {
    for (final type in values) {
      if (type.code == value) return type;
    }
    return SavedWordSourceType.reading;
  }
}

class SavedWordContext {
  const SavedWordContext({
    required this.id,
    this.articleId,
    this.sourceType = SavedWordSourceType.reading,
    this.sourceId,
    this.sourceTitle,
    required this.lemma,
    required this.definition,
    required this.sentence,
    this.sentenceTranslation,
    this.paragraphIndex = 0,
    required this.createdAt,
    this.wordId,
    this.pronunciation,
    this.contextMeaning,
    this.note,
  });

  final String id;
  final String? articleId;
  final SavedWordSourceType sourceType;
  final String? sourceId;
  final String? sourceTitle;
  final String? wordId;
  final String lemma;
  final String definition;
  final String? pronunciation;
  final String? contextMeaning;
  final String? note;
  final String sentence;
  final String? sentenceTranslation;
  final int paragraphIndex;
  final DateTime createdAt;

  String get effectiveSourceId {
    final explicit = sourceId?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    final article = articleId?.trim();
    if (article != null && article.isNotEmpty) return article;
    return id;
  }
}

class SavedWordEntry {
  const SavedWordEntry({
    this.article,
    required this.word,
    this.occurrenceCount = 1,
  });

  final ArticleListItem? article;
  final SavedWordContext word;
  final int occurrenceCount;

  SavedWordSourceType get sourceType => word.sourceType;

  String get sourceTitle {
    final articleTitle = article?.article.title.trim();
    if (articleTitle != null && articleTitle.isNotEmpty) return articleTitle;
    final explicit = word.sourceTitle?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    return word.sourceType.label;
  }

  String get sourceScopeKey =>
      article != null ? 'reading:${article!.article.id}' : '${word.sourceType.code}:${word.effectiveSourceId}';
}

class SavedAnnotationEntry {
  const SavedAnnotationEntry({required this.article, required this.annotation});

  final ArticleListItem article;
  final ReadingAnnotation annotation;
}

enum ReadingFont { system, serif, sans }

extension ReadingFontLabel on ReadingFont {
  String get label => switch (this) {
    ReadingFont.system => '系统字体',
    ReadingFont.serif => '衬线字体',
    ReadingFont.sans => '无衬线字体',
  };

  String get fontFamily => switch (this) {
    ReadingFont.system => 'Microsoft YaHei UI',
    ReadingFont.serif => 'Georgia',
    ReadingFont.sans => 'Segoe UI',
  };

  static ReadingFont fromName(String? value) {
    for (final font in ReadingFont.values) {
      if (font.name == value) return font;
    }
    return ReadingFont.system;
  }
}

enum ReadingPageTheme { paper, white, dark }

extension ReadingPageThemeLabel on ReadingPageTheme {
  String get label => switch (this) {
    ReadingPageTheme.paper => '纸色',
    ReadingPageTheme.white => '纯白',
    ReadingPageTheme.dark => '深色',
  };

  static ReadingPageTheme fromName(String? value) {
    for (final theme in ReadingPageTheme.values) {
      if (theme.name == value) return theme;
    }
    return ReadingPageTheme.paper;
  }
}

class ArticleImportPreview {
  const ArticleImportPreview({
    required this.title,
    required this.content,
    required this.sourceUrl,
    required this.wordCount,
    required this.difficulty,
    required this.warnings,
    this.listBased = false,
    this.author,
    this.publishedAt,
    this.summary,
    this.siteName,
    this.duplicate,
    this.sourceType = ReadingSourceType.web,
    this.sourceName,
    this.folder,
    this.tags = const [],
  });

  final String title;
  final String content;
  final String sourceUrl;
  final int wordCount;
  final ArticleDifficulty difficulty;
  final List<String> warnings;
  final bool listBased;
  final String? author;
  final DateTime? publishedAt;
  final String? summary;
  final String? siteName;
  final ReadingArticle? duplicate;
  final ReadingSourceType sourceType;
  final String? sourceName;
  final String? folder;
  final List<String> tags;
}

enum ArticleImportAction { cancel, import, openExisting }

class ArticleImportResult {
  const ArticleImportResult({
    required this.action,
    required this.title,
    required this.content,
  });

  final ArticleImportAction action;
  final String title;
  final String content;
}

class ReadingSettings {
  const ReadingSettings({
    this.fontSize = 17,
    this.lineHeight = 1.8,
    this.contentWidth = 760,
    this.lookupEnabled = true,
    this.font = ReadingFont.system,
    this.pageTheme = ReadingPageTheme.paper,
    this.focusMode = false,
    this.highlightSavedWords = true,
    this.autoOrganizeWeb = true,
    this.compactAiOrganizeConfirm = false,
    this.bilingualMode = false,
    this.toolsPanelWidth = 380,
    this.ttsRate = 1.0,
  });

  final double fontSize;
  final double lineHeight;
  final double contentWidth;
  final bool lookupEnabled;
  final ReadingFont font;
  final ReadingPageTheme pageTheme;
  final bool focusMode;
  final bool highlightSavedWords;
  final bool autoOrganizeWeb;
  final bool compactAiOrganizeConfirm;
  final bool bilingualMode;
  final double toolsPanelWidth;
  final double ttsRate;

  ReadingSettings copyWith({
    double? fontSize,
    double? lineHeight,
    double? contentWidth,
    bool? lookupEnabled,
    ReadingFont? font,
    ReadingPageTheme? pageTheme,
    bool? focusMode,
    bool? highlightSavedWords,
    bool? autoOrganizeWeb,
    bool? compactAiOrganizeConfirm,
    bool? bilingualMode,
    double? toolsPanelWidth,
    double? ttsRate,
  }) {
    return ReadingSettings(
      fontSize: fontSize ?? this.fontSize,
      lineHeight: lineHeight ?? this.lineHeight,
      contentWidth: contentWidth ?? this.contentWidth,
      lookupEnabled: lookupEnabled ?? this.lookupEnabled,
      font: font ?? this.font,
      pageTheme: pageTheme ?? this.pageTheme,
      focusMode: focusMode ?? this.focusMode,
      highlightSavedWords: highlightSavedWords ?? this.highlightSavedWords,
      autoOrganizeWeb: autoOrganizeWeb ?? this.autoOrganizeWeb,
      compactAiOrganizeConfirm:
          compactAiOrganizeConfirm ?? this.compactAiOrganizeConfirm,
      bilingualMode: bilingualMode ?? this.bilingualMode,
      toolsPanelWidth: toolsPanelWidth ?? this.toolsPanelWidth,
      ttsRate: ttsRate ?? this.ttsRate,
    );
  }

  Map<String, String> toValues() => {
    'font_size': fontSize.toString(),
    'line_height': lineHeight.toString(),
    'content_width': contentWidth.toString(),
    'lookup_enabled': lookupEnabled.toString(),
    'font_family': font.name,
    'page_theme': pageTheme.name,
    'focus_mode': focusMode.toString(),
    'highlight_saved_words': highlightSavedWords.toString(),
    'auto_organize_web': autoOrganizeWeb.toString(),
    'compact_ai_organize_confirm': compactAiOrganizeConfirm.toString(),
    'bilingual_mode': bilingualMode.toString(),
    'tools_panel_width': toolsPanelWidth.toString(),
    'tts_rate': ttsRate.toString(),
  };

  static ReadingSettings fromValues(Map<String, String> values) {
    double readDouble(String key, double fallback) =>
        double.tryParse(values[key] ?? '') ?? fallback;
    return ReadingSettings(
      fontSize: readDouble('font_size', 17).clamp(13, 24).toDouble(),
      lineHeight: readDouble('line_height', 1.8).clamp(1.3, 2.4).toDouble(),
      contentWidth: readDouble('content_width', 760).clamp(560, 920).toDouble(),
      lookupEnabled: values['lookup_enabled'] != 'false',
      font: ReadingFontLabel.fromName(values['font_family']),
      pageTheme: ReadingPageThemeLabel.fromName(values['page_theme']),
      focusMode: values['focus_mode'] == 'true',
      highlightSavedWords: values['highlight_saved_words'] != 'false',
      autoOrganizeWeb: values['auto_organize_web'] != 'false',
      compactAiOrganizeConfirm:
          values['compact_ai_organize_confirm'] == 'true',
      bilingualMode: values['bilingual_mode'] == 'true',
      toolsPanelWidth: readDouble(
        'tools_panel_width',
        380,
      ).clamp(300, 560).toDouble(),
      ttsRate: readDouble('tts_rate', 1.0).clamp(0.6, 1.8).toDouble(),
    );
  }
}
