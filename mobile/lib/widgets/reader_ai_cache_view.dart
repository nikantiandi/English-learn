import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../theme/mobile_theme.dart';

/// Structured read-only renderer for PC-synced AI study cache entries.
class ReaderAiCacheView extends StatelessWidget {
  const ReaderAiCacheView({
    super.key,
    required this.aiCache,
    required this.paragraphs,
    required this.palette,
    required this.onJumpToParagraph,
  });

  final List<MobileAiCacheEntry> aiCache;
  final List<String> paragraphs;
  final MobileAppPalette palette;
  final ValueChanged<int> onJumpToParagraph;

  int? _findParagraphIndexForText(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    for (var i = 0; i < paragraphs.length; i++) {
      if (paragraphs[i].trim() == trimmed) return i;
    }
    final norm = _normalizeWs(trimmed).toLowerCase();
    for (var i = 0; i < paragraphs.length; i++) {
      if (_normalizeWs(paragraphs[i]).toLowerCase().contains(norm)) return i;
    }
    return null;
  }

  String _effectiveKind(MobileAiCacheEntry item) {
    if (item.kind.trim().isNotEmpty) return item.kind.trim();
    final idx = item.key.indexOf('|');
    return idx > 0 ? item.key.substring(0, idx) : '';
  }

  String _keyRemainder(MobileAiCacheEntry item) {
    final idx = item.key.indexOf('|');
    return idx >= 0 && idx + 1 < item.key.length
        ? item.key.substring(idx + 1)
        : '';
  }

  @override
  Widget build(BuildContext context) {
    if (aiCache.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            '暂无电脑端同步的 AI 精读笔记',
            textAlign: TextAlign.center,
            style: TextStyle(color: palette.muted),
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: aiCache.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final item = aiCache[index];
        final kind = _effectiveKind(item);
        return switch (kind) {
          'guide' => _GuideCard(
              entry: item,
              paragraphCount: paragraphs.length,
              palette: palette,
              onJumpToParagraph: onJumpToParagraph,
            ),
          'paragraph-study-v1' => _ParagraphStudyCard(
              entry: item,
              paragraphIndex: _findParagraphIndexForText(_keyRemainder(item)),
              palette: palette,
              onJumpToParagraph: onJumpToParagraph,
            ),
          'translate' => _SimpleTextAiCard(
              badge: _paraBadge(
                '段落翻译',
                _findParagraphIndexForText(_keyRemainder(item)),
              ),
              paragraphIndex: _findParagraphIndexForText(_keyRemainder(item)),
              body: item.content.trim(),
              palette: palette,
              onJumpToParagraph: onJumpToParagraph,
            ),
          'analyze' => _SimpleTextAiCard(
              badge: '长难句解析',
              quote: _keyRemainder(item).trim(),
              paragraphIndex: _findParagraphIndexForText(_keyRemainder(item)),
              body: item.content.trim(),
              palette: palette,
              onJumpToParagraph: onJumpToParagraph,
            ),
          'context-v2' => _buildContextWordCard(item),
          _ => _SimpleTextAiCard(
              badge: kind.isEmpty ? 'AI 解析' : kind,
              body: item.content.trim(),
              palette: palette,
              onJumpToParagraph: onJumpToParagraph,
            ),
        };
      },
    );
  }

  Widget _buildContextWordCard(MobileAiCacheEntry item) {
    final rem = _keyRemainder(item);
    final sep = rem.indexOf('|');
    final word = sep > 0 ? rem.substring(0, sep).trim() : '';
    final sentence = sep >= 0 && sep + 1 < rem.length
        ? rem.substring(sep + 1).trim()
        : '';
    return _SimpleTextAiCard(
      badge: word.isEmpty ? '语境词义' : '语境词义 · $word',
      quote: sentence,
      paragraphIndex: _findParagraphIndexForText(sentence),
      body: item.content.trim(),
      palette: palette,
      onJumpToParagraph: onJumpToParagraph,
    );
  }

  String _paraBadge(String label, int? pIdx) {
    if (pIdx == null) return label;
    return '第 ${pIdx + 1} 段 · $label';
  }
}

class _GuideCard extends StatelessWidget {
  const _GuideCard({
    required this.entry,
    required this.paragraphCount,
    required this.palette,
    required this.onJumpToParagraph,
  });

  final MobileAiCacheEntry entry;
  final int paragraphCount;
  final MobileAppPalette palette;
  final ValueChanged<int> onJumpToParagraph;

