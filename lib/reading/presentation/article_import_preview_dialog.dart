import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../practice/services/practice_ai_service.dart';
import '../../theme.dart';
import '../../widgets/ui_primitives.dart';
import '../application/reading_controller.dart';
import '../domain/article_difficulty.dart';
import '../domain/article_organization.dart';
import '../domain/article_organization_diff.dart';
import '../domain/models.dart';
import '../domain/text_utils.dart';
import '../services/reading_ai_service.dart';
import 'widgets/article_organization_diff_view.dart';
import 'widgets/article_organize_confirm_dialog.dart';

Future<ArticleImportResult> showArticleImportPreviewDialog(
  BuildContext context,
  ArticleImportPreview preview, {
  ReadingController? reading,
  bool manual = false,
}) async {
  final result = await showDialog<ArticleImportResult>(
    context: context,
    barrierColor: context.palette.dialogBarrier,
    builder: (_) => _ArticleImportPreviewDialog(
      preview: preview,
      reading: reading,
      manual: manual,
    ),
  );
  return result ??
      ArticleImportResult(
        action: ArticleImportAction.cancel,
        title: preview.title,
        content: preview.content,
      );
}

class _ArticleImportPreviewDialog extends StatefulWidget {
  const _ArticleImportPreviewDialog({
    required this.preview,
    this.reading,
    required this.manual,
  });

  final ReadingController? reading;
  final bool manual;
  final ArticleImportPreview preview;

  @override
  State<_ArticleImportPreviewDialog> createState() =>
      _ArticleImportPreviewDialogState();
}

class _Draft {
  _Draft(String text) : paragraphs = splitReadingParagraphs(text);

  final List<String> paragraphs;
  final removed = <int>{};
  String get content => [
    for (var i = 0; i < paragraphs.length; i++)
      if (!removed.contains(i)) paragraphs[i],
  ].join('\n\n');
}

enum _PreviewTab { original, organized, diff }

