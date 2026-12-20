import 'package:material_ui/material_ui.dart';

import '../../../theme.dart';
import '../../../widgets/study_word_popover.dart';
import '../../../widgets/ui_primitives.dart';
import '../../domain/models.dart';
import '../../domain/paragraph_study.dart';
import '../reader_colors.dart';

/// 针对单个段落的一次追问记录（含流式生成与错误状态）。
@immutable
class ParagraphQaEntry {
  const ParagraphQaEntry({
    required this.question,
    this.answer = '',
    this.loading = false,
    this.error,
    this.savedToNote = false,
  });

  final String question;
  final String answer;
  final bool loading;
  final String? error;
  final bool savedToNote;

  ParagraphQaEntry copyWith({
    String? answer,
    bool? loading,
    String? error,
    bool clearError = false,
    bool? savedToNote,
  }) {
    return ParagraphQaEntry(
      question: question,
      answer: answer ?? this.answer,
      loading: loading ?? this.loading,
      error: clearError ? null : (error ?? this.error),
      savedToNote: savedToNote ?? this.savedToNote,
    );
  }
}

/// 面向备考（考研/雅思/托福）的段落级精读报告卡片。
class ParagraphStudyCard extends StatelessWidget {
  const ParagraphStudyCard({
    super.key,
    required this.paragraphIndex,
    required this.report,
    required this.loading,
    required this.error,
    required this.colors,
    required this.savedLemmas,
    required this.highlightSavedWords,
    required this.onGenerate,
    required this.onCancel,
    required this.onSpeak,
    required this.onWordTap,
    required this.savedAnnotationFor,
    required this.onTogglePhrase,
  });

