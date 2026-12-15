import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../application/reading_controller.dart';
import '../domain/article_organization.dart';
import '../domain/article_difficulty.dart';
import '../domain/models.dart';
import '../domain/text_utils.dart';
import '../../theme.dart';

Future<ArticleImportResult> showArticleImportPreviewDialog(
  BuildContext context,
  ArticleImportPreview preview, {
  ReadingController? reading,
  bool manual = false,
}) async {
  final result = await showDialog<ArticleImportResult>(
    context: context,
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

class _ArticleImportPreviewDialogState
    extends State<_ArticleImportPreviewDialog> {
  late final TextEditingController _titleController;
  final _body = TextEditingController();
  late _Draft _original;
  _Draft? _organized;
  late int _inputWords;
  bool _useAi = false;
  bool _editing = false;
  bool _busy = false;
  String? _notice;
  ImportPlan? _plan;

  _Draft get _current => _useAi ? _organized! : _original;
  String get _content => _editing ? _body.text : _current.content;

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
      unawaited(_organize(manual: widget.manual));
    }
  }

  @override
  void dispose() {
    _body.dispose();
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _confirmAndOrganize() async {
    if (_busy) return;
    final text = _content;
    final trimmed = text.trim();
    final wordCount = countEnglishWords(text);
    final charCount = text.length;
    final isEmpty = trimmed.isEmpty;
    final isOverLimit = wordCount > 3000 || charCount > 20000;
    final isLong = !isOverLimit && (wordCount > 1500 || charCount > 10000);
    final hasReading = widget.reading != null;
    final canOrganize = !isEmpty && !isOverLimit && hasReading;
    final excludedCount = _editing ? 0 : _current.removed.length;
    final willRefresh = _notice != null || _organized != null;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: AppColors.border),
        ),
        title: Row(
          children: [
            Icon(
              Icons.auto_awesome_outlined,
              size: 18,
              color: AppColors.greenDeep,
            ),
            const SizedBox(width: 8),
            const Text('用 AI 整理该文章'),
          ],
        ),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '确认后，将把当前勾选的正文发送给已配置的 AI 模型整理。AI 将会：',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.55,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 10),
                const _AiActionItem(
                  title: '衔接碎片与修复排版',
                  detail:
                      '按事件脉络合并快讯、采访、视频转录或分散图注，修复断句与标点，整理为适合精读的自然段落。',
                ),
                const SizedBox(height: 8),
                const _AiActionItem(
                  title: '清理无关噪音',
                  detail: '删除广告、页面导航与完全重复的噪音内容，仅补充必要的指代和过渡衔接。',
                ),
                const SizedBox(height: 8),
                const _AiActionItem(
                  title: '保留原文词汇、难度与事实',
                  detail:
                      '尽量逐句保留原词、句式、数字、时间、观点与引语；不会概括缩写、降低难度、编造内容或翻译成中文。',
                ),
                const SizedBox(height: 8),
                const _AiActionItem(
                  title: '自动校验，可随时切回原文',
                  detail:
                      '若原文已连贯完整会保留不变；若整理结果与原文差异过大（或改动数字）会自动拦截。整理后可在「原始文稿」与「AI 整理稿」之间随时切换。',
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.panelTint,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: AppColors.cardBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '当前将发送约 $wordCount 词（$charCount 字符）给 AI，会消耗模型 API 额度。',
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.5,
                          color: AppColors.inkSoft,
                        ),
                      ),
                      if (excludedCount > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '已排除 $excludedCount 个未勾选段落，不会发送给 AI。',
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.5,
                              color: AppColors.inkSoft,
                            ),
                          ),
                        ),
                      if (_editing)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '确认后将先保存当前正文编辑内容，再发送给 AI 整理。',
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.5,
                              color: AppColors.inkSoft,
                            ),
                          ),
                        ),
                      if (isLong)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '当前文章较长，整理会消耗较多额度且耗时略长。',
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.5,
                              color: AppColors.inkSoft,
                            ),
                          ),
                        ),
                      if (willRefresh && canOrganize)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '本次将重新请求 AI 整理，不复用上次缓存结果。',
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.5,
                              color: AppColors.inkSoft,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (!canOrganize) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.highlight,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: AppColors.highlightBorder),
                    ),
                    child: Text(
                      isEmpty
                          ? '当前正文为空，请至少保留一个正文段落后再整理。'
                          : isOverLimit
                          ? '当前正文超过 3,000 词或 20,000 字符上限，请先取消勾选无关段落或拆分后再整理。'
                          : '当前未连接 AI 服务，暂无法发起整理。',
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.5,
                        color: AppColors.danger,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const ValueKey('reading-import-ai-organize-confirm'),
            onPressed: canOrganize
                ? () => Navigator.of(dialogContext).pop(true)
                : null,
            child: const Text('开始 AI 整理'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (_editing) {
      setState(_toggleEditor);
    }
    await _organize(manual: true, forceRefresh: willRefresh);
  }

  Future<void> _organize({
    required bool manual,
    bool forceRefresh = false,
  }) async {
    final reading = widget.reading;
    if (_busy || reading == null) return;
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      var input = widget.preview;
      // 手动请求仅包含当前勾选且编辑后的正文，不重新发送被删掉的段落。
      if (manual && _content != input.content) {
        input = await reading.previewContent(
          content: _content,
          title: input.title,
          sourceType: input.sourceType,
        );
        if (!mounted) return;
        if (planImport(input, reading.settings) == ImportPlan.overLimit) {
          _notice = '编辑后的正文超过整理上限，未发送给 AI。';
          return;
        }
      }
      _inputWords = input.wordCount;
      final result = await reading.organizeImport(
        input,
        manual: manual,
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      if (result == input.content) {
        _notice = '无需整理，已保留原文。';
      } else {
        _organized = _Draft(result);
        _useAi = true;
        _notice = null;
      }
    } on FormatException {
      _notice = '整理稿与原文差异过大，已保留原文。';
    } catch (_) {
      _notice = 'AI 整理失败，已保留原文。请检查模型设置或网络。';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toggleEditor() {
    if (!_editing) {
      _body.text = _current.content;
    } else if (_useAi) {
      _organized = _Draft(_body.text);
    } else {
      _original = _Draft(_body.text);
    }
    _editing = !_editing;
  }

  Widget _organizationControls() {
    final organizeButton = OutlinedButton.icon(
      key: const ValueKey('reading-import-ai-organize'),
      onPressed: _busy ? null : _confirmAndOrganize,
      icon: _busy
          ? SizedBox(
              width: 13,
              height: 13,
              child: CircularProgressIndicator(
                strokeWidth: 1.8,
                color: AppColors.greenDeep,
              ),
            )
          : const Icon(Icons.auto_awesome_outlined, size: 15),
      label: Text(_busy ? 'AI 正在整理…' : '用 AI 整理该文章'),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.greenDeep,
        side: BorderSide(color: AppColors.greenBorder),
        backgroundColor: AppColors.greenSoft,
        minimumSize: const Size(0, 32),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );

    if (_busy) {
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
                'AI 正在整理原稿…',
                style: TextStyle(fontSize: 12, color: AppColors.inkSoft),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const LinearProgressIndicator(),
        ],
      );
    }

    if (_organized != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              organizeButton,
              for (final ai in [false, true])
                ChoiceChip(
                  label: Text(ai ? 'AI 整理稿' : '原始文稿'),
                  selected: _useAi == ai,
                  onSelected: (_) => setState(() {
                    if (_editing) _toggleEditor();
                    _useAi = ai;
                  }),
                ),
              Text(
                '原稿 $_inputWords 词 → 整理后 ${countEnglishWords(_useAi ? _content : _organized!.content)} 词',
                style: TextStyle(fontSize: 12, color: AppColors.inkSoft),
              ),
            ],
          ),
          if (_notice != null) ...[
            const SizedBox(height: 6),
            Text(
              _notice!,
              style: TextStyle(fontSize: 12, color: AppColors.inkSoft),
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
            style: TextStyle(fontSize: 12, color: AppColors.inkSoft),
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
    return AlertDialog(
      backgroundColor: AppColors.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppColors.border),
      ),
      title: const Text('确认导入文章'),
      content: SizedBox(
        width: 720,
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
                    color: AppColors.highlight,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: AppColors.highlightBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            size: 15,
                            color: AppColors.danger,
                          ),
                          SizedBox(width: 6),
                          Text(
                            '导入前请检查',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.danger,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      for (final warning in preview.warnings)
                        Text(
                          '• $warning',
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.5,
                            color: AppColors.inkSoft,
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
                    color: AppColors.greenSoft,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: AppColors.greenBorder),
                  ),
                  child: Text(
                    '这篇文章已经导入过：「${duplicate.title}」。可以直接打开已有文章，避免重复收藏。',
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.55,
                      color: AppColors.greenDeep,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              _organizationControls(),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    '正文段落',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.inkSoft,
                    ),
                  ),
                  const Spacer(),
                  if (!_editing)
                    Flexible(
                      child: Text(
                        '取消勾选可去除无关段落',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                  TextButton(
                    onPressed: _busy ? null : () => setState(_toggleEditor),
                    child: Text(_editing ? '完成编辑' : '编辑正文'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (_editing)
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
                    color: AppColors.panelTint,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.cardBorder),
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
                          controlAffinity: ListTileControlAffinity.leading,
                          dense: true,
                          title: Text(
                            '第 ${index + 1} 段',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: AppColors.muted,
                            ),
                          ),
                          subtitle: Text(
                            paragraph.length > 20000
                                ? '${paragraph.substring(0, 500)}…（编辑正文可查看全文）'
                                : paragraph,
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.5,
                              color: removed
                                  ? AppColors.muted
                                  : AppColors.inkSoft,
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
                  style: TextStyle(fontSize: 11.5, color: AppColors.danger),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => _pop(ArticleImportAction.cancel),
          child: const Text('取消'),
        ),
        if (duplicate != null) ...[
          OutlinedButton(
            onPressed: _busy || content.trim().isEmpty
                ? null
                : () => _pop(ArticleImportAction.import),
            child: const Text('仍然导入'),
          ),
          FilledButton(
            onPressed: () => _pop(ArticleImportAction.openExisting),
            child: const Text('打开已有文章'),
          ),
        ] else
          FilledButton(
            onPressed: _busy || content.trim().isEmpty
                ? null
                : () => _pop(ArticleImportAction.import),
            child: const Text('导入并阅读'),
          ),
      ],
    );
  }
}

class _AiActionItem extends StatelessWidget {
  const _AiActionItem({required this.title, required this.detail});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              color: AppColors.greenDeep,
              shape: BoxShape.circle,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text.rich(
            TextSpan(
              style: TextStyle(
                fontSize: 12,
                height: 1.55,
                color: AppColors.inkSoft,
              ),
              children: [
                TextSpan(
                  text: '$title：',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
                TextSpan(text: detail),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.greenSoft,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 10.5, color: AppColors.greenDeep),
      ),
    );
  }
}
