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
import '../../widgets/ui_primitives.dart';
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
      AppState? app;
      try {
        app = Provider.of<AppState>(context, listen: false);
      } on ProviderNotFoundException {
        app = null;
      }
      if (app?.pendingDroppedDocumentPath != null) {
        _tab = 2;
        if (controller.activeArticle != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && controller.activeArticle != null) {
              controller.closeArticle();
            }
          });
        }
      }
    }
    final article = controller.activeArticle;
    return LazyPageStack(
      index: article == null ? 0 : 1,
      transientIndex: 1,
      children: [
        _library(controller),
        if (article != null)
          ReadingScreen(
            key: ValueKey('reading-screen-${article.id}'),
            article: article,
            active: widget.active,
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
    final tabs = SlidingSegmentedControl<int>(
      value: tab,
      onChanged: onTabChanged,
      trackColor: context.palette.panelTint,
      borderColor: context.palette.border,
      thumbColor: context.palette.panel,
      selectedTextColor: context.palette.ink,
      unselectedTextColor: context.palette.inkSoft,
      hoverTextColor: context.palette.ink,
      hoverFillColor: context.palette.hover,
      focusRingColor: context.palette.focusRing,
      options: const [
        SegmentedOption(
          value: 0,
          label: '文章库',
          key: ValueKey('reading-tab-library'),
        ),
        SegmentedOption(
          value: 1,
          label: '发现文章',
          key: ValueKey('reading-tab-discover'),
        ),
        SegmentedOption(
          value: 2,
          label: '链接 / 本地导入',
          key: ValueKey('reading-tab-import'),
        ),
        SegmentedOption(
          value: 3,
          label: '积累本',
          key: ValueKey('reading-tab-saved-words'),
        ),
      ],
    );

    final statusPill = Semantics(
      header: true,
      child: Container(
        height: AppControlSizes.button,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: context.palette.panelTint,
          borderRadius: BorderRadius.circular(AppRadii.pill),
          border: Border.all(color: context.palette.border),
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
              size: 15,
              color: context.palette.inkSoft,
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
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: context.palette.inkSoft,
                ),
              ),
            ),
            const SizedBox(width: 7),
            ExcludeSemantics(
              child: Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: context.palette.green,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    final refreshButton = AppIconButton(
      icon: Icons.refresh,
      size: AppControlSizes.iconButton,
      iconSize: 17,
      tooltip: '刷新最近阅读',
      onPressed: () => unawaited(onRefresh()),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 720;
        final hPad = isCompact ? 16.0 : 24.0;
        return Container(
          constraints: const BoxConstraints(minHeight: 56),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: context.palette.cardBorder)),
          ),
          padding: EdgeInsets.fromLTRB(hPad, 10, 12, 10),
          child: isCompact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: tabs,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        if (tab == 1 || tab == 2) const _WebOrganizationToggle(),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(child: statusPill),
                            const SizedBox(width: 8),
                            refreshButton,
                          ],
                        ),
                      ],
                    ),
                  ],
                )
              : Row(
                  children: [
                    tabs,
                    if (tab == 1 || tab == 2)
                      const Expanded(child: _WebOrganizationToggle())
                    else
                      const Spacer(),
                    Flexible(child: statusPill),
                    const SizedBox(width: 8),
                    refreshButton,
                  ],
                ),
        );
      },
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
      child: AppButton(
        label: 'AI 自动整理网页',
        icon: enabled ? Icons.check_box : Icons.check_box_outline_blank,
        variant: AppButtonVariant.ghost,
        size: AppButtonSize.regular,
        foregroundColor: enabled ? context.palette.greenDeep : context.palette.inkSoft,
        tooltip: '仅将疑似碎片化的网页正文发给 AI，可能消耗额度。超过 1,500 词或 10,000 字符不自动发送。',
        onPressed: () => reading.updateSettings(
          reading.settings.copyWith(autoOrganizeWeb: !enabled),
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
                        color: context.palette.ink,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '支持粘贴文章链接、直接粘贴英文正文，或导入本地 TXT / Markdown / EPUB / PDF。网页在本机解析，启用自动整理时仅将疑似碎片稿发送给 AI。',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.7,
                      color: context.palette.inkSoft,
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
                      color: context.palette.panelTint,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: context.palette.border),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.keyboard,
                          size: 15,
                          color: context.palette.greenDeep,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '按 Ctrl+V 粘贴链接或英文正文，或点左下角「+」导入本地文档，然后点击「开始导入」。',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: context.palette.inkSoft,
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
        color: context.palette.panelTint,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.palette.cardBorder),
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
                color: context.palette.panel,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: context.palette.cardBorder),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 15, color: context.palette.greenDeep),
            ),
            const SizedBox(width: 8),
            Text(
              number,
              style: TextStyle(
                fontSize: 12,
                letterSpacing: 0.6,
                color: context.palette.muted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          title,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: context.palette.ink,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          caption,
          style: TextStyle(
            fontSize: 12,
            height: 1.55,
            color: context.palette.muted,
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
      child: Icon(Icons.arrow_forward, size: 13, color: context.palette.muted),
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
              Icon(Icons.error_outline, size: 34, color: context.palette.danger),
              const SizedBox(height: 12),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.7,
                  color: context.palette.inkSoft,
                ),
              ),
              const SizedBox(height: 14),
              AppButton(
                label: '重试',
                variant: AppButtonVariant.primary,
                onPressed: () => unawaited(onRetry()),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
