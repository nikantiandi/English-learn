import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../application/reading_controller.dart';
import '../../domain/models.dart';
import '../../../theme.dart';
import '../../../widgets/ui_primitives.dart';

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
        barrierColor: context.palette.dialogBarrier,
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
    barrierColor: context.palette.dialogBarrier,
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
  final confirmed = await showAppConfirmDialog(
    context,
    title: '删除这篇文章？',
    message: '「${item.article.title}」将移至回收站，阅读进度、笔记和语境生词会保留，可随时撤销。',
    confirmLabel: '删除',
    cancelLabel: '取消',
    danger: true,
    icon: Icons.delete_outline,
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
    return Dialog(
      backgroundColor: context.palette.panel,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.dialog),
        side: BorderSide(color: context.palette.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text('编辑文章信息', style: AppTypography.sectionTitleFor(context.palette)),
              ),
              const SizedBox(height: AppSpacing.lg),
              TextField(
                key: const ValueKey('article-metadata-title-field'),
                controller: _titleController,
                autofocus: true,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                decoration: const InputDecoration(labelText: '标题'),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _folderController,
                decoration: const InputDecoration(labelText: '文件夹'),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _tagsController,
                decoration: const InputDecoration(
                  labelText: '标签',
                  hintText: '使用逗号分隔，例如：考研, 环境, 精读',
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AppButton(
                    label: '取消',
                    variant: AppButtonVariant.secondary,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  AppButton(
                    label: '保存',
                    variant: AppButtonVariant.primary,
                    onPressed: _submit,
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
    return Dialog(
      backgroundColor: context.palette.panel,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.dialog),
        side: BorderSide(color: context.palette.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text('编辑文章正文', style: AppTypography.sectionTitleFor(context.palette)),
              ),
              const SizedBox(height: AppSpacing.md),
              Flexible(
                child: SingleChildScrollView(
                  child: TextField(
                    key: const ValueKey('article-content-edit-field'),
                    controller: _contentController,
                    minLines: 12,
                    maxLines: 22,
                    decoration: const InputDecoration(
                      hintText: '粘贴或修改英文正文…',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AppButton(
                    label: '取消',
                    variant: AppButtonVariant.secondary,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  AppButton(
                    label: '保存',
                    variant: AppButtonVariant.primary,
                    onPressed: () =>
                        Navigator.of(context).pop(_contentController.text),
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
