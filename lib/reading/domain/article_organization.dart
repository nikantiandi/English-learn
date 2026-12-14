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

ImportPlan planImport(ArticleImportPreview preview, ReadingSettings settings) {
  final text = preview.content;
  if (text.length > 20000 || preview.wordCount > 3000) {
    return ImportPlan.overLimit;
  }
  if (preview.duplicate != null) return ImportPlan.duplicate;
  if (preview.sourceType != ReadingSourceType.web) return ImportPlan.manual;
  if (!settings.autoOrganizeWeb) return ImportPlan.disabled;
  if (text.length > 10000 || preview.wordCount > 1500) return ImportPlan.long;
  return preview.listBased || _looksFragmented(text)
      ? ImportPlan.automatic
      : ImportPlan.intact;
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

bool _looksFragmented(String text) {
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

/// 保守拦截摘要、翻译、数字增删等明显偏差；词频重合不能代替事实核查。
bool preservesArticle(String original, String draft) {
  if (draft.isEmpty || draft.contains('```')) return false;
  final numbers = RegExp(r'\d+(?:[.,:]\d+)*%?');
  Set<String> values(String text) =>
      numbers.allMatches(text).map((m) => m[0]!).toSet();
  final before = values(original);
  final after = values(draft);
  if (before.length != after.length || !after.containsAll(before)) return false;

  final words = RegExp('[a-z]+');
  final remaining = <String, int>{};
  var input = 0, output = 0, retained = 0;
  for (final match in words.allMatches(original.toLowerCase())) {
    final word = match[0]!;
    remaining[word] = (remaining[word] ?? 0) + 1;
    input++;
  }
  for (final match in words.allMatches(draft.toLowerCase())) {
    output++;
    final word = match[0]!;
    final available = remaining[word] ?? 0;
    if (available > 0) {
      remaining[word] = available - 1;
      retained++;
    }
  }
  return input > 0 && retained >= input * 0.75 && retained >= output * 0.75;
}
