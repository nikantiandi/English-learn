import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../theme/mobile_theme.dart';
import 'reader_markdown_text.dart';

typedef ParagraphNoteDialogResult = ({
  String action,
  String snippet,
  String note,
  String color,
});

/// Opens the Markdown table-of-contents bottom sheet.
Future<void> showReaderTocSheet({
  required BuildContext context,
  required List<MobileTocEntry> entries,
  required ValueChanged<int> onJumpToParagraph,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: SizedBox(
        height: 380,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Text(
                '文章目录 (${entries.length})',
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: entries.length,
                itemBuilder: (_, i) {
                  final entry = entries[i];
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.only(
                      left: 12.0 * (entry.level - 1) + 8.0,
                      right: 8,
                    ),
                    title: Text(
                      entry.title,
                      style: TextStyle(
                        fontWeight:
                            entry.level == 1 ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                    trailing: Text(
                      'P${entry.paragraphIndex + 1}',
                      style: Theme.of(ctx).textTheme.labelSmall,
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      onJumpToParagraph(entry.paragraphIndex);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Opens the long-press action menu for a paragraph.
Future<void> showParagraphActionsSheet({
  required BuildContext context,
  required int paragraphIndex,
  required bool hasBookmark,
  required VoidCallback onSpeakFromHere,
  required VoidCallback onToggleBookmark,
  required VoidCallback onAddNote,
  required VoidCallback onCopyText,
}) {
  final palette = MobileAppPalette.of(context);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Text(
                '第 ${paragraphIndex + 1} 段操作',
                style: Theme.of(ctx).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: palette.ink,
                    ),
              ),
            ),
            ListTile(
              leading: Icon(Icons.volume_up_outlined, color: palette.greenDeep),
              title: const Text('从本段开始朗读'),
              subtitle: const Text('离线英语语音朗读并自动连读下一段'),
              onTap: () {
                Navigator.pop(ctx);
                onSpeakFromHere();
              },
            ),
            ListTile(
              leading: Icon(
                hasBookmark ? Icons.bookmark : Icons.bookmark_border,
                color: hasBookmark ? palette.starActive : palette.greenDeep,
              ),
              title: Text(hasBookmark ? '取消本段书签' : '添加段落书签'),
              onTap: () {
                Navigator.pop(ctx);
                onToggleBookmark();
              },
            ),
            ListTile(
              leading: Icon(Icons.edit_note, color: palette.greenDeep),
              title: const Text('添加高亮与笔记'),
              onTap: () {
                Navigator.pop(ctx);
                onAddNote();
              },
            ),
            ListTile(
              leading: Icon(Icons.copy_outlined, color: palette.inkSoft),
              title: const Text('复制本段文本'),
              onTap: () {
                Navigator.pop(ctx);
                onCopyText();
              },
            ),
          ],
        ),
      ),
    ),
  );
}

/// Shows the highlight-color + note editor dialog for a paragraph.
Future<ParagraphNoteDialogResult?> showParagraphNoteDialog({
  required BuildContext context,
  required int paragraphIndex,
  required String paragraph,
  MobileReadingAnnotation? editing,
}) async {
  final defaultSnippet = editing?.selectedText.isNotEmpty == true
      ? editing!.selectedText
      : (paragraph.length > 140 ? paragraph.substring(0, 140) : paragraph);
  final snippetCtrl = TextEditingController(text: defaultSnippet);
  final noteCtrl = TextEditingController(text: editing?.note ?? '');
  var selectedColor =
      editing?.color.isNotEmpty == true ? editing!.color : 'yellow';

  const colorOptions = <(String, String, Color)>[
    ('yellow', '暖黄', Color(0xFFF6D96B)),
    ('green', '松绿', Color(0xFF8CC48A)),
    ('blue', '雾蓝', Color(0xFF87BBE8)),
    ('pink', '浅樱', Color(0xFFEBA0BC)),
  ];

  final action = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        title: Text(
          editing == null
              ? '第 ${paragraphIndex + 1} 段 · 高亮与笔记'
              : '第 ${paragraphIndex + 1} 段 · 编辑标注',
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: snippetCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: '高亮摘录片段（正文中自动标色）',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  for (final (code, label, swatch) in colorOptions)
                    ChoiceChip(
                      selected: selectedColor == code,
                      avatar: CircleAvatar(
                        backgroundColor: swatch,
                        radius: 7,
                      ),
                      label: Text(label),
                      onSelected: (_) =>
                          setDialogState(() => selectedColor = code),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteCtrl,
                maxLines: 4,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: '笔记 / 句意理解 / 语法拆解',
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          if (editing != null)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'delete'),
              style: TextButton.styleFrom(
                foregroundColor: MobileAppPalette.of(ctx).danger,
              ),
              child: const Text('删除'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'save'),
            child: const Text('保存标注'),
          ),
        ],
      ),
    ),
  );

  final snippet = snippetCtrl.text.trim().isNotEmpty
      ? snippetCtrl.text.trim()
      : (paragraph.length > 160 ? paragraph.substring(0, 160) : paragraph);
  final note = noteCtrl.text;
  snippetCtrl.dispose();
  noteCtrl.dispose();

  if (action == null || action == 'cancel') return null;
  return (
    action: action,
    snippet: snippet,
    note: note,
    color: selectedColor,
  );
}

/// Confirms deleting the current reading article.
Future<bool> showDeleteArticleConfirmDialog(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('删除文章'),
      content: const Text('确定删除这篇文章吗？删除操作会同步到云端与电脑端。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: FilledButton.styleFrom(
            backgroundColor: MobileAppPalette.of(ctx).danger,
          ),
          child: const Text('删除'),
        ),
      ],
    ),
  );
  return ok == true;
}
