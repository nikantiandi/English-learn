import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../application/reading_controller.dart';
import '../domain/article_source.dart';
import '../domain/models.dart';
import '../services/article_fetch_service.dart';
import '../../services/local_source_history_store.dart';
import '../../source_identity.dart';
import '../../theme.dart';
import '../../widgets/source_status_caption.dart';
import '../../widgets/ui_primitives.dart';
import 'article_import_preview_dialog.dart';
import 'widgets/article_source_badge.dart';

enum _SourceAccessFilter { all, free, subscription }

class ArticleDiscoverView extends StatefulWidget {
  const ArticleDiscoverView({super.key});

  @override
  State<ArticleDiscoverView> createState() => _ArticleDiscoverViewState();
}

class _ArticleDiscoverViewState extends State<ArticleDiscoverView> {
  final _feedController = TextEditingController();
  final _feedFocusNode = FocusNode();
  bool _feedFocused = false;
  FetchedFeed? _feed;
  bool _loading = false;
  String? _error;
  String? _importingLink;
  String? _loadedFeedUrl;
  _SourceAccessFilter _accessFilter = _SourceAccessFilter.all;

  @override
  void initState() {
    super.initState();
    _feedFocusNode.addListener(_onFeedFocusChanged);
  }

  void _onFeedFocusChanged() {
    if (_feedFocused != _feedFocusNode.hasFocus) {
      setState(() => _feedFocused = _feedFocusNode.hasFocus);
    }
  }

  @override
  void dispose() {
    _feedFocusNode
      ..removeListener(_onFeedFocusChanged)
      ..dispose();
    _feedController.dispose();
    super.dispose();
  }

