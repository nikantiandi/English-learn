import 'models.dart';
import 'text_utils.dart';

/// 自动整理只用于疑似碎片化的网页，其他来源需用户主动选择。
enum ImportPlan {
  automatic,
  intact,
  manual,
  long,
  overLimit,
  duplicate,
  disabled,
}

enum ArticleOrganizationMode {
  standard('standard', '标准整理', '清理广告与导航噪音、修复断行与标点，保留原文词汇与难度'),
  fragmented('fragmented', '碎片衔接', '按事件脉络重组快讯、采访、视频/播客字幕与图注为连贯段落'),
  layoutOnly('layout_only', '仅修排版', '仅修复硬换行、跨页连字符与页眉页脚，严禁改写原句');

  const ArticleOrganizationMode(this.code, this.label, this.description);

  final String code;
  final String label;
  final String description;
}

enum OrganizationValidationStatus { passed, needsReview, rejected }

class OrganizationValidationResult {
  const OrganizationValidationResult({
    required this.status,
    required this.reasons,
    required this.addedNumbers,
    required this.removedNumbers,
    required this.inputWordCount,
    required this.outputWordCount,
    required this.retainedInputRatio,
    required this.retainedOutputRatio,
  });

  final OrganizationValidationStatus status;
  final List<String> reasons;
  final Set<String> addedNumbers;
  final Set<String> removedNumbers;
  final int inputWordCount;
  final int outputWordCount;
  final double retainedInputRatio;
  final double retainedOutputRatio;

  bool get isPassed => status == OrganizationValidationStatus.passed;
  bool get needsReview => status == OrganizationValidationStatus.needsReview;
  bool get isRejected => status == OrganizationValidationStatus.rejected;
}

class ArticleOrganizationOutcome {
  const ArticleOrganizationOutcome({
    required this.content,
    required this.unchanged,
    required this.mode,
    required this.validation,
    this.fromCache = false,
  });

  final String content;
  final bool unchanged;
  final ArticleOrganizationMode mode;
  final OrganizationValidationResult validation;
  final bool fromCache;
}

class ArticleOrganizationException extends FormatException {
  ArticleOrganizationException(super.message, {required this.validation});

  final OrganizationValidationResult validation;
}

ImportPlan planImport(ArticleImportPreview preview, ReadingSettings settings) {
  final text = preview.content;
  if (text.length > 20000 || preview.wordCount > 3000) {
    return ImportPlan.overLimit;
  }
  if (preview.duplicate != null) return ImportPlan.duplicate;
  if (preview.sourceType != ReadingSourceType.web) return ImportPlan.manual;
  if (!settings.autoOrganizeWeb) return ImportPlan.disabled;
  if (text.length > 10000 || preview.wordCount > 1500) return ImportPlan.long;
  return preview.listBased || looksFragmentedText(text)
      ? ImportPlan.automatic
      : ImportPlan.intact;
}

ArticleOrganizationMode defaultOrganizationMode(ArticleImportPreview preview) {
  if (preview.sourceType == ReadingSourceType.pdf) {
    return ArticleOrganizationMode.layoutOnly;
  }
  if (preview.listBased || looksFragmentedText(preview.content)) {
    return ArticleOrganizationMode.fragmented;
  }
  return ArticleOrganizationMode.standard;
}

final _markup = RegExp(r'^[#>]+\s*');
final _time = RegExp(
  r'^(?:updated |posted |published |at )?\[?\d{1,2}:\d{2}\b|^\d+ (?:minutes?|hours?) ago\b',
  caseSensitive: false,
);
final _speaker = RegExp(
  r'^(?:[A-Z][\w.\x27-]*(?: [A-Z][\w.\x27-]*){0,3}:|[QA][.：])\s+',
);
final _bullet = RegExp(r'^(?:[-*•–]|\d+[.)])\s+');
final _sentenceEnd = RegExp(r'[.!?][”’"\x27)\]]*$');