  final int paragraphIndex;
  final ParagraphStudyReport? report;
  final bool loading;
  final String? error;
  final ReaderColors colors;
  final Set<String> savedLemmas;
  final bool highlightSavedWords;
  final void Function({bool forceRefresh}) onGenerate;
  final VoidCallback onCancel;
  final ValueChanged<String> onSpeak;
  final void Function(String word, Offset position, {String? sentence}) onWordTap;
  final ReadingAnnotation? Function(String text) savedAnnotationFor;
  final void Function(String text, ReadingAnnotation? saved, {String? meaning})
  onTogglePhrase;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return _buildLoading();
    }
    if (report == null) {
      return _buildEmptyOrError();
    }
    return _buildReport(report!);
  }

  Widget _buildLoading() {
    return Container(
      key: ValueKey('paragraph-study-loading-$paragraphIndex'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      decoration: BoxDecoration(
        color: colors.panelTint,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 1.8,
              color: colors.accent,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '正在拆解本段长难句与考点…',
              style: TextStyle(fontSize: 12.5, color: colors.secondary),
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(0, AppControlSizes.buttonCompact),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            ),
            onPressed: onCancel,
            child: const Text('取消'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyOrError() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.panelTint,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.account_tree_outlined,
                size: 16,
                color: colors.accent,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '本段备考语法精读',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: colors.text,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '自动概括段落逻辑与指代，精准筛选并拆解真正复杂的长难句（主干 / 修饰 / 译文 / 考点），提炼高频词块与熟词僻义。',
            style: TextStyle(
              fontSize: 12.5,
              height: 1.55,
              color: colors.secondary,
            ),
          ),
          if (error != null) ...[
            const SizedBox(height: 8),
            Text(
              error!,
              style: TextStyle(fontSize: 12.5, color: colors.danger),
            ),
          ],
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              key: ValueKey('paragraph-study-generate-$paragraphIndex'),
              onPressed: () => onGenerate(forceRefresh: false),
              icon: const Icon(Icons.auto_awesome_outlined, size: 15),
              label: Text(error != null ? '重试生成精读' : '生成本段精读'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReport(ParagraphStudyReport report) {
    return Column(
      key: ValueKey('paragraph-study-report-$paragraphIndex'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (error != null) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              error!,
              style: TextStyle(fontSize: 12.5, color: colors.danger),
            ),
          ),
        ],
        // 1. 段落逻辑
        Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 12),
          decoration: BoxDecoration(
            color: colors.accentSoft,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: colors.accentBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    '段落逻辑',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: colors.accent,
                    ),
                  ),
                  if (report.discourseRole?.isNotEmpty == true) ...[
                    const SizedBox(width: 8),
                    _TagPill(
                      label: report.discourseRole!,
                      colors: colors,
                      filled: true,
                    ),
                  ],
                  const Spacer(),
                  AppIconButton(
                    key: ValueKey('paragraph-study-refresh-$paragraphIndex'),
                    tooltip: '重新生成本段精读',
                    onPressed: () => onGenerate(forceRefresh: true),
                    icon: Icons.refresh,
                    size: AppControlSizes.iconButtonCompact,
                    iconSize: 15,
                    color: colors.accent,
                    focusRingColor: colors.focusRing,
                  ),
                ],
              ),
              if (report.logicSummary.isNotEmpty) ...[
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: SelectableText(
                    report.logicSummary,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.6,
                      color: colors.text,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        // 2. 长难句语法精拆
        _SectionLabel(
          icon: Icons.account_tree_outlined,
          label: report.difficultSentences.isEmpty
              ? '长难句语法精拆'
              : '长难句语法精拆（${report.difficultSentences.length} 句）',
          colors: colors,
        ),
        const SizedBox(height: 8),
        if (report.difficultSentences.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: colors.panelTint,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colors.cardBorder),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.check_circle_outline,
                  size: 16,
                  color: colors.accent,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '本段句式较简单，暂无典型长难句，可展开下方「逐句细查」按需查看。',
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.5,
                      color: colors.secondary,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          for (var i = 0; i < report.difficultSentences.length; i++)
            _DifficultSentenceCard(
              key: ValueKey('paragraph-difficult-$paragraphIndex-$i'),
              breakdown: report.difficultSentences[i],
              colors: colors,
              savedLemmas: savedLemmas,
              highlightSavedWords: highlightSavedWords,
              onSpeak: onSpeak,
              onWordTap: onWordTap,
              saved: savedAnnotationFor(report.difficultSentences[i].sentence),
              onToggleSave: (saved) => onTogglePhrase(
                report.difficultSentences[i].sentence,
                saved,
                meaning: report.difficultSentences[i].translation,
              ),
            ),
        // 3. 高频词块 & 熟词僻义
        if (report.keyExpressions.isNotEmpty) ...[
          const SizedBox(height: 14),
          _SectionLabel(
            icon: Icons.style_outlined,
            label: '高频词块 & 熟词僻义',
            colors: colors,
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < report.keyExpressions.length; i++)
            _KeyExpressionTile(
              paragraphIndex: paragraphIndex,
              exprIndex: i,
              expression: report.keyExpressions[i],
              colors: colors,
              saved: savedAnnotationFor(report.keyExpressions[i].phrase),
              onToggleSave: (saved) {
                final item = report.keyExpressions[i];
                final meaning = item.usageNote.isNotEmpty
                    ? '${item.meaning} · ${item.usageNote}'
                    : item.meaning;
                onTogglePhrase(item.phrase, saved, meaning: meaning);
              },
            ),
        ],
      ],
    );
  }
}

class _DifficultSentenceCard extends StatelessWidget {
  const _DifficultSentenceCard({
    super.key,
    required this.breakdown,
    required this.colors,
    required this.savedLemmas,
    required this.highlightSavedWords,
    required this.onSpeak,
    required this.onWordTap,
    required this.saved,
    required this.onToggleSave,
  });

