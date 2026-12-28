import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../application/reading_controller.dart';
import '../domain/models.dart';
import '../domain/text_utils.dart';
import '../services/document_import_service.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/ui_primitives.dart';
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
  AppState? _app;
  XFile? _localFile;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = _readOptionalAppState();
    if (!identical(_app, app)) {
      _app?.removeListener(_consumeDroppedDocumentIfAny);
      _app = app;
      app?.addListener(_consumeDroppedDocumentIfAny);
      _consumeDroppedDocumentIfAny();
    }
  }

  AppState? _readOptionalAppState() {
    try {
      return Provider.of<AppState>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }

  void _consumeDroppedDocumentIfAny() {
    final dropped = _app?.takePendingDroppedDocumentPath();
    if (dropped == null || !mounted) return;
    _controller.clear();
    setState(() {
      _localFile = XFile(dropped, name: p.basename(dropped));
      _error = null;
    });
  }

  void _onFocusChanged() {
    if (_focused != _focusNode.hasFocus) {
      setState(() => _focused = _focusNode.hasFocus);
    }
  }

  @override
  void dispose() {
    _app?.removeListener(_consumeDroppedDocumentIfAny);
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
        color: context.palette.panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _focused ? context.palette.focusRing : context.palette.border,
          width: _focused ? 2.0 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: _focused
                ? context.palette.focusRing.withValues(alpha: 0.12)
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
            style: TextStyle(fontSize: 14.5, color: context.palette.ink),
            decoration: InputDecoration(
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 11),
              hintText: local != null
                  ? '已选择本地文档，点「开始导入」后可编辑标题并删除噪音段落…'
                  : '粘贴文章链接 / 英文正文，或选择 TXT / Markdown / EPUB / PDF…',
              hintStyle: TextStyle(fontSize: 14, color: context.palette.muted),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 4),
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: TextStyle(fontSize: 12.5, color: context.palette.danger),
              ),
            ),
          ],
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final pickButton = AppIconButton(
                tooltip: '选择本地 TXT / Markdown / EPUB / PDF',
                onPressed: _loading ? null : _pickFile,
                icon: Icons.add,
                size: AppControlSizes.iconButton,
                iconSize: 20,
              );
              final formatBadge = Container(
                height: AppControlSizes.buttonCompact,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: context.palette.panelTint,
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                  border: Border.all(color: context.palette.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _looksLikeUrl ? Icons.link : Icons.text_fields,
                      size: 14,
                      color: context.palette.inkSoft,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      _looksLikeUrl ? '识别为文章链接' : '链接 / 正文自动识别',
                      style: TextStyle(
                        fontSize: 12,
                        color: context.palette.inkSoft,
                      ),
                    ),
                  ],
                ),
              );
              final secondaryAction = (local == null &&
                      !_looksLikeUrl &&
                      _controller.text.trim().isNotEmpty)
                  ? AppButton(
                      label: '预览与整理',
                      variant: AppButtonVariant.ghost,
                      size: AppButtonSize.regular,
                      tooltip: '打开导入预览，可编辑标题、剔除噪音段落并用 AI 整理',
                      onPressed: _canSubmit
                          ? () => _submit(previewPaste: true)
                          : null,
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.lock_outline,
                          size: 13,
                          color: context.palette.muted,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '保存到本机',
                          style: TextStyle(
                            fontSize: 12,
                            color: context.palette.muted,
                          ),
                        ),
                      ],
                    );
              // Keep FilledButton widget type for existing tests referencing ValueKey('reading-composer-submit').
              final submitButton = TactilePress(
                enabled: _canSubmit,
                pressedScale: 0.97,
                child: FilledButton.icon(
                  key: const ValueKey('reading-composer-submit'),
                  onPressed: _canSubmit ? _submit : null,
                  icon: _loading
                      ? SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: context.palette.onAccent,
                          ),
                        )
                      : const Icon(Icons.arrow_upward, size: 15.5),
                  label: Text(_loading ? '正在导入…' : '开始导入'),
                  style: ButtonStyle(
                    backgroundColor: WidgetStateProperty.resolveWith((states) {
                      if (states.contains(WidgetState.disabled)) {
                        return context.palette.accent.withValues(alpha: 0.42);
                      }
                      return context.palette.accent;
                    }),
                    foregroundColor: WidgetStateProperty.resolveWith((states) {
                      if (states.contains(WidgetState.disabled)) {
                        return context.palette.onAccent.withValues(alpha: 0.72);
                      }
                      return context.palette.onAccent;
                    }),
                    side: WidgetStateProperty.resolveWith((states) {
                      if (states.contains(WidgetState.focused)) {
                        return BorderSide(
                          color: context.palette.focusRing,
                          width: 2.0,
                        );
                      }
                      return BorderSide.none;
                    }),
                    minimumSize: const WidgetStatePropertyAll(
                      Size(0, AppControlSizes.button),
                    ),
                    padding: const WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    ),
                    shape: const WidgetStatePropertyAll(StadiumBorder()),
                    textStyle: const WidgetStatePropertyAll(
                      TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              );

              if (constraints.maxWidth < 480) {
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        pickButton,
                        const SizedBox(width: 4),
                        formatBadge,
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        secondaryAction,
                        const SizedBox(width: 10),
                        submitButton,
                      ],
                    ),
                  ],
                );
              }

              return Row(
                children: [
                  pickButton,
                  const SizedBox(width: 4),
                  formatBadge,
                  const Spacer(),
                  secondaryAction,
                  const SizedBox(width: 12),
                  submitButton,
                ],
              );
            },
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
      padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
      decoration: BoxDecoration(
        color: context.palette.greenSoft,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: Border.all(color: context.palette.greenBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.description_outlined,
            size: 15,
            color: context.palette.greenDeep,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              fileName,
              style: TextStyle(
                fontSize: 12,
                color: context.palette.greenDeep,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 4),
          AppIconButton(
            icon: Icons.close,
            size: 30,
            iconSize: 14,
            tooltip: '移除本地文档',
            semanticLabel: '移除本地文档',
            iconColor: context.palette.greenDeep,
            onPressed: onClear,
          ),
        ],
      ),
    );
  }
}
