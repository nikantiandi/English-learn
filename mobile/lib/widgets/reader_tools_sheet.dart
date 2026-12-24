import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/mobile_app_state.dart';
import '../theme/mobile_theme.dart';

/// Opens the 3-tab tools bottom sheet (Notes & Bookmarks / Article Words / AI Cache).
Future<void> showReaderToolsSheet({
  required BuildContext context,
  required String articleId,
  required List<String> paragraphs,
  required List<MobileReadingAnnotation> Function() getAnnotations,
  required List<MobileAiCacheEntry> Function() getAiCache,
  required ValueChanged<int> onJumpToParagraph,
  required void Function(
    int paragraphIndex,
    String paragraphText,
    MobileReadingAnnotation annotation,
  ) onEditAnnotation,
  required Future<void> Function(String annotationId) onDeleteAnnotation,
  int initialTab = 0,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        final state = ctx.watch<MobileAppState>();
        final palette = MobileAppPalette.of(ctx);
        final annotations = getAnnotations();
        final aiCache = getAiCache();
        final articleWords = state.savedWords
            .where((w) => w.articleId == articleId)
            .toList();

        return DefaultTabController(
          length: 3,
          initialIndex: initialTab.clamp(0, 2),
          child: SizedBox(
            height: MediaQuery.sizeOf(ctx).height * 0.68,
            child: Column(
              children: [
                TabBar(
                  tabs: [
                    Tab(text: '笔记与书签 (${annotations.length})'),
                    Tab(text: '本篇生词 (${articleWords.length})'),
                    Tab(text: 'AI 精读 (${aiCache.length})'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _AnnotationsTabView(
                        annotations: annotations,
                        paragraphs: paragraphs,
                        palette: palette,
                        onJump: (pIdx) {
                          Navigator.pop(ctx);
                          onJumpToParagraph(pIdx);
                        },
                        onEdit: (ann, paraText) {
                          Navigator.pop(ctx);
                          onEditAnnotation(ann.paragraphIndex, paraText, ann);
                        },
                        onDelete: (annId) async {
                          await onDeleteAnnotation(annId);
                          if (ctx.mounted) {
                            setSheetState(() {});
                          }
                        },
                      ),
                      _ArticleWordsTabView(
                        words: articleWords,
                        palette: palette,
                        onJump: (pIdx) {
                          Navigator.pop(ctx);
                          onJumpToParagraph(pIdx);
                        },
                      ),
                      _AiCacheTabView(
                        aiCache: aiCache,
                        palette: palette,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _AnnotationsTabView extends StatelessWidget {
  const _AnnotationsTabView({
    required this.annotations,
    required this.paragraphs,
    required this.palette,
    required this.onJump,
    required this.onEdit,
    required this.onDelete,
  });

  final List<MobileReadingAnnotation> annotations;
  final List<String> paragraphs;
  final MobileAppPalette palette;
  final ValueChanged<int> onJump;
  final void Function(MobileReadingAnnotation ann, String paraText) onEdit;
  final Future<void> Function(String annotationId) onDelete;

  @override
  Widget build(BuildContext context) {
    if (annotations.isEmpty) {
      return Center(
        child: Text(
          '长按任意段落即可添加书签或笔记',
          style: TextStyle(color: palette.muted),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: annotations.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        final ann = annotations[i];
        final isBookmark = ann.kind == 'bookmark';
        final paraText = ann.paragraphIndex >= 0 &&
                ann.paragraphIndex < paragraphs.length
            ? paragraphs[ann.paragraphIndex]
            : ann.selectedText;
        return Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => onJump(ann.paragraphIndex),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        isBookmark ? Icons.bookmark : Icons.edit_note,
                        size: 16,
                        color: isBookmark
                            ? palette.starActive
                            : palette.greenDeep,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '第 ${ann.paragraphIndex + 1} 段 · ${isBookmark ? '书签' : '笔记'}',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: palette.greenDeep,
                        ),
                      ),
                      const Spacer(),
                      if (!isBookmark)
                        IconButton(
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          tooltip: '编辑笔记',
                          onPressed: () => onEdit(ann, paraText),
                          icon: const Icon(Icons.edit_outlined, size: 19),
                        ),
                      IconButton(
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        tooltip: '删除标注',
                        onPressed: () => onDelete(ann.id),
                        icon: const Icon(Icons.delete_outline, size: 19),
                      ),
                    ],
                  ),
                  if (ann.note.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      ann.note,
                      style: TextStyle(color: palette.ink, height: 1.45),
                    ),
                  ],
                  if (ann.selectedText.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      ann.selectedText,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.muted,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ArticleWordsTabView extends StatelessWidget {
  const _ArticleWordsTabView({
    required this.words,
    required this.palette,
    required this.onJump,
  });

  final List<MobileSavedWord> words;
  final MobileAppPalette palette;
  final ValueChanged<int> onJump;

  @override
  Widget build(BuildContext context) {
    if (words.isEmpty) {
      return Center(
        child: Text(
          '在正文中点击单词即可查词并收藏到本篇生词',
          style: TextStyle(color: palette.muted),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: words.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final w = words[i];
        return Card(
          child: ListTile(
            title: Row(
              children: [
                Text(
                  w.lemma,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                if (w.pronunciation.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      w.pronunciation,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.greenDeep,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            subtitle: Text(
              w.contextMeaning.isNotEmpty ? w.contextMeaning : w.definition,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Text(
              'P${w.paragraphIndex + 1}',
              style: TextStyle(fontSize: 12, color: palette.muted),
            ),
            onTap: () => onJump(w.paragraphIndex),
          ),
        );
      },
    );
  }
}

class _AiCacheTabView extends StatelessWidget {
  const _AiCacheTabView({
    required this.aiCache,
    required this.palette,
  });

  final List<MobileAiCacheEntry> aiCache;
  final MobileAppPalette palette;

  @override
  Widget build(BuildContext context) {
    if (aiCache.isEmpty) {
      return Center(
        child: Text(
          '暂无电脑端同步的 AI 精读笔记',
          style: TextStyle(color: palette.muted),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: aiCache.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        final item = aiCache[i];
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: palette.greenSoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    item.kind.isEmpty ? 'AI 解析' : item.kind,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: palette.greenDeep,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SelectableText(
                  item.content,
                  style: const TextStyle(height: 1.5),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
