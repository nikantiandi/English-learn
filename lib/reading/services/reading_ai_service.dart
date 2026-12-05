import 'dart:convert';

import '../../practice/services/practice_ai_service.dart';
import '../domain/reading_guide.dart';

abstract interface class ReadingAiService {
  Future<String> translate(String text);
  Future<String> analyzeSentence(String text);
  Future<String> explainWordInContext({
    required String word,
    required String sentence,
  });
  Future<ReadingArticleGuide> generateArticleGuide({
    required String title,
    required List<String> paragraphs,
  });
  void dispose();
}

class OpenAiReadingAiService implements ReadingAiService {
  OpenAiReadingAiService({required this.delegate});

  final OpenAiPracticeAiService delegate;

  @override
  Future<String> translate(String text) async {
    final content = await delegate.completeText(
      systemPrompt: '你是专业的英语学习助手。请把用户给出的英文准确、自然地翻译成简体中文，保留必要术语，不要添加解释。',
      userPrompt: text,
    );
    return content.trim();
  }

  @override
  Future<String> analyzeSentence(String text) async {
    final content = await delegate.completeText(
      systemPrompt:
          '你是考研英语长难句分析老师。请用简体中文分析句子，按“句子主干、从句与修饰、核心结构、中文直译、学习提示”输出，语言简洁。',
      userPrompt: text,
    );
    return content.trim();
  }

  @override
  Future<String> explainWordInContext({
    required String word,
    required String sentence,
  }) async {
    final content = await delegate.completeText(
      systemPrompt:
          '你是英语阅读精读老师。请结合给出的句子解释英文单词或短语在当前语境中的具体含义，'
          '用 1–2 句简体中文回答，区分字面义与语境义，不要复述整句，也不要添加额外标题。',
      userPrompt: '单词/短语：$word\n所在句子：$sentence',
    );
    return content.trim();
  }

  @override
  Future<ReadingArticleGuide> generateArticleGuide({
    required String title,
    required List<String> paragraphs,
  }) async {
    final numberedParagraphs = [
      for (var i = 0; i < paragraphs.length; i++)
        '第 ${i + 1} 段：${paragraphs[i]}',
    ].join('\n\n');
    final content = await delegate.completeText(
      systemPrompt:
          '你是英语阅读理解与精读教学老师。请根据文章生成中文导读、地道表达和 2–3 道理解自测题。'
          '严格返回一个 JSON 对象，不要 Markdown 代码块或额外说明。'
          '字段为 paragraph_summaries（数组，元素含 paragraph_index、main_idea、structure_role）、'
          'collocations（数组，元素含 phrase、meaning、example）、'
          'questions（数组，元素含 question、options、correct_option_index、answer、explanation）。'
          'paragraph_index 从 0 开始；questions 恰好 2–3 道，options 为 4 个字符串，'
          'correct_option_index 从 0 开始，answer 为正确选项文本，explanation 解释原文依据。',
      userPrompt: '文章标题：$title\n\n$numberedParagraphs',
    );
    return _parseArticleGuide(content);
  }

  ReadingArticleGuide _parseArticleGuide(String content) {
    final stripped = content.trim();
    final candidates = <String>[stripped];
    final fenced = RegExp(r'```(?:json)?\s*([\s\S]*?)```').firstMatch(stripped);
    if (fenced != null) candidates.add(fenced.group(1)!.trim());
    final start = stripped.indexOf('{');
    final end = stripped.lastIndexOf('}');
    if (start >= 0 && end > start) {
      candidates.add(stripped.substring(start, end + 1));
    }
    for (final candidate in candidates) {
      try {
        final decoded = jsonDecode(candidate);
        if (decoded is Map<String, dynamic>) {
          return ReadingArticleGuide.fromJson(decoded);
        }
      } on FormatException {
        continue;
      }
    }
    throw const FormatException('AI 返回的导读格式无效，请重试');
  }

  @override
  void dispose() => delegate.dispose();
}