  final DifficultSentenceBreakdown breakdown;
  final ReaderColors colors;
  final Set<String> savedLemmas;
  final bool highlightSavedWords;
  final ValueChanged<String> onSpeak;
  final void Function(String word, Offset position, {String? sentence}) onWordTap;
  final ReadingAnnotation? saved;
  final ValueChanged<ReadingAnnotation?> onToggleSave;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.panel,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 5,
                  runSpacing: 4,
                  children: [
                    for (final tag in breakdown.clauseTags)
                      _TagPill(label: tag, colors: colors),
                  ],
                ),
              ),
              AppIconButton(
                tooltip: '朗读此句',
                onPressed: () => onSpeak(breakdown.sentence),
                icon: Icons.volume_up_outlined,
                size: AppControlSizes.iconButtonCompact,
                iconSize: 15,
                color: colors.muted,
                focusRingColor: colors.focusRing,
              ),
              AppIconButton(
                tooltip: saved != null ? '取消收藏' : '收藏句子',
                onPressed: () => onToggleSave(saved),
                icon: saved != null
                    ? Icons.bookmark
                    : Icons.bookmark_add_outlined,
                size: AppControlSizes.iconButtonCompact,
                iconSize: 15,
                color: saved != null ? colors.accent : colors.muted,
                focusRingColor: colors.focusRing,
              ),
            ],
          ),
          const SizedBox(height: 6),
          InteractiveSentenceText(
            text: breakdown.sentence,
            style: TextStyle(fontSize: 13.5, height: 1.6, color: colors.text),
            enabled: true,
            savedLemmas: savedLemmas,
            highlightSavedWords: highlightSavedWords,
            onWordTap: (_, word, position) =>
                onWordTap(word, position, sentence: breakdown.sentence),
          ),
          if (breakdown.backbone.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
              decoration: BoxDecoration(
                color: colors.panelTint,
                borderRadius: BorderRadius.circular(8),
                border: Border(
                  left: BorderSide(color: colors.accent, width: 2.5),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '主干',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: colors.accent,
                    ),
                  ),
                  const SizedBox(height: 3),
                  SelectableText(
                    breakdown.backbone,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.55,
                      color: colors.text,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (breakdown.modifiers.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '修饰拆解',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: colors.muted,
              ),
            ),
            const SizedBox(height: 4),
            for (final item in breakdown.modifiers)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '• ',
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.55,
                        color: colors.accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Expanded(
                      child: SelectableText(
                        item,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.55,
                          color: colors.secondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          if (breakdown.translation.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '参考译文',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: colors.muted,
              ),
            ),
            const SizedBox(height: 3),
            SelectableText(
              breakdown.translation,
              style: TextStyle(fontSize: 12.5, height: 1.6, color: colors.text),
            ),
          ],
          if (breakdown.examPoint.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: colors.highlight,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.lightbulb_outline,
                    size: 14,
                    color: colors.accent,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: SelectableText(
                      breakdown.examPoint,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.5,
                        color: colors.text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _KeyExpressionTile extends StatelessWidget {
  const _KeyExpressionTile({
    required this.paragraphIndex,
    required this.exprIndex,
    required this.expression,
    required this.colors,
    required this.saved,
    required this.onToggleSave,
  });

  final int paragraphIndex;
  final int exprIndex;
  final ParagraphKeyExpression expression;
  final ReaderColors colors;
  final ReadingAnnotation? saved;
  final ValueChanged<ReadingAnnotation?> onToggleSave;

  @override
  Widget build(BuildContext context) {
    final isSaved = saved != null;
    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.fromLTRB(11, 9, 8, 9),
      decoration: BoxDecoration(
        color: colors.panelTint,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      expression.phrase,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: colors.text,
                      ),
                    ),
                    if (expression.tag?.isNotEmpty == true)
                      _TagPill(label: expression.tag!, colors: colors),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  expression.meaning,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.45,
                    color: colors.text,
                  ),
                ),
                if (expression.usageNote.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    expression.usageNote,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.45,
                      color: colors.muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 6),
          TextButton(
            key: ValueKey('paragraph-expr-save-$paragraphIndex-$exprIndex'),
            style: TextButton.styleFrom(
              minimumSize: const Size(0, AppControlSizes.buttonCompact),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              backgroundColor: isSaved ? colors.accentSoft : Colors.transparent,
              foregroundColor: isSaved ? colors.accent : colors.secondary,
              side: BorderSide(
                color: isSaved ? colors.accentBorder : colors.border,
              ),
              textStyle: const TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            onPressed: () => onToggleSave(saved),
            child: Text(isSaved ? '已收藏' : '+ 收藏'),
          ),
        ],
      ),
    );
  }
}

/// 针对当前段的追问历史列表，支持一键将 AI 解答追加到本段笔记。
class ParagraphQaSection extends StatelessWidget {
  const ParagraphQaSection({
    super.key,
    required this.paragraphIndex,
    required this.entries,
    required this.colors,
    required this.onSaveNote,
  });

  final int paragraphIndex;
  final List<ParagraphQaEntry> entries;
  final ReaderColors colors;
  final void Function(int entryIndex, ParagraphQaEntry entry) onSaveNote;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 14),
        _SectionLabel(
          icon: Icons.forum_outlined,
          label: '本段追问',
          colors: colors,
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < entries.length; i++)
          _QaEntryCard(
            paragraphIndex: paragraphIndex,
            entryIndex: i,
            entry: entries[i],
            colors: colors,
            onSaveNote: () => onSaveNote(i, entries[i]),
          ),
      ],
    );
  }
}

