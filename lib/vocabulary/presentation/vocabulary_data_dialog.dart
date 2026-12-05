import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme.dart';
import '../../utils.dart';
import '../application/vocabulary_controller.dart';
import '../data/vocabulary_enrichment_service.dart';

Future<void> showVocabularyDataDialog(
  BuildContext context,
  VocabularyController controller,
) {
  return showDialog<void>(
    context: context,
    builder: (_) => ChangeNotifierProvider<VocabularyController>.value(
      value: controller,
      child: const _VocabularyDataDialog(),
    ),
  );
}

class _VocabularyDataDialog extends StatefulWidget {
  const _VocabularyDataDialog();

  @override
  State<_VocabularyDataDialog> createState() => _VocabularyDataDialogState();
}

class _VocabularyDataDialogState extends State<_VocabularyDataDialog> {
  bool _busy = false;
  bool _enriching = false;
  bool _cancelEnrichmentRequested = false;
  VocabularyEnrichmentProgress? _enrichmentProgress;
  VocabularyEnrichmentSummary? _enrichmentSummary;
  String? _error;
  String? _message;

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    try {
      await action();
    } catch (err) {
      if (mounted) setState(() => _error = '$err');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _backup(VocabularyController controller) async {
    final location = await getSaveLocation(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'SQLite 词库备份', extensions: ['sqlite', 'db']),
      ],
      suggestedName: 'vocabulary-backup-${_timestamp()}.sqlite',
      confirmButtonText: '保存备份',
    );
    if (location == null) return;
    await controller.backupVocabulary(location.path);
    await controller.validateVocabularyBackup(location.path);
    if (mounted) setState(() => _message = '备份已保存：${location.path}');
  }

  Future<void> _restore(VocabularyController controller) async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'SQLite 词库备份', extensions: ['sqlite', 'db']),
      ],
    );
    if (file == null || !mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('恢复词库备份？'),
        content: const Text(
          '当前词库会被备份文件覆盖。建议先备份当前数据，再继续恢复。',
          style: TextStyle(fontSize: 12, height: 1.7),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text('确认恢复'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await controller.restoreVocabulary(file.path);
    if (mounted) setState(() => _message = '词库已恢复。');
  }

  Future<void> _export(
    VocabularyController controller, {
    required bool json,
  }) async {
    final deck = controller.selectedDeck?.deck;
    if (deck == null) throw StateError('请先选择一本词书。');
    final extension = json ? 'json' : 'csv';
    final location = await getSaveLocation(
      acceptedTypeGroups: [
        XTypeGroup(label: extension.toUpperCase(), extensions: [extension]),
      ],
      suggestedName: '${_safeFileName(deck.name)}.$extension',
      confirmButtonText: '导出词书',
    );
    if (location == null) return;
    final content = json
        ? await controller.exportDeckJson(deck.id, deck.name)
        : await controller.exportDeckCsv(deck.id);
    await File(location.path).writeAsString(content, encoding: utf8);
    if (mounted) setState(() => _message = '词书已导出：${location.path}');
  }

  Future<void> _enrich(VocabularyController controller, {int? limit}) async {
    if (limit == null) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text('全量补全音标和例句？'),
          content: const Text(
            '会逐个查询所有缺失字段的单词，可能需要较长时间。只补缺失内容，不会覆盖现有音标和例句。',
            style: TextStyle(fontSize: 12, height: 1.7),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('开始全量补全'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    setState(() {
      _busy = true;
      _enriching = true;
      _cancelEnrichmentRequested = false;
      _enrichmentProgress = null;
      _enrichmentSummary = null;
      _error = null;
      _message = null;
    });
    try {
      final summary = await controller.enrichVocabulary(
        limit: limit,
        onProgress: (progress) {
          if (mounted) setState(() => _enrichmentProgress = progress);
        },
        isCancelled: () => _cancelEnrichmentRequested,
      );
      if (mounted) setState(() => _enrichmentSummary = summary);
    } catch (err) {
      if (mounted) setState(() => _error = '$err');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _enriching = false;
        });
      }
    }
  }

  String _timestamp() {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${now.year}${two(now.month)}${two(now.day)}-'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}';
  }

  String _safeFileName(String value) {
    return value.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_').trim();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<VocabularyController>();
    final path = controller.vocabularyDatabasePath ?? '内存数据库';
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text(
        '词库数据',
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
      ),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '数据库位置',
                style: TextStyle(fontSize: 11.5, color: AppColors.muted),
              ),
              const SizedBox(height: 4),
              SelectableText(
                path,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.inkSoft,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    key: const ValueKey('vocabulary-backup-button'),
                    onPressed: _busy
                        ? null
                        : () => _run(() => _backup(controller)),
                    icon: const Icon(Icons.backup_outlined, size: 15),
                    label: const Text('备份词库'),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('vocabulary-restore-button'),
                    onPressed: _busy
                        ? null
                        : () => _run(() => _restore(controller)),
                    icon: const Icon(Icons.restore_outlined, size: 15),
                    label: const Text('恢复词库'),
                  ),
                  TextButton.icon(
                    onPressed: _busy
                        ? null
                        : () => openInExplorer(File(path).parent.path),
                    icon: const Icon(Icons.folder_open_outlined, size: 15),
                    label: const Text('打开数据目录'),
                  ),
                ],
              ),
              const Divider(height: 28),
              const Text(
                '导出当前词书',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                controller.selectedDeck?.deck.name ?? '尚未选择词书',
                style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    key: const ValueKey('vocabulary-export-csv-button'),
                    onPressed: _busy
                        ? null
                        : () => _run(() => _export(controller, json: false)),
                    icon: const Icon(Icons.table_chart_outlined, size: 15),
                    label: const Text('导出 CSV'),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('vocabulary-export-json-button'),
                    onPressed: _busy
                        ? null
                        : () => _run(() => _export(controller, json: true)),
                    icon: const Icon(Icons.data_object_outlined, size: 15),
                    label: const Text('导出 JSON'),
                  ),
                ],
              ),
              const Divider(height: 28),
              const Text(
                '在线补全音标 / 例句',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              const Text(
                '只补缺失字段，不覆盖现有内容。建议先试跑 100 词评估覆盖率。',
                style: TextStyle(fontSize: 11.5, color: AppColors.muted),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    key: const ValueKey('vocabulary-enrich-100-button'),
                    onPressed: _busy
                        ? null
                        : () => _enrich(controller, limit: 100),
                    icon: const Icon(Icons.auto_awesome_outlined, size: 15),
                    label: const Text('试跑 100 词'),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('vocabulary-enrich-all-button'),
                    onPressed: _busy ? null : () => _enrich(controller),
                    icon: const Icon(Icons.cloud_download_outlined, size: 15),
                    label: const Text('全量补全'),
                  ),
                  if (_enriching)
                    TextButton.icon(
                      key: const ValueKey('vocabulary-enrich-cancel-button'),
                      onPressed: () => _cancelEnrichmentRequested = true,
                      icon: const Icon(Icons.stop_outlined, size: 15),
                      label: const Text('取消'),
                    ),
                ],
              ),
              if (_enrichmentProgress != null) ...[
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: _enrichmentProgress!.total == 0
                      ? 0
                      : _enrichmentProgress!.processed /
                            _enrichmentProgress!.total,
                ),
                const SizedBox(height: 6),
                Text(
                  '${_enrichmentProgress!.processed}/${_enrichmentProgress!.total}'
                  ' · 已补 ${_enrichmentProgress!.updated}'
                  ' · 无数据 ${_enrichmentProgress!.noData}'
                  ' · 失败 ${_enrichmentProgress!.failed}'
                  '${_enrichmentProgress!.currentWord == null ? '' : ' · 当前 ${_enrichmentProgress!.currentWord}'}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.inkSoft,
                  ),
                ),
              ],
              if (_enrichmentSummary != null) ...[
                const SizedBox(height: 10),
                Text(
                  _enrichmentSummary!.cancelled
                      ? '已取消：处理 ${_enrichmentSummary!.total} 词，'
                            '补全 ${_enrichmentSummary!.updated}，'
                            '无数据 ${_enrichmentSummary!.noData}，'
                            '失败 ${_enrichmentSummary!.failed}。'
                      : '补全完成：处理 ${_enrichmentSummary!.total} 词，'
                            '补全 ${_enrichmentSummary!.updated}，'
                            '无数据 ${_enrichmentSummary!.noData}，'
                            '失败 ${_enrichmentSummary!.failed}。'
                            '${_enrichmentSummary!.stopReason ?? ''}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.greenDeep,
                  ),
                ),
              ],
              if (_message != null) ...[
                const SizedBox(height: 14),
                Text(
                  _message!,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.greenDeep,
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 14),
                Text(
                  _error!,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.danger,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}
