import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../reader_colors.dart';

Future<({String note, String color, bool delete})?> showReaderAnnotationDialog(
  BuildContext context,
  ReadingAnnotation annotation,
  ReaderColors colors,
) {
  final noteController = TextEditingController(text: annotation.note ?? '');
  var selectedColor = annotation.color ?? readingHighlightPalette.first.value;
  return showDialog<({String note, String color, bool delete})>(
    context: context,
    builder: (dialogContext) => Theme(
      data: readingDialogTheme(colors),
      child: StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            annotation.kind == ReadingAnnotationKind.phrase
                ? '编辑划线与批注'
                : '编辑批注',
          ),
          content: SizedBox(
            width: 420,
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
                      fontSize: 12,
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
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final item in readingHighlightPalette)
                      ChoiceChip(
                        label: Text(
                          item.label,
                          style: TextStyle(
                            color: selectedColor == item.value
                                ? colors.accent
                                : colors.text,
                          ),
                        ),
                        selected: selectedColor == item.value,
                        onSelected: (_) =>
                            setDialogState(() => selectedColor = item.value),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.of(dialogContext)
                      .pop((note: '', color: selectedColor, delete: true)),
              child: const Text('删除高亮'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop((
                note: noteController.text,
                color: selectedColor,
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
  final controller = TextEditingController(text: existingNote ?? '');
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => Theme(
      data: readingDialogTheme(colors),
      child: AlertDialog(
        title: Text(existingNote == null ? '添加段落笔记' : '编辑段落笔记'),
        content: TextField(
          controller: controller,
          minLines: 4,
          maxLines: 8,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: '记录理解、疑问或值得复盘的表达…',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: const Text('保存'),
          ),
        ],
      ),
    ),
  ).whenComplete(controller.dispose);
}

Future<String?> showReaderWordDialog(
  BuildContext context,
  SavedWordContext word,
  ReaderColors colors,
) {
  final noteController = TextEditingController(text: word.note ?? '');
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => Theme(
      data: readingDialogTheme(colors),
      child: AlertDialog(
        title: Text('编辑 ${word.lemma} 的语境笔记'),
        content: TextField(
          controller: noteController,
          minLines: 3,
          maxLines: 6,
          decoration: const InputDecoration(
            hintText: '记录这个词在本文中的理解…',
            border: OutlineInputBorder(),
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
  ).whenComplete(noteController.dispose);
}
