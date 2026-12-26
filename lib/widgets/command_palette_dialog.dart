import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../practice/application/practice_controller.dart';
import '../reading/application/reading_controller.dart';
import '../state/app_state.dart';
import '../theme.dart';

/// 全局命令面板中的单条可跳转/可执行项。
class CommandPaletteItem {
  const CommandPaletteItem({
    required this.id,
    required this.group,
    required this.title,
    required this.icon,
    required this.onSelect,
    this.subtitle,
    this.shortcut,
    this.keywords = '',
  });

  final String id;
  final String group;
  final String title;
  final String? subtitle;
  final IconData icon;
  final String? shortcut;
  final String keywords;
  final FutureOr<void> Function() onSelect;

  bool matches(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return true;
    final haystack = '$group $title ${subtitle ?? ''} $keywords'.toLowerCase();
    for (final token in normalized.split(RegExp(r'\s+'))) {
      if (token.isNotEmpty && !haystack.contains(token)) {
        return false;
      }
    }
    return true;
  }
}

/// 打开 `Ctrl+K` 全局命令面板，支持跨模块检索页面、剧集、文章、生词和真题。
Future<void> showCommandPalette(BuildContext context) {
  final items = buildCommandPaletteItems(context);
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0x4D000000),
    builder: (_) => CommandPaletteDialog(items: items),
  );
}

List<CommandPaletteItem> buildCommandPaletteItems(BuildContext context) {
  final app = context.read<AppState>();
  ReadingController? reading;
  try {
    reading = context.read<ReadingController>();
  } on ProviderNotFoundException {
    reading = null;
  }
  PracticeController? practice;
  try {
    practice = context.read<PracticeController>();
  } on ProviderNotFoundException {
    practice = null;
  }

  final items = <CommandPaletteItem>[
    CommandPaletteItem(
      id: 'nav:overview',
      group: '导航',
      title: '总览',
      subtitle: '学习仪表盘与今日打卡',
      icon: Icons.dashboard_outlined,
      shortcut: 'Ctrl+1',
      keywords: 'overview home dashboard',
      onSelect: app.openOverview,
    ),
    CommandPaletteItem(
      id: 'nav:home',
      group: '导航',
      title: '听力工作台',
      subtitle: '导入视频、播客与精听资料',
      icon: Icons.headphones_outlined,
      shortcut: 'Ctrl+2',
      keywords: 'listening podcast bilibili audio video',
      onSelect: app.openHome,
    ),
    CommandPaletteItem(
      id: 'nav:reading',
      group: '导航',
      title: '深度阅读',
      subtitle: '文章库、长难句与生词积累',
      icon: Icons.menu_book_outlined,
      shortcut: 'Ctrl+3',
      keywords: 'reading article vocab epub pdf',
      onSelect: app.openReading,
    ),
    CommandPaletteItem(
      id: 'nav:practice',
      group: '导航',
      title: '考研真题',
      subtitle: '历年试卷与 AI 批改复盘',
      icon: Icons.quiz_outlined,
      shortcut: 'Ctrl+4',
      keywords: 'kaoyan exam practice paper',
      onSelect: app.openPractice,
    ),
    CommandPaletteItem(
      id: 'nav:profile',
      group: '导航',
      title: '个人中心与备份',
      subtitle: '学习统计、账号同步与全量备份',
      icon: Icons.person_outline,
      keywords: 'profile backup sync stats account',
      onSelect: app.openProfile,
    ),
    CommandPaletteItem(
      id: 'action:sidebar',
      group: '快捷操作',
      title: '折叠 / 展开侧栏',
      icon: Icons.view_sidebar_outlined,
      shortcut: 'Ctrl+B',
      keywords: 'sidebar collapse expand toggle',
      onSelect: app.toggleSidebarCollapsed,
    ),
    CommandPaletteItem(
      id: 'settings:general',
      group: '设置',
      title: '打开设置',
      subtitle: '外观主题、发音口音与常规选项',
      icon: Icons.settings_outlined,
      shortcut: 'Ctrl+,',
      keywords: 'settings theme preferences',
      onSelect: () => app.openSettings(SettingsSection.general),
    ),
    CommandPaletteItem(
      id: 'settings:models',
      group: '设置',
      title: 'AI 模型与密钥',
      subtitle: '配置翻译服务、API Key 与连接测试',
      icon: Icons.auto_awesome_outlined,
      keywords: 'ai model api key deepseek openai',
      onSelect: () => app.openSettings(SettingsSection.models),
    ),
  ];

  for (final episode in app.episodes.take(60)) {
    items.add(
      CommandPaletteItem(
        id: 'episode:${episode.dirPath}',
        group: '精听剧集',
        title: episode.title,
        subtitle: episode.series,
        icon: Icons.play_circle_outline,
        keywords: '${episode.series} ${episode.folder}',
        onSelect: () => app.openEpisode(episode),
      ),
    );
  }

  if (reading != null) {
    final readingController = reading;
    for (final item in readingController.articles.take(60)) {
      items.add(
        CommandPaletteItem(
          id: 'article:${item.article.id}',
          group: '阅读文章',
          title: item.article.title,
          subtitle: item.article.folder ?? item.article.siteName,
          icon: Icons.article_outlined,
          keywords: item.searchText,
          onSelect: () async {
            app.openReading();
            await readingController.openArticle(item.article.id);
          },
        ),
      );
    }
    for (final entry in readingController.savedWords.take(40)) {
      final word = entry.word;
      items.add(
        CommandPaletteItem(
          id: 'word:${word.id}',
          group: '生词本',
          title: word.lemma,
          subtitle: word.contextMeaning ?? word.definition,
          icon: Icons.bookmark_border,
          keywords: '${word.lemma} ${word.definition} ${entry.sourceTitle}',
          onSelect: () async {
            app.openReading();
            final articleId = entry.article?.article.id;
            if (articleId != null) {
              await readingController.openArticle(
                articleId,
                paragraphIndex: word.paragraphIndex,
              );
            }
          },
        ),
      );
    }
  }

  if (practice != null) {
    for (final paper in practice.papers.take(40)) {
      items.add(
        CommandPaletteItem(
          id: 'paper:${paper.paperId}',
          group: '考研真题',
          title: paper.title,
          subtitle: '${paper.year} · ${paper.examType}',
          icon: Icons.description_outlined,
          keywords: '${paper.year} ${paper.examType} ${paper.title}',
          onSelect: app.openPractice,
        ),
      );
    }
  }

  return items;
}