  Future<void> _loadFeed() async {
    final raw = _feedController.text.trim();
    if (raw.isEmpty) {
      setState(() => _error = '请输入 RSS / Atom 订阅地址');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final feed = await context.read<ReadingController>().discoverFeed(raw);
      if (!mounted) return;
      setState(() {
        _feed = feed;
        _loadedFeedUrl = raw;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _importItem(
    FetchedFeedItem item, {
    bool openAfterImport = true,
  }) async {
    if (_importingLink != null) return;
    setState(() => _importingLink = item.link);
    try {
      final reading = context.read<ReadingController>();
      final preview = await reading.previewFeedItem(item);
      if (!mounted) return;
      if (!openAfterImport) {
        if (preview.duplicate != null) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text('「${preview.duplicate!.title}」已在文章库中'),
                behavior: SnackBarBehavior.floating,
              ),
            );
          return;
        }
        final article = await reading.importPreview(preview);
        if (normalizeSourceUrl(item.link) !=
            normalizeSourceUrl(article.sourceName ?? '')) {
          await reading.recordImportedSourceUrl(
            item.link,
            title: article.title,
            processedAt: article.createdAt,
          );
        }
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('已加入文章库：「${article.title}」'),
              behavior: SnackBarBehavior.floating,
              action: SnackBarAction(
                label: '立即阅读',
                onPressed: () => reading.openArticle(article.id),
              ),
            ),
          );
        return;
      }
      final result = await showArticleImportPreviewDialog(
        context,
        preview,
        reading: reading,
      );
      if (!mounted || result.action == ArticleImportAction.cancel) return;
      if (result.action == ArticleImportAction.openExisting) {
        final duplicate = preview.duplicate;
        if (duplicate != null) await reading.openArticle(duplicate.id);
      } else {
        final article = await reading.importPreview(
          preview,
          title: result.title,
          content: result.content,
        );
        if (normalizeSourceUrl(item.link) !=
            normalizeSourceUrl(article.sourceName ?? '')) {
          await reading.recordImportedSourceUrl(
            item.link,
            title: article.title,
            processedAt: article.createdAt,
          );
        }
        await reading.openArticle(article.id);
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('导入失败：$error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _importingLink = null);
    }
  }

  void _reset() {
    _feedController.clear();
    setState(() {
      _feed = null;
      _loadedFeedUrl = null;
      _error = null;
    });
  }

  Future<void> _saveCurrentFeed() async {
    final feed = _feed;
    final url = _loadedFeedUrl;
    if (feed == null || url == null) return;
    try {
      await context.read<ReadingController>().saveCustomFeed(
        title: feed.title,
        feedUrl: url,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('已保存为长期订阅源'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('保存订阅失败：$error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _editCustomFeed(ReadingCustomFeed? feed) async {
    final titleController = TextEditingController(text: feed?.title ?? '');
    final urlController = TextEditingController(text: feed?.feedUrl ?? '');
    var category = feed?.category ?? ArticleCategory.society;
    final saved = await showDialog<bool>(
      context: context,
      barrierColor: context.palette.dialogBarrier,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => Dialog(
          backgroundColor: context.palette.panel,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.dialog),
            side: BorderSide(color: context.palette.border),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      feed == null ? '添加自定义订阅' : '编辑订阅源',
                      style: AppTypography.sectionTitleFor(context.palette),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  TextField(
                    controller: titleController,
                    decoration: const InputDecoration(labelText: '显示名称'),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: urlController,
                    decoration: const InputDecoration(labelText: 'RSS / Atom 地址'),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButton<ArticleCategory>(
                    value: category,
                    isExpanded: true,
                    items: [
                      for (final item in ArticleCategory.values)
                        DropdownMenuItem(value: item, child: Text(item.label)),
                    ],
                    onChanged: (value) {
                      if (value != null) setDialogState(() => category = value);
                    },
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      AppButton(
                        label: '取消',
                        variant: AppButtonVariant.secondary,
                        onPressed: () => Navigator.of(dialogContext).pop(false),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      AppButton(
                        label: '保存',
                        variant: AppButtonVariant.primary,
                        onPressed: () => Navigator.of(dialogContext).pop(true),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final title = titleController.text;
    final url = urlController.text;
    titleController.dispose();
    urlController.dispose();
    if (saved != true || !mounted) return;
    try {
      await context.read<ReadingController>().saveCustomFeed(
        id: feed?.id,
        title: title,
        feedUrl: url,
        category: category,
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('保存订阅失败：$error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _deleteCustomFeed(ReadingCustomFeed feed) async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: '删除订阅源？',
      message: '「${feed.title}」将从长期订阅列表中移除，不影响已导入文章。',
      confirmLabel: '删除',
      cancelLabel: '取消',
      danger: true,
      icon: Icons.delete_outline,
    );
    if (confirmed == true && mounted) {
      await context.read<ReadingController>().deleteCustomFeed(feed.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ReadingController>();
    final source = controller.activeArticleSource;
    if (source != null) {
      return _buildSourceFeed(controller, source);
    }

    final feed = _feed;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 18, 28, 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '发现英文阅读材料',
                style: TextStyle(
                  fontSize: 24,
                  height: 1.3,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.8,
                  color: context.palette.ink,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '精选考研常见外刊与新闻源，点击来源读取最新文章；也可以粘贴 RSS / Atom 订阅地址，抓取正文后直接阅读。',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.7,
                  color: context.palette.inkSoft,
                ),
              ),
              const SizedBox(height: 20),
              AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                padding: const EdgeInsets.fromLTRB(12, 5, 6, 5),
                decoration: BoxDecoration(
                  color: context.palette.panel,
                  borderRadius: BorderRadius.circular(AppRadii.lg),
                  border: Border.all(
                    color: _feedFocused
                        ? context.palette.focusRing
                        : context.palette.border,
                    width: _feedFocused ? 2.0 : 1.0,
                  ),
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 4),
                    Icon(
                      Icons.rss_feed,
                      size: 16,
                      color: context.palette.muted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        key: const ValueKey('reading-feed-field'),
                        focusNode: _feedFocusNode,
                        controller: _feedController,
                        onChanged: (_) => setState(() {}),
                        onSubmitted: (_) => _loadFeed(),
                        style: TextStyle(
                          fontSize: 13.5,
                          color: context.palette.ink,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          hintText: '粘贴 RSS / Atom 订阅地址，例如 https://example.com/feed.xml',
                          hintStyle: TextStyle(
                            fontSize: 13,
                            color: context.palette.muted,
                          ),
                        ),
                      ),
                    ),
                    if (_feedController.text.trim().isNotEmpty)
                      AppIconButton(
                        tooltip: '清除',
                        onPressed: _reset,
                        icon: Icons.close,
                        size: AppControlSizes.iconButtonCompact,
                        iconSize: 15,
                        iconColor: context.palette.muted,
                      ),
                    const SizedBox(width: 4),
                    AppButton(
                      key: const ValueKey('reading-feed-submit'),
                      label: _loading ? '读取中…' : '读取订阅',
                      variant: AppButtonVariant.primary,
                      loading: _loading,
                      onPressed: _loading ? null : _loadFeed,
                    ),
                  ],
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: context.palette.dangerSoft,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: context.palette.dangerBorder),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline,
                        size: 16,
                        color: context.palette.danger,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          _error!,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: context.palette.danger,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),
              if (feed != null) ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: AppButton(
                    key: const ValueKey('reading-feed-back'),
                    label: '返回精选来源',
                    icon: Icons.arrow_back,
                    variant: AppButtonVariant.ghost,
                    size: AppButtonSize.compact,
                    onPressed: _reset,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 620),
                      child: Text(
                        feed.title,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: context.palette.ink,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${feed.items.length} 篇',
                          style: TextStyle(
                            fontSize: 12,
                            color: context.palette.muted,
                          ),
                        ),
                        const SizedBox(width: 10),
                        AppButton(
                          key: const ValueKey('reading-save-custom-feed'),
                          label: '保存订阅',
                          icon: Icons.bookmark_add_outlined,
                          size: AppButtonSize.compact,
                          onPressed: _saveCurrentFeed,
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                for (final item in feed.items)
                  _buildFeedArticleCard(controller, item),
              ] else
                _buildSourceBrowser(controller),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSourceBrowser(ReadingController controller) {
    final allSources = controller.visibleArticleSources;
    final sources = allSources
        .where((source) {
          return switch (_accessFilter) {
            _SourceAccessFilter.all => true,
            _SourceAccessFilter.free => !source.requiresSubscription,
            _SourceAccessFilter.subscription => source.requiresSubscription,
          };
        })
        .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              '精选外刊与新闻源',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: context.palette.ink,
              ),
            ),
            const Spacer(),
            Text(
              '${sources.length} 个来源',
              style: TextStyle(fontSize: 12, color: context.palette.muted),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final category in ArticleCategory.values)
              AppChoiceChip(
                key: ValueKey('reading-category-${category.name}'),
                label: category.label,
                selected: controller.articleCategory == category,
                onTap: () => controller.setArticleCategory(category),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final entry in const [
              (_SourceAccessFilter.all, '全部访问'),
              (_SourceAccessFilter.free, '免费公开源'),
              (_SourceAccessFilter.subscription, '部分需订阅'),
            ])
              AppChoiceChip(
                key: ValueKey('reading-access-${entry.$1.name}'),
                label: entry.$2,
                selected: _accessFilter == entry.$1,
                onTap: () => setState(() => _accessFilter = entry.$1),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (sources.isEmpty)
          const _DiscoverEmptyState()
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 720
                  ? 3
                  : (constraints.maxWidth >= 480 ? 2 : 1);
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  mainAxisExtent: columns == 1 ? 216 : 226,
                ),
                itemCount: sources.length,
                itemBuilder: (context, index) {
                  final source = sources[index];
                  return _ArticleSourceCard(
                    key: ValueKey('reading-source-${source.id}'),
                    source: source,
                    onTap: () => controller.openArticleSource(source),
                  );
                },
              );
            },
          ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '我的长期订阅',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: context.palette.ink,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${controller.customFeeds.length} 个',
                  style: TextStyle(fontSize: 12, color: context.palette.muted),
                ),
              ],
            ),
            AppButton(
              key: const ValueKey('reading-add-custom-feed'),
              label: '添加订阅',
              icon: Icons.add,
              variant: AppButtonVariant.ghost,
              size: AppButtonSize.compact,
              onPressed: () => _editCustomFeed(null),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (controller.customFeeds.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: context.palette.panelTint,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: context.palette.cardBorder),
            ),
            child: Text(
              '读取自定义 RSS 后可点「保存订阅」，或在这里手动添加。',
              style: TextStyle(fontSize: 12.5, color: context.palette.muted),
            ),
          )
        else
          for (final feed in controller.customFeeds)
            _CustomFeedCard(
              key: ValueKey('reading-custom-feed-${feed.id}'),
              feed: feed,
              onOpen: () => controller.openCustomFeed(feed),
              onRefresh: () =>
                  controller.openCustomFeed(feed, forceRefresh: true),
              onEdit: () => _editCustomFeed(feed),
              onDelete: () => _deleteCustomFeed(feed),
            ),
      ],
    );
  }

