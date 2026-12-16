import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../application/reading_controller.dart';
import '../domain/models.dart';
import '../domain/text_utils.dart';
import '../services/document_import_service.dart';
import '../../theme.dart';
import 'article_import_preview_dialog.dart';

const int maxLocalReadingFileBytes = 50 * 1024 * 1024;

void validateLocalReadingFileSize(int byteLength) {
  if (byteLength > maxLocalReadingFileBytes) {
    throw ArgumentError('文件超过 50MB，请拆分后再导入，避免内存不足。');
  }
}

class ReadingComposer extends StatefulWidget {
  const ReadingComposer({super.key});

  @override
  State<ReadingComposer> createState() => _ReadingComposerState();
}

class _ReadingComposerState extends State<ReadingComposer> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  bool _focused = false;
  final _documentImportService = DocumentImportService();
  XFile? _localFile;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (_focused != _focusNode.hasFocus) {
      setState(() => _focused = _focusNode.hasFocus);
    }
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_onFocusChanged)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  bool get _looksLikeUrl {
    final value = _controller.text.trim();
    return value.startsWith('http://') ||
        value.startsWith('https://') ||
        RegExp(r'^[\w-]+(\.[\w-]+)+(?:/.*)?$').hasMatch(value);
  }

  bool get _canSubmit =>
      !_loading && (_localFile != null || _controller.text.trim().isNotEmpty);

  Future<void> _pickFile() async {
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: '阅读文档',
            extensions: ['txt', 'md', 'markdown', 'epub', 'pdf'],
          ),
        ],
      );
      if (file == null || !mounted) return;
      setState(() {
        _localFile = file;
        _controller.clear();
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = '无法打开文件选择器：$error');
    }
  }

  Future<void> _submit({bool previewPaste = false}) async {
    if (!_canSubmit) return;
    final reading = context.read<ReadingController>();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final local = _localFile;
      final ArticleImportPreview preview;
      if (local != null) {
        validateLocalReadingFileSize(await local.length());
        final sourceType = sourceTypeForFileName(local.name);
        final String content;
        final String title;
        final List<String> warnings;
        if (sourceType == ReadingSourceType.epub) {
          final extracted = await _documentImportService.extractEpub(
            await local.readAsBytes(),
          );
          content = extracted.content;
          title = extracted.title;
          warnings = extracted.warnings;
        } else if (sourceType == ReadingSourceType.pdf) {
          final extracted = await _documentImportService.extractPdf(
            await local.readAsBytes(),
          );
          content = extracted.content;
          title = p.basenameWithoutExtension(local.name);
          warnings = extracted.warnings;
        } else {
          content = DocumentImportService.decodeTextBytes(
            await local.readAsBytes(),
          );
          title = p.basenameWithoutExtension(local.name);
          warnings = const [];
        }
        preview = await reading.previewContent(
          content: content,
          title: title,
          sourceType: sourceType,
          sourceName: local.name,
          warnings: warnings,
        );
      } else {
        final raw = _controller.text.trim();
        if (_looksLikeUrl) {
          preview = await reading.previewWebArticle(raw);
        } else if (previewPaste) {
          preview = await reading.previewContent(
            content: raw,
            title: inferArticleTitle(content: raw),
          );
        } else {
          final article = await reading.importText(content: raw);
          await reading.openArticle(article.id);
          return;
        }
      }
      if (!mounted) return;
      setState(() => _loading = false);
      final result = await showArticleImportPreviewDialog(
        context,
        preview,
        reading: reading,
      );
      if (!mounted || result.action == ArticleImportAction.cancel) return;
      setState(() => _loading = true);
      if (result.action == ArticleImportAction.openExisting) {
        final duplicate = preview.duplicate;
        if (duplicate != null) await reading.openArticle(duplicate.id);
      } else {
        final article = await reading.importPreview(
          preview,
          title: result.title,
          content: result.content,
        );
        await reading.openArticle(article.id);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final local = _localFile;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _focused ? AppColors.greenDeep : AppColors.border,
          width: _focused ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: _focused
                ? AppColors.greenDeep.withValues(alpha: 0.1)
                : const Color(0x0A000000),
            blurRadius: _focused ? 14 : 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(14, 6, 12, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (local != null)
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 2),
              child: Align(
                alignment: Alignment.centerLeft,
                child: _LocalFileChip(
                  fileName: local.name,
                  onClear: () => setState(() => _localFile = null),
                ),
              ),
            ),
          TextField(
            key: const ValueKey('reading-composer-field'),
            focusNode: _focusNode,
            controller: _controller,
            minLines: 1,
            maxLines: 4,
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {}),
            style: TextStyle(fontSize: 14.5, color: AppColors.ink),
            decoration: InputDecoration(
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 11),
              hintText: local != null
                  ? '已选择本地文档，点「开始导入」后可编辑标题并删除噪音段落…'
                  : '粘贴文章链接 / 英文正文，或选择 TXT / Markdown / EPUB / PDF…',
              hintStyle: TextStyle(fontSize: 14, color: AppColors.muted),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 4),
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: TextStyle(fontSize: 11.5, color: AppColors.danger),
              ),
            ),
          ],
          const SizedBox(height: 6),
          Row(
            children: [
              IconButton(
                tooltip: '选择本地 TXT / Markdown / EPUB / PDF',
                onPressed: _loading ? null : _pickFile,
                icon: Icon(Icons.add, size: 20, color: AppColors.inkSoft),
                constraints: const BoxConstraints.tightFor(
                  width: 34,
                  height: 34,
                ),
                padding: EdgeInsets.zero,
              ),
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.panelTint,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _looksLikeUrl ? Icons.link : Icons.text_fields,
                      size: 13,
                      color: AppColors.inkSoft,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      _looksLikeUrl ? '识别为文章链接' : '链接 / 正文自动识别',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: AppColors.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              if (local == null &&
                  !_looksLikeUrl &&
                  _controller.text.trim().isNotEmpty)
                Tooltip(
                  message: '打开导入预览，可编辑标题、剔除噪音段落并用 AI 整理',
                  child: TextButton(
                    onPressed: _canSubmit
                        ? () => _submit(previewPaste: true)
                        : null,
                    child: const Text('预览与整理'),
                  ),
                )
              else ...[
                Icon(Icons.lock_outline, size: 12, color: AppColors.muted),
                const SizedBox(width: 5),
                Text(
                  '保存到本机',
                  style: TextStyle(fontSize: 10.5, color: AppColors.muted),
                ),
              ],
              const SizedBox(width: 12),
              FilledButton.icon(
                key: const ValueKey('reading-composer-submit'),
                onPressed: _canSubmit ? _submit : null,
                icon: _loading
                    ? SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.8,
                          color: AppColors.onAccent,
                        ),
                      )
                    : const Icon(Icons.arrow_upward, size: 15),
                label: Text(_loading ? '正在导入…' : '开始导入'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: AppColors.onAccent,
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LocalFileChip extends StatelessWidget {
  const _LocalFileChip({required this.fileName, required this.onClear});

  final String fileName;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 5, 5, 5),
      decoration: BoxDecoration(
        color: AppColors.greenSoft,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.greenBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.description_outlined,
            size: 14,
            color: AppColors.greenDeep,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              fileName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                color: AppColors.greenDeep,
              ),
            ),
          ),
          const SizedBox(width: 4),
          Semantics(
            button: true,
            label: '移除本地文档',
            child: Tooltip(
              message: '移除本地文档',
              child: InkWell(
                borderRadius: BorderRadius.circular(5),
                onTap: onClear,
                child: Padding(
                  padding: EdgeInsets.all(3),
                  child: Icon(
                    Icons.close,
                    size: 13,
                    color: AppColors.greenDeep,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
