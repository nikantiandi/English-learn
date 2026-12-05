import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme.dart';
import '../application/vocabulary_controller.dart';
import '../data/import/wordbook_draft.dart';
import '../data/import/wordbook_importer.dart';
import '../domain/read_models.dart';

const _importValue = '__import_wordbook__';
const _manageValue = '__manage_wordbooks__';

/// 词书切换器。今日页与词库页共用，点开就能换书、导入、管理。
class DeckSwitcherButton extends StatelessWidget {
  const DeckSwitcherButton({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<VocabularyController>();
    final selected = controller.selectedDeck;
    final label = selected?.name ?? '未选择词书';
    final count = selected?.total ?? 0;

    return PopupMenuButton<String>(
      tooltip: '切换词书',
      offset: const Offset(0, 38),
      color: Colors.white,
      surfaceTintColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.cardBorder),
      ),
      onSelected: (value) {
        if (value == _importValue) {
          showImportWordbookFlow(context, controller);
          return;
        }
        if (value == _manageValue) {
          showDeckManagerDialog(context, controller);
          return;
        }
        controller.selectDeck(value);
      },
      itemBuilder: (context) => [
        for (final summary in controller.deckSummaries)
          PopupMenuItem<String>(
            value: summary.id,
            height: 44,
            child: _DeckMenuRow(
              summary: summary,
              selected: summary.id == controller.selectedDeckId,
            ),
          ),
        if (controller.deckSummaries.isNotEmpty) const PopupMenuDivider(),
        const PopupMenuItem<String>(
          value: _importValue,
          height: 38,
          child: _MenuAction(icon: Icons.add_circle_outline, label: '导入词书…'),
        ),
        if (controller.deckSummaries.isNotEmpty)
          const PopupMenuItem<String>(
            value: _manageValue,
            height: 38,
            child: _MenuAction(icon: Icons.tune, label: '管理词书…'),
          ),
      ],
      child: Container(
        key: const ValueKey('vocabulary-deck-switcher'),
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 12,
          vertical: compact ? 5 : 7,
        ),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.menu_book_outlined,
              size: 14,
              color: AppColors.greenDeep,
            ),
            const SizedBox(width: 7),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 180),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: compact ? 11.5 : 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '$count 词',
              style: const TextStyle(fontSize: 10.5, color: AppColors.muted),
            ),
            const SizedBox(width: 2),
            const Icon(
              Icons.expand_more,
              size: 15,
              color: AppColors.muted,
            ),
          ],
        ),
      ),
    );
  }
}

class _DeckMenuRow extends StatelessWidget {
  const _DeckMenuRow({required this.summary, required this.selected});

  final DeckSummary summary;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 18,
          child: selected
              ? const Icon(Icons.check, size: 14, color: AppColors.greenDeep)
              : null,
        ),
        Expanded(
          child: Text(
            summary.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: AppColors.ink,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          '${summary.total} 词',
          style: const TextStyle(fontSize: 10.5, color: AppColors.muted),
        ),
        if (summary.due > 0) ...[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: AppColors.dangerSoft,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '复习 ${summary.due}',
              style: const TextStyle(fontSize: 9.5, color: AppColors.danger),
            ),
          ),
        ],
      ],
    );
  }
}

class _MenuAction extends StatelessWidget {
  const _MenuAction({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 15, color: AppColors.inkSoft),
        const SizedBox(width: 9),
        Text(
          label,
          style: const TextStyle(fontSize: 12.5, color: AppColors.inkSoft),
        ),
      ],
    );
  }
}

