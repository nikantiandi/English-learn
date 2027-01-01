import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../practice/application/practice_controller.dart';
import '../practice/domain/models.dart';
import '../reading/application/reading_controller.dart';
import '../reading/domain/models.dart';
import '../services/app_backup_service.dart';
import '../services/app_logger.dart';
import '../services/update_controller.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'ui_primitives.dart';

/// 全局命令面板中的单条可跳转/可执行项。
class CommandPaletteItem {
  CommandPaletteItem({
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

  late final String searchText = '$group $title ${subtitle ?? ''} $keywords'
      .toLowerCase();

  bool matches(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return true;
    for (final token in normalized.split(RegExp(r'\s+'))) {
      if (token.isNotEmpty && !searchText.contains(token)) {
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
  final messenger = ScaffoldMessenger.maybeOf(context);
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
  UpdateController? updater;
  try {
    updater = context.read<UpdateController>();
  } on ProviderNotFoundException {
    updater = null;
  }

  void showHint(String message) {
    if (messenger == null || !messenger.mounted) return;
    messenger.showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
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
      id: 'action:import_media',
      group: '快捷操作',
      title: '导入本地音视频',
      subtitle: '前往听力工作台选择或拖入音视频文件',
      icon: Icons.video_file_outlined,
      keywords: 'import audio video mp3 mp4 media local',
      onSelect: app.openHome,
    ),
    CommandPaletteItem(
      id: 'action:import_article',
      group: '快捷操作',
      title: '导入阅读文章',
      subtitle: '直达深度阅读「链接 / 本地导入」页',
      icon: Icons.note_add_outlined,
      keywords: 'import article epub pdf md txt web',
      onSelect: () {
        reading?.closeArticle();
        reading?.requestTab(2);
        app.openReading();
      },
    ),
    CommandPaletteItem(
      id: 'action:open_vocab',
      group: '快捷操作',
      title: '打开生词本',
      subtitle: '直达统一积累本查看跨模块生词与例句',
      icon: Icons.bookmarks_outlined,
      keywords: 'vocab vocabulary notebook saved words',
      onSelect: () {
        reading?.closeArticle();
        reading?.requestTab(3);
        app.openReading();
      },
    ),
    CommandPaletteItem(
      id: 'action:start_flashcards',
      group: '快捷操作',
      title: '开始生词闪卡',
      subtitle: '直达积累本并开启生词间隔复习',
      icon: Icons.style_outlined,
      keywords: 'flashcard review srs vocab quiz',
      onSelect: () {
        reading?.closeArticle();
        reading?.requestFlashcardReview();
        app.openReading();
      },
    ),
    CommandPaletteItem(
      id: 'action:backup_now',
      group: '快捷操作',
      title: '立即全量备份',
      subtitle: '创建当前学习数据的本地 zip 快照',
      icon: Icons.backup_outlined,
      keywords: 'backup snapshot zip export save',
      onSelect: () async {
        final readingRef = reading;
        final practiceRef = practice;
        if (readingRef == null && practiceRef == null) {
          app.openProfile();
          return;
        }
        try {
          final file = await AppBackupService().runAutoBackupIfDue(
            interval: Duration.zero,
            exportReading: readingRef?.exportAllData,
            exportPractice: practiceRef?.exportAllData,
          );
          if (file != null) {
            showHint('已创建全量备份：${file.path}');
          }
        } catch (error) {
          showHint('创建备份失败：$error');
        }
      },
    ),
    CommandPaletteItem(
      id: 'action:export_diagnostics',
      group: '快捷操作',
      title: '导出诊断日志',
      subtitle: '打包脱敏后的运行与崩溃日志为 zip',
      icon: Icons.bug_report_outlined,
      keywords: 'diagnostics log crash export bundle',
      onSelect: () async {
        try {
          final dir = await AppLogger.instance.ensureLogDirectory();
          final stamp = DateTime.now().millisecondsSinceEpoch;
          final file = await AppLogger.instance.exportDiagnosticBundle(
            p.join(dir.path, 'diagnostics-$stamp.zip'),
          );
          showHint('已导出诊断日志：${file.path}');
        } catch (error) {
          showHint('导出诊断日志失败：$error');
        }
      },
    ),
    CommandPaletteItem(
      id: 'action:check_update',
      group: '快捷操作',
      title: '检查更新',
      subtitle: '查询是否存在可用的新版本安装包',
      icon: Icons.system_update_alt_outlined,
      keywords: 'update version upgrade release check',
      onSelect: () async {
        final updateController = updater;
        if (updateController == null) {
          app.openSettings(SettingsSection.general);
          return;
        }
        try {
          final info = await updateController.checkForUpdate();
          showHint(
            info == null
                ? '当前已是最新版本'
                : '发现新版本 ${info.version}，可在设置中下载更新',
          );
        } catch (error) {
          showHint('检查更新失败：$error');
        }
      },
    ),
    CommandPaletteItem(
      id: 'action:toggle_theme',
      group: '快捷操作',
      title: '切换主题',
      subtitle: '当前：${app.themeStyle.label}',
      icon: Icons.palette_outlined,
      keywords: 'theme dark light classic pine graphite charcoal',
      onSelect: () async {
        const styles = AppThemeStyle.values;
        final nextIndex = (styles.indexOf(app.themeStyle) + 1) % styles.length;
        final nextStyle = styles[nextIndex];
        await app.setThemeStyle(nextStyle);
        showHint('已切换主题：${nextStyle.label}');
      },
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

  Future<bool> confirmReplaceActivePractice(String targetTitle) async {
    final practiceController = practice;
    if (practiceController == null) return true;
    final active = practiceController.activeSession;
    if (active == null || active.isSubmitted) return true;
    if (!context.mounted) return false;
    final confirmed = await showAppConfirmDialog(
      context,
      title: '切换真题练习？',
      message:
          '当前正在进行一套未提交的真题练习，已作答内容会保留在草稿中。\n确定切换到「$targetTitle」吗？',
      confirmLabel: '切换练习',
      cancelLabel: '继续当前练习',
      icon: Icons.quiz_outlined,
    );
    return confirmed == true;
  }

  for (final episode in app.episodes) {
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
    for (final item in readingController.articles) {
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
    for (final entry in readingController.savedWords) {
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
            if (entry.sourceType == SavedWordSourceType.listening) {
              final targetPath = word.sourceId?.trim() ?? '';
              if (targetPath.isNotEmpty) {
                final match = app.episodes
                    .where((ep) => p.equals(ep.dirPath, targetPath))
                    .firstOrNull;
                if (match != null) {
                  app.openEpisode(match, sentenceIndex: word.paragraphIndex);
                  return;
                }
              }
              readingController.closeArticle();
              readingController.requestTab(3);
              app.openReading();
              showHint('未在精听库中找到对应素材，已打开积累本');
              return;
            }
            if (entry.sourceType == SavedWordSourceType.practice) {
              final sourceId = word.sourceId?.trim() ?? '';
              final practiceController = practice;
              if (practiceController != null && sourceId.isNotEmpty) {
                app.openPractice();
                final allowed = await confirmReplaceActivePractice(
                  entry.sourceTitle.isNotEmpty ? entry.sourceTitle : word.lemma,
                );
                if (!allowed) return;
                await practiceController.openPracticeUnitFromSourceId(sourceId);
                return;
              }
              readingController.closeArticle();
              readingController.requestTab(3);
              app.openReading();
              return;
            }
            app.openReading();
            final articleId = entry.article?.article.id;
            if (articleId != null) {
              await readingController.openArticle(
                articleId,
                paragraphIndex: word.paragraphIndex,
              );
            } else {
              readingController.closeArticle();
              readingController.requestTab(3);
            }
          },
        ),
      );
    }
  }

  if (practice != null) {
    final practiceController = practice;
    for (final paper in practiceController.papers) {
      items.add(
        CommandPaletteItem(
          id: 'paper:${paper.paperId}',
          group: '考研真题',
          title: paper.title,
          subtitle: '${paper.year} · ${paper.examType.displayName}',
          icon: Icons.description_outlined,
          keywords: '${paper.year} ${paper.examType.displayName} ${paper.title}',
          onSelect: () async {
            app.openPractice();
            final active = practiceController.activeSession;
            if (active != null &&
                !active.isSubmitted &&
                active.attempt.mode == AttemptMode.fullPaper &&
                active.attempt.paperId == paper.paperId) {
              return;
            }
            final allowed = await confirmReplaceActivePractice(paper.title);
            if (!allowed) return;
            await practiceController.startFullPaper(paper.paperId);
          },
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
  String? _cachedQuery;
  List<CommandPaletteItem> _cachedResults = const [];

  List<CommandPaletteItem> get _filtered {
    final query = _queryController.text;
    if (_cachedQuery == query) return _cachedResults;
    final matches = [
      for (final item in widget.items)
        if (item.matches(query)) item,
    ];
    _cachedQuery = query;
    _cachedResults = matches.length > 50 ? matches.sublist(0, 50) : matches;
    return _cachedResults;
  }

  @override
  void initState() {
    super.initState();
    _queryController.addListener(_onQueryChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _inputFocus.requestFocus();
    });
  }

  @override
  void didUpdateWidget(covariant CommandPaletteDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.items, widget.items)) {
      _cachedQuery = null;
    }
  }

  void _onQueryChanged() {
    if (_cachedQuery == _queryController.text) return;
    setState(() {
      _selectedIndex = 0;
      _cachedQuery = null;
    });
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
      backgroundColor: context.palette.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: context.palette.borderStrong),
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
            final composing = _queryController.value.composing;
            if (composing.isValid && !composing.isCollapsed) {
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
                    Icon(Icons.search_rounded, size: 20, color: context.palette.muted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _queryController,
                        focusNode: _inputFocus,
                        style: TextStyle(fontSize: 14.5, color: context.palette.ink),
                        decoration: InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          hintText: '搜索页面、精听剧集、阅读文章、生词或真题…',
                          hintStyle: TextStyle(color: context.palette.muted),
                        ),
                      ),
                    ),
                    Text(
                      'Esc',
                      style: TextStyle(
                        fontSize: 11,
                        color: context.palette.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: context.palette.border),
              Flexible(
                child: results.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(28),
                        child: Text(
                          '没有找到匹配的结果',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: context.palette.muted,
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
                                  ? context.palette.hover
                                  : Colors.transparent,
                              child: Row(
                                children: [
                                  Icon(
                                    item.icon,
                                    size: 18,
                                    color: selected
                                        ? context.palette.accent
                                        : context.palette.muted,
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
                                            color: context.palette.ink,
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
                                              color: context.palette.muted,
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
                                      color: context.palette.panelTint,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: context.palette.border,
                                      ),
                                    ),
                                    child: Text(
                                      item.shortcut ?? item.group,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: context.palette.muted,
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
