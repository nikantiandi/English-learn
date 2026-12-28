import 'package:material_ui/material_ui.dart';

import '../../../theme.dart';
import '../../domain/article_organization_diff.dart';

class ArticleOrganizationDiffView extends StatelessWidget {
  const ArticleOrganizationDiffView({super.key, required this.summary});

  final OrganizationDiffSummary summary;

  String _indexRange(List<int> indices) {
    if (indices.isEmpty) return '';
    if (indices.length == 1) return '第 ${indices.first + 1} 段';
    return '第 ${indices.first + 1}–${indices.last + 1} 段';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxHeight: 320),
      decoration: BoxDecoration(
        color: context.palette.panelTint,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: context.palette.cardBorder),
      ),
      child: summary.blocks.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                '暂无可对比内容。',
                style: TextStyle(fontSize: 12.5, color: context.palette.muted),
              ),
            )
          : ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.all(10),
              itemCount: summary.blocks.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final block = summary.blocks[index];
                return switch (block.kind) {
                  OrganizationDiffKind.unchanged =>
                    _buildUnchanged(context, block),
                  OrganizationDiffKind.removed => _buildRemoved(context, block),
                  OrganizationDiffKind.modified =>
                    _buildModified(context, block),
                  OrganizationDiffKind.added => _buildAdded(context, block),
                };
              },
            ),
    );
  }

  Widget _buildUnchanged(BuildContext context, OrganizationDiffBlock block) {
    final text = block.organizedParagraphs.join('\n\n');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: context.palette.panel,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: context.palette.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '未改动 · ${_indexRange(block.organizedIndices)}',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: context.palette.muted,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            text,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.5,
              color: context.palette.muted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRemoved(BuildContext context, OrganizationDiffBlock block) {
    final text = block.originalParagraphs.join('\n\n');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: context.palette.dangerSoft,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: context.palette.dangerBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '已移除 · 原${_indexRange(block.originalIndices)}',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: context.palette.danger,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            text,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.5,
              color: context.palette.inkSoft,
              decoration: TextDecoration.lineThrough,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModified(BuildContext context, OrganizationDiffBlock block) {
    return Container(
      decoration: BoxDecoration(
        color: context.palette.panel,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: context.palette.greenBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: context.palette.greenSoft,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(7),
              ),
            ),
            child: Text(
              '已合并 / 调整（原${_indexRange(block.originalIndices)} → 整理后${_indexRange(block.organizedIndices)}）',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: context.palette.greenDeep,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '原稿',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: context.palette.muted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  block.originalParagraphs.join('\n'),
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.45,
                    color: context.palette.muted,
                  ),
                ),
                Divider(height: 12, color: context.palette.cardBorder),
                Text(
                  '整理后',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: context.palette.greenDeep,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  block.organizedParagraphs.join('\n\n'),
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.5,
                    color: context.palette.ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAdded(BuildContext context, OrganizationDiffBlock block) {
    final text = block.organizedParagraphs.join('\n\n');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: context.palette.highlight,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: context.palette.highlightBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '新增内容 · 整理后${_indexRange(block.organizedIndices)}',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: context.palette.ink,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            text,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.5,
              color: context.palette.ink,
            ),
          ),
        ],
      ),
    );
  }
}
