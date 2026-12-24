import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../services/mobile_url_article_fetcher.dart';
import '../state/mobile_app_state.dart';
import '../theme/mobile_theme.dart';

class ImportArticleSheet extends StatefulWidget {
  const ImportArticleSheet({
    super.key,
    this.initialUrl,
    this.initialText,
    this.initialTitle,
  });

  final String? initialUrl;
  final String? initialText;
  final String? initialTitle;

  @override
  State<ImportArticleSheet> createState() => _ImportArticleSheetState();
}

class _ImportArticleSheetState extends State<ImportArticleSheet>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  // Tab 1: Paste text or local .txt/.md file
  final _titleCtrl = TextEditingController();
  final _contentCtrl = TextEditingController();
  String? _importedFileName;

  // Tab 2: Paste URL
  final _urlCtrl = TextEditingController();
  final _fetchedTitleCtrl = TextEditingController();
  final _fetchedContentCtrl = TextEditingController();
  FetchedMobileArticle? _fetched;
  bool _fetching = false;
  bool _saving = false;
  bool _allowDiscardPop = false;
  String? _error;
  String? _clipboardUrlHint;

  bool get _hasUnsavedDraft =>
      _titleCtrl.text.trim().isNotEmpty ||
      _contentCtrl.text.trim().isNotEmpty ||
      _fetched != null ||
      _fetchedContentCtrl.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    final startOnUrlTab = widget.initialUrl != null &&
        widget.initialUrl!.trim().isNotEmpty;
    _tabCtrl = TabController(
      length: 2,
      vsync: this,
      initialIndex: startOnUrlTab ? 1 : 0,
    );
    if (widget.initialTitle != null && widget.initialTitle!.trim().isNotEmpty) {
      _titleCtrl.text = widget.initialTitle!.trim();
    }
    if (widget.initialText != null && widget.initialText!.trim().isNotEmpty) {
      _contentCtrl.text = widget.initialText!.trim();
    }
    _titleCtrl.addListener(_onDraftChanged);
    _contentCtrl.addListener(_onDraftChanged);
    _fetchedContentCtrl.addListener(_onDraftChanged);
    if (startOnUrlTab) {
      _urlCtrl.text = widget.initialUrl!.trim();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fetchUrl();
      });
    } else if (widget.initialText == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _peekClipboardUrl());
    }
  }

  Future<void> _peekClipboardUrl() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final raw = data?.text?.trim() ?? '';
      if (!mounted || raw.isEmpty || raw.contains('\n')) return;
      final uri = Uri.tryParse(raw);
      if (uri != null &&
          (uri.scheme == 'http' || uri.scheme == 'https') &&
          uri.host.isNotEmpty) {
        setState(() => _clipboardUrlHint = raw);
      }
    } catch (_) {}
  }

  void _onDraftChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _pickLocalFile() async {
    try {
      final picked = await context.read<MobileAppState>().pickLocalTextFile();
      if (!mounted || picked == null) return;
      final content = picked.content.trim();
      if (content.isEmpty) {
        setState(() => _error = '所选文件内容为空。');
        return;
      }
      final baseName = picked.name
          .replaceFirst(RegExp(r'\.(txt|md|markdown)$', caseSensitive: false), '')
          .trim();
      setState(() {
        _error = null;
        _importedFileName = picked.name;
        if (baseName.isNotEmpty) {
          _titleCtrl.text = baseName;
        }
        _contentCtrl.text = content;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = '导入本地文件失败：$e');
      }
    }
  }

  Future<void> _confirmDiscardDraft() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('放弃草稿？'),
        content: const Text('当前导入的文章内容尚未保存，确定放弃并关闭吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('继续编辑'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('放弃草稿'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      setState(() => _allowDiscardPop = true);
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _titleCtrl.removeListener(_onDraftChanged);
    _contentCtrl.removeListener(_onDraftChanged);
    _fetchedContentCtrl.removeListener(_onDraftChanged);
    _tabCtrl.dispose();
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    _urlCtrl.dispose();
    _fetchedTitleCtrl.dispose();
    _fetchedContentCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchUrl() async {
    final raw = _urlCtrl.text.trim();
    if (raw.isEmpty) {
      setState(() => _error = '请粘贴英文文章网址。');
      return;
    }
    setState(() {
      _fetching = true;
      _error = null;
    });
    try {
      final result =
          await context.read<MobileAppState>().urlFetcher.fetchArticle(raw);
      if (!mounted) return;
      setState(() {
        _fetched = result;
        _fetchedTitleCtrl.text = result.title;
        _fetchedContentCtrl.text = result.content;
        _fetching = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _fetching = false;
          _error = '$e';
        });
      }
    }
  }

  Future<void> _saveManual() async {
    final content = _contentCtrl.text.trim();
    if (content.isEmpty) {
      setState(() => _error = '请粘贴英文正文内容。');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final firstLine = content.split('\n').first.trim();
      final isFile = _importedFileName != null;
      final created = await context.read<MobileAppState>().createArticle(
            title: _titleCtrl.text.trim().isEmpty
                ? firstLine.substring(0, firstLine.length.clamp(0, 60))
                : _titleCtrl.text.trim(),
            content: content,
            sourceType: isFile ? 'file' : 'manual',
            sourceName: isFile ? _importedFileName! : '手机粘贴导入',
          );
      if (mounted) {
        _allowDiscardPop = true;
        Navigator.of(context).pop(created);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '$e';
        });
      }
    }
  }

  Future<void> _saveFetched() async {
    final title = _fetchedTitleCtrl.text.trim();
    final content = _fetchedContentCtrl.text.trim();
    if (content.isEmpty) {
      setState(() => _error = '正文不能为空。');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final created = await context.read<MobileAppState>().createArticle(
            title: title.isEmpty ? 'Imported Article' : title,
            content: content,
            sourceType: 'url',
            sourceName: _fetched?.sourceUrl ?? _urlCtrl.text.trim(),
            author: _fetched?.author ?? '',
            siteName: _fetched?.siteName ?? '',
            summary: _fetched?.summary ?? '',
          );
      if (mounted) {
        _allowDiscardPop = true;
        Navigator.of(context).pop(created);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final palette = MobileAppPalette.of(context);
    final mq = MediaQuery.of(context);
    final usableHeight = math.max(260.0, mq.size.height - mq.viewInsets.bottom);
    final availableHeight = (usableHeight * 0.85)
        .clamp(260.0, math.max(260.0, usableHeight - 48))
        .toDouble();

    return PopScope(
      canPop: _allowDiscardPop || _saving || !_hasUnsavedDraft,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _hasUnsavedDraft && !_saving) {
          _confirmDiscardDraft();
        }
      },
      child: Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          bottom: mq.viewInsets.bottom + 16,
        ),
        child: SizedBox(
        height: availableHeight,
        child: Column(
          children: [
            TabBar(
              controller: _tabCtrl,
              tabs: const [
                Tab(text: '粘贴文本'),
                Tab(text: '粘贴网址'),
              ],
            ),
            if (_clipboardUrlHint != null) ...[
              const SizedBox(height: 8),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  final url = _clipboardUrlHint!;
                  setState(() {
                    _urlCtrl.text = url;
                    _clipboardUrlHint = null;
                  });
                  _tabCtrl.animateTo(1);
                },
                child: Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: palette.greenSoft,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: palette.greenBorder),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.link, size: 16, color: palette.greenDeep),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '检测到剪贴板链接，点此填入：$_clipboardUrlHint',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: palette.greenDeep,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: cs.errorContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _error!,
                  style: TextStyle(color: cs.onErrorContainer, fontSize: 13),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Expanded(
              child: TabBarView(
                controller: _tabCtrl,
                children: [
                  // Tab 1: Paste English text or pick local .txt/.md file
                  SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _saving ? null : _pickLocalFile,
                          icon: const Icon(Icons.upload_file_outlined, size: 18),
                          label: Text(
                            _importedFileName != null
                                ? '已载入文件：$_importedFileName（点击更换）'
                                : '导入 .txt / .md 文件',
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _titleCtrl,
                          decoration: const InputDecoration(
                            labelText: '文章标题（可选）',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _contentCtrl,
                          maxLines: 8,
                          decoration: const InputDecoration(
                            labelText: '粘贴英文文章正文',
                            alignLabelWithHint: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          onPressed: _saving ? null : _saveManual,
                          icon: const Icon(Icons.check),
                          label: const Text('保存并开始阅读'),
                        ),
                      ],
                    ),
                  ),
                  // Tab 2: Paste URL (local on-device fetch)
                  SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '网页正文将在你的手机本地直接抓取解析，不消耗云端服务器流量。',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                key: const ValueKey('import_url_field'),
                                controller: _urlCtrl,
                                keyboardType: TextInputType.url,
                                decoration: const InputDecoration(
                                  labelText: '英文文章网址',
                                  hintText: 'https://...',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.tonal(
                              onPressed: _fetching ? null : _fetchUrl,
                              child: _fetching
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Text('抓取预览'),
                            ),
                          ],
                        ),
                        if (_fetched != null) ...[
                          const SizedBox(height: 12),
                          TextField(
                            controller: _fetchedTitleCtrl,
                            decoration: const InputDecoration(
                              labelText: '标题（可编辑）',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _fetchedContentCtrl,
                            maxLines: 7,
                            decoration: const InputDecoration(
                              labelText: '正文预览（可编辑）',
                              alignLabelWithHint: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: _saving ? null : _saveFetched,
                            icon: const Icon(Icons.check),
                            label: const Text('保存并开始阅读'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