  @override
  Widget build(BuildContext context) {
    final parsed = _tryDecodeJsonMap(entry.content);
    if (parsed == null) {
      return _SimpleTextAiCard(
        badge: '全文导读',
        body: entry.content.trim(),
        palette: palette,
        onJumpToParagraph: onJumpToParagraph,
      );
    }

    final rawSummaries = parsed['paragraph_summaries'];
    final summaries = <Map<String, dynamic>>[
      if (rawSummaries is List)
        for (final item in rawSummaries)
          if (item is Map) Map<String, dynamic>.from(item),
    ];

    final rawCollocations = parsed['collocations'];
    final collocations = <Map<String, dynamic>>[
      if (rawCollocations is List)
        for (final item in rawCollocations)
          if (item is Map) Map<String, dynamic>.from(item),
    ];

    final rawQuestions = parsed['questions'];
    final questions = <Map<String, dynamic>>[
      if (rawQuestions is List)
        for (final item in rawQuestions)
          if (item is Map) Map<String, dynamic>.from(item),
    ];

    if (summaries.isEmpty && collocations.isEmpty && questions.isEmpty) {
      return _SimpleTextAiCard(
        badge: '全文导读',
        body: entry.content.trim(),
        palette: palette,
        onJumpToParagraph: onJumpToParagraph,
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _AiBadge(label: '全文导读', palette: palette),
            if (summaries.isNotEmpty) ...[
              const SizedBox(height: 12),
              _SectionTitle(title: '段落主旨', palette: palette),
              const SizedBox(height: 6),
              for (final item in summaries)
                _buildSummaryRow(item),
            ],
            if (collocations.isNotEmpty) ...[
              const SizedBox(height: 12),
              _SectionTitle(title: '高频表达', palette: palette),
              const SizedBox(height: 6),
              for (final item in collocations)
                _buildCollocationTile(item),
            ],
            if (questions.isNotEmpty) ...[
              const SizedBox(height: 12),
              _SectionTitle(title: '阅读理解自测', palette: palette),
              const SizedBox(height: 6),
              for (var i = 0; i < questions.length; i++)
                _ComprehensionQuestionTile(
                  index: i + 1,
                  data: questions[i],
                  palette: palette,
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryRow(Map<String, dynamic> item) {
    final pIdx = (item['paragraph_index'] as num?)?.toInt() ?? 0;
    final idea = _str(item['main_idea']);
    final role = _str(item['structure_role']);
    if (idea.isEmpty) return const SizedBox.shrink();
    final canJump = pIdx >= 0 && pIdx < paragraphCount;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: canJump ? () => onJumpToParagraph(pIdx) : null,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: palette.panelTint,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: palette.cardBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'P${pIdx + 1}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: palette.greenDeep,
                    ),
                  ),
                  if (role.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: palette.greenSoft,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        role,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: palette.greenDeep,
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                  if (canJump)
                    Icon(
                      Icons.north_east,
                      size: 14,
                      color: palette.muted,
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                idea,
                style: TextStyle(
                  fontSize: 13.5,
                  color: palette.ink,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCollocationTile(Map<String, dynamic> item) {
    final phrase = _str(item['phrase']);
    final meaning = _str(item['meaning']);
    final example = _str(item['example']);
    if (phrase.isEmpty && meaning.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.panelTint,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            phrase,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: palette.ink,
            ),
          ),
          if (meaning.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              meaning,
              style: TextStyle(
                fontSize: 13,
                color: palette.inkSoft,
                height: 1.4,
              ),
            ),
          ],
          if (example.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              example,
              style: TextStyle(
                fontSize: 12,
                color: palette.muted,
                fontStyle: FontStyle.italic,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ComprehensionQuestionTile extends StatefulWidget {
  const _ComprehensionQuestionTile({
    required this.index,
    required this.data,
    required this.palette,
  });

  final int index;
  final Map<String, dynamic> data;
  final MobileAppPalette palette;

  @override
  State<_ComprehensionQuestionTile> createState() =>
      _ComprehensionQuestionTileState();
}

class _ComprehensionQuestionTileState
    extends State<_ComprehensionQuestionTile> {
  bool _revealed = false;

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final question = _str(widget.data['question']);
    final rawOpts = widget.data['options'];
    final options = <String>[
      if (rawOpts is List)
        for (final o in rawOpts)
          if (_str(o).isNotEmpty) _str(o),
    ];
    final correctIdx =
        (widget.data['correct_option_index'] as num?)?.toInt() ?? 0;
    final answer = _str(widget.data['answer']);
    final explanation = _str(widget.data['explanation']);
    if (question.isEmpty) return const SizedBox.shrink();

    const letters = ['A', 'B', 'C', 'D', 'E', 'F'];
    final answerDisplay = answer.isNotEmpty
        ? answer
        : (correctIdx >= 0 && correctIdx < letters.length
            ? letters[correctIdx]
            : '${correctIdx + 1}');

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: palette.panelTint,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Q${widget.index}. $question',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: palette.ink,
              height: 1.4,
            ),
          ),
          if (options.isNotEmpty) ...[
            const SizedBox(height: 6),
            for (var i = 0; i < options.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  '${i < letters.length ? letters[i] : '${i + 1}'}. ${options[i]}',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: _revealed && i == correctIdx
                        ? palette.greenDeep
                        : palette.inkSoft,
                    fontWeight: _revealed && i == correctIdx
                        ? FontWeight.w700
                        : FontWeight.w400,
                  ),
                ),
              ),
          ],
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _revealed = !_revealed),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: const Size(48, 40),
              ),
              child: Text(_revealed ? '收起答案与解析' : '查看答案与解析'),
            ),
          ),
          if (_revealed) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: palette.greenSoft,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: palette.greenBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '参考答案：$answerDisplay',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: palette.greenDeep,
                    ),
                  ),
                  if (explanation.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      explanation,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: palette.ink,
                        height: 1.45,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ParagraphStudyCard extends StatelessWidget {
  const _ParagraphStudyCard({
    required this.entry,
    required this.paragraphIndex,
    required this.palette,
    required this.onJumpToParagraph,
  });

  final MobileAiCacheEntry entry;
  final int? paragraphIndex;
  final MobileAppPalette palette;
  final ValueChanged<int> onJumpToParagraph;

  @override
  Widget build(BuildContext context) {
    final badge = paragraphIndex != null
        ? '第 ${paragraphIndex! + 1} 段 · 段落精读'
        : '段落精读';
    final parsed = _tryDecodeJsonMap(entry.content);
    if (parsed == null) {
      return _SimpleTextAiCard(
        badge: badge,
        paragraphIndex: paragraphIndex,
        body: entry.content.trim(),
        palette: palette,
        onJumpToParagraph: onJumpToParagraph,
      );
    }

    final role = _str(parsed['discourse_role'] ?? parsed['discourseRole']);
    final summary = _str(parsed['logic_summary'] ?? parsed['logicSummary']);
    final rawSents =
        parsed['difficult_sentences'] ?? parsed['difficultSentences'];
    final sentences = <Map<String, dynamic>>[
      if (rawSents is List)
        for (final s in rawSents)
          if (s is Map) Map<String, dynamic>.from(s),
    ];
    final rawExprs = parsed['key_expressions'] ?? parsed['keyExpressions'];
    final exprs = <Map<String, dynamic>>[
      if (rawExprs is List)
        for (final e in rawExprs)
          if (e is Map) Map<String, dynamic>.from(e),
    ];

    if (role.isEmpty &&
        summary.isEmpty &&
        sentences.isEmpty &&
        exprs.isEmpty) {
      return _SimpleTextAiCard(
        badge: badge,
        paragraphIndex: paragraphIndex,
        body: entry.content.trim(),
        palette: palette,
        onJumpToParagraph: onJumpToParagraph,
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _HeaderRow(
              badge: badge,
              extraTag: role.isNotEmpty ? role : null,
              paragraphIndex: paragraphIndex,
              palette: palette,
              onJumpToParagraph: onJumpToParagraph,
            ),
            if (summary.isNotEmpty) ...[
              const SizedBox(height: 10),
              SelectableText(
                summary,
                style: TextStyle(
                  fontSize: 14,
                  color: palette.ink,
                  height: 1.5,
                ),
              ),
            ],
            if (sentences.isNotEmpty) ...[
              const SizedBox(height: 12),
              _SectionTitle(title: '长难句拆解', palette: palette),
              const SizedBox(height: 6),
              for (final s in sentences) _buildSentenceBreakdown(s),
            ],
            if (exprs.isNotEmpty) ...[
              const SizedBox(height: 12),
              _SectionTitle(title: '核心词块', palette: palette),
              const SizedBox(height: 6),
              for (final e in exprs) _buildExpressionTile(e),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSentenceBreakdown(Map<String, dynamic> s) {
    final sentence = _str(s['sentence']);
    final backbone = _str(s['backbone']);
    final translation = _str(s['translation']);
    final examPoint = _str(s['exam_point'] ?? s['examPoint']);
    final tags = _strList(s['clause_tags'] ?? s['clauseTags']);
    final modifiers = _strList(s['modifiers']);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.panelTint,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (sentence.isNotEmpty)
            Text(
              sentence,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: palette.ink,
                height: 1.45,
              ),
            ),
          if (tags.isNotEmpty) ...[
            const SizedBox(height: 5),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final t in tags)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: palette.greenSoft,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      t,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: palette.greenDeep,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (backbone.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '主干：$backbone',
              style: TextStyle(
                fontSize: 12.5,
                color: palette.inkSoft,
                height: 1.4,
              ),
            ),
          ],
          for (final mod in modifiers)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                '• $mod',
                style: TextStyle(
                  fontSize: 12.5,
                  color: palette.inkSoft,
                  height: 1.4,
                ),
              ),
            ),
          if (translation.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              '译文：$translation',
              style: TextStyle(
                fontSize: 12.5,
                color: palette.ink,
                height: 1.45,
              ),
            ),
          ],
          if (examPoint.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              '考点：$examPoint',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: palette.starActive,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildExpressionTile(Map<String, dynamic> e) {
    final phrase = _str(e['phrase']);
    final meaning = _str(e['meaning']);
    final usageNote = _str(e['usage_note'] ?? e['usageNote']);
    final tag = _str(e['tag']);
    if (phrase.isEmpty && meaning.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.panelTint,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                phrase,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: palette.ink,
                ),
              ),
              if (tag.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: palette.highlight,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: palette.highlightBorder),
                  ),
                  child: Text(
                    tag,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: palette.starActive,
                    ),
                  ),
                ),
            ],
          ),
          if (meaning.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              meaning,
              style: TextStyle(
                fontSize: 12.5,
                color: palette.inkSoft,
                height: 1.4,
              ),
            ),
          ],
          if (usageNote.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              usageNote,
              style: TextStyle(
                fontSize: 12,
                color: palette.muted,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SimpleTextAiCard extends StatelessWidget {
  const _SimpleTextAiCard({
    required this.badge,
    required this.body,
    required this.palette,
    required this.onJumpToParagraph,
    this.quote,
    this.paragraphIndex,
  });

  final String badge;
  final String body;
  final String? quote;
  final int? paragraphIndex;
  final MobileAppPalette palette;
  final ValueChanged<int> onJumpToParagraph;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _HeaderRow(
              badge: badge,
              paragraphIndex: paragraphIndex,
              palette: palette,
              onJumpToParagraph: onJumpToParagraph,
            ),
            if (quote != null && quote!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: palette.panelTint,
                  borderRadius: BorderRadius.circular(8),
                  border: Border(
                    left: BorderSide(color: palette.green, width: 3),
                  ),
                ),
                child: Text(
                  quote!,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: palette.muted,
                    fontStyle: FontStyle.italic,
                    height: 1.4,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            SelectableText(
              body,
              style: TextStyle(
                fontSize: 13.5,
                color: palette.ink,
                height: 1.55,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({
    required this.badge,
    required this.palette,
    required this.onJumpToParagraph,
    this.extraTag,
    this.paragraphIndex,
  });

  final String badge;
  final String? extraTag;
  final int? paragraphIndex;
  final MobileAppPalette palette;
  final ValueChanged<int> onJumpToParagraph;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Flexible(
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _AiBadge(label: badge, palette: palette),
              if (extraTag != null && extraTag!.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: palette.highlight,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: palette.highlightBorder),
                  ),
                  child: Text(
                    extraTag!,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: palette.starActive,
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (paragraphIndex != null)
          TextButton(
            onPressed: () => onJumpToParagraph(paragraphIndex!),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              minimumSize: const Size(48, 36),
            ),
            child: Text('跳到 P${paragraphIndex! + 1}'),
          ),
      ],
    );
  }
}

class _AiBadge extends StatelessWidget {
  const _AiBadge({required this.label, required this.palette});

  final String label;
  final MobileAppPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: palette.greenSoft,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: palette.greenBorder),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: palette.greenDeep,
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, required this.palette});

  final String title;
  final MobileAppPalette palette;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: palette.greenDeep,
      ),
    );
  }
}

