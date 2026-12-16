import 'package:material_ui/material_ui.dart';

import '../../../theme.dart';
import '../../domain/article_organization.dart';
import '../../services/reading_ai_service.dart';

class ArticleOrganizeConfirmResult {
  const ArticleOrganizeConfirmResult({
    required this.mode,
    required this.compactConfirm,
  });

  final ArticleOrganizationMode mode;
  final bool compactConfirm;
}

Future<ArticleOrganizeConfirmResult?> showArticleOrganizeConfirmDialog(
  BuildContext context, {
  required ArticleOrganizationMode initialMode,
  required int wordCount,
  required int charCount,
  required bool isEmpty,
  required bool isOverLimit,
  required bool isLong,
  required int excludedCount,
  required bool editingOriginal,
  required bool editingOrganized,
  required bool hasExistingDraft,
  required ArticleOrganizationMode? lastAttemptedMode,
  required bool lastWasNotice,
  required bool initialCompactConfirm,
  required Future<ReadingAiAvailability> availabilityFuture,
}) {
  return showDialog<ArticleOrganizeConfirmResult>(
    context: context,
    builder: (_) => _ArticleOrganizeConfirmDialog(
      initialMode: initialMode,
      wordCount: wordCount,
      charCount: charCount,
      isEmpty: isEmpty,
      isOverLimit: isOverLimit,
      isLong: isLong,
      excludedCount: excludedCount,
      editingOriginal: editingOriginal,
      editingOrganized: editingOrganized,
      hasExistingDraft: hasExistingDraft,
      lastAttemptedMode: lastAttemptedMode,
      lastWasNotice: lastWasNotice,
      initialCompactConfirm: initialCompactConfirm,
      availabilityFuture: availabilityFuture,
    ),
  );
}

class _ArticleOrganizeConfirmDialog extends StatefulWidget {
  const _ArticleOrganizeConfirmDialog({
    required this.initialMode,
    required this.wordCount,
    required this.charCount,
    required this.isEmpty,
    required this.isOverLimit,
    required this.isLong,
    required this.excludedCount,
    required this.editingOriginal,
    required this.editingOrganized,
    required this.hasExistingDraft,
    required this.lastAttemptedMode,
    required this.lastWasNotice,
    required this.initialCompactConfirm,
    required this.availabilityFuture,
  });

  final ArticleOrganizationMode initialMode;
  final int wordCount;
  final int charCount;
  final bool isEmpty;
  final bool isOverLimit;
  final bool isLong;
  final int excludedCount;
  final bool editingOriginal;
  final bool editingOrganized;
  final bool hasExistingDraft;
  final ArticleOrganizationMode? lastAttemptedMode;
  final bool lastWasNotice;
  final bool initialCompactConfirm;
  final Future<ReadingAiAvailability> availabilityFuture;

  @override
  State<_ArticleOrganizeConfirmDialog> createState() =>
      _ArticleOrganizeConfirmDialogState();
}