  Widget _buildFeedArticleCard(
    ReadingController controller,
    FetchedFeedItem item,
  ) {
    final status = controller.importStatusForUrl(item.link);
    return _FeedArticleCard(
      item: item,
      importing: _importingLink == item.link,
      existingArticle: status.article,
      historyRecord: status.history,
      onImport: () => _importItem(item),
      onReadLater: () => _importItem(item, openAfterImport: false),
      onOpenExisting: status.article == null
          ? null
          : () => controller.openArticle(status.article!.article.id),
    );
  }

  Widget _buildSourceFeed(ReadingController controller, ArticleSource source) {
    final feed = controller.activeArticleFeed;
    var activeImportedCount = 0;
    var historyImportedCount = 0;
    if (feed != null) {
      for (final item in feed.items) {
        final status = controller.importStatusForUrl(item.link);
        if (status.article != null) {
          activeImportedCount++;
        } else if (status.history != null) {
          historyImportedCount++;
        }
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 12, 28, 14),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: context.palette.panelTint,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: context.palette.cardBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    AppButton(
                      key: const ValueKey('reading-source-back'),
                      label: '返回发现',
                      icon: Icons.arrow_back,
                      variant: AppButtonVariant.ghost,
                      size: AppButtonSize.compact,
                      onPressed: controller.closeArticleSource,
                    ),
                    const Spacer(),
                    AppIconButton(
                      key: const ValueKey('reading-source-refresh'),
                      tooltip: '刷新最新文章',
                      size: AppControlSizes.iconButtonCompact,
                      iconSize: 17,
                      loading: controller.articleFeedLoading,
                      onPressed: controller.articleFeedLoading
                          ? null
                          : () => controller.openArticleSource(
                              source,
                              forceRefresh: true,
                            ),
                      icon: Icons.refresh,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    ArticleSourceBadge(
                      key: ValueKey('reading-source-detail-badge-${source.id}'),
                      source: source,
                      size: 48,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            source.displayTitle,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                              color: context.palette.ink,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            [
                              source.title,
                              source.readingTag,
                              if (feed != null) '已加载 ${feed.items.length} 篇',
                              if (activeImportedCount > 0)
                                '已导入 $activeImportedCount 篇',
                              if (activeImportedCount == 0 &&
                                  historyImportedCount > 0)
                                '曾导入 $historyImportedCount 篇',
                            ].join(' · '),
                            style: TextStyle(
                              fontSize: 12.5,
                              color: context.palette.muted,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  source.description,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.65,
                    color: context.palette.inkSoft,
                  ),
                ),
                if (source.accessNote.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    source.accessNote,
                    style: TextStyle(
                      fontSize: 12,
                      color: context.palette.muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (controller.articleFeedError != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 10),
            child: _SourceErrorBanner(message: controller.articleFeedError!),
          ),
        Expanded(
          child: controller.articleFeedLoading && feed == null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: context.palette.green,
                        ),
                      ),
                      SizedBox(height: 10),
                      Text(
                        '正在读取最新文章…',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: context.palette.muted,
                        ),
                      ),
                    ],
                  ),
                )
              : controller.articleFeedError != null && feed == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          controller.articleFeedError!,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: context.palette.danger,
                          ),
                        ),
                        const SizedBox(height: 12),
                        AppButton(
                          label: '重试',
                          icon: Icons.refresh,
                          size: AppButtonSize.compact,
                          onPressed: () => controller.openArticleSource(
                            source,
                            forceRefresh: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : feed == null || feed.items.isEmpty
              ? Center(
                  child: Text(
                    '该来源暂时没有可读取的文章',
                    style: TextStyle(fontSize: 12.5, color: context.palette.muted),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(28, 0, 28, 16),
                  itemCount: feed.items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final item = feed.items[index];
                    return _buildFeedArticleCard(controller, item);
                  },
                ),
        ),
      ],
    );
  }
}