bool looksFragmentedText(String text) {
  var times = 0, speakers = 0, bullets = 0, fragments = 0, lines = 0;
  for (final raw in text.split('\n')) {
    final line = raw.trim().replaceFirst(_markup, '');
    if (line.isEmpty) continue;
    lines++;
    if (_time.hasMatch(line) && ++times >= 2) return true;
    if (_speaker.hasMatch(line) && ++speakers >= 2) return true;
    if (_bullet.hasMatch(line) && ++bullets >= 3) return true;
    if (!_sentenceEnd.hasMatch(line)) fragments++;
  }
  return (fragments >= 3 && fragments * 2 >= lines) ||
      (lines <= 2 && fragments == lines && countEnglishWords(text) >= 40);
}

final _outerFence = RegExp(r'^```[a-zA-Z0-9_-]*\n([\s\S]*?)\n```$');
final _leadingPreamble = RegExp(
  r'^(?:here\s+is\s+(?:the\s+)?(?:organized|cleaned|revised|formatted)\s+(?:article|text|version)[^\n]*:|organized\s+(?:article|text)[^\n]*:|以下是整理后的[^\n]*[：:])\s*\n\s*\n+([\s\S]+)$',
  caseSensitive: false,
);

/// 轻量清洗模型偶发包裹的外层 Markdown 代码块围栏或单行客套前缀；正文内部不做改动。
String sanitizeOrganizedDraft(String raw) {
  var text = normalizeReadingText(raw);
  final fenceMatch = _outerFence.firstMatch(text);
  if (fenceMatch != null) {
    final inner = fenceMatch.group(1)!.trim();
    if (!inner.contains('```')) {
      text = inner;
    }
  }
  final preambleMatch = _leadingPreamble.firstMatch(text);
  if (preambleMatch != null) {
    final rest = preambleMatch.group(1)!.trim();
    if (rest.isNotEmpty) {
      text = rest;
    }
  }
  return normalizeReadingText(text);
}

final _numberPattern = RegExp(r'\d+(?:[.,:]\d+)*%?');
final _wordPattern = RegExp('[a-z]+');
final _cjkPattern = RegExp(r'[\u4e00-\u9fff]');
final _lineBreakHyphen = RegExp(r'([A-Za-z])-\s*\n\s*([A-Za-z])');

String _sampleValues(Set<String> values, {int max = 4}) {
  final list = values.take(max).toList(growable: false);
  final joined = list.join('、');
  return values.length > max ? '$joined 等' : joined;
}

