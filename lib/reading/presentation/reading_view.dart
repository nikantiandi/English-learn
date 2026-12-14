import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../practice/application/practice_controller.dart';
import '../../state/app_state.dart';
import '../application/reading_controller.dart';
import '../domain/models.dart';
import '../../theme.dart';
import '../../widgets/lazy_page_stack.dart';
import 'article_discover_view.dart';
import 'article_library_view.dart';
import 'reading_composer.dart';
import 'reading_screen.dart';
import 'saved_words_view.dart';

class ReadingView extends StatefulWidget {
  const ReadingView({super.key, this.active = true});

  final bool active;

  @override
  State<ReadingView> createState() => _ReadingViewState();
}

class _ReadingViewState extends State<ReadingView> {
  int _tab = 0;

  // Reuse the tab widgets so navigation alone does not re-sort the library.
  late final _tabs = <Widget>[
    ArticleLibraryView(
      onImport: () => setState(() => _tab = 2),
      onDiscover: () => setState(() => _tab = 1),
      onOpen: _openArticle,
    ),
    const ArticleDiscoverView(),
    const _ImportTabBody(),
    SavedWordsView(
      onOpenContext: (article, paragraphIndex) =>
          _openArticle(article, paragraphIndex: paragraphIndex),
      onOpenExternalContext: _openExternalContext,
    ),
  ];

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

  void _openExternalContext(SavedWordEntry entry) {
    AppState? app;
    try {
      app = context.read<AppState>();
    } catch (_) {
      return;
    }
    if (entry.sourceType == SavedWordSourceType.listening) {
      final targetPath = entry.word.sourceId?.trim() ?? '';
      if (targetPath.isNotEmpty) {
        final match = app.episodes
            .where((ep) => p.equals(ep.dirPath, targetPath))
            .firstOrNull;
        if (match != null) {
          app.openEpisode(match, sentenceIndex: entry.word.paragraphIndex);
          return;
        }
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('未在当前精听库中找到对应素材，可能已移动或删除。'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (entry.sourceType == SavedWordSourceType.practice) {
      app.openPractice();
      final sourceId = entry.word.sourceId?.trim() ?? '';
      if (sourceId.isNotEmpty) {
        try {
          final practice = context.read<PracticeController>();
          unawaited(practice.openPracticeUnitFromSourceId(sourceId));
        } catch (_) {
          // 独立测试场景可能未注入 PracticeController，保留打开真题首页即可。
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ReadingController>();
    if (widget.active) {
      _tab = controller.takePendingTabIndex() ?? _tab;
    }
    final article = controller.activeArticle;
    return LazyPageStack(
      index: article == null ? 0 : 1,
      transientIndex: 1,
      children: [
        _library(controller),
        if (widget.active && article != null)
          ReadingScreen(
            key: ValueKey('reading-screen-${article.id}'),
            article: article,
          )
        else
          const SizedBox.shrink(),
      ],
    );
  }

  Widget _library(ReadingController controller) {
    return Column(
      children: [
        _ReadingHeader(
          tab: _tab,
          onTabChanged: (value) => setState(() => _tab = value),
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
              : LazyPageStack(index: _tab, children: _tabs),
        ),
      ],
    );
  }
}

class _ReadingHeader extends StatelessWidget {
  const _ReadingHeader({
    required this.tab,
    required this.onTabChanged,
    required this.onRefresh,
  });

  final int tab;
  final ValueChanged<int> onTabChanged;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.cardBorder)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 12, 8),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: AppColors.panelTint,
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
                  const SizedBox(width: 2),
                  _TabChip(
                    key: const ValueKey('reading-tab-saved-words'),
                    label: '积累本',
                    selected: tab == 3,
                    onTap: () => onTabChanged(3),
                  ),
                ],
              ),
            ),
            if (tab == 1 || tab == 2)
              const Expanded(child: _WebOrganizationToggle())
            else
              const Spacer(),
            Flexible(
              child: Semantics(
                header: true,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.panelTint,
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
                          2 => Icons.link,
                          _ => Icons.bookmark_border,
                        },
                        size: 14,
                        color: AppColors.inkSoft,
                      ),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          switch (tab) {
                            0 => '文本阅读 · 文章库',
                            1 => '文本阅读 · 文章发现',
                            2 => '文本阅读 · 在线导入',
                            _ => '文本阅读 · 积累本',
                          },
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppColors.inkSoft,
                          ),
                        ),
                      ),
                      const SizedBox(width: 7),
                      ExcludeSemantics(
                        child: Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: AppColors.green,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            _HeaderIconButton(
              icon: Icons.refresh,
              tooltip: '刷新最近阅读',
              onTap: onRefresh,
            ),
          ],
        ),
      ),
    );
  }
}

class _WebOrganizationToggle extends StatelessWidget {
  const _WebOrganizationToggle();

  @override
  Widget build(BuildContext context) {
    final reading = context.watch<ReadingController>();
    final enabled = reading.settings.autoOrganizeWeb;
    return Center(
      child: Tooltip(
        message: '仅将疑似碎片化的网页正文发给 AI，可能消耗额度。超过 1,500 词或 10,000 字符不自动发送。',
        child: TextButton.icon(
          onPressed: () => reading.updateSettings(
            reading.settings.copyWith(autoOrganizeWeb: !enabled),
          ),
          icon: Icon(
            enabled ? Icons.check_box : Icons.check_box_outline_blank,
            size: 16,
          ),
          label: const Text(
            'AI 自动整理网页',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12),
          ),
        ),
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
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: selected ? AppColors.panel : Colors.transparent,
        borderRadius: BorderRadius.circular(7),
        elevation: selected ? 0.5 : 0,
        shadowColor: const Color(0x18000000),
        child: InkWell(
          borderRadius: BorderRadius.circular(7),
          hoverColor: AppColors.hover,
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
                  Semantics(
                    header: true,
                    child: Text(
                      '导入新的阅读材料',
                      style: TextStyle(
                        fontSize: 24,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.4,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '支持粘贴文章链接、直接粘贴英文正文，或导入本地 TXT / Markdown / EPUB / PDF。网页在本机解析，启用自动整理时仅将疑似碎片稿发送给 AI。',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.7,
                      color: AppColors.inkSoft,
                    ),
                  ),
                  const SizedBox(height: 20),
                  const _FlowGuide(),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.panelTint,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.keyboard,
                          size: 15,
                          color: AppColors.greenDeep,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '按 Ctrl+V 粘贴链接或英文正文，或点左下角「+」导入本地文档，然后点击「开始导入」。',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.inkSoft,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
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
                color: AppColors.panel,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: AppColors.cardBorder),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 15, color: AppColors.greenDeep),
            ),
            const SizedBox(width: 8),
            Text(
              number,
              style: TextStyle(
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
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          caption,
          style: TextStyle(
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
    return Padding(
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
              Icon(Icons.error_outline, size: 34, color: AppColors.danger),
              const SizedBox(height: 12),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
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
