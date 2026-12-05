import 'package:material_ui/material_ui.dart';

import '../domain/models.dart';
import '../domain/text_utils.dart';
import '../../theme.dart';

Future<ArticleImportResult> showArticleImportPreviewDialog(
  BuildContext context,
  ArticleImportPreview preview,
) async {
  final result = await showDialog<ArticleImportResult>(
    context: context,
    builder: (_) => _ArticleImportPreviewDialog(preview: preview),
  );
  return result ??
      ArticleImportResult(
        action: ArticleImportAction.cancel,
        title: preview.title,
        content: preview.content,
      );
}

class _ArticleImportPreviewDialog extends StatefulWidget {
  const _ArticleImportPreviewDialog({required this.preview});

  final ArticleImportPreview preview;

  @override
  State<_ArticleImportPreviewDialog> createState() =>
      _ArticleImportPreviewDialogState();
}

class _ArticleImportPreviewDialogState
    extends State<_ArticleImportPreviewDialog> {
  late final TextEditingController _titleController;
  late final List<String> _paragraphs;
  late final Set<int> _removedParagraphs;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.preview.title);
    _paragraphs = splitReadingParagraphs(widget.preview.content);
    _removedParagraphs = {};
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  String get _content => [
    for (var i = 0; i < _paragraphs.length; i++)
      if (!_removedParagraphs.contains(i)) _paragraphs[i],
  ].join('\n\n');

  void _toggleParagraph(int index, bool? checked) {
    setState(() {
      if (checked == false) {
        _removedParagraphs.add(index);
      } else {
        _removedParagraphs.remove(index);
      }
    });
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
    return AlertDialog(
      backgroundColor: AppColors.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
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
                  _MetaPill(text: preview.difficulty.label),
                  _MetaPill(text: preview.difficulty.examLabel),
                  if (preview.siteName != null)
                    _MetaPill(text: preview.siteName!),
                  if (preview.author != null) _MetaPill(text: preview.author!),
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
                    border: Border.all(color: const Color(0xFFE8D7B5)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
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
                          style: const TextStyle(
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
                    border: Border.all(color: const Color(0xFFC4D39D)),
                  ),
                  child: Text(
                    '这篇文章已经导入过：「${duplicate.title}」。可以直接打开已有文章，避免重复收藏。',
                    style: const TextStyle(
                      fontSize: 11.5,
                      height: 1.55,
                      color: AppColors.greenDeep,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  const Text(
                    '正文段落',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.inkSoft,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '取消勾选可删除抓错的首尾噪音段落',
                    style: TextStyle(fontSize: 10.5, color: AppColors.muted),
                  ),
                ],
              ),
              const SizedBox(height: 6),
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
                    itemCount: _paragraphs.length,
                    itemBuilder: (context, index) {
                      final removed = _removedParagraphs.contains(index);
                      final paragraph = _paragraphs[index];
                      return CheckboxListTile(
                        key: ValueKey('reading-import-paragraph-$index'),
                        value: !removed,
                        onChanged: (value) => _toggleParagraph(index, value),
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
                          paragraph.length > 220
                              ? '${paragraph.substring(0, 217)}…'
                              : paragraph,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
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
                const Text(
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
            onPressed: content.trim().isEmpty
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
            onPressed: content.trim().isEmpty
                ? null
                : () => _pop(ArticleImportAction.import),
            child: const Text('导入并阅读'),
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
        style: const TextStyle(fontSize: 10.5, color: AppColors.greenDeep),
      ),
    );
  }
}
