import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../practice/application/practice_controller.dart';
import '../reading/application/reading_controller.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'ui_primitives.dart';

/// 全局快速跳转弹窗（Ctrl+K）：支持搜索页面、精听材料、阅读文章与真题。
Future<void> showQuickJumpDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierColor: AppColors.dialogBarrier,
    builder: (_) => const _QuickJumpDialog(),
  );
}

class _QuickJumpItem {
  const _QuickJumpItem({
    required this.id,
    required this.group,
    required this.icon,
    required this.title,
    this.subtitle,
    this.shortcutKeys,
    required this.keywords,
    required this.onSelect,
  });

  final String id;
  final String group;
  final IconData icon;
  final String title;
  final String? subtitle;
  final List<String>? shortcutKeys;
  final String keywords;
  final VoidCallback onSelect;
}

class _QuickJumpDialog extends StatefulWidget {
  const _QuickJumpDialog();

  @override
  State<_QuickJumpDialog> createState() => _QuickJumpDialogState();
}

class _QuickJumpDialogState extends State<_QuickJumpDialog> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  int _selectedIndex = 0;

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  ReadingController? _maybeReading(BuildContext context) {
    try {
      return Provider.of<ReadingController>(context, listen: false);
    } catch (_) {
      return null;
    }
  }

  PracticeController? _maybePractice(BuildContext context) {
    try {
      return Provider.of<PracticeController>(context, listen: false);
    } catch (_) {
      return null;
    }
  }

  List<_QuickJumpItem> _buildItems(BuildContext context) {
    final app = context.read<AppState>();
    final reading = _maybeReading(context);
    final practice = _maybePractice(context);
    final query = _controller.text.trim().toLowerCase();

    final all = <_QuickJumpItem>[
      _QuickJumpItem(
        id: 'nav-overview',
        group: '页面与操作',
        icon: Icons.space_dashboard_outlined,
        title: '首页总览',
        subtitle: '查看今日金句、学习记录与继续学习入口',
        shortcutKeys: const ['Ctrl', '1'],
        keywords: '首页 总览 overview home dashboard 打卡 日历',
        onSelect: app.openOverview,
      ),
      _QuickJumpItem(
        id: 'nav-listening',
        group: '页面与操作',
        icon: Icons.headphones_outlined,
        title: '听力精听',
        subtitle: '导入音视频链接或发现播客并开始精听',
        shortcutKeys: const ['Ctrl', '2'],
        keywords: '听力 精听 listening podcast 播客 导入',
        onSelect: app.openHome,
      ),
      _QuickJumpItem(
        id: 'nav-reading',
        group: '页面与操作',
        icon: Icons.menu_book_outlined,
        title: '文本阅读',
        subtitle: '外刊文章库、网页导入与查词精读',
        shortcutKeys: const ['Ctrl', '3'],
        keywords: '阅读 文章 外刊 reading article',
        onSelect: app.openReading,
      ),
      if (reading != null)
        _QuickJumpItem(
          id: 'nav-notebook',
          group: '页面与操作',
          icon: Icons.bookmarks_outlined,
          title: '积累本',
          subtitle: '共 ${reading.savedWords.length} 个已收藏生词与笔记',
          keywords: '积累本 生词 单词 词汇 笔记 notebook words vocabulary',
          onSelect: () {
            reading.requestTab(3);
            app.openReading();
          },
        ),
      _QuickJumpItem(
        id: 'nav-practice',
        group: '页面与操作',
        icon: Icons.quiz_outlined,
        title: '题目练习',
        subtitle: '考研英语历年真题、专项与错题本',
        shortcutKeys: const ['Ctrl', '4'],
        keywords: '练习 真题 考研 错题 practice exam',
        onSelect: app.openPractice,
      ),
      _QuickJumpItem(
        id: 'nav-profile',
        group: '页面与操作',
        icon: Icons.person_outline,
        title: '个人账号与学习档案',
        subtitle: '账号资料、自动云同步、学习统计与全量备份',
        keywords: '个人账号 账号 学习档案 统计 备份 同步 profile account sync',
        onSelect: app.openProfile,
      ),
      _QuickJumpItem(
        id: 'action-settings',
        group: '页面与操作',
        icon: Icons.settings_outlined,
        title: '设置中心',
        subtitle: '外观主题、AI 模型、代理网络与学习偏好',
        shortcutKeys: const ['Ctrl', ','],
        keywords: '设置 主题 模型 代理 快捷键 settings preferences',
        onSelect: app.openSettings,
      ),
      _QuickJumpItem(
        id: 'action-toggle-sidebar',
        group: '页面与操作',
        icon: Icons.view_sidebar_outlined,
        title: app.preferences.sidebarCollapsed ? '展开侧栏' : '收起侧栏',
        subtitle: '切换左侧导航栏宽度',
        shortcutKeys: const ['Ctrl', 'B'],
        keywords: '侧栏 侧边栏 折叠 展开 sidebar collapse',
        onSelect: () => unawaited(app.toggleSidebarCollapsed()),
      ),
    ];

    for (final episode in app.episodes) {
      final progress = app.progressForEpisode(episode.dirPath);
      final progressText = progress != null && progress.hasStarted
          ? ' · ${progress.completed ? '已完成' : '已听 ${progress.progressPercent}%'}'
          : '';
      all.add(
        _QuickJumpItem(
          id: 'ep-${episode.dirPath}',
          group: '精听材料',
          icon: Icons.headphones_outlined,
          title: episode.title,
          subtitle: '${episode.series}$progressText',
          keywords:
              '${episode.title} ${episode.series} ${episode.folder} 精听 听力'
                  .toLowerCase(),
          onSelect: () => app.openEpisode(episode),
        ),
      );
    }

    if (reading != null) {
      for (final item in reading.articles) {
        final pct = item.progress != null && item.progress!.percent > 0
            ? ' · ${(item.progress!.percent * 100).round()}%'
            : '';
        final meta = item.article.siteName ?? item.article.sourceType.label;
        all.add(
          _QuickJumpItem(
            id: 'art-${item.article.id}',
            group: '阅读文章',
            icon: Icons.article_outlined,
            title: item.article.title,
            subtitle: '$meta$pct',
            keywords:
                '${item.article.title} $meta ${item.article.folder ?? ''} ${item.article.tags.join(' ')} 阅读'
                    .toLowerCase(),
            onSelect: () {
              app.openReading();
              unawaited(reading.openArticle(item.article.id));
            },
          ),
        );
      }
    }

    if (practice != null) {
      final draft = practice.latestDraft;
      if (draft != null) {
        final paper = practice.paperSummaryById(draft.paperId);
        all.add(
          _QuickJumpItem(
            id: 'practice-draft-${draft.id}',
            group: '题目练习',
            icon: Icons.play_circle_outline,
            title: '继续未完成练习：${paper?.title ?? draft.paperId}',
            subtitle: draft.unitId ?? '整卷练习',
            keywords:
                '继续 练习 草稿 ${paper?.title ?? ''} ${draft.paperId}'.toLowerCase(),
            onSelect: () {
              app.openPractice();
              unawaited(practice.resumeAttempt(draft.id));
            },
          ),
        );
      }
      for (final paper in practice.papers) {
        all.add(
          _QuickJumpItem(
            id: 'paper-${paper.paperId}',
            group: '考研真题',
            icon: Icons.description_outlined,
            title: paper.title,
            subtitle: '${paper.year} 年 · ${paper.units.length} 个单元',
            keywords: '${paper.title} ${paper.year} 考研 真题'.toLowerCase(),
            onSelect: () {
              app.openPractice();
              unawaited(practice.startFullPaper(paper.paperId));
            },
          ),
        );
      }
    }

    if (query.isEmpty) {
      // 无关键词时展示所有页面操作 + 最近 4 篇精听 + 最近 4 篇阅读，保持列表精炼。
      final compact = <_QuickJumpItem>[];
      var epCount = 0;
      var artCount = 0;
      var practiceCount = 0;
      for (final item in all) {
        if (item.group == '页面与操作') {
          compact.add(item);
        } else if (item.group == '精听材料' && epCount < 4) {
          compact.add(item);
          epCount++;
        } else if (item.group == '阅读文章' && artCount < 4) {
          compact.add(item);
          artCount++;
        } else if (item.group == '题目练习' && practiceCount < 2) {
          compact.add(item);
          practiceCount++;
        }
      }
      return compact;
    }

    final terms = query.split(RegExp(r'\s+')).where((t) => t.isNotEmpty);
    return all
        .where((item) {
          final haystack =
              '${item.title.toLowerCase()} ${(item.subtitle ?? '').toLowerCase()} ${item.keywords}';
          return terms.every(haystack.contains);
        })
        .take(24)
        .toList(growable: false);
  }

  void _activate(_QuickJumpItem item) {
    Navigator.of(context).pop();
    item.onSelect();
  }

  @override
  Widget build(BuildContext context) {
    final items = _buildItems(context);
    final selected = items.isEmpty
        ? -1
        : _selectedIndex.clamp(0, items.length - 1);

    return Dialog(
      key: const ValueKey('quick-jump-dialog'),
      backgroundColor: AppColors.panel,
      surfaceTintColor: Colors.transparent,
      elevation: 14,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.dialog),
        side: BorderSide(color: AppColors.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 520),
        child: Focus(
          onKeyEvent: (_, event) {
            if (event is! KeyDownEvent) return KeyEventResult.ignored;
            if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
              if (items.isNotEmpty) {
                setState(() => _selectedIndex = (selected + 1) % items.length);
              }
              return KeyEventResult.handled;
            }
            if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
              if (items.isNotEmpty) {
                setState(
                  () => _selectedIndex =
                      (selected - 1 + items.length) % items.length,
                );
              }
              return KeyEventResult.handled;
            }
            if (event.logicalKey == LogicalKeyboardKey.enter && selected >= 0) {
              _activate(items[selected]);
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
                child: Row(
                  children: [
                    Icon(Icons.search, size: 18, color: AppColors.muted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        key: const ValueKey('quick-jump-input'),
                        controller: _controller,
                        focusNode: _focusNode,
                        autofocus: true,
                        onChanged: (_) => setState(() => _selectedIndex = 0),
                        onSubmitted: (_) {
                          if (selected >= 0) _activate(items[selected]);
                        },
                        style: TextStyle(fontSize: 14, color: AppColors.ink),
                        decoration: InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          hintText: '搜索页面、精听材料、阅读文章或考研真题…',
                          hintStyle: TextStyle(
                            fontSize: 13.5,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                    ),
                    if (_controller.text.isNotEmpty)
                      AppIconButton(
                        icon: Icons.close,
                        size: 28,
                        iconSize: 15,
                        tooltip: '清空',
                        color: AppColors.muted,
                        onPressed: () {
                          _controller.clear();
                          setState(() => _selectedIndex = 0);
                        },
                      ),
                    const SizedBox(width: 6),
                    const AppKeyCap('Esc'),
                  ],
                ),
              ),
              Divider(height: 1, color: AppColors.cardBorder),
              Flexible(
                child: items.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 34,
                        ),
                        child: Text(
                          '没有找到匹配的页面或学习材料',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.muted,
                          ),
                        ),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final item = items[index];
                          final showGroupHeader =
                              index == 0 ||
                              items[index - 1].group != item.group;
                          final isSelected = index == selected;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (showGroupHeader)
                                Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    10,
                                    index == 0 ? 2 : 10,
                                    10,
                                    4,
                                  ),
                                  child: Text(
                                    item.group,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ),
                              Material(
                                color: isSelected
                                    ? AppColors.navActive
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(
                                  AppRadii.sm,
                                ),
                                child: InkWell(
                                  key: ValueKey('quick-jump-item-${item.id}'),
                                  borderRadius: BorderRadius.circular(
                                    AppRadii.sm,
                                  ),
                                  splashFactory: NoSplash.splashFactory,
                                  hoverColor: AppColors.hover,
                                  onHover: (hovered) {
                                    if (hovered && _selectedIndex != index) {
                                      setState(() => _selectedIndex = index);
                                    }
                                  },
                                  onTap: () => _activate(item),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 8,
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          item.icon,
                                          size: 16,
                                          color: isSelected
                                              ? AppColors.greenDeep
                                              : AppColors.inkSoft,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                item.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: isSelected
                                                      ? FontWeight.w600
                                                      : FontWeight.w500,
                                                  color: AppColors.ink,
                                                ),
                                              ),
                                              if (item.subtitle != null &&
                                                  item.subtitle!.isNotEmpty)
                                                Text(
                                                  item.subtitle!,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    color: AppColors.muted,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                        if (item.shortcutKeys != null) ...[
                                          const SizedBox(width: 8),
                                          for (
                                            var i = 0;
                                            i < item.shortcutKeys!.length;
                                            i++
                                          ) ...[
                                            if (i > 0) const SizedBox(width: 3),
                                            AppKeyCap(item.shortcutKeys![i]),
                                          ],
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
              ),
              Divider(height: 1, color: AppColors.cardBorder),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    const AppKeyCap('↑'),
                    const SizedBox(width: 3),
                    const AppKeyCap('↓'),
                    const SizedBox(width: 5),
                    Text(
                      '选择',
                      style: TextStyle(fontSize: 11.5, color: AppColors.muted),
                    ),
                    const SizedBox(width: 14),
                    const AppKeyCap('Enter'),
                    const SizedBox(width: 5),
                    Text(
                      '打开',
                      style: TextStyle(fontSize: 11.5, color: AppColors.muted),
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