/// 分级校验整理稿：
/// - `rejected`：空内容、残留代码块、新增原稿不存在的数字、整段翻译成中文、极端缩水或大幅改写。
/// - `needsReview`：合法删除含数字噪音或词数变动较大，保留整理稿并给出诊断原因供用户复核。
/// - `passed`：各项指标均在保守安全范围内。
OrganizationValidationResult evaluateOrganizedDraft(
  String original,
  String draft, {
  ArticleOrganizationMode mode = ArticleOrganizationMode.standard,
}) {
  final beforeNumbers = _numberPattern
      .allMatches(original)
      .map((m) => m[0]!)
      .toSet();
  final afterNumbers = _numberPattern
      .allMatches(draft)
      .map((m) => m[0]!)
      .toSet();
  final addedNumbers = afterNumbers.difference(beforeNumbers);
  final removedNumbers = beforeNumbers.difference(afterNumbers);

  final remaining = <String, int>{};
  var inputWords = 0;
  var outputWords = 0;
  var retained = 0;
  final normalizedOriginalForWords = original.replaceAllMapped(
    _lineBreakHyphen,
    (m) => '${m[1]}${m[2]}',
  );
  for (final match
      in _wordPattern.allMatches(normalizedOriginalForWords.toLowerCase())) {
    final word = match[0]!;
    remaining[word] = (remaining[word] ?? 0) + 1;
    inputWords++;
  }
  for (final match in _wordPattern.allMatches(draft.toLowerCase())) {
    outputWords++;
    final word = match[0]!;
    final available = remaining[word] ?? 0;
    if (available > 0) {
      remaining[word] = available - 1;
      retained++;
    }
  }
  final retainedInputRatio = inputWords == 0 ? 0.0 : retained / inputWords;
  final retainedOutputRatio = outputWords == 0 ? 0.0 : retained / outputWords;

  final origCjkCount = _cjkPattern.allMatches(original).length;
  final draftCjkCount = _cjkPattern.allMatches(draft).length;
  final origNonSpace = original.replaceAll(RegExp(r'\s+'), '').length;
  final draftNonSpace = draft.replaceAll(RegExp(r'\s+'), '').length;
  final origCjkRatio = origNonSpace == 0 ? 0.0 : origCjkCount / origNonSpace;
  final draftCjkRatio =
      draftNonSpace == 0 ? 0.0 : draftCjkCount / draftNonSpace;

  final rejectReasons = <String>[];
  if (draft.trim().isEmpty) {
    rejectReasons.add('AI 返回内容为空');
  }
  if (draft.contains('```')) {
    rejectReasons.add('整理稿包含未清除的 Markdown 代码块');
  }
  if (addedNumbers.isNotEmpty) {
    rejectReasons.add(
      '整理稿出现原稿不存在的数字（${_sampleValues(addedNumbers)}），疑似编造或改写',
    );
  }
  if (draftCjkCount >= 20 && draftCjkRatio >= 0.15 && origCjkRatio < 0.05) {
    rejectReasons.add('整理稿包含大量中文，疑似被翻译而非整理');
  }
  if (rejectReasons.isEmpty &&
      (inputWords == 0 ||
          retainedInputRatio < 0.45 ||
          retainedOutputRatio < 0.55)) {
    final retainedPct = (retainedInputRatio * 100).round();
    rejectReasons.add('整理稿与原稿差异过大（原词保留约 $retainedPct%），疑似被摘要或大幅重写');
  }

  if (rejectReasons.isNotEmpty) {
    return OrganizationValidationResult(
      status: OrganizationValidationStatus.rejected,
      reasons: List<String>.unmodifiable(rejectReasons),
      addedNumbers: Set<String>.unmodifiable(addedNumbers),
      removedNumbers: Set<String>.unmodifiable(removedNumbers),
      inputWordCount: inputWords,
      outputWordCount: outputWords,
      retainedInputRatio: retainedInputRatio,
      retainedOutputRatio: retainedOutputRatio,
    );
  }

  final reviewReasons = <String>[];
  if (removedNumbers.isNotEmpty) {
    reviewReasons.add(
      '移除了 ${removedNumbers.length} 处原稿数字（${_sampleValues(removedNumbers)}），请确认均为页码、序号或广告噪音',
    );
  }
  final minInputRatio = mode == ArticleOrganizationMode.layoutOnly ? 0.88 : 0.75;
  final minOutputRatio =
      mode == ArticleOrganizationMode.layoutOnly ? 0.88 : 0.75;
  if (retainedInputRatio < minInputRatio) {
    final reducedPct = ((1 - retainedInputRatio) * 100).round();
    reviewReasons.add('原词约减少 $reducedPct%，请确认未误删正文');
  }
  if (retainedOutputRatio < minOutputRatio) {
    reviewReasons.add('补充或调整了较多用词，建议在「变更对比」中核对');
  }

  return OrganizationValidationResult(
    status: reviewReasons.isEmpty
        ? OrganizationValidationStatus.passed
        : OrganizationValidationStatus.needsReview,
    reasons: List<String>.unmodifiable(reviewReasons),
    addedNumbers: Set<String>.unmodifiable(addedNumbers),
    removedNumbers: Set<String>.unmodifiable(removedNumbers),
    inputWordCount: inputWords,
    outputWordCount: outputWords,
    retainedInputRatio: retainedInputRatio,
    retainedOutputRatio: retainedOutputRatio,
  );
}

/// 兼容旧调用：严格通过全部保守校验时返回 true。
bool preservesArticle(String original, String draft) =>
    evaluateOrganizedDraft(original, draft).isPassed;
