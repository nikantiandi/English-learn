import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../application/reading_controller.dart';
import '../../domain/models.dart';
import '../../../theme.dart';

void _showArticleSnack(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
  );
}

Future<void> showEditArticleMetadataDialog(
  BuildContext context,
  ReadingController controller,
  ArticleListItem item,
) async {
  final ReadingArticle? article;
  try {
    article = await controller.getArticleForEdit(item.article.id);
  } catch (error) {
    if (context.mounted) _showArticleSnack(context, '读取文章失败：$error');
    return;
  }
  if (article == null || !context.mounted) return;
  final result =
      await showDialog<({String title, String? folder, List<String> tags})>(
        context: context,
        builder: (_) => _EditArticleMetadataDialog(article: article!),
      );
  if (result == null || !context.mounted) return;
  try {
    await controller.updateArticle(
      id: article.id,
      title: result.title,
      content: article.content,
      folder: result.folder,
      tags: result.tags,
    );
  } catch (error) {
    if (context.mounted) _showArticleSnack(context, '保存文章信息失败：$error');
  }
}

Future<void> showEditArticleContentDialog(
  BuildContext context,
  ReadingController controller,
  ArticleListItem item,
) async {
  final ReadingArticle? article;
  try {
    article = await controller.getArticleForEdit(item.article.id);
  } catch (error) {
    if (context.mounted) _showArticleSnack(context, '读取文章失败：$error');
    return;
  }
  if (article == null || !context.mounted) return;
  final content = await showDialog<String>(
    context: context,
    builder: (_) => _EditArticleContentDialog(initialContent: article!.content),
  );
  if (content == null || !context.mounted) return;
  try {
    await controller.updateArticle(
      id: article.id,
      title: article.title,
      content: content,
      folder: article.folder,
      tags: article.tags,
    );
  } catch (error) {
    if (context.mounted) _showArticleSnack(context, '保存正文失败：$error');
  }
}

Future<void> showDeleteArticleDialog(
  BuildContext context,
  ReadingController controller,
  ArticleListItem item,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('删除这篇文章？'),
      content: Text('「${item.article.title}」将移至回收站，阅读进度、笔记和语境生词会保留，可随时撤销。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('删除'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await controller.deleteArticle(item.article.id);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text('已移至回收站：${item.article.title}'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
        persist: false,
        action: SnackBarAction(
          label: '撤销',
          onPressed: () => unawaited(() async {
            try {
              await controller.restoreArticle(item.article.id);
            } catch (error) {
              messenger.showSnackBar(
                SnackBar(
                  content: Text('恢复文章失败：$error'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            }
          }()),
        ),
      ),
    );
  } catch (error) {
    if (context.mounted) _showArticleSnack(context, '删除文章失败：$error');
  }
}

class _EditArticleMetadataDialog extends StatefulWidget {
  const _EditArticleMetadataDialog({required this.article});

  final ReadingArticle article;

  @override
  State<_EditArticleMetadataDialog> createState() =>
      _EditArticleMetadataDialogState();
}

class _EditArticleMetadataDialogState
    extends State<_EditArticleMetadataDialog> {
  late final TextEditingController _titleController;
  late final TextEditingController _folderController;
  late final TextEditingController _tagsController;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.article.title);
    _folderController = TextEditingController(
      text: widget.article.folder ?? '',
    );
    _tagsController = TextEditingController(
      text: widget.article.tags.join(', '),
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _folderController.dispose();
    _tagsController.dispose();
    super.dispose();
  }

  void _submit() {
    final folder = _folderController.text.trim();
    final tags = _tagsController.text
        .split(RegExp(r'[,，]'))
        .map((tag) => tag.trim())
        .where((tag) => tag.isNotEmpty)
        .toSet()
        .toList(growable: false);
    Navigator.of(context).pop((
      title: _titleController.text,
      folder: folder.isEmpty ? null : folder,
      tags: tags,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('编辑文章信息'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('article-metadata-title-field'),
              controller: _titleController,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              decoration: const InputDecoration(labelText: '标题'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _folderController,
              decoration: const InputDecoration(labelText: '文件夹'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _tagsController,
              decoration: const InputDecoration(
                labelText: '标签',
                hintText: '使用逗号分隔，例如：考研, 环境, 精读',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _submit, child: const Text('保存')),
      ],
    );
  }
}

class _EditArticleContentDialog extends StatefulWidget {
  const _EditArticleContentDialog({required this.initialContent});

  final String initialContent;

  @override
  State<_EditArticleContentDialog> createState() =>
      _EditArticleContentDialogState();
}

class _EditArticleContentDialogState extends State<_EditArticleContentDialog> {
  late final TextEditingController _contentController;

  @override
  void initState() {
    super.initState();
    _contentController = TextEditingController(text: widget.initialContent);
  }

  @override
  void dispose() {
    _contentController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('编辑文章正文'),
      content: SizedBox(
        width: 720,
        child: TextField(
          key: const ValueKey('article-content-edit-field'),
          controller: _contentController,
          minLines: 12,
          maxLines: 24,
          decoration: const InputDecoration(
            hintText: '粘贴或修改英文正文…',
            border: OutlineInputBorder(),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_contentController.text),
          child: const Text('保存'),
        ),
      ],
    );
  }
}
