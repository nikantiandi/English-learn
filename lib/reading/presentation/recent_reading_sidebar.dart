import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../application/reading_controller.dart';
import '../domain/models.dart';
import '../../theme.dart';

class RecentReadingSidebar extends StatefulWidget {
  const RecentReadingSidebar({super.key});

  @override
  State<RecentReadingSidebar> createState() => _RecentReadingSidebarState();
}

class _RecentReadingSidebarState extends State<RecentReadingSidebar> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _open(ArticleListItem item) async {
    try {
      await context.read<ReadingController>().openArticle(item.article.id);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('打开文章失败：$error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ReadingController>();
    final query = _searchController.text.trim().toLowerCase();
    final items = controller.articles
        .where((item) {
          if (query.isEmpty) return true;
          return item.searchText.contains(query);
        })
        .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                '最近阅读',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.8,
                  color: AppColors.muted,
                ),
              ),
            ),
            if (controller.loading)
              const SizedBox(
                width: 11,
                height: 11,
                child: CircularProgressIndicator(strokeWidth: 1.4),
              )
            else
              Text(
                '${items.length}',
                style: const TextStyle(fontSize: 10.5, color: AppColors.muted),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (controller.articles.isNotEmpty) ...[
          Container(
            height: 34,
            padding: const EdgeInsets.fromLTRB(9, 0, 6, 0),
            decoration: BoxDecoration(
              color: AppColors.panelTint,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                const Icon(Icons.search, size: 14, color: AppColors.muted),
                const SizedBox(width: 6),
                Expanded(
                  child: TextField(
                    key: const ValueKey('reading-search-field'),
                    controller: _searchController,
                    onChanged: (_) => setState(() {}),
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.ink,
                    ),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      isDense: true,
                      hintText: '搜索标题或正文',
                      hintStyle: TextStyle(
                        fontSize: 11,
                        color: AppColors.muted,
                      ),
                    ),
                  ),
                ),
                if (_searchController.text.isNotEmpty)
                  InkWell(
                    borderRadius: BorderRadius.circular(5),
                    onTap: () {
                      _searchController.clear();
                      setState(() {});
                    },
                    child: const Padding(
                      padding: EdgeInsets.all(3),
                      child: Icon(
                        Icons.close,
                        size: 13,
                        color: AppColors.muted,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
        ],
        Expanded(
          child: controller.articles.isEmpty
              ? const Padding(
                  padding: EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: Text(
                    '暂无阅读文章',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                      height: 1.6,
                    ),
                  ),
                )
              : items.isEmpty
              ? const Padding(
                  padding: EdgeInsets.fromLTRB(8, 10, 8, 0),
                  child: Text(
                    '没有找到匹配的文章',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                      height: 1.6,
                    ),
                  ),
                )
              : ListView.builder(
                  padding: EdgeInsets.zero,
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return _RecentReadingTile(
                      item: item,
                      onTap: () => _open(item),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _RecentReadingTile extends StatelessWidget {
  const _RecentReadingTile({required this.item, required this.onTap});

  final ArticleListItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final article = item.article;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        hoverColor: AppColors.hover,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    article.sourceType == ReadingSourceType.web
                        ? Icons.public
                        : Icons.description_outlined,
                    size: 14,
                    color: AppColors.inkSoft,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      article.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${_formatDate(item.lastReadAt)} · ${article.sourceType.label}',
                style: const TextStyle(fontSize: 10, color: AppColors.muted),
              ),
              if (item.isStarted) ...[
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: item.percent,
                    minHeight: 3,
                    backgroundColor: AppColors.panelTint,
                    color: AppColors.green,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();
    return '${local.month}月${local.day}日';
  }
}