class _QaEntryCard extends StatelessWidget {
  const _QaEntryCard({
    required this.paragraphIndex,
    required this.entryIndex,
    required this.entry,
    required this.colors,
    required this.onSaveNote,
  });

  final int paragraphIndex;
  final int entryIndex;
  final ParagraphQaEntry entry;
  final ReaderColors colors;
  final VoidCallback onSaveNote;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: colors.panel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.help_outline, size: 14, color: colors.accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  entry.question,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: colors.text,
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          if (entry.loading && entry.answer.isEmpty)
            Row(
              children: [
                SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.6,
                    color: colors.accent,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '思考中…',
                  style: TextStyle(fontSize: 12.5, color: colors.muted),
                ),
              ],
            )
          else if (entry.error != null)
            Text(
              entry.error!,
              style: TextStyle(fontSize: 12.5, color: colors.danger),
            )
          else ...[
            SelectableText(
              entry.answer,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.6,
                color: colors.secondary,
              ),
            ),
            if (!entry.loading && entry.answer.isNotEmpty) ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  key: ValueKey('paragraph-qa-save-$entryIndex'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, AppControlSizes.buttonCompact),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    textStyle: const TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onPressed: entry.savedToNote ? null : onSaveNote,
                  icon: Icon(
                    entry.savedToNote
                        ? Icons.check_circle_outline
                        : Icons.note_add_outlined,
                    size: 14,
                  ),
                  label: Text(entry.savedToNote ? '已存为笔记' : '存为笔记'),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// 固定在精读分析 Tab 底部的追问输入区与备考快捷胶囊。
class ParagraphQaComposer extends StatelessWidget {
  const ParagraphQaComposer({
    super.key,
    required this.paragraphIndex,
    required this.controller,
    required this.loading,
    required this.colors,
    required this.onSubmit,
    required this.onCancel,
  });

  static const List<String> quickPrompts = [
    '拆解最难的一句',
    '理清代词与指代',
    '有哪些熟词僻义',
    '考研标准译文怎么写',
  ];

  final int paragraphIndex;
  final TextEditingController controller;
  final bool loading;
  final ReaderColors colors;
  final ValueChanged<String> onSubmit;
  final VoidCallback onCancel;

  void _sendCurrent() {
    final text = controller.text.trim();
    if (text.isEmpty || loading) return;
    controller.clear();
    onSubmit(text);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: colors.panel,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < quickPrompts.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  ActionChip(
                    key: ValueKey('paragraph-qa-chip-$i'),
                    label: Text(
                      quickPrompts[i],
                      style: TextStyle(fontSize: 11.5, color: colors.secondary),
                    ),
                    backgroundColor: colors.panelTint,
                    side: BorderSide(color: colors.cardBorder),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 0,
                    ),
                    onPressed: loading ? null : () => onSubmit(quickPrompts[i]),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('paragraph-qa-input'),
                  controller: controller,
                  enabled: !loading,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _sendCurrent(),
                  style: TextStyle(fontSize: 12.5, color: colors.text),
                  decoration: InputDecoration(
                    hintText: '追问第 ${paragraphIndex + 1} 段的语法、指代或逻辑…',
                    hintStyle: TextStyle(fontSize: 12.5, color: colors.muted),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 9,
                    ),
                    filled: true,
                    fillColor: colors.panelTint,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              AppIconButton(
                key: const ValueKey('paragraph-qa-send'),
                tooltip: loading ? '停止生成' : '发送追问',
                onPressed: loading ? onCancel : _sendCurrent,
                icon: loading ? Icons.stop_circle_outlined : Icons.send_rounded,
                size: AppControlSizes.iconButtonCompact,
                iconSize: 17,
                color: colors.accent,
                focusRingColor: colors.focusRing,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({
    required this.icon,
    required this.label,
    required this.colors,
  });

  final IconData icon;
  final String label;
  final ReaderColors colors;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 15, color: colors.accent),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: colors.text,
            ),
          ),
        ),
      ],
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill({
    required this.label,
    required this.colors,
    this.filled = false,
  });

  final String label;
  final ReaderColors colors;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: filled ? colors.panel : colors.accentSoft,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colors.accentBorder),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: colors.accent,
          height: 1.25,
        ),
      ),
    );
  }
}