class _ArticleOrganizeConfirmDialogState
    extends State<_ArticleOrganizeConfirmDialog> {
  late ArticleOrganizationMode _selectedMode;
  late bool _compactConfirm;
  late bool _rulesExpanded;
  ReadingAiAvailability? _availability;
  bool _loadingAvailability = true;

  @override
  void initState() {
    super.initState();
    _selectedMode = widget.initialMode;
    _compactConfirm = widget.initialCompactConfirm;
    _rulesExpanded = !widget.initialCompactConfirm;
    widget.availabilityFuture.then((result) {
      if (!mounted) return;
      setState(() {
        _availability = result;
        _loadingAvailability = false;
      });
    }).catchError((Object error) {
      if (!mounted) return;
      setState(() {
        _availability = ReadingAiAvailability(
          available: false,
          issue: '$error',
        );
        _loadingAvailability = false;
      });
    });
  }

  bool get _willRefresh {
    if (widget.lastAttemptedMode == _selectedMode &&
        (widget.hasExistingDraft || widget.lastWasNotice)) {
      return true;
    }
    return widget.lastAttemptedMode == null && widget.lastWasNotice;
  }

  bool get _aiReady => !_loadingAvailability && (_availability?.available ?? false);

  bool get _canOrganize => !widget.isEmpty && !widget.isOverLimit && _aiReady;

  String? get _blockingReason {
    if (widget.isEmpty) {
      return '当前正文为空，请至少保留一个正文段落后再整理。';
    }
    if (widget.isOverLimit) {
      return '当前正文超过 3,000 词或 20,000 字符上限，请先取消勾选无关段落或拆分后再整理。';
    }
    if (!_loadingAvailability && _availability != null && !_availability!.available) {
      return _availability!.issue ?? '当前未连接 AI 服务，暂无法发起整理。';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final modelName = _availability?.modelName?.trim();
    final blockingReason = _blockingReason;
    return AlertDialog(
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
          const Expanded(
            child: Text(
              '用 AI 整理该文章',
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (modelName != null && modelName.isNotEmpty)
            Container(
              key: const ValueKey('reading-import-ai-model'),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.panelTint,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                '模型：$modelName',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: AppColors.inkSoft,
                ),
              ),
            )
          else if (_loadingAvailability)
            Text(
              '检查模型中…',
              style: TextStyle(fontSize: 11, color: AppColors.muted),
            ),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '选择整理模式（已按文章来源自动预选）：',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 8),
              for (final mode in ArticleOrganizationMode.values) ...[
                _ModeOptionCard(
                  key: ValueKey('reading-import-ai-mode-${mode.code}'),
                  mode: mode,
                  selected: _selectedMode == mode,
                  onTap: () => setState(() => _selectedMode = mode),
                ),
                if (mode != ArticleOrganizationMode.values.last)
                  const SizedBox(height: 6),
              ],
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
                      '基准：原始文稿（约 ${widget.wordCount} 词 · ${widget.charCount} 字符），发送给 AI 会消耗模型 API 额度。',
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.5,
                        color: AppColors.inkSoft,
                      ),
                    ),
                    if (widget.hasExistingDraft)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '将基于当前勾选后的原始文稿重新整理（不会对上次整理稿二次改写）。',
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.5,
                            color: AppColors.inkSoft,
                          ),
                        ),
                      ),
                    if (widget.excludedCount > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '已排除 ${widget.excludedCount} 个未勾选段落，不会发送给 AI。',
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.5,
                            color: AppColors.inkSoft,
                          ),
                        ),
                      ),
                    if (widget.editingOriginal)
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
                    if (widget.editingOrganized)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '确认后将退出整理稿编辑，并基于原始文稿重新整理。',
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.5,
                            color: AppColors.inkSoft,
                          ),
                        ),
                      ),
                    if (widget.isLong)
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
                    if (_willRefresh && _canOrganize)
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
              const SizedBox(height: 10),
              Row(
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () =>
                        setState(() => _rulesExpanded = !_rulesExpanded),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _rulesExpanded
                                ? Icons.expand_more
                                : Icons.chevron_right,
                            size: 16,
                            color: AppColors.inkSoft,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'AI 将会做什么（整理规则与保护）',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: AppColors.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  InkWell(
                    key: const ValueKey('reading-import-ai-compact-toggle'),
                    borderRadius: BorderRadius.circular(6),
                    onTap: () =>
                        setState(() => _compactConfirm = !_compactConfirm),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _compactConfirm
                                ? Icons.check_box
                                : Icons.check_box_outline_blank,
                            size: 15,
                            color: _compactConfirm
                                ? AppColors.greenDeep
                                : AppColors.muted,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '下次默认收起',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.inkSoft,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (_rulesExpanded) ...[
                const SizedBox(height: 8),
                const _AiActionItem(
                  title: '衔接碎片与修复排版',
                  detail:
                      '按选定模式合并断行、快讯、采访或分散图注，修复断句与标点，整理为适合精读的自然段落。',
                ),
                const SizedBox(height: 6),
                const _AiActionItem(
                  title: '清理无关噪音',
                  detail: '删除广告、页面导航、页眉页脚与完全重复的噪音内容，尽量不改动正文语义。',
                ),
                const SizedBox(height: 6),
                const _AiActionItem(
                  title: '保留原文词汇、难度与事实',
                  detail:
                      '尽量逐句保留原词、句式、数字、时间、观点与引语；不会概括缩写、降低难度、编造内容或翻译成中文。',
                ),
                const SizedBox(height: 6),
                const _AiActionItem(
                  title: '分级校验，可随时对比与切回原文',
                  detail:
                      '新增编造数字或极端删改会自动拦截；清理含数字噪音会标出复核提醒。整理后可在「原始文稿」「AI 整理稿」「变更对比」间自由切换。',
                ),
              ],
              if (blockingReason != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.dangerSoft,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: AppColors.dangerBorder),
                  ),
                  child: Text(
                    blockingReason,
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
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const ValueKey('reading-import-ai-organize-confirm'),
          onPressed: _canOrganize
              ? () => Navigator.of(context).pop(
                  ArticleOrganizeConfirmResult(
                    mode: _selectedMode,
                    compactConfirm: _compactConfirm,
                  ),
                )
              : null,
          child: const Text('开始 AI 整理'),
        ),
      ],
    );
  }
}

class _ModeOptionCard extends StatelessWidget {
  const _ModeOptionCard({
    super.key,
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final ArticleOrganizationMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.greenSoft : AppColors.panelTint,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: selected ? AppColors.greenBorder : AppColors.cardBorder,
              width: selected ? 1.2 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: 16,
                  color: selected ? AppColors.greenDeep : AppColors.muted,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mode.label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: selected ? AppColors.greenDeep : AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      mode.description,
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.45,
                        color: AppColors.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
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
                fontSize: 11.5,
                height: 1.5,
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
