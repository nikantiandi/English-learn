import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../widgets/ui_primitives.dart';
import '../../domain/models.dart';
import '../reader_colors.dart';

Color _readerBarrierColor(ReaderColors colors) {
  final isDark =
      ThemeData.estimateBrightnessForColor(colors.background) ==
      Brightness.dark;
  return isDark ? Colors.black54 : Colors.black26;
}

double _dialogContentWidth(BuildContext context) =>
    math.min(420.0, math.max(240.0, MediaQuery.sizeOf(context).width - 80.0));

Future<({String note, bool delete})?> showReaderAnnotationDialog(
  BuildContext context,
  ReadingAnnotation annotation,
  ReaderColors colors,
) {
  final noteController = TextEditingController(text: annotation.note ?? '');
  final isDark =
      ThemeData.estimateBrightnessForColor(colors.background) ==
      Brightness.dark;
  return showDialog<({String note, bool delete})>(
    context: context,
    barrierColor: _readerBarrierColor(colors),
    builder: (dialogContext) => Theme(
      data: readingDialogTheme(colors),
      child: Builder(
        builder: (context) => AlertDialog(
          title: const Text('编辑批注'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SizedBox(
              width: _dialogContentWidth(context),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (annotation.selectedText?.isNotEmpty == true) ...[
                    Text(
                      annotation.selectedText!,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.5,
                        color: colors.secondary,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: noteController,
                    minLines: 3,
                    maxLines: 6,
                    decoration: const InputDecoration(
                      hintText: '添加批注、理解或提醒…',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            AppButton(
              label: '删除',
              variant: AppButtonVariant.danger,
              foregroundColor: colors.danger,
              backgroundColor: colors.danger.withValues(
                alpha: isDark ? 0.14 : 0.1,
              ),
              borderColor: colors.danger.withValues(alpha: 0.45),
              focusRingColor: colors.focusRing,
              onPressed: () async {
                final confirmed = await showAppConfirmDialog(
                  context,
                  title: '删除这条批注？',
                  message: '删除后无法恢复。',
                  confirmLabel: '确认删除',
                  danger: true,
                  icon: Icons.delete_outline_rounded,
                );
                if (confirmed == true && dialogContext.mounted) {
                  Navigator.of(dialogContext).pop((note: '', delete: true));
                }
              },
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop((
                note: noteController.text,
                delete: false,
              )),
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    ),
  ).whenComplete(noteController.dispose);
}

Future<String?> showReaderNoteDialog(
  BuildContext context,
  String? existingNote,
  ReaderColors colors,
) {
  return showDialog<String>(
    context: context,
    barrierColor: _readerBarrierColor(colors),
    builder: (_) => Theme(
      data: readingDialogTheme(colors),
      child: _ParagraphNoteDialog(existingNote: existingNote),
    ),
  );
}

class _ParagraphNoteDialog extends StatefulWidget {
  const _ParagraphNoteDialog({required this.existingNote});

  final String? existingNote;

  @override
  State<_ParagraphNoteDialog> createState() => _ParagraphNoteDialogState();
}

class _ParagraphNoteDialogState extends State<_ParagraphNoteDialog> {
  late final _controller = TextEditingController(text: widget.existingNote);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _confirmDelete() async {
    final theme = Theme.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Theme(
        data: theme,
        child: AlertDialog(
          title: const Text('删除段落笔记？'),
          content: const Text('删除后无法恢复。段落收藏和其他批注会保留。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.error,
                foregroundColor: theme.colorScheme.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('确认删除'),
            ),
          ],
        ),
      ),
    );
    // saveNote treats an empty string as deletion; null cancels the edit.
    if (confirmed == true && mounted) Navigator.of(context).pop('');
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existingNote != null;
    return AlertDialog(
      title: Text(editing ? '编辑段落笔记' : '添加段落笔记'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SizedBox(
          width: _dialogContentWidth(context),
          child: TextField(
            controller: _controller,
            minLines: 4,
            maxLines: 8,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: '记录理解、疑问或值得复盘的表达…',
              border: OutlineInputBorder(),
            ),
          ),
        ),
      ),
      actions: [
        if (editing)
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: _confirmDelete,
            child: const Text('删除笔记'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () {
            if (editing && _controller.text.trim().isEmpty) {
              _confirmDelete();
              return;
            }
            Navigator.of(context).pop(_controller.text);
          },
          child: const Text('保存'),
        ),
      ],
    );
  }
}

Future<String?> showReaderWordDialog(
  BuildContext context,
  SavedWordContext word,
  ReaderColors colors,
) {
  final noteController = TextEditingController(text: word.note ?? '');
  return showDialog<String>(
    context: context,
    barrierColor: _readerBarrierColor(colors),
    builder: (dialogContext) => Theme(
      data: readingDialogTheme(colors),
      child: Builder(
        builder: (context) => AlertDialog(
          title: Text('编辑 ${word.lemma} 的语境笔记'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SizedBox(
              width: _dialogContentWidth(context),
              child: TextField(
                controller: noteController,
                minLines: 3,
                maxLines: 6,
                decoration: const InputDecoration(
                  hintText: '记录这个词在本文中的理解…',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(noteController.text),
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    ),
  ).whenComplete(noteController.dispose);
}
