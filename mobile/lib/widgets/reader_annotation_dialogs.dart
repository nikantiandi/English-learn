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
  VoidCallback? onSelectPhrase,
}) {
  final palette = MobileAppPalette.of(context);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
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
            if (onSelectPhrase != null)
              ListTile(
                leading: Icon(Icons.text_fields_rounded, color: palette.greenDeep),
                title: const Text('自由划词 / 选短语'),
                subtitle: const Text('拖选短语或句段，精准查词、高亮或写笔记'),
                onTap: () {
                  Navigator.pop(ctx);
                  onSelectPhrase();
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

/// Opens a sheet with selectable paragraph text so learners can drag-select
/// arbitrary phrases/clauses for lookup, highlighting, or note-taking.
Future<void> showPhraseSelectionSheet({
  required BuildContext context,
  required int paragraphIndex,
  required String paragraph,
  required ValueChanged<String> onLookupPhrase,
  required ValueChanged<String> onAnnotatePhrase,
}) {
  final palette = MobileAppPalette.of(context);
  final plainText = paragraph
      .replaceAll(RegExp(r'^#{1,4}\s+', multiLine: true), '')
      .replaceAll(RegExp(r'^>\s?', multiLine: true), '')
      .replaceAll(RegExp(r'\*\*([^*]+)\*\*'), r'$1')
      .replaceAll(RegExp(r'\*([^*]+)\*'), r'$1')
      .replaceAll('`', '')
      .trim();

  var selectedPhrase = '';
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '自由划词 · 第 ${paragraphIndex + 1} 段',
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: palette.ink,
                    ),
              ),
              const SizedBox(height: 6),
              Text(
                '长按并拖动选择词组或句子，再点击下方操作。',
                style: TextStyle(fontSize: 12.5, color: palette.muted),
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: SingleChildScrollView(
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: palette.panelTint,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: palette.cardBorder),
                    ),
                    child: SelectableText(
                      plainText,
                      style: TextStyle(
                        fontSize: 16.5,
                        height: 1.65,
                        color: palette.ink,
                      ),
                      onSelectionChanged: (selection, _) {
                        final next = selection.isValid &&
                                selection.start >= 0 &&
                                selection.end <= plainText.length &&
                                selection.start < selection.end
                            ? plainText
                                .substring(selection.start, selection.end)
                                .trim()
                            : '';
                        if (next != selectedPhrase) {
                          setModalState(() => selectedPhrase = next);
                        }
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: selectedPhrase.isEmpty
                          ? null
                          : () {
                              final phrase = selectedPhrase;
                              Navigator.pop(ctx);
                              onLookupPhrase(phrase);
                            },
                      icon: const Icon(Icons.search, size: 18),
                      label: const Text('查所选词/短语'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: selectedPhrase.isEmpty
                          ? null
                          : () {
                              final phrase = selectedPhrase;
                              Navigator.pop(ctx);
                              onAnnotatePhrase(phrase);
                            },
                      icon: const Icon(Icons.edit_note, size: 18),
                      label: const Text('高亮 / 笔记'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Splits a paragraph into clean sentences for quick highlight selection.
List<String> splitParagraphSentences(String paragraph) {
  final cleaned = paragraph
      .replaceAll(RegExp(r'^#{1,4}\s+', multiLine: true), '')
      .replaceAll(RegExp(r'^>\s?', multiLine: true), '')
      .replaceAll(RegExp(r'\*\*([^*]+)\*\*'), r'$1')
      .replaceAll(RegExp(r'\*([^*]+)\*'), r'$1')
      .replaceAll('`', '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (cleaned.isEmpty) return const [];
  final matches = RegExp(r'[^.!?。！？]+[.!?。！？]+["”’\)\]]*|[^.!?。！？]+$')
      .allMatches(cleaned);
  final out = <String>[
    for (final m in matches)
      if (m.group(0)!.trim().isNotEmpty) m.group(0)!.trim(),
  ];
  return out;
}

typedef EditArticleDialogResult = ({
  String title,
  String folder,
  String tags,
  String content,
});

/// Shows an editor dialog for updating article title, folder, tags, and content.
Future<EditArticleDialogResult?> showEditArticleDialog({
  required BuildContext context,
  required MobileReadingArticle article,
}) {
  return showDialog<EditArticleDialogResult>(
    context: context,
    builder: (_) => _EditArticleDialog(article: article),
  );
}

class _EditArticleDialog extends StatefulWidget {
  const _EditArticleDialog({required this.article});

  final MobileReadingArticle article;

  @override
  State<_EditArticleDialog> createState() => _EditArticleDialogState();
}

class _EditArticleDialogState extends State<_EditArticleDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _folderCtrl;
  late final TextEditingController _tagsCtrl;
  late final TextEditingController _contentCtrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.article.title);
    _folderCtrl = TextEditingController(text: widget.article.folder);
    _tagsCtrl = TextEditingController(
      text: parseMobileArticleTags(widget.article.tags).join(', '),
    );
    _contentCtrl = TextEditingController(text: widget.article.content);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _folderCtrl.dispose();
    _tagsCtrl.dispose();
    _contentCtrl.dispose();
    super.dispose();
  }

  void _save() {
    final title = _titleCtrl.text.trim();
    final content = _contentCtrl.text.trim();
    if (title.isEmpty) {
      setState(() => _error = '文章标题不能为空。');
      return;
    }
    if (content.isEmpty) {
      setState(() => _error = '文章正文不能为空。');
      return;
    }
    Navigator.pop<EditArticleDialogResult>(
      context,
      (
        title: title,
        folder: _folderCtrl.text.trim(),
        tags: encodeMobileArticleTags(_tagsCtrl.text),
        content: content,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('编辑文章'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const ValueKey('edit_article_title_field'),
                controller: _titleCtrl,
                decoration: const InputDecoration(labelText: '文章标题'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _folderCtrl,
                      decoration: const InputDecoration(
                        labelText: '文件夹（可选）',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _tagsCtrl,
                      decoration: const InputDecoration(
                        labelText: '标签（逗号分隔）',
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('edit_article_content_field'),
                controller: _contentCtrl,
                maxLines: 8,
                decoration: const InputDecoration(
                  labelText: '正文内容（支持 Markdown）',
                  alignLabelWithHint: true,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: TextStyle(
                    color: MobileAppPalette.of(context).danger,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text('保存修改'),
        ),
      ],
    );
  }
}

/// Shows the highlight-color + note editor dialog for a paragraph.
Future<ParagraphNoteDialogResult?> showParagraphNoteDialog({
  required BuildContext context,
  required int paragraphIndex,
  required String paragraph,
  MobileReadingAnnotation? editing,
  String? initialSnippet,
}) {
  return showDialog<ParagraphNoteDialogResult>(
    context: context,
    builder: (_) => _ParagraphNoteDialog(
      paragraphIndex: paragraphIndex,
      paragraph: paragraph,
      editing: editing,
      initialSnippet: initialSnippet,
    ),
  );
}

class _ParagraphNoteDialog extends StatefulWidget {
  const _ParagraphNoteDialog({
    required this.paragraphIndex,
    required this.paragraph,
    this.editing,
    this.initialSnippet,
  });

  final int paragraphIndex;
  final String paragraph;
  final MobileReadingAnnotation? editing;
  final String? initialSnippet;

  @override
  State<_ParagraphNoteDialog> createState() => _ParagraphNoteDialogState();
}

class _ParagraphNoteDialogState extends State<_ParagraphNoteDialog> {
  static const _colorOptions = <(String, String, Color)>[
    ('yellow', '暖黄', Color(0xFFF6D96B)),
    ('green', '松绿', Color(0xFF8CC48A)),
    ('blue', '雾蓝', Color(0xFF87BBE8)),
    ('pink', '浅樱', Color(0xFFEBA0BC)),
  ];

  late final List<String> _sentences;
  late final TextEditingController _snippetCtrl;
  late final TextEditingController _noteCtrl;
  late String _selectedColor;
  int? _selectedChipIndex; // -1 = full paragraph, 0..N-1 = sentence

  @override
  void initState() {
    super.initState();
    _sentences = splitParagraphSentences(widget.paragraph);
    final editing = widget.editing;
    final String initialSnippet;
    if (editing?.selectedText.isNotEmpty == true) {
      initialSnippet = editing!.selectedText;
    } else if (widget.initialSnippet?.trim().isNotEmpty == true) {
      initialSnippet = widget.initialSnippet!.trim();
    } else if (_sentences.isNotEmpty) {
      initialSnippet = _sentences.first;
      _selectedChipIndex = 0;
    } else {
      initialSnippet = widget.paragraph;
      _selectedChipIndex = -1;
    }
    _snippetCtrl = TextEditingController(text: initialSnippet);
    _noteCtrl = TextEditingController(text: editing?.note ?? '');
    _selectedColor =
        editing?.color.isNotEmpty == true ? editing!.color : 'yellow';
  }

  @override
  void dispose() {
    _snippetCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _finish(String action) {
    final fallback = _sentences.isNotEmpty ? _sentences.first : widget.paragraph;
    final snippet = _snippetCtrl.text.trim().isNotEmpty
        ? _snippetCtrl.text.trim()
        : fallback;
    Navigator.pop<ParagraphNoteDialogResult>(
      context,
      (
        action: action,
        snippet: snippet,
        note: _noteCtrl.text,
        color: _selectedColor,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.editing;
    final palette = MobileAppPalette.of(context);
    return AlertDialog(
      title: Text(
        editing == null
            ? '第 ${widget.paragraphIndex + 1} 段 · 高亮与笔记'
            : '第 ${widget.paragraphIndex + 1} 段 · 编辑标注',
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_sentences.length >= 2) ...[
                Text(
                  '快捷选择高亮句子',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: palette.muted,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      selected: _selectedChipIndex == -1,
                      label: const Text('全段'),
                      onSelected: (_) {
                        setState(() {
                          _selectedChipIndex = -1;
                          _snippetCtrl.text = widget.paragraph.trim();
                        });
                      },
                    ),
                    for (var i = 0; i < _sentences.length; i++)
                      ChoiceChip(
                        selected: _selectedChipIndex == i,
                        label: Text('句 ${i + 1}'),
                        onSelected: (_) {
                          setState(() {
                            _selectedChipIndex = i;
                            _snippetCtrl.text = _sentences[i];
                          });
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: _snippetCtrl,
                maxLines: 3,
                onChanged: (_) {
                  if (_selectedChipIndex != null) {
                    setState(() => _selectedChipIndex = null);
                  }
                },
                decoration: const InputDecoration(
                  labelText: '高亮摘录片段（正文中自动标色）',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  for (final (code, label, swatch) in _colorOptions)
                    ChoiceChip(
                      selected: _selectedColor == code,
                      avatar: CircleAvatar(
                        backgroundColor: swatch,
                        radius: 7,
                      ),
                      label: Text(label),
                      onSelected: (_) =>
                          setState(() => _selectedColor = code),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _noteCtrl,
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
      ),
      actions: [
        if (editing != null)
          TextButton(
            onPressed: () => _finish('delete'),
            style: TextButton.styleFrom(
              foregroundColor: palette.danger,
            ),
            child: const Text('删除'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => _finish('save'),
          child: const Text('保存标注'),
        ),
      ],
    );
  }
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