class _ArticleImportPreviewDialogState
    extends State<_ArticleImportPreviewDialog> {
  late final TextEditingController _titleController;
  final _body = TextEditingController();
  late _Draft _original;
  _Draft? _organized;
  late int _inputWords;
  _PreviewTab _tab = _PreviewTab.original;
  bool _editing = false;
  bool _busy = false;
  String? _notice;
  bool _noticeIsError = false;
  ImportPlan? _plan;
  ArticleOrganizationMode? _lastMode;
  ArticleOrganizationMode? _activeMode;
  OrganizationValidationResult? _lastValidation;
  OrganizationDiffSummary? _diffSummary;
  int _streamedWords = 0;
  DateTime? _lastStreamUpdate;
  AiCancelToken? _cancelToken;
  String _lastBasisText = '';

  _Draft get _current =>
      _tab == _PreviewTab.original ? _original : (_organized ?? _original);

  String get _content => _editing ? _body.text : _current.content;

  String get _originalContent =>
      (_editing && _tab == _PreviewTab.original) ? _body.text : _original.content;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.preview.title);
    _original = _Draft(widget.preview.content);
    _inputWords = widget.preview.wordCount;
    final reading = widget.reading;
    if (reading == null) return;
    final plan = planImport(widget.preview, reading.settings);
    _plan = plan;
    if (plan != ImportPlan.overLimit &&
        (widget.manual || plan == ImportPlan.automatic)) {
      unawaited(
        _organize(
          manual: widget.manual,
          mode: widget.manual
              ? defaultOrganizationMode(widget.preview)
              : ArticleOrganizationMode.fragmented,
        ),
      );
    }
  }

  @override
  void dispose() {
    _cancelToken?.cancel();
    _body.dispose();
    _titleController.dispose();
    super.dispose();
  }

  void _cancelActiveOrganization() {
    _cancelToken?.cancel();
  }

  Future<void> _confirmAndOrganize() async {
    if (_busy) return;
    final reading = widget.reading;
    final basisText = _originalContent;
    final trimmed = basisText.trim();
    final wordCount = countEnglishWords(basisText);
    final charCount = basisText.length;
    final isEmpty = trimmed.isEmpty;
    final isOverLimit = wordCount > 3000 || charCount > 20000;
    final isLong = !isOverLimit && (wordCount > 1500 || charCount > 10000);
    final editingOriginal = _editing && _tab == _PreviewTab.original;
    final editingOrganized = _editing && _tab == _PreviewTab.organized;
    final excludedCount = editingOriginal ? 0 : _original.removed.length;
    final initialMode = _lastMode ?? defaultOrganizationMode(widget.preview);
    final availabilityFuture = reading != null
        ? reading.checkAiAvailability()
        : Future<ReadingAiAvailability>.value(
            const ReadingAiAvailability(
              available: false,
              issue: '当前未连接 AI 服务，暂无法发起整理。',
            ),
          );

    final confirmed = await showArticleOrganizeConfirmDialog(
      context,
      initialMode: initialMode,
      wordCount: wordCount,
      charCount: charCount,
      isEmpty: isEmpty,
      isOverLimit: isOverLimit,
      isLong: isLong,
      excludedCount: excludedCount,
      editingOriginal: editingOriginal,
      editingOrganized: editingOrganized,
      hasExistingDraft: _organized != null,
      lastAttemptedMode: _lastMode,
      lastWasNotice: _notice != null,
      initialCompactConfirm: reading?.settings.compactAiOrganizeConfirm ?? false,
      availabilityFuture: availabilityFuture,
    );
    if (confirmed == null || !mounted) return;
    if (reading != null &&
        confirmed.compactConfirm != reading.settings.compactAiOrganizeConfirm) {
      unawaited(
        reading
            .updateSettings(
              reading.settings.copyWith(
                compactAiOrganizeConfirm: confirmed.compactConfirm,
              ),
            )
            .catchError((Object _) {}),
      );
    }
    if (_editing) {
      setState(_toggleEditor);
    }
    final sameBasisAndMode =
        _lastMode == confirmed.mode &&
        (_organized != null || _notice != null) &&
        (_lastBasisText.isEmpty || _lastBasisText == _original.content);
    await _organize(
      manual: true,
      mode: confirmed.mode,
      forceRefresh: sameBasisAndMode,
    );
  }

  Future<void> _organize({
    required bool manual,
    required ArticleOrganizationMode mode,
    bool forceRefresh = false,
  }) async {
    final reading = widget.reading;
    if (_busy || reading == null) return;
    final token = AiCancelToken();
    setState(() {
      _busy = true;
      _notice = null;
      _noticeIsError = false;
      _activeMode = mode;
      _streamedWords = 0;
      _lastStreamUpdate = null;
      _cancelToken = token;
    });
    try {
      var input = widget.preview;
      final basisContent = manual ? _original.content : widget.preview.content;
      // 手动请求始终基于当前勾选且编辑后的原始文稿，不重新发送被删段落，也不二次喂入上次整理稿。
      if (manual && basisContent != input.content) {
        input = await reading.previewContent(
          content: basisContent,
          title: input.title,
          sourceType: input.sourceType,
          sourceName: input.sourceName,
          siteName: input.siteName,
        );
        if (!mounted || token.isCancelled) return;
        if (planImport(input, reading.settings) == ImportPlan.overLimit) {
          _notice = '编辑后的正文超过整理上限，未发送给 AI。';
          _noticeIsError = true;
          return;
        }
      }
      _inputWords = input.wordCount;
      _lastBasisText = input.content;
      final outcome = await reading.organizeImportDetailed(
        input,
        mode: mode,
        manual: manual,
        forceRefresh: forceRefresh,
        cancelToken: token,
        onPartial: (partial) {
          if (!mounted || token.isCancelled) return;
          final words = countEnglishWords(partial);
          final now = DateTime.now();
          if (words != _streamedWords &&
              (_lastStreamUpdate == null ||
                  now.difference(_lastStreamUpdate!).inMilliseconds >= 80)) {
            _lastStreamUpdate = now;
            setState(() => _streamedWords = words);
          }
        },
      );
      if (!mounted || token.isCancelled) return;
      _lastMode = outcome.mode;
      if (outcome.unchanged) {
        _notice = '无需整理，已保留原文。';
        _noticeIsError = false;
      } else {
        _organized = _Draft(outcome.content);
        _lastValidation = outcome.validation;
        _diffSummary = buildOrganizationDiff(input.content, outcome.content);
        // 自动整理遇到 needsReview 时保留成果与复核提示，但默认停留在原始文稿防误导入。
        if (!manual && outcome.validation.needsReview) {
          _tab = _PreviewTab.original;
        } else {
          _tab = _PreviewTab.organized;
        }
        _notice = null;
        _noticeIsError = false;
      }
    } on AiCancelledException {
      if (!mounted) return;
      _notice = '已取消 AI 整理，已保留原文。';
      _noticeIsError = false;
    } on ArticleOrganizationException catch (error) {
      if (!mounted) return;
      _notice = '整理稿未通过校验（${error.message}），已保留原文。';
      _noticeIsError = true;
    } on FormatException catch (error) {
      if (!mounted) return;
      final detail = error.message.trim();
      _notice = detail.isEmpty
          ? '整理稿与原文差异过大，已保留原文。'
          : '整理稿与原文差异过大（$detail），已保留原文。';
      _noticeIsError = true;
    } on PracticeAiException catch (error) {
      if (!mounted) return;
      _notice = '${error.message} 已保留原文。';
      _noticeIsError = true;
    } catch (error) {
      if (!mounted) return;
      _notice = 'AI 整理失败（$error），已保留原文。请检查模型设置或网络。';
      _noticeIsError = true;
    } finally {
      if (_cancelToken == token) {
        _cancelToken = null;
      }
      if (mounted) {
        setState(() {
          _busy = false;
          _activeMode = null;
        });
      }
    }
  }

  void _toggleEditor() {
    if (_tab == _PreviewTab.diff) return;
    if (!_editing) {
      _body.text = _current.content;
    } else if (_tab == _PreviewTab.organized) {
      _organized = _Draft(_body.text);
      _diffSummary = buildOrganizationDiff(
        _lastBasisText.isEmpty ? _original.content : _lastBasisText,
        _organized!.content,
      );
    } else {
      _original = _Draft(_body.text);
    }
    _editing = !_editing;
  }

  void _selectTab(_PreviewTab next) {
    if (_tab == next) return;
    setState(() {
      if (_editing) _toggleEditor();
      _tab = next;
    });
  }

  Widget _organizationControls() {
    final organizeButton = AppButton(
      key: const ValueKey('reading-import-ai-organize'),
      label: _busy
          ? 'AI 正在整理…'
          : (_organized != null ? '重新用 AI 整理' : '用 AI 整理该文章'),
      icon: Icons.auto_awesome_outlined,
      loading: _busy,
      variant: AppButtonVariant.secondary,
      size: AppButtonSize.regular,
      backgroundColor: context.palette.greenSoft,
      borderColor: context.palette.greenBorder,
      foregroundColor: context.palette.greenDeep,
      onPressed: _busy ? null : _confirmAndOrganize,
    );

    if (_busy) {
      final modeLabel = _activeMode?.label ?? '标准整理';
      final progressText = _streamedWords > 0
          ? '已接收约 $_streamedWords / $_inputWords 词（$modeLabel）'
          : 'AI 正在整理原稿（$modeLabel）…';
      final progressValue = (_streamedWords > 0 && _inputWords > 0)
          ? (_streamedWords / _inputWords).clamp(0.05, 0.95).toDouble()
          : null;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              organizeButton,
              Text(
                progressText,
                style: TextStyle(fontSize: 12.5, color: context.palette.inkSoft),
              ),
              AppButton(
                key: const ValueKey('reading-import-ai-cancel'),
                label: '取消整理',
                icon: Icons.close,
                variant: AppButtonVariant.danger,
                size: AppButtonSize.compact,
                onPressed: _cancelActiveOrganization,
              ),
            ],
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(value: progressValue),
        ],
      );
    }

    if (_organized != null) {
      final summary = _diffSummary;
      final validation = _lastValidation;
      final organizedWords = countEnglishWords(_organized!.content);
      final deltaPercent = summary != null && summary.originalWordCount > 0
          ? '${summary.wordDelta >= 0 ? '+' : ''}${summary.wordDeltaPercent.toStringAsFixed(0)}%'
          : null;
      final summaryParts = <String>[
        if (summary != null)
          '段落 ${summary.originalParagraphCount} → ${summary.organizedParagraphCount}',
        '词数 $_inputWords → $organizedWords${deltaPercent != null ? '（$deltaPercent）' : ''}',
        if (summary != null && summary.removedParagraphCount > 0)
          '移除 ${summary.removedParagraphCount} 段噪音',
        if (summary != null && summary.modifiedBlockCount > 0)
          '合并调整 ${summary.modifiedBlockCount} 处',
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              organizeButton,
              AppChoiceChip(
                label: '原始文稿',
                selected: _tab == _PreviewTab.original,
                onTap: () => _selectTab(_PreviewTab.original),
              ),
              AppChoiceChip(
                label: 'AI 整理稿',
                selected: _tab == _PreviewTab.organized,
                onTap: () => _selectTab(_PreviewTab.organized),
              ),
              AppChoiceChip(
                label: '变更对比',
                selected: _tab == _PreviewTab.diff,
                onTap: () => _selectTab(_PreviewTab.diff),
              ),
              if (validation != null)
                _ValidationBadge(status: validation.status),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            summaryParts.join(' · '),
            style: TextStyle(fontSize: 12, color: context.palette.inkSoft),
          ),
          if (validation != null && validation.needsReview) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: context.palette.highlight,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: context.palette.highlightBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.info_outline,
                        size: 16,
                        color: context.palette.ink,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _tab == _PreviewTab.original
                              ? '请复核变更（已暂留原始文稿，可切至「变更对比」或「AI 整理稿」验收后采用）'
                              : '请复核变更（建议在「变更对比」中确认未误删正文，或随时切回「原始文稿」）',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: context.palette.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (validation.reasons.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    for (final reason in validation.reasons)
                      Text(
                        '• $reason',
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.45,
                          color: context.palette.inkSoft,
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
          if (_notice != null) ...[
            const SizedBox(height: 6),
            Text(
              _notice!,
              style: TextStyle(
                fontSize: 12.5,
                color: _noticeIsError ? context.palette.danger : context.palette.inkSoft,
              ),
            ),
          ],
        ],
      );
    }

    final message =
        _notice ??
        switch (_plan) {
          ImportPlan.long => '长文未自动发送，手动整理会消耗较多额度。',
          ImportPlan.overLimit => '超过 3,000 词或 20,000 字符，请拆分或取消勾选部分段落后再整理。',
          ImportPlan.intact => '本地判断结构完整，未调用 AI。',
          ImportPlan.manual => '仅手动整理时将勾选的正文发送给 AI。',
          ImportPlan.disabled => '网页自动整理已关闭。',
          ImportPlan.duplicate => '已跳过重复文章的自动整理。',
          ImportPlan.automatic || null => '',
        };
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        organizeButton,
        if (message.isNotEmpty)
          Text(
            message,
            style: TextStyle(
              fontSize: 12.5,
              color: _noticeIsError ? context.palette.danger : context.palette.inkSoft,
            ),
          ),
      ],
    );
  }

  void _pop(ArticleImportAction action) {
    Navigator.of(context).pop(
      ArticleImportResult(
        action: action,
        title: _titleController.text.trim(),
        content: _content,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final preview = widget.preview;
    final duplicate = preview.duplicate;
    final content = _content;
    final wordCount = countEnglishWords(content);
    final difficulty = content == preview.content || content.length > 20000
        ? preview.difficulty
        : assessArticleDifficulty(content).difficulty;
    final draft = _current;
    return Dialog(
      backgroundColor: context.palette.panel,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.dialog),
        side: BorderSide(color: context.palette.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 740),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text('确认导入文章', style: AppTypography.sectionTitleFor(context.palette)),
              ),
              const SizedBox(height: AppSpacing.md),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        key: const ValueKey('reading-import-title'),
                        controller: _titleController,
                        decoration: const InputDecoration(
                          labelText: '文章标题',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _MetaPill(text: '$wordCount 词'),
                          _MetaPill(text: difficulty.label),
                          _MetaPill(text: difficulty.examLabel),
                          if (preview.siteName?.trim().isNotEmpty == true)
                            _MetaPill(text: preview.siteName!.trim()),
                          if (preview.author?.trim().isNotEmpty == true)
                            _MetaPill(text: preview.author!.trim()),
                          if (preview.publishedAt != null)
                            _MetaPill(
                              text:
                                  '${preview.publishedAt!.year}-'
                                  '${preview.publishedAt!.month.toString().padLeft(2, '0')}-'
                                  '${preview.publishedAt!.day.toString().padLeft(2, '0')}',
                            ),
                        ],
                      ),
                      if (preview.warnings.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: context.palette.highlight,
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(color: context.palette.highlightBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.warning_amber_rounded,
                                    size: 16,
                                    color: context.palette.danger,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '导入前请检查',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: context.palette.danger,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              for (final warning in preview.warnings)
                                Text(
                                  '• $warning',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    height: 1.5,
                                    color: context.palette.inkSoft,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                      if (duplicate != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: context.palette.greenSoft,
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(color: context.palette.greenBorder),
                          ),
                          child: Text(
                            '这篇文章已经导入过：「${duplicate.title}」。可以直接打开已有文章，避免重复收藏。',
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.55,
                              color: context.palette.greenDeep,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      _organizationControls(),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        alignment: WrapAlignment.spaceBetween,
                        children: [
                          Text(
                            _tab == _PreviewTab.diff
                                ? '段落变更对比（导入时将采用 AI 整理稿）'
                                : '正文段落',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: context.palette.inkSoft,
                            ),
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (_tab != _PreviewTab.diff && !_editing)
                                Text(
                                  '取消勾选可去除无关段落',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: context.palette.muted,
                                  ),
                                ),
                              if (_tab != _PreviewTab.diff)
                                AppButton(
                                  label: _editing ? '完成编辑' : '编辑正文',
                                  variant: AppButtonVariant.ghost,
                                  size: AppButtonSize.compact,
                                  onPressed: _busy
                                      ? null
                                      : () => setState(_toggleEditor),
                                ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (_tab == _PreviewTab.diff && _diffSummary != null)
                        ArticleOrganizationDiffView(summary: _diffSummary!)
                      else if (_editing)
                        TextField(
                          key: const ValueKey('reading-import-body'),
                          controller: _body,
                          minLines: 4,
                          maxLines: 10,
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setState(() {}),
                        )
                      else
                        Container(
                          constraints: const BoxConstraints(maxHeight: 300),
                          decoration: BoxDecoration(
                            color: context.palette.panelTint,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: context.palette.cardBorder),
                          ),
                          child: Material(
                            type: MaterialType.transparency,
                            child: ListView.builder(
                              shrinkWrap: true,
                              itemCount: draft.paragraphs.length,
                              itemBuilder: (context, index) {
                                final removed = draft.removed.contains(index);
                                final paragraph = draft.paragraphs[index];
                                return CheckboxListTile(
                                  key: ValueKey('reading-import-paragraph-$index'),
                                  value: !removed,
                                  onChanged: _busy
                                      ? null
                                      : (value) => setState(() {
                                          if (removed) {
                                            draft.removed.remove(index);
                                          } else {
                                            draft.removed.add(index);
                                          }
                                        }),
                                  controlAffinity:
                                      ListTileControlAffinity.leading,
                                  dense: true,
                                  title: Text(
                                    '第 ${index + 1} 段',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: context.palette.muted,
                                    ),
                                  ),
                                  subtitle: Text(
                                    paragraph.length > 20000
                                        ? '${paragraph.substring(0, 500)}…（编辑正文可查看全文）'
                                        : paragraph,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      height: 1.5,
                                      color: removed
                                          ? context.palette.muted
                                          : context.palette.inkSoft,
                                      decoration: removed
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      if (content.trim().isEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          '至少保留一个正文段落。',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: context.palette.danger,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                alignment: WrapAlignment.end,
                children: [
                  AppButton(
                    label: '取消',
                    variant: AppButtonVariant.secondary,
                    onPressed: () => _pop(ArticleImportAction.cancel),
                  ),
                  if (duplicate != null) ...[
                    AppButton(
                      label: '仍然导入',
                      variant: AppButtonVariant.secondary,
                      onPressed: _busy || content.trim().isEmpty
                          ? null
                          : () => _pop(ArticleImportAction.import),
                    ),
                    AppButton(
                      label: '打开已有文章',
                      variant: AppButtonVariant.primary,
                      onPressed: () => _pop(ArticleImportAction.openExisting),
                    ),
                  ] else
                    AppButton(
                      label: '导入并阅读',
                      variant: AppButtonVariant.primary,
                      onPressed: _busy || content.trim().isEmpty
                          ? null
                          : () => _pop(ArticleImportAction.import),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ValidationBadge extends StatelessWidget {
  const _ValidationBadge({required this.status});

  final OrganizationValidationStatus status;

  @override
  Widget build(BuildContext context) {
    final isPassed = status == OrganizationValidationStatus.passed;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: isPassed ? context.palette.greenSoft : context.palette.highlight,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(
          color: isPassed ? context.palette.greenBorder : context.palette.highlightBorder,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isPassed ? Icons.check_circle_outline : Icons.warning_amber_rounded,
            size: 14,
            color: isPassed ? context.palette.greenDeep : context.palette.ink,
          ),
          const SizedBox(width: 4),
          Text(
            isPassed ? '校验通过' : '请复核',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: isPassed ? context.palette.greenDeep : context.palette.ink,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: context.palette.greenSoft,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 12, color: context.palette.greenDeep),
      ),
    );
  }
}