Map<String, dynamic>? _tryDecodeJsonMap(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final candidates = <String>[trimmed];
  final fenced = RegExp(
    r'```(?:json)?\s*([\s\S]*?)```',
    caseSensitive: false,
  ).firstMatch(trimmed);
  if (fenced != null) {
    candidates.add(fenced.group(1)!.trim());
  }
  final start = trimmed.indexOf('{');
  final end = trimmed.lastIndexOf('}');
  if (start >= 0 && end > start) {
    candidates.add(trimmed.substring(start, end + 1));
  }
  for (final candidate in candidates) {
    if (candidate.isEmpty) continue;
    try {
      final decoded = jsonDecode(candidate);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } on FormatException {
      continue;
    }
  }
  return null;
}

String _str(Object? value) {
  if (value == null) return '';
  return (value is String ? value : value.toString()).trim();
}

List<String> _strList(Object? value) {
  if (value is List) {
    return [
      for (final item in value)
        if (_str(item).isNotEmpty) _str(item),
    ];
  }
  final s = _str(value);
  if (s.isEmpty) return const [];
  return [
    for (final line in s.replaceAll('\r\n', '\n').split('\n'))
      if (line.trim().isNotEmpty)
        line.trim().replaceFirst(RegExp(r'^[-*+•]\s+'), ''),
  ];
}

String _normalizeWs(String raw) => raw.trim().replaceAll(RegExp(r'\s+'), ' ');