class _ArticleSourceCard extends StatefulWidget {
  const _ArticleSourceCard({
    super.key,
    required this.source,
    required this.onTap,
  });

  final ArticleSource source;
  final VoidCallback onTap;

  @override
  State<_ArticleSourceCard> createState() => _ArticleSourceCardState();
}

class _ArticleSourceCardState extends State<_ArticleSourceCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final source = widget.source;
    return Material(
      color: context.palette.panel,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        hoverColor: context.palette.hover,
        onFocusChange: (focused) {
          if (_focused != focused) setState(() => _focused = focused);
        },
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _focused ? context.palette.focusRing : context.palette.cardBorder,
              width: _focused ? 2.0 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ArticleSourceBadge(
                    key: ValueKey('reading-source-badge-${source.id}'),
                    source: source,
                    size: 42,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          source.displayTitle,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: context.palette.ink,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          source.title,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.palette.muted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                source.readingTag,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: context.palette.greenDeep,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Text(
                  source.description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.45,
                    color: context.palette.inkSoft,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    source.accessNote.isEmpty
                        ? Icons.public
                        : Icons.lock_outline,
                    size: 13,
                    color: context.palette.muted,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      source.accessNote.isEmpty ? '公开文章' : '部分需订阅',
                      style: TextStyle(
                        fontSize: 12,
                        color: context.palette.muted,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    '读取文章',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: context.palette.greenDeep,
                    ),
                  ),
                  Icon(
                    Icons.chevron_right,
                    size: 15,
                    color: context.palette.greenDeep,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CustomFeedCard extends StatelessWidget {
  const _CustomFeedCard({
    super.key,
    required this.feed,
    required this.onOpen,
    required this.onRefresh,
    required this.onEdit,
    required this.onDelete,
  });

  final ReadingCustomFeed feed;
  final VoidCallback onOpen;
  final VoidCallback onRefresh;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: context.palette.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: context.palette.cardBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          dense: true,
          leading: ArticleSourceBadge(
            key: ValueKey('reading-custom-feed-badge-${feed.id}'),
            source: feed.toArticleSource(),
            size: 36,
          ),
          title: Text(
            feed.title,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: context.palette.ink,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            feed.feedUrl,
            style: TextStyle(fontSize: 12, color: context.palette.muted),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: onOpen,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIconButton(
                tooltip: '刷新',
                onPressed: onRefresh,
                icon: Icons.refresh,
                size: AppControlSizes.iconButtonCompact,
                iconSize: 16,
                iconColor: context.palette.muted,
              ),
              AppIconButton(
                tooltip: '编辑',
                onPressed: onEdit,
                icon: Icons.edit_outlined,
                size: AppControlSizes.iconButtonCompact,
                iconSize: 16,
                iconColor: context.palette.muted,
              ),
              AppIconButton(
                tooltip: '删除',
                onPressed: onDelete,
                icon: Icons.delete_outline,
                size: AppControlSizes.iconButtonCompact,
                iconSize: 16,
                danger: true,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SourceErrorBanner extends StatelessWidget {
  const _SourceErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: context.palette.dangerSoft,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: context.palette.dangerBorder),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, size: 16, color: context.palette.danger),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 12.5, color: context.palette.danger),
            ),
          ),
        ],
      ),
    );
  }
}

