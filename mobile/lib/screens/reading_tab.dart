// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/mobile_app_state.dart';
import 'article_reader_screen.dart';
import 'import_article_sheet.dart';

class ReadingTab extends StatefulWidget {
  const ReadingTab({super.key});

  @override
  State<ReadingTab> createState() => _ReadingTabState();
}

class _ReadingTabState extends State<ReadingTab> {
  String _query = '';
  String _sourceFilter = 'all';

  String _sourceLabel(String src) => switch (src.toLowerCase()) {
        'sample' => '示例',
        'url' || 'web' => '网页',
        'manual' || 'paste' => '手动',
        'rss' => '订阅',
        'file' || 'txt' || 'markdown' || 'epub' || 'pdf' => '文档',
        'transcript' => '精听文稿',
        'practice' => '真题',
        _ => src,
      };

  bool _matchesSourceFilter(String sourceType) {
    final s = sourceType.toLowerCase();
    return switch (_sourceFilter) {
      'all' => true,
      'sample' => s == 'sample',
      'manual' => s == 'manual' || s == 'paste',
      'url' => s == 'url' || s == 'web' || s == 'rss',
      _ => s == _sourceFilter,
    };
  }

  Future<void> _openImportSheet() async {
    final created = await showModalBottomSheet<MobileReadingArticle>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const ImportArticleSheet(),
    );
    if (created != null && mounted) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ArticleReaderScreen(article: created),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<MobileAppState>();
    final cs = Theme.of(context).colorScheme;
    final q = _query.trim().toLowerCase();

    final filtered = state.articles.where((a) {
      if (!_matchesSourceFilter(a.sourceType)) {
        return false;
      }
      if (q.isEmpty) return true;
      return a.title.toLowerCase().contains(q) ||
          a.content.toLowerCase().contains(q) ||
          a.sourceName.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('精读'),
        actions: [
          IconButton(
            tooltip: '同步云端',
            onPressed: state.isSyncing ? null : () => state.syncNow().catchError((_) => null),
            icon: state.isSyncing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openImportSheet,
        icon: const Icon(Icons.add),
        label: const Text('导入文章'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: '搜索文章标题或正文…',
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                for (final (key, label) in const [
                  ('all', '全部'),
                  ('sample', '精选示例'),
                  ('manual', '手动粘贴'),
                  ('url', '网页导入'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      selected: _sourceFilter == key,
                      label: Text(label),
                      onSelected: (_) => setState(() => _sourceFilter = key),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                try {
                  await state.syncNow();
                } catch (_) {}
              },
              child: filtered.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.all(24),
                      children: [
                        const SizedBox(height: 50),
                        Icon(
                          Icons.menu_book_outlined,
                          size: 56,
                          color: cs.onSurfaceVariant,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          '还没有匹配的文章',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '点击右下角「导入文章」粘贴英文文本或网址，或下拉同步电脑端书架。',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final art = filtered[index];
                        final prog = state.readingProgress[art.id];
                        final pct = prog?.percent ?? 0.0;
                        return Card(
                          elevation: 0,
                          color: cs.surfaceContainerLow,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                              color: cs.outlineVariant.withValues(alpha: 0.5),
                            ),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      ArticleReaderScreen(article: art),
                                ),
                              );
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: cs.secondaryContainer,
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          _sourceLabel(art.sourceType),
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                color: cs.onSecondaryContainer,
                                              ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        '${art.wordCount} 词',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: cs.onSurfaceVariant,
                                            ),
                                      ),
                                      const Spacer(),
                                      if (prog?.isCompleted == true)
                                        Icon(
                                          Icons.check_circle,
                                          size: 16,
                                          color: cs.primary,
                                        )
                                      else if (pct > 0)
                                        Text(
                                          '${(pct * 100).round()}%',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(color: cs.primary),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    art.title,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w600),
                                  ),
                                  if (art.summary.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      art.summary,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(color: cs.onSurfaceVariant),
                                    ),
                                  ],
                                  if (pct > 0) ...[
                                    const SizedBox(height: 8),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(4),
                                      child: LinearProgressIndicator(
                                        value: pct,
                                        minHeight: 3.5,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