/// 空词库引导。没有词书时替换掉今日页/词库页的主内容。
class EmptyWordbookState extends StatelessWidget {
  const EmptyWordbookState({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final controller = context.read<VocabularyController>();
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: EdgeInsets.all(compact ? 20 : 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: AppColors.greenSoft,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.library_add_outlined,
                  size: 26,
                  color: AppColors.greenDeep,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                '本地词库是空的',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                '导入一本词书就能开始背。支持红宝书这类「单词 + 释义」的 JSON，'
                '也支持 CSV / TSV 表格；导入多本后可以随时切换，'
                '同一个单词的学习进度会跨词书保留。',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.8,
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                key: const ValueKey('vocabulary-import-empty'),
                onPressed: () => showImportWordbookFlow(context, controller),
                icon: const Icon(Icons.file_upload_outlined, size: 16),
                label: const Text('导入词书'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9),
                  ),
                  textStyle: const TextStyle(fontSize: 12.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 选文件 → 解析预览 → 写库。
Future<void> showImportWordbookFlow(
  BuildContext context,
  VocabularyController controller,
) async {
  const typeGroup = XTypeGroup(
    label: '词书文件',
    extensions: ['json', 'csv', 'tsv', 'txt'],
  );
  final file = await openFile(acceptedTypeGroups: const [typeGroup]);
  if (file == null || !context.mounted) return;

  final String content;
  try {
    content = await file.readAsString();
  } catch (err) {
    if (!context.mounted) return;
    await _showErrorDialog(context, '读取文件失败', '$err');
    return;
  }
  if (!context.mounted) return;

  final WordbookDraft draft;
  try {
    draft = parseWordbook(content: content, fileName: file.name);
  } on WordbookParseException catch (err) {
    if (!context.mounted) return;
    await _showErrorDialog(context, '无法识别这本词书', err.message);
    return;
  } catch (err) {
    if (!context.mounted) return;
    await _showErrorDialog(context, '解析词书失败', '$err');
    return;
  }
  if (!context.mounted) return;

  final outcome = await showDialog<ImportOutcome>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ImportPreviewDialog(
      controller: controller,
      fileName: file.name,
      content: content,
      draft: draft,
    ),
  );
  if (outcome == null || !context.mounted) return;

  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    SnackBar(
      content: Text('已导入《${outcome.deckName}》：${outcome.summary}'),
      behavior: SnackBarBehavior.floating,
      width: 420,
      backgroundColor: AppColors.ink,
    ),
  );
}

class _ImportPreviewDialog extends StatefulWidget {
  const _ImportPreviewDialog({
    required this.controller,
    required this.fileName,
    required this.content,
    required this.draft,
  });

  final VocabularyController controller;
  final String fileName;
  final String content;
  final WordbookDraft draft;

  @override
  State<_ImportPreviewDialog> createState() => _ImportPreviewDialogState();
}

class _ImportPreviewDialogState extends State<_ImportPreviewDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.draft.name,
  );
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _import() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '给这本词书起个名字。');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final outcome = await widget.controller.importWordbook(
        fileName: widget.fileName,
        content: widget.content,
        name: name,
      );
      if (!mounted) return;
      Navigator.of(context).pop(outcome);
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '$err';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = widget.draft;
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text(
        '导入词书',
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
      ),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _InfoRow(label: '文件', value: widget.fileName),
            const SizedBox(height: 6),
            _InfoRow(
              label: '识别为',
              value: '${draft.format.toUpperCase()} · ${draft.wordCount} 词',
            ),
            if (draft.mergedDuplicates > 0) ...[
              const SizedBox(height: 6),
              _InfoRow(
                label: '重复词形',
                value: '${draft.mergedDuplicates} 组合并为一个多义项',
              ),
            ],
            if (draft.skipped > 0) ...[
              const SizedBox(height: 6),
              _InfoRow(
                label: '已跳过',
                value: '${draft.skipped} 条缺词形或释义的记录',
              ),
            ],
            const SizedBox(height: 16),
            const Text(
              '词书名称',
              style: TextStyle(fontSize: 11.5, color: AppColors.muted),
            ),
            const SizedBox(height: 6),
            TextField(
              key: const ValueKey('vocabulary-import-name'),
              controller: _name,
              enabled: !_busy,
              style: const TextStyle(fontSize: 13, color: AppColors.ink),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: AppColors.panelTint,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: AppColors.greenSoft,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                '导入后会自动切换到这本词书。已存在于其它词书的单词会复用原有释义与学习进度。',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.6,
                  color: AppColors.greenDeep,
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(fontSize: 11.5, color: AppColors.danger),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const ValueKey('vocabulary-import-confirm'),
          onPressed: _busy ? null : _import,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.accent,
            foregroundColor: Colors.white,
          ),
          child: _busy
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    color: Colors.white,
                  ),
                )
              : Text('导入 ${draft.wordCount} 词'),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 64,
          child: Text(
            label,
            style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontSize: 12, color: AppColors.inkSoft),
          ),
        ),
      ],
    );
  }
}

Future<void> _showErrorDialog(
  BuildContext context,
  String title,
  String message,
) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(
        title,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
      content: SizedBox(
        width: 420,
        child: Text(
          message,
          style: const TextStyle(
            fontSize: 12,
            height: 1.7,
            color: AppColors.inkSoft,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('知道了'),
        ),
      ],
    ),
  );
}

/// 词书管理：看每本书的规模与进度，删掉不想要的。
Future<void> showDeckManagerDialog(
  BuildContext context,
  VocabularyController controller,
) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => ChangeNotifierProvider<
      VocabularyController
    >.value(
      value: controller,
      child: const _DeckManagerDialog(),
    ),
  );
}

class _DeckManagerDialog extends StatelessWidget {
  const _DeckManagerDialog();

  Future<void> _confirmDelete(
    BuildContext context,
    VocabularyController controller,
    DeckSummary summary,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          '删除《${summary.name}》？',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        content: Text(
          '这本书的 ${summary.total} 个词会从词库移除。'
          '如果某个词只属于这本书，它的学习进度和作答记录也会一并删除；'
          '同时存在于其它词书的词会保留。',
          style: const TextStyle(
            fontSize: 12,
            height: 1.7,
            color: AppColors.inkSoft,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await controller.deleteDeck(summary.id);
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<VocabularyController>();
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text(
        '管理词书',
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
      ),
      content: SizedBox(
        width: 480,
        child: controller.deckSummaries.isEmpty
            ? const Text(
                '还没有导入任何词书。',
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final summary in controller.deckSummaries)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                      decoration: BoxDecoration(
                        color: summary.id == controller.selectedDeckId
                            ? AppColors.greenSoft
                            : AppColors.panelTint,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.cardBorder),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  summary.name,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.ink,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${summary.total} 词 · 已学 ${summary.learned}'
                                  ' · 已掌握 ${summary.mastered}',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: '删除',
                            onPressed: () =>
                                _confirmDelete(context, controller, summary),
                            icon: const Icon(
                              Icons.delete_outline,
                              size: 17,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
        FilledButton(
          onPressed: () => showImportWordbookFlow(context, controller),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.accent,
            foregroundColor: Colors.white,
          ),
          child: const Text('导入新词书'),
        ),
      ],
    );
  }
}