class _FeedArticleCard extends StatelessWidget {
  const _FeedArticleCard({
    required this.item,
    required this.importing,
    this.existingArticle,
    this.historyRecord,
    required this.onImport,
    this.onReadLater,
    this.onOpenExisting,
  });

  final FetchedFeedItem item;
  final bool importing;
  final ArticleListItem? existingArticle;
  final LocalSourceHistoryEntry? historyRecord;
  final VoidCallback onImport;
  final VoidCallback? onReadLater;
  final VoidCallback? onOpenExisting;

  @override
  Widget build(BuildContext context) {
    final imported = existingArticle != null;
    final previouslyImported = !imported && historyRecord != null;
    final statusDate = imported
        ? (historyRecord?.processedAt ?? existingArticle!.article.createdAt)
        : historyRecord?.processedAt;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.palette.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: imported ? context.palette.greenBorder : context.palette.border,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 2,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    height: 1.45,
                    color: context.palette.ink,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                if (item.summary.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    item.summary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.55,
                      color: context.palette.inkSoft,
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Text(
                  item.publishedAt.isEmpty
                      ? _host(item.link)
                      : '${_host(item.link)} · ${item.publishedAt}',
                  style: TextStyle(
                    fontSize: 12,
                    color: context.palette.muted,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (imported)
                AppButton(
                  label: '打开阅读',
                  icon: Icons.menu_book_outlined,
                  variant: AppButtonVariant.secondary,
                  size: AppButtonSize.compact,
                  backgroundColor: context.palette.greenSoft,
                  borderColor: context.palette.greenBorder,
                  foregroundColor: context.palette.greenDeep,
                  onPressed: onOpenExisting,
                )
              else
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onReadLater != null) ...[
                      AppButton(
                        key: ValueKey('reading-feed-later-${item.link.hashCode}'),
                        label: '稍后阅读',
                        icon: Icons.bookmark_add_outlined,
                        variant: AppButtonVariant.ghost,
                        size: AppButtonSize.compact,
                        onPressed: importing ? null : onReadLater,
                      ),
                      const SizedBox(width: 6),
                    ],
                    AppButton(
                      label: importing ? '导入中' : '导入阅读',
                      icon: Icons.download_outlined,
                      loading: importing,
                      variant: AppButtonVariant.secondary,
                      size: AppButtonSize.compact,
                      onPressed: importing ? null : onImport,
                    ),
                  ],
                ),
              if (imported) ...[
                const SizedBox(height: 6),
                SourceStatusCaption(
                  label: '已导入',
                  active: true,
                  date: statusDate,
                  tooltip: '已导入本地文章库，点击上方按钮可直接打开阅读',
                ),
              ] else if (previouslyImported) ...[
                const SizedBox(height: 6),
                SourceStatusCaption(
                  label: '曾导入',
                  active: false,
                  date: statusDate,
                  tooltip: '此前已导入过该文章（当前文章库中已移除），可再次导入',
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  String _host(String link) => Uri.tryParse(link)?.host ?? link;
}

class _DiscoverEmptyState extends StatelessWidget {
  const _DiscoverEmptyState();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 30, 24, 26),
      decoration: BoxDecoration(
        color: context.palette.panelTint,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.palette.cardBorder),
      ),
      child: Column(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: context.palette.panel,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: context.palette.cardBorder),
            ),
            child: Icon(
              Icons.rss_feed,
              size: 25,
              color: context.palette.greenDeep,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            '从一个订阅源开始',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: context.palette.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '支持标准 RSS 2.0 与 Atom。常用英语新闻、博客和学习网站都可以提供订阅地址。',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              height: 1.65,
              color: context.palette.inkSoft,
            ),
          ),
          const SizedBox(height: 18),
          const Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.center,
            children: [
              _FeatureChip(icon: Icons.public, label: '新闻网站'),
              _FeatureChip(icon: Icons.school_outlined, label: '学习博客'),
              _FeatureChip(icon: Icons.science_outlined, label: '科技媒体'),
            ],
          ),
        ],
      ),
    );
  }
}

class _FeatureChip extends StatelessWidget {
  const _FeatureChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: context.palette.panel,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: context.palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: context.palette.greenDeep),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(fontSize: 12, color: context.palette.inkSoft),
          ),
        ],
      ),
    );
  }
}
