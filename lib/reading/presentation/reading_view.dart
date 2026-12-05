import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../application/reading_controller.dart';
import '../domain/models.dart';
import '../../theme.dart';
import 'article_discover_view.dart';
import 'article_library_view.dart';
import 'reading_composer.dart';
import 'reading_screen.dart';
import 'saved_words_view.dart';

class ReadingView extends StatefulWidget {
  const ReadingView({super.key});

  @override
  State<ReadingView> createState() => _ReadingViewState();
}

class _ReadingViewState extends State<ReadingView> {
  int _tab = 0;

  Future<void> _openArticle(ArticleListItem item, {int? paragraphIndex}) async {
    try {
      await context.read<ReadingController>().openArticle(
        item.article.id,
        paragraphIndex: paragraphIndex,
      );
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

  Future<void> _openSavedWords() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: AppColors.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.border),
        ),
        child: SizedBox(
          width: 780,
          height: 620,
          child: Column(
            children: [
              Container(
                height: 58,
                padding: const EdgeInsets.fromLTRB(20, 0, 12, 0),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: AppColors.border)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.bookmark_border,
                      size: 18,
                      color: AppColors.greenDeep,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      '阅读积累本',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: '关闭',
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      icon: const Icon(
                        Icons.close,
                        size: 18,
                        color: AppColors.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SavedWordsView(
                  onOpenContext: (article, paragraphIndex) {
                    Navigator.of(dialogContext).pop();
                    _openArticle(article, paragraphIndex: paragraphIndex);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ReadingController>();
    if (controller.activeArticle case final article?) {
      return ReadingScreen(
        key: ValueKey('reading-screen-${article.id}'),
        article: article,
      );
    }
    return Column(
      children: [
        _ReadingHeader(
          tab: _tab,
          onTabChanged: (value) => setState(() => _tab = value),
          onOpenSavedWords: _openSavedWords,
          onRefresh: controller.refresh,
        ),
        Expanded(
          child: controller.loading
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
              : controller.error != null
              ? _ErrorState(
                  message: controller.error!,
                  onRetry: controller.init,
                )
              : IndexedStack(
                  index: _tab,
                  children: [
                    ArticleLibraryView(
                      onImport: () => setState(() => _tab = 2),
                      onDiscover: () => setState(() => _tab = 1),
                      onOpen: _openArticle,
                    ),
                    const ArticleDiscoverView(),
                    const _ImportTabBody(),
                  ],
                ),
        ),
      ],
    );
  }
}

class _ReadingHeader extends StatelessWidget {
  const _ReadingHeader({
    required this.tab,
    required this.onTabChanged,
    required this.onOpenSavedWords,
    required this.onRefresh,
  });

  final int tab;
  final ValueChanged<int> onTabChanged;
  final VoidCallback onOpenSavedWords;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: Stack(
        children: [
          Positioned(
            left: 24,
            top: 0,
            bottom: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F4E6),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _TabChip(
                      key: const ValueKey('reading-tab-library'),
                      label: '文章库',
                      selected: tab == 0,
                      onTap: () => onTabChanged(0),
                    ),
                    const SizedBox(width: 2),
                    _TabChip(
                      key: const ValueKey('reading-tab-discover'),
                      label: '发现文章',
                      selected: tab == 1,
                      onTap: () => onTabChanged(1),
                    ),
                    const SizedBox(width: 2),
                    _TabChip(
                      key: const ValueKey('reading-tab-import'),
                      label: '链接 / 本地导入',
                      selected: tab == 2,
                      onTap: () => onTabChanged(2),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFFF9F9EF),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    switch (tab) {
                      0 => Icons.menu_book_outlined,
                      1 => Icons.rss_feed,
                      _ => Icons.link,
                    },
                    size: 14,
                    color: AppColors.inkSoft,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    switch (tab) {
                      0 => '文本阅读 · 文章库',
                      1 => '文本阅读 · 文章发现',
                      _ => '文本阅读 · 在线导入',
                    },
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.inkSoft,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: AppColors.green,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            right: 10,
            top: 10,
            child: Row(
              children: [
                _HeaderIconButton(
                  icon: Icons.bookmark_border,
                  tooltip: '阅读积累本',
                  onTap: onOpenSavedWords,
                ),
                const SizedBox(width: 2),
                _HeaderIconButton(
                  icon: Icons.refresh,
                  tooltip: '刷新最近阅读',
                  onTap: onRefresh,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TabChip extends StatelessWidget {
  const _TabChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? Colors.white : Colors.transparent,
      borderRadius: BorderRadius.circular(7),
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected ? AppColors.ink : AppColors.inkSoft,
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: IconButton(
        onPressed: onTap,
        icon: Icon(icon, size: 17, color: AppColors.inkSoft),
        constraints: const BoxConstraints.tightFor(width: 34, height: 34),
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          hoverColor: AppColors.hover,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
    );
  }
}

class _ImportTabBody extends StatelessWidget {
  const _ImportTabBody();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const verticalPadding = 16.0 + 24.0;
        final minHeight = (constraints.maxHeight - verticalPadding)
            .clamp(0.0, constraints.maxHeight)
            .toDouble();
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(32, 16, 32, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 820, minHeight: minHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '导入新的阅读材料',
                    style: TextStyle(
                      fontSize: 24,
                      height: 1.3,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.8,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '支持粘贴文章链接、直接粘贴英文正文，或导入本地 TXT / Markdown。网页正文会在本机提取并保存。',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.7,
                      color: AppColors.inkSoft,
                    ),
                  ),
                  const SizedBox(height: 22),
                  const _FlowGuide(),
                  const SizedBox(height: 18),
                  const Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.keyboard_arrow_down,
                          size: 14,
                          color: AppColors.muted,
                        ),
                        SizedBox(width: 4),
                        Text(
                          '在下方粘贴链接或选择本地文件，然后点「开始导入」',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  const ReadingComposer(),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FlowGuide extends StatelessWidget {
  const _FlowGuide();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(
        color: AppColors.panelTint,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _FlowStep(
              number: '01',
              icon: Icons.link,
              title: '导入来源',
              caption: '文章链接、粘贴正文或本地文本',
            ),
          ),
          _FlowArrow(),
          Expanded(
            child: _FlowStep(
              number: '02',
              icon: Icons.description_outlined,
              title: '本机解析',
              caption: '提取标题与正文并保存到本机',
            ),
          ),
          _FlowArrow(),
          Expanded(
            child: _FlowStep(
              number: '03',
              icon: Icons.menu_book_outlined,
              title: '开始阅读',
              caption: '导入后自动加入最近阅读',
            ),
          ),
        ],
      ),
    );
  }
}

class _FlowStep extends StatelessWidget {
  const _FlowStep({
    required this.number,
    required this.icon,
    required this.title,
    required this.caption,
  });

  final String number;
  final IconData icon;
  final String title;
  final String caption;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: AppColors.cardBorder),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 15, color: AppColors.greenDeep),
            ),
            const SizedBox(width: 8),
            Text(
              number,
              style: const TextStyle(
                fontSize: 10,
                letterSpacing: 0.6,
                color: AppColors.muted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          title,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          caption,
          style: const TextStyle(
            fontSize: 10.5,
            height: 1.55,
            color: AppColors.muted,
          ),
        ),
      ],
    );
  }
}

class _FlowArrow extends StatelessWidget {
  const _FlowArrow();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.fromLTRB(10, 8, 10, 0),
      child: Icon(Icons.arrow_forward, size: 13, color: AppColors.muted),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline,
                size: 34,
                color: AppColors.danger,
              ),
              const SizedBox(height: 12),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.7,
                  color: AppColors.inkSoft,
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(onPressed: onRetry, child: const Text('重试')),
            ],
          ),
        ),
      ),
    );
  }
}
