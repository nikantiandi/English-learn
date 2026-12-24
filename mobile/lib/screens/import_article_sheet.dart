// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/mobile_url_article_fetcher.dart';
import '../state/mobile_app_state.dart';

class ImportArticleSheet extends StatefulWidget {
  const ImportArticleSheet({super.key});

  @override
  State<ImportArticleSheet> createState() => _ImportArticleSheetState();
}

class _ImportArticleSheetState extends State<ImportArticleSheet>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  // Tab 1: Paste text
  final _titleCtrl = TextEditingController();
  final _contentCtrl = TextEditingController();

  // Tab 2: Paste URL
  final _urlCtrl = TextEditingController();
  final _fetchedTitleCtrl = TextEditingController();
  final _fetchedContentCtrl = TextEditingController();
  FetchedMobileArticle? _fetched;
  bool _fetching = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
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
      final created = await context.read<MobileAppState>().createArticle(
            title: _titleCtrl.text.trim().isEmpty
                ? content.split('\n').first.trim().substring(
                      0,
                      content.split('\n').first.trim().length.clamp(0, 60),
                    )
                : _titleCtrl.text.trim(),
            content: content,
            sourceType: 'manual',
            sourceName: '手机粘贴导入',
          );
      if (mounted) {
        Navigator.of(context).maybePop(created);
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
        Navigator.of(context).maybePop(created);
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
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SizedBox(
        height: 520,
        child: Column(
          children: [
            TabBar(
              controller: _tabCtrl,
              tabs: const [
                Tab(text: '粘贴文本'),
                Tab(text: '粘贴网址'),
              ],
            ),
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
                  // Tab 1: Paste English text
                  SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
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
                          maxLines: 10,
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
                            maxLines: 8,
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
    );
  }
}