class CommandPaletteDialog extends StatefulWidget {
  const CommandPaletteDialog({super.key, required this.items});

  final List<CommandPaletteItem> items;

  @override
  State<CommandPaletteDialog> createState() => _CommandPaletteDialogState();
}

class _CommandPaletteDialogState extends State<CommandPaletteDialog> {
  final TextEditingController _queryController = TextEditingController();
  final FocusNode _inputFocus = FocusNode();
  final ScrollController _scrollController = ScrollController();
  int _selectedIndex = 0;

  List<CommandPaletteItem> get _filtered {
    final query = _queryController.text;
    final matches = [
      for (final item in widget.items)
        if (item.matches(query)) item,
    ];
    return matches.length > 50 ? matches.sublist(0, 50) : matches;
  }

  @override
  void initState() {
    super.initState();
    _queryController.addListener(_onQueryChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _inputFocus.requestFocus();
    });
  }

  void _onQueryChanged() {
    setState(() => _selectedIndex = 0);
  }

  void _moveSelection(int delta, int count) {
    if (count == 0) return;
    setState(() {
      _selectedIndex = (_selectedIndex + delta + count) % count;
    });
    if (_scrollController.hasClients) {
      const estimatedRowHeight = 52.0;
      final target = (_selectedIndex - 2) * estimatedRowHeight;
      final clamped = target
          .clamp(0.0, _scrollController.position.maxScrollExtent)
          .toDouble();
      _scrollController.animateTo(
        clamped,
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOut,
      );
    }
  }

  void _activate(CommandPaletteItem item) {
    Navigator.of(context).pop();
    unawaited(Future.sync(item.onSelect));
  }

  @override
  void dispose() {
    _queryController
      ..removeListener(_onQueryChanged)
      ..dispose();
    _inputFocus.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final results = _filtered;
    final safeIndex = results.isEmpty
        ? 0
        : _selectedIndex.clamp(0, results.length - 1);

    return Dialog(
      backgroundColor: AppColors.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppColors.borderStrong),
      ),
      alignment: const Alignment(0, -0.35),
      insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 480),
        child: Focus(
          onKeyEvent: (_, event) {
            if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
              return KeyEventResult.ignored;
            }
            if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
              _moveSelection(1, results.length);
              return KeyEventResult.handled;
            }
            if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
              _moveSelection(-1, results.length);
              return KeyEventResult.handled;
            }
            if (event.logicalKey == LogicalKeyboardKey.enter &&
                results.isNotEmpty) {
              _activate(results[safeIndex]);
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 10),
                child: Row(
                  children: [
                    Icon(Icons.search_rounded, size: 20, color: AppColors.muted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _queryController,
                        focusNode: _inputFocus,
                        style: TextStyle(fontSize: 14.5, color: AppColors.ink),
                        decoration: InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          hintText: '搜索页面、精听剧集、阅读文章、生词或真题…',
                          hintStyle: TextStyle(color: AppColors.muted),
                        ),
                      ),
                    ),
                    Text(
                      'Esc',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: AppColors.border),
              Flexible(
                child: results.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(28),
                        child: Text(
                          '没有找到匹配的结果',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: AppColors.muted,
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        itemCount: results.length,
                        itemBuilder: (context, index) {
                          final item = results[index];
                          final selected = index == safeIndex;
                          return InkWell(
                            onTap: () => _activate(item),
                            onHover: (hovering) {
                              if (hovering && _selectedIndex != index) {
                                setState(() => _selectedIndex = index);
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                              color: selected
                                  ? AppColors.hover
                                  : Colors.transparent,
                              child: Row(
                                children: [
                                  Icon(
                                    item.icon,
                                    size: 18,
                                    color: selected
                                        ? AppColors.accent
                                        : AppColors.muted,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          item.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: selected
                                                ? FontWeight.w600
                                                : FontWeight.w500,
                                            color: AppColors.ink,
                                          ),
                                        ),
                                        if (item.subtitle != null &&
                                            item.subtitle!.trim().isNotEmpty)
                                          Text(
                                            item.subtitle!,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              color: AppColors.muted,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.panelTint,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: AppColors.border,
                                      ),
                                    ),
                                    child: Text(
                                      item.shortcut ?? item.group,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AppColors.muted,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
