import 'dart:io';
import 'dart:math' as math;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../practice/application/practice_controller.dart';
import '../practice/domain/models.dart'
    show ExamType, PracticeSettings, TimerMode;
import '../services/ai_usage_store.dart';
import '../services/preferences_service.dart' show StudyPreferences;
import '../services/pronunciation_service.dart'
    show
        CachedHumanPronunciationService,
        PronunciationAccent,
        PronunciationService;
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import '../widgets/ai_provider_key_panel.dart';
import '../widgets/backend_diagnostics_controls.dart';
import '../widgets/brand_mark.dart';
import '../widgets/dialogs.dart';
import '../widgets/model_manager.dart';
import '../widgets/settings/network_download_controls.dart';
import '../widgets/settings/settings_common.dart';
import '../widgets/settings_card.dart';
import '../widgets/ui_primitives.dart';
import '../widgets/update_controls.dart';

part 'settings_view_widgets.dart';

const String settingsDialogRouteName = '/settings-modal';

extension _SettingsSectionMeta on SettingsSection {
  IconData get icon => switch (this) {
    SettingsSection.general => Icons.tune,
    SettingsSection.appearance => Icons.palette_outlined,
    SettingsSection.models => Icons.memory,
    SettingsSection.network => Icons.public,
    SettingsSection.environment => Icons.graphic_eq,
    SettingsSection.shortcuts => Icons.keyboard_outlined,
    SettingsSection.listening => Icons.headphones_outlined,
    SettingsSection.practice => Icons.quiz_outlined,
  };

  String get label => switch (this) {
    SettingsSection.general => '常规',
    SettingsSection.appearance => '界面风格',
    SettingsSection.models => 'AI 模型',
    SettingsSection.network => '下载与网络',
    SettingsSection.environment => '生成环境',
    SettingsSection.shortcuts => '快捷键',
    SettingsSection.listening => '听力精听',
    SettingsSection.practice => '题目练习',
  };

  String get description => switch (this) {
    SettingsSection.general => '应用版本更新、当前外观预览与本地数据说明。',
    SettingsSection.appearance => '在保留原色的基础上，一键切换亮色与暗色工作台，选择后立即生效并自动保存。',
    SettingsSection.models =>
      '选择本机转写模型，直接粘贴 API Key 接入翻译服务；密钥保存在 Windows 安全存储，不写入 config.json。',
    SettingsSection.network =>
      '配置代理与浏览器 Cookie，用于 YouTube、抖音及海外新闻站点下载；代理凭据保存在 Windows 安全存储。',
    SettingsSection.environment => '检查 BiliSub 后端、Python 环境与输出目录；更换路径后重启应用生效。',
    SettingsSection.shortcuts => '查看全局及精听页内生效的键盘操作。',
    SettingsSection.listening => '调整打开一集精听时的初始状态与播放行为。',
    SettingsSection.practice => '考研真题原件目录、默认科目、计时方式与 AI 缓存管理。',
  };
}

const List<SettingsSection> _appSections = <SettingsSection>[
  SettingsSection.general,
  SettingsSection.appearance,
  SettingsSection.shortcuts,
];

const List<SettingsSection> _serviceSections = <SettingsSection>[
  SettingsSection.models,
  SettingsSection.network,
  SettingsSection.environment,
];

const List<SettingsSection> _moduleSections = <SettingsSection>[
  SettingsSection.listening,
  SettingsSection.practice,
];

/// 创建居中独立设置弹窗路由（供 [showSettingsDialog] 与 [ShellScreen] 精确控制关闭）。
Route<void> createSettingsDialogRoute({
  Future<XFile?> Function()? onPickCookieFile,
  Future<List<XFile>> Function()? onPickCookieFiles,
}) {
  return RawDialogRoute<void>(
    barrierDismissible: true,
    barrierLabel: '关闭设置',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 180),
    settings: const RouteSettings(name: settingsDialogRouteName),
    pageBuilder: (dialogContext, _, _) {
      return _SettingsModalDialog(
        onPickCookieFile: onPickCookieFile,
        onPickCookieFiles: onPickCookieFiles,
      );
    },
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.97, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// 以居中独立窗口形式打开设置。
Future<void> showSettingsDialog(
  BuildContext context, {
  Future<XFile?> Function()? onPickCookieFile,
  Future<List<XFile>> Function()? onPickCookieFiles,
}) {
  return Navigator.of(context, rootNavigator: true).push<void>(
    createSettingsDialogRoute(
      onPickCookieFile: onPickCookieFile,
      onPickCookieFiles: onPickCookieFiles,
    ),
  );
}

class _SettingsModalDialog extends StatefulWidget {
  const _SettingsModalDialog({
    this.onPickCookieFile,
    this.onPickCookieFiles,
  });

  final Future<XFile?> Function()? onPickCookieFile;
  final Future<List<XFile>> Function()? onPickCookieFiles;

  @override
  State<_SettingsModalDialog> createState() => _SettingsModalDialogState();
}

class _SettingsModalDialogState extends State<_SettingsModalDialog> {
  final GlobalKey<_SettingsViewState> _settingsKey =
      GlobalKey<_SettingsViewState>();

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    if (!mounted || event is! KeyDownEvent) return false;
    if (ModalRoute.of(context)?.isCurrent != true) return false;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      if (_settingsKey.currentState?.handleEscape() == true) {
        return true;
      }
      Navigator.of(context).maybePop();
      return true;
    }
    final keyboard = HardwareKeyboard.instance;
    final primaryModifier = keyboard.isControlPressed || keyboard.isMetaPressed;
    if (primaryModifier &&
        !keyboard.isAltPressed &&
        !keyboard.isShiftPressed &&
        event.logicalKey == LogicalKeyboardKey.comma) {
      Navigator.of(context).maybePop();
      return true;
    }
    if (primaryModifier &&
        !keyboard.isAltPressed &&
        !keyboard.isShiftPressed &&
        event.logicalKey == LogicalKeyboardKey.keyF) {
      _settingsKey.currentState?.focusSearch();
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    // 订阅 Theme 变化，确保在设置窗口内切换亮/暗色主题时，外框、阴影与遮罩立即同步更新。
    final palette = context.palette;
    final screen = MediaQuery.sizeOf(context);
    final maxWidth = math.max(0.0, screen.width - 48.0);
    final maxHeight = math.max(0.0, screen.height - 48.0);
    final width = (screen.width - 64.0)
        .clamp(math.min(640.0, maxWidth), math.min(980.0, maxWidth))
        .toDouble();
    final height = (screen.height - 64.0)
        .clamp(math.min(480.0, maxHeight), math.min(760.0, maxHeight))
        .toDouble();

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: GestureDetector(
            key: const ValueKey('settings-modal-barrier'),
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.of(context).maybePop(),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              color: palette.isDark
                  ? const Color(0x8F000000)
                  : const Color(0x42000000),
            ),
          ),
        ),
        SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: SizedBox(
                width: width,
                height: height,
                child: DecoratedBox(
                  key: const ValueKey('settings-modal-window'),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: palette.isDark
                            ? const Color(0x99000000)
                            : const Color(0x28000000),
                        blurRadius: 36,
                        offset: const Offset(0, 14),
                      ),
                      BoxShadow(
                        color: palette.isDark
                            ? const Color(0x52000000)
                            : const Color(0x14000000),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Material(
                    color: palette.panel,
                    surfaceTintColor: Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: palette.border),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ScaffoldMessenger(
                      key: const ValueKey('settings-modal-messenger'),
                      child: Scaffold(
                        backgroundColor: Colors.transparent,
                        body: SettingsView(
                          key: _settingsKey,
                          onClose: () => Navigator.of(context).maybePop(),
                          onPickCookieFile: widget.onPickCookieFile,
                          onPickCookieFiles: widget.onPickCookieFiles,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class SettingsView extends StatefulWidget {
  const SettingsView({
    super.key,
    this.initialSection,
    this.onClose,
    this.onPickCookieFile,
    this.onPickCookieFiles,
  });

  final SettingsSection? initialSection;
  final VoidCallback? onClose;
  final Future<XFile?> Function()? onPickCookieFile;
  final Future<List<XFile>> Function()? onPickCookieFiles;

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final ScrollController _contentScrollController = ScrollController();
  AppState? _app;
  late SettingsSection _section;
  SettingsSection? _lastSyncedAppSection;
  bool _pendingEditorScheduled = false;
  bool _contentScrolled = false;
  String? _checkedPdfDir;
  bool _checkedPdfDirExists = false;
  bool _pickingPdfDir = false;
  bool _clearingAiCache = false;

  bool _pdfDirExists(String path) {
    final trimmed = path.trim();
    if (trimmed.isEmpty) {
      _checkedPdfDir = '';
      _checkedPdfDirExists = false;
      return false;
    }
    if (_checkedPdfDir == trimmed) return _checkedPdfDirExists;
    _checkedPdfDir = trimmed;
    _checkedPdfDirExists = Directory(trimmed).existsSync();
    return _checkedPdfDirExists;
  }

  /// 快捷键 Ctrl+F 聚焦左侧搜索框并选中已有关键词。
  void focusSearch() {
    _searchFocusNode.requestFocus();
    if (_searchController.text.isNotEmpty) {
      _searchController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _searchController.text.length,
      );
    }
  }

  /// 搜索框有内容或处于聚焦状态时，先清空/失焦，避免首次按 Esc 直接关闭整个设置窗口。
  bool handleEscape() {
    if (_searchController.text.isNotEmpty) {
      _searchController.clear();
      _searchFocusNode.unfocus();
      setState(() => _contentScrolled = false);
      if (_contentScrollController.hasClients) {
        _contentScrollController.jumpTo(0);
      }
      return true;
    }
    if (_searchFocusNode.hasFocus) {
      _searchFocusNode.unfocus();
      return true;
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    final app = context.read<AppState>();
    _lastSyncedAppSection = app.settingsSection;
    _section = widget.initialSection ?? app.settingsSection;
    _contentScrollController.addListener(_onContentScroll);
    _schedulePendingEditorIfNeeded(app);
  }

  void _onContentScroll() {
    if (!_contentScrollController.hasClients) return;
    final next = _contentScrollController.offset > 4;
    if (next != _contentScrolled) {
      setState(() => _contentScrolled = next);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = Provider.of<AppState>(context, listen: false);
    if (!identical(_app, app)) {
      _app?.removeListener(_handleAppStateChanged);
      _app = app;
      app.addListener(_handleAppStateChanged);
    }
  }

  void _handleAppStateChanged() {
    final app = _app;
    if (!mounted || app == null) return;
    if (app.settingsSection != _lastSyncedAppSection) {
      _lastSyncedAppSection = app.settingsSection;
      if (_searchController.text.isNotEmpty) {
        _searchController.clear();
      }
      if (_searchFocusNode.hasFocus) {
        _searchFocusNode.unfocus();
      }
      setState(() {
        _section = app.settingsSection;
        _contentScrolled = false;
      });
      if (_contentScrollController.hasClients) {
        _contentScrollController.jumpTo(0);
      }
    }
    _schedulePendingEditorIfNeeded(app);
  }

  @override
  void dispose() {
    _app?.removeListener(_handleAppStateChanged);
    _contentScrollController.removeListener(_onContentScroll);
    _searchController.dispose();
    _searchFocusNode.dispose();
    _contentScrollController.dispose();
    super.dispose();
  }

  void _schedulePendingEditorIfNeeded(AppState app) {
    if (_pendingEditorScheduled || !app.hasPendingAiProviderEditor) return;
    _pendingEditorScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pendingEditorScheduled = false;
      if (!mounted) return;
      final currentApp = context.read<AppState>();
      if (!currentApp.consumePendingAiProviderEditor()) return;
      showAiProviderEditor(context);
    });
  }

  void _selectSection(SettingsSection section) {
    final app = context.read<AppState>();
    final hadSearch = _searchController.text.isNotEmpty;
    if (hadSearch) {
      _searchController.clear();
    }
    _lastSyncedAppSection = section;
    app.selectSettingsSection(section);
    setState(() {
      _section = section;
      _contentScrolled = false;
    });
    if (_contentScrollController.hasClients) {
      _contentScrollController.jumpTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    context.select<
      AppState,
      ({
        SettingsSection section,
        AppThemeStyle themeStyle,
        StudyPreferences preferences,
        AiModelSettings? aiModels,
        bool aiModelsLoading,
        String? aiModelsError,
        DownloadSettings downloadSettings,
        bool downloadSettingsLoading,
        String? downloadSettingsError,
        bool hasPendingEditor,
      })
    >(
      (state) => (
        section: state.settingsSection,
        themeStyle: state.themeStyle,
        preferences: state.preferences,
        aiModels: state.aiModels,
        aiModelsLoading: state.aiModelsLoading,
        aiModelsError: state.aiModelsError,
        downloadSettings: state.downloadSettings,
        downloadSettingsLoading: state.downloadSettingsLoading,
        downloadSettingsError: state.downloadSettingsError,
        hasPendingEditor: state.hasPendingAiProviderEditor,
      ),
    );
    final app = context.read<AppState>();
    final hasPractice = _hasPracticeController(context);
    final activeSection =
        (!hasPractice && _section == SettingsSection.practice)
        ? SettingsSection.general
        : _section;

    final query = _searchController.text.trim();
    final searching = query.isNotEmpty;
    final searchMatches = searching
        ? _matchSearchableSettings(app, query, hasPractice: hasPractice)
        : const <_SearchableSetting>[];

    final sidebarBg = context.palette.isDark ? context.palette.panel : context.palette.panelTint;
    final canvasBg = context.palette.isDark ? context.palette.bg : context.palette.logBg;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 760;
        final sidebarWidth = compact ? 198.0 : 232.0;
        final horizontal = compact ? 18.0 : 26.0;

        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FocusTraversalGroup(
              child: Container(
                width: sidebarWidth,
                color: sidebarBg,
                child: _SettingsNav(
                  section: activeSection,
                  searching: searching,
                  hasPractice: hasPractice,
                  searchController: _searchController,
                  searchFocusNode: _searchFocusNode,
                  onSearchChanged: (_) {
                    setState(() => _contentScrolled = false);
                    if (_contentScrollController.hasClients) {
                      _contentScrollController.jumpTo(0);
                    }
                  },
                  onSearchClear: () {
                    _searchController.clear();
                    setState(() => _contentScrolled = false);
                    if (_contentScrollController.hasClients) {
                      _contentScrollController.jumpTo(0);
                    }
                  },
                  onSelect: _selectSection,
                ),
              ),
            ),
            Container(width: 1, color: context.palette.cardBorder),
            Expanded(
              child: FocusTraversalGroup(
                child: ColoredBox(
                  color: canvasBg,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ContentHeader(
                        title: searching ? '搜索结果' : activeSection.label,
                        subtitle: searching
                            ? (searchMatches.isEmpty
                                  ? '未找到与「$query」相关的设置项'
                                  : '找到 ${searchMatches.length} 个相关分类 · 关键词「$query」')
                            : activeSection.description,
                        horizontalPadding: horizontal,
                        showDivider: _contentScrolled,
                        onClose: widget.onClose,
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          controller: _contentScrollController,
                          padding: EdgeInsets.fromLTRB(
                            horizontal,
                            14,
                            horizontal,
                            28,
                          ),
                          child: Align(
                            alignment: Alignment.topLeft,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 680),
                              child: searching
                                  ? _searchResultsBody(searchMatches, query)
                                  : _sectionContent(app, activeSection),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _sectionContent(AppState app, SettingsSection section) {
    return switch (section) {
      SettingsSection.general => _generalBody(app),
      SettingsSection.appearance => _appearanceBody(app),
      SettingsSection.models => _modelsBody(app),
      SettingsSection.network => _networkBody(app),
      SettingsSection.environment => _environmentBody(app),
      SettingsSection.shortcuts => _shortcutsBody(),
      SettingsSection.listening => _listeningBody(app),
      SettingsSection.practice => _practiceBody(),
    };
  }

  List<_SearchableSetting> _matchSearchableSettings(
    AppState app,
    String rawQuery, {
    required bool hasPractice,
  }) {
    final q = rawQuery.toLowerCase();
    final entries = <_SearchableSetting>[
      _SearchableSetting(
        section: SettingsSection.general,
        title: '版本与关于',
        keywords: const [
          '常规',
          '版本',
          '更新',
          '检查更新',
          'update',
          '关于',
          'english-learn',
          '同步',
          '工作台',
          '隐私',
          '托盘',
          '最小化',
          '后台',
          '通知',
          'tray',
        ],
        builder: () => _generalBody(app),
      ),
      _SearchableSetting(
        section: SettingsSection.appearance,
        title: '界面风格',
        keywords: const [
          '界面',
          '风格',
          '主题',
          '外观',
          'theme',
          '亮色',
          '暗色',
          '深色',
          '护眼',
          '经典原色',
          '松纸亮色',
          '石墨暗色',
          '暖碳羊皮',
          '配色',
        ],
        builder: () => _appearanceBody(app),
      ),
      _SearchableSetting(
        section: SettingsSection.models,
        title: 'AI 模型',
        keywords: const [
          'ai',
          '模型',
          '转写',
          'whisper',
          '翻译',
          '服务',
          'openai',
          'deepseek',
          'kimi',
          'glm',
          'ollama',
          'api',
          'key',
          '密钥',
          '安全',
          'provider',
        ],
        builder: () => _modelsBody(app),
      ),
      _SearchableSetting(
        section: SettingsSection.network,
        title: '下载与网络',
        keywords: const [
          '下载',
          '网络',
          '代理',
          'proxy',
          'socks',
          'http',
          'cookie',
          'cookies',
          'youtube',
          '抖音',
          'b站',
          '浏览器',
          '直连',
          '国内',
          'edge',
          'chrome',
          'firefox',
        ],
        builder: () => _networkBody(app),
      ),
      _SearchableSetting(
        section: SettingsSection.environment,
        title: '生成环境',
        keywords: const [
          '生成',
          '环境',
          'bilisub',
          '后端',
          'python',
          '目录',
          '路径',
          '输出',
          '诊断',
          'config',
          '常驻',
          '内存',
          '显存',
          '释放',
          'worker',
        ],
        builder: () => _environmentBody(app),
      ),
      _SearchableSetting(
        section: SettingsSection.shortcuts,
        title: '快捷键',
        keywords: const [
          '快捷键',
          '键盘',
          '热键',
          'shortcut',
          '空格',
          'esc',
          'ctrl',
          '使用说明',
          '帮助',
        ],
        builder: _shortcutsBody,
      ),
      _SearchableSetting(
        section: SettingsSection.listening,
        title: '听力精听',
        keywords: const [
          '听力',
          '精听',
          '学习偏好',
          '默认',
          '重置',
          '恢复',
          '模式',
          '字幕',
          '英文',
          '中英',
          '盲听',
          '速度',
          '倍速',
          '逐句停顿',
          '自动跟随',
          '播放',
          '循环',
          '发音',
          '口音',
          '美音',
          '英音',
          '真人',
          '朗读',
          'tts',
          '缓存',
        ],
        builder: () => _listeningBody(app),
      ),
      if (hasPractice)
        _SearchableSetting(
          section: SettingsSection.practice,
          title: '题目练习',
          keywords: const [
            '题目',
            '练习',
            '考研',
            '真题',
            'pdf',
            '目录',
            '路径',
            '科目',
            '英语一',
            '英语二',
            '计时',
            '倒计时',
            '正计时',
            '字号',
            '字体',
            '查词',
            '错题',
            '缓存',
            '清空',
          ],
          builder: _practiceBody,
        ),
    ];

    return entries.where((entry) => entry.matches(q)).toList(growable: false);
  }

  Widget _searchResultsBody(
    List<_SearchableSetting> matches,
    String rawQuery,
  ) {
    if (matches.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 48),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.search_off_rounded, size: 34, color: context.palette.muted),
              const SizedBox(height: 10),
              Text(
                '未找到与「$rawQuery」相关的设置',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: context.palette.inkSoft,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '试试搜索「主题」「模型」「代理」「Cookie」「倍速」或「真题」。',
                style: settingsCaptionStyleOf(context),
              ),
              const SizedBox(height: 14),
              SoftActionButton(
                icon: Icons.clear,
                label: '清除搜索',
                onTap: () {
                  _searchController.clear();
                  setState(() => _contentScrolled = false);
                },
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < matches.length; i++) ...[
          if (i > 0) const SizedBox(height: 20),
          Row(
            children: [
              Icon(
                matches[i].section.icon,
                size: 14,
                color: context.palette.greenDeep,
              ),
              const SizedBox(width: 6),
              Text(
                matches[i].section.label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: context.palette.inkSoft,
                ),
              ),
              const Spacer(),
              AppButton(
                label: '前往该分类',
                variant: AppButtonVariant.ghost,
                size: AppButtonSize.compact,
                foregroundColor: context.palette.greenDeep,
                onPressed: () => _selectSection(matches[i].section),
              ),
            ],
          ),
          const SizedBox(height: 8),
          matches[i].builder(),
        ],
      ],
    );
  }

  bool _hasPracticeController(BuildContext context) {
    try {
      context.read<PracticeController>();
      return true;
    } catch (_) {
      return false;
    }
  }

  Widget _generalBody(AppState app) {
    final palette = app.themeStyle.palette;
    final whisper = app.aiModels?.whisperModel ?? app.config.whisperModel;
    final activeProvider = app.aiModels?.activeProvider;
    final aiReady =
        activeProvider != null &&
        (activeProvider.hasKey || activeProvider.isLocal);
    final pipelineSummary = activeProvider == null
        ? 'Whisper $whisper · 尚未配置翻译服务'
        : 'Whisper $whisper · ${activeProvider.name} (${activeProvider.model})';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const UpdateControls(),
        const SizedBox(height: 14),
        SettingsGroupCard(
          icon: Icons.dashboard_customize_outlined,
          title: '关于本机工作台',
          subtitle: '本地优先，密钥保存在本机安全存储，学习记录支持可选云同步',
          children: [
            _CurrentThemeSummaryRow(
              style: app.themeStyle,
              palette: palette,
              onChangeTheme: () => _selectSection(SettingsSection.appearance),
            ),
            SettingsItemRow(
              title: '精听与转写管线',
              subtitle: pipelineSummary,
              titleTrailing: StatusPill(
                activeProvider == null
                    ? '待配置'
                    : (aiReady ? '已就绪' : '待填密钥'),
                active: aiReady,
                danger: activeProvider != null && !aiReady,
              ),
              trailing: SoftActionButton(
                icon: Icons.memory,
                label: '管理 AI 模型',
                compact: true,
                onTap: () => _selectSection(SettingsSection.models),
              ),
            ),
            SettingsItemRow(
              title: '运行后台任务时关闭窗口最小化到托盘',
              subtitle: '启用后，下载、转写或翻译进行中点击关闭将隐藏到系统托盘，并在任务完成或失败时发送通知',
              trailing: Switch(
                key: const ValueKey('setting-minimize-to-tray-switch'),
                value: app.preferences.minimizeToTrayWhenRunning,
                onChanged: app.setMinimizeToTrayWhenRunning,
              ),
            ),
            SettingsItemRow(
              title: '启动时自动静默检查更新',
              subtitle: '每 24 小时在后台低频检查一次新版本，仅在侧栏设置图标处显示温和提示，不弹窗打断学习',
              trailing: Switch(
                key: const ValueKey('setting-auto-check-updates-switch'),
                value: app.preferences.autoCheckUpdates,
                onChanged: app.setAutoCheckUpdates,
              ),
            ),
            SettingsItemRow(
              title: '快捷开关设置',
              subtitle: '在任意页面随时呼出或关闭本设置窗口；窗口内按 Ctrl+F 聚焦搜索',
              trailing: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [AppKeyCap('Ctrl'), SizedBox(width: 4), AppKeyCap(',')],
              ),
            ),
            SettingsItemRow(
              title: '使用说明与帮助',
              subtitle: '音频下载与转写在本机完成；字幕翻译与 AI 讲解按所选服务执行',
              stacked: true,
              trailing: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SoftActionButton(
                    icon: Icons.menu_book_outlined,
                    label: '打开使用说明',
                    compact: true,
                    onTap: () => showHelpDialog(context),
                  ),
                  SoftActionButton(
                    icon: Icons.keyboard_outlined,
                    label: '查看快捷键',
                    compact: true,
                    onTap: () => _selectSection(SettingsSection.shortcuts),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _appearanceBody(AppState app) {
    return SettingsGroupCard(
      icon: Icons.palette_outlined,
      title: '工作台主题配色',
      subtitle: '共提供 4 套亮色与暗色工作台方案，点击卡片立即作用于全部页面并自动保存',
      trailing: StatusPill(
        app.themeStyle.isDark ? '暗色模式' : '亮色模式',
        active: true,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: _ThemeStyleSelector(
            selected: app.themeStyle,
            onSelected: app.setThemeStyle,
          ),
        ),
      ],
    );
  }

  Widget _modelsBody(AppState app) {
    return _AiModelControls(app: app);
  }

  Widget _networkBody(AppState app) {
    return NetworkDownloadControls(
      app: app,
      onPickCookieFile: widget.onPickCookieFile,
      onPickCookieFiles: widget.onPickCookieFiles,
    );
  }

  Widget _environmentBody(AppState app) {
    return BackendDiagnosticsControls(config: app.config);
  }

  Widget _shortcutsBody() {
    const globalShortcuts = <_ShortcutEntry>[
      _ShortcutEntry(['Ctrl', 'K'], '打开全局命令面板（跨模块快速跳转）'),
      _ShortcutEntry(['Ctrl', '1'], '切换到首页总览'),
      _ShortcutEntry(['Ctrl', '2'], '切换到听力精听'),
      _ShortcutEntry(['Ctrl', '3'], '切换到文本阅读'),
      _ShortcutEntry(['Ctrl', '4'], '切换到题目练习'),
      _ShortcutEntry(['Ctrl', 'B'], '收起 / 展开左侧边栏'),
      _ShortcutEntry(['Ctrl', ','], '打开 / 关闭设置窗口'),
      _ShortcutEntry(['Ctrl', 'F'], '设置窗口 / 阅读页内搜索'),
      _ShortcutEntry(['Esc'], '清空搜索或关闭当前浮层 / 弹窗'),
    ];
    const studyShortcuts = <_ShortcutEntry>[
      _ShortcutEntry(['空格'], '播放 / 暂停（逐句模式接下一句）'),
      _ShortcutEntry(['↑', '↓'], '上一句 / 下一句', chord: false),
      _ShortcutEntry(['←', '→'], '快退 / 快进 5 秒', chord: false),
      _ShortcutEntry(['R'], '重听本句'),
      _ShortcutEntry(['L'], '单句循环'),
      _ShortcutEntry(['P'], '切换逐句停顿模式'),
      _ShortcutEntry(['F'], '切换字幕自动跟随'),
      _ShortcutEntry(['D'], '切换点词查词'),
      _ShortcutEntry(['V'], '盲听逐级看原文 / 译文'),
      _ShortcutEntry(['S'], '收藏难句'),
      _ShortcutEntry(['[', ']'], '减速 / 加速', chord: false),
      _ShortcutEntry(['1', '2', '3'], '英文 / 中英 / 盲听', chord: false),
      _ShortcutEntry(['Home'], '回到本集开头重听'),
      _ShortcutEntry(['Esc'], '返回首页'),
    ];
    const readingShortcuts = <_ShortcutEntry>[
      _ShortcutEntry(['J', 'K'], '下一段 / 上一段', chord: false),
      _ShortcutEntry(['Ctrl', 'F'], '文内关键词搜索'),
      _ShortcutEntry(['Ctrl', '+'], '放大阅读字号'),
      _ShortcutEntry(['Ctrl', '-'], '缩小阅读字号'),
      _ShortcutEntry(['Esc'], '关闭查词浮层 / 选词栏 / 搜索栏'),
    ];
    const flashcardShortcuts = <_ShortcutEntry>[
      _ShortcutEntry(['空格', 'Enter'], '翻面查看释义与语境', chord: false),
      _ShortcutEntry(['1'], '记不清，本轮重练'),
      _ShortcutEntry(['2'], '已掌握，按记忆曲线排期'),
      _ShortcutEntry(['R'], '朗读当前单词'),
      _ShortcutEntry(['←', '→'], '上一张 / 下一张', chord: false),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroupCard(
          icon: Icons.window_outlined,
          title: '全局快捷键',
          subtitle: '在应用任意页面均可直接使用的桌面快捷键',
          children: [_ShortcutGrid(items: globalShortcuts)],
        ),
        const SizedBox(height: 14),
        SettingsGroupCard(
          icon: Icons.keyboard_outlined,
          title: '精听页快捷键',
          subtitle: '在听力精听页面内生效的键盘操作（斜杠表示任选其一）',
          trailing: SoftActionButton(
            icon: Icons.menu_book_outlined,
            label: '打开使用说明',
            compact: true,
            onTap: () => showHelpDialog(context),
          ),
          children: [_ShortcutGrid(items: studyShortcuts)],
        ),
        const SizedBox(height: 14),
        SettingsGroupCard(
          icon: Icons.menu_book_outlined,
          title: '阅读页快捷键',
          subtitle: '在深度阅读正文页面生效的键盘导航与视图缩放',
          children: [_ShortcutGrid(items: readingShortcuts)],
        ),
        const SizedBox(height: 14),
        SettingsGroupCard(
          icon: Icons.style_outlined,
          title: '生词闪卡快捷键',
          subtitle: '在积累本闪卡复习弹窗内生效的快捷操作',
          children: [_ShortcutGrid(items: flashcardShortcuts)],
        ),
      ],
    );
  }

  Future<void> _clearPronunciationCache() async {
    PronunciationService? service;
    try {
      service = context.read<PronunciationService>();
    } catch (_) {
      service = null;
    }
    var deleted = 0;
    if (service is CachedHumanPronunciationService) {
      deleted = await service.cache.clear();
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            deleted > 0
                ? '已清理 $deleted 条真人发音缓存。'
                : '当前没有可清理的真人发音缓存。',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Widget _listeningBody(AppState app) {
    const defaults = StudyPreferences();
    final prefs = app.preferences;
    final isDefault =
        prefs.mode == defaults.mode &&
        prefs.speed == defaults.speed &&
        prefs.sentenceBySentence == defaults.sentenceBySentence &&
        prefs.autoFollow == defaults.autoFollow &&
        prefs.pronunciationAccent == defaults.pronunciationAccent &&
        prefs.humanPronunciationEnabled == defaults.humanPronunciationEnabled;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroupCard(
          icon: Icons.tune,
          title: '学习偏好',
          subtitle: '打开一集精听时使用的初始状态，在精听页内仍可随时临时调整',
          trailing: AppButton(
            key: const ValueKey('listening-reset-prefs'),
            label: isDefault ? '已是默认' : '恢复默认偏好',
            icon: Icons.restart_alt,
            variant: AppButtonVariant.ghost,
            size: AppButtonSize.compact,
            onPressed: isDefault
                ? null
                : () {
                    app.resetPreferences();
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        const SnackBar(
                          content: Text('已恢复默认听力精听偏好。'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                  },
          ),
          children: [
            SettingsItemRow(
              title: '默认模式',
              subtitle: '英文只看英文字幕；中英对照；盲听先隐藏文本',
              trailing: _ModeSelector(
                selected: prefs.mode,
                onSelected: app.setDefaultStudyMode,
              ),
            ),
            SettingsItemRow(
              title: '默认速度',
              subtitle: '决定每次打开课程时的初始播放倍速',
              stacked: true,
              trailing: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final speed in studySpeeds)
                    _SpeedChip(
                      speed: speed,
                      selected: prefs.speed == speed,
                      onTap: () => app.setDefaultSpeed(speed),
                    ),
                ],
              ),
            ),
            SettingsToggleRow(
              label: '默认开启逐句停顿',
              hint: '每播完一句自动暂停，按空格进入下一句（适合精听复述）',
              value: prefs.sentenceBySentence,
              onChanged: app.setDefaultSentenceBySentence,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              borderRadius: 0,
            ),
            SettingsToggleRow(
              label: '默认开启自动跟随',
              hint: '播放或切换句子时，列表自动平滑滚动到当前句',
              value: prefs.autoFollow,
              onChanged: app.setDefaultAutoFollow,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              borderRadius: 0,
            ),
            SettingsItemRow(
              title: '默认朗读口音',
              subtitle: '作用于单词发音与阅读全文朗读（需系统已安装对应英文语音包）',
              trailing: SlidingSegmentedControl<PronunciationAccent>(
                key: const ValueKey('listening-pronunciation-accent'),
                value: prefs.pronunciationAccent,
                compact: true,
                options: const [
                  SegmentedOption(
                    value: PronunciationAccent.us,
                    label: '美音 (US)',
                  ),
                  SegmentedOption(
                    value: PronunciationAccent.uk,
                    label: '英音 (UK)',
                  ),
                ],
                onChanged: app.setPronunciationAccent,
              ),
            ),
            SettingsItemRow(
              title: '优先在线真人单词发音并本地缓存',
              subtitle: '单词与短语优先播放在线词典真人读音并缓存到本地复用；离线、超时或整句朗读自动回退系统语音',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppButton(
                    key: const ValueKey('listening-clear-pronunciation-cache'),
                    label: '清空缓存',
                    variant: AppButtonVariant.ghost,
                    size: AppButtonSize.compact,
                    onPressed: _clearPronunciationCache,
                  ),
                  const SizedBox(width: 8),
                  Switch(
                    key: const ValueKey('listening-human-pronunciation-switch'),
                    value: prefs.humanPronunciationEnabled,
                    onChanged: app.setHumanPronunciationEnabled,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        SettingsGroupCard(
          icon: Icons.play_circle_outline,
          title: '播放行为说明',
          subtitle: '内嵌播放器的常用交互，在精听页内随时生效',
          trailing: AppButton(
            label: '查看快捷键',
            icon: Icons.keyboard_outlined,
            variant: AppButtonVariant.ghost,
            size: AppButtonSize.compact,
            foregroundColor: context.palette.greenDeep,
            onPressed: () => _selectSection(SettingsSection.shortcuts),
          ),
          children: const [
            Padding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SettingsInfoRow('单击句子', '只播放这一句，播完自动暂停'),
                  SettingsInfoRow('单句循环', '反复播放当前句，再次点击、切句或拖动进度条关闭'),
                  SettingsInfoRow('断点续听', '自动记住上次位置、已听比例与难句收藏（★）'),
                  SettingsInfoRow('盲听分层', '点「英」先看英文原文，再点「中」对照中文'),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _practiceBody() {
    return Selector<PracticeController, PracticeSettings>(
      selector: (_, c) => c.settings,
      builder: (builderContext, settings, _) {
        final practice = builderContext.read<PracticeController>();
        Future<void> update(PracticeSettings next) =>
            practice.updateSettings(next);
        final hasDir = settings.sourcePdfDir.trim().isNotEmpty;
        final dirExists = _pdfDirExists(settings.sourcePdfDir);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SettingsGroupCard(
              icon: Icons.folder_copy_outlined,
              title: '真题原件目录',
              subtitle: '复盘时点击「原卷 PDF」「逐年解析 PDF」将从该目录读取对应文件',
              trailing: StatusPill(
                !hasDir ? '未设置' : (dirExists ? '已找到目录' : '目录不存在'),
                active: hasDir && dirExists,
                danger: hasDir && !dirExists,
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: context.palette.logBg,
                          borderRadius: BorderRadius.circular(AppRadii.sm),
                          border: Border.all(
                            color: hasDir && !dirExists
                                ? context.palette.dangerBorder
                                : context.palette.cardBorder,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              hasDir
                                  ? (dirExists
                                        ? Icons.folder_outlined
                                        : Icons.folder_off_outlined)
                                  : Icons.create_new_folder_outlined,
                              size: 16,
                              color: hasDir && !dirExists
                                  ? context.palette.danger
                                  : context.palette.muted,
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                hasDir
                                    ? settings.sourcePdfDir
                                    : '未设置（可选，如需查看本地真题 PDF 请选择目录）',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  height: 1.45,
                                  color: hasDir
                                      ? (dirExists
                                            ? context.palette.ink
                                            : context.palette.danger)
                                      : context.palette.muted,
                                ),
                              ),
                            ),
                            if (hasDir)
                              AppIconButton(
                                icon: Icons.copy_outlined,
                                tooltip: '复制目录路径',
                                semanticLabel: '复制真题目录路径',
                                size: 30,
                                iconSize: 14,
                                color: context.palette.muted,
                                onPressed: () async {
                                  await Clipboard.setData(
                                    ClipboardData(
                                      text: settings.sourcePdfDir,
                                    ),
                                  );
                                  if (!mounted) return;
                                  ScaffoldMessenger.of(context)
                                    ..hideCurrentSnackBar()
                                    ..showSnackBar(
                                      const SnackBar(
                                        content: Text('已复制真题目录路径。'),
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                },
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          SoftActionButton(
                            icon: Icons.drive_folder_upload_outlined,
                            label: _pickingPdfDir
                                ? '选择中…'
                                : (hasDir ? '重新选择目录' : '选择目录'),
                            compact: true,
                            loading: _pickingPdfDir,
                            onTap: _pickingPdfDir
                                ? null
                                : () async {
                                    setState(() => _pickingPdfDir = true);
                                    try {
                                      final picked = await getDirectoryPath(
                                        initialDirectory: dirExists
                                            ? settings.sourcePdfDir
                                            : null,
                                      );
                                      if (picked == null ||
                                          picked.trim().isEmpty ||
                                          !mounted) {
                                        return;
                                      }
                                      _checkedPdfDir = null;
                                      await update(
                                        settings.copyWith(
                                          sourcePdfDir: picked.trim(),
                                        ),
                                      );
                                    } finally {
                                      if (mounted) {
                                        setState(() => _pickingPdfDir = false);
                                      }
                                    }
                                  },
                          ),
                          SoftActionButton(
                            icon: Icons.folder_open,
                            label: '打开真题目录',
                            compact: true,
                            onTap: dirExists
                                ? () => openInExplorer(settings.sourcePdfDir)
                                : null,
                          ),
                          if (hasDir)
                            AppButton(
                              key: const ValueKey('practice-clear-pdf-dir'),
                              label: '清除目录',
                              variant: AppButtonVariant.ghost,
                              size: AppButtonSize.compact,
                              foregroundColor: context.palette.danger,
                              onPressed: () async {
                                _checkedPdfDir = null;
                                await update(
                                  settings.copyWith(sourcePdfDir: ''),
                                );
                              },
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SettingsGroupCard(
              icon: Icons.quiz_outlined,
              title: '刷题默认偏好',
              subtitle: '套卷模考、专项练习与复盘的默认行为',
              children: [
                SettingsItemRow(
                  title: '默认科目',
                  subtitle: '新建真题练习时默认选中的考研科目',
                  trailing: SlidingSegmentedControl<ExamType>(
                    value: settings.defaultExamType,
                    compact: true,
                    options: [
                      for (final exam in ExamType.values)
                        SegmentedOption(value: exam, label: exam.displayName),
                    ],
                    onChanged: (exam) =>
                        update(settings.copyWith(defaultExamType: exam)),
                  ),
                ),
                SettingsItemRow(
                  title: '套卷默认计时方式',
                  subtitle: '模考套卷进入时的默认计时器模式',
                  stacked: true,
                  trailing: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final tm in TimerMode.values)
                        _ChoiceChip(
                          label: tm == TimerMode.countdown
                              ? '倒计时 (180分钟)'
                              : tm.displayName,
                          selected: settings.defaultTimerMode == tm,
                          onTap: () =>
                              update(settings.copyWith(defaultTimerMode: tm)),
                        ),
                    ],
                  ),
                ),
                SettingsItemRow(
                  title: '文章默认字号',
                  subtitle: '阅读理解与完形正文排版字号',
                  stacked: true,
                  trailing: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final entry in const [
                            (size: 14.0, label: '小 (14)'),
                            (size: 15.5, label: '中 (15.5)'),
                            (size: 17.0, label: '大 (17)'),
                          ])
                            _ChoiceChip(
                              label: entry.label,
                              selected:
                                  (settings.readingFontSize - entry.size)
                                      .abs() <
                                  0.3,
                              onTap: () => update(
                                settings.copyWith(readingFontSize: entry.size),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: context.palette.logBg,
                          borderRadius: BorderRadius.circular(AppRadii.sm),
                          border: Border.all(color: context.palette.cardBorder),
                        ),
                        child: Text(
                          'Reading preview: Consistent daily practice builds durable vocabulary and comprehension.',
                          style: TextStyle(
                            fontSize: settings.readingFontSize,
                            height: 1.55,
                            color: context.palette.inkSoft,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SettingsToggleRow(
                  label: '专项练习默认开启点词查词',
                  hint: '套卷模考始终默认关闭查词；专项练习可按需默认开启',
                  value: settings.lookupInUnitMode,
                  onChanged: (v) =>
                      update(settings.copyWith(lookupInUnitMode: v)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 13,
                  ),
                  borderRadius: 0,
                ),
                SettingsToggleRow(
                  label: '交卷复盘默认开启点词查词',
                  hint: '复盘时点击文章英文单词可直接查释义并收藏到积累本',
                  value: settings.lookupInReviewMode,
                  onChanged: (v) =>
                      update(settings.copyWith(lookupInReviewMode: v)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 13,
                  ),
                  borderRadius: 0,
                ),
                SettingsItemRow(
                  title: '本地 AI 解析缓存',
                  subtitle: '清空已缓存的真题 AI 讲题与作文批改记录（不影响做题成绩与错题本）',
                  trailing: SoftActionButton(
                    key: const ValueKey('practice-clear-ai-cache'),
                    icon: Icons.cleaning_services_outlined,
                    label: _clearingAiCache ? '清空中…' : '清空本地 AI 解析缓存',
                    compact: true,
                    danger: true,
                    loading: _clearingAiCache,
                    onTap: _clearingAiCache
                        ? null
                        : () async {
                            final confirmed = await showAppConfirmDialog(
                              context,
                              title: '清空本地 AI 解析缓存？',
                              message:
                                  '会删除已缓存的真题 AI 讲题与作文批改记录，下次查看时需重新请求 AI 生成；您的做题记录与错题本不会受影响。',
                              confirmLabel: '清空缓存',
                              cancelLabel: '取消',
                              danger: true,
                              icon: Icons.cleaning_services_outlined,
                            );
                            if (confirmed != true || !mounted) return;
                            setState(() => _clearingAiCache = true);
                            try {
                              await practice.clearAiCache();
                              if (!mounted) return;
                              ScaffoldMessenger.of(context)
                                ..hideCurrentSnackBar()
                                ..showSnackBar(
                                  const SnackBar(
                                    content: Text('已清空本地 AI 讲题与批改缓存。'),
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                            } finally {
                              if (mounted) {
                                setState(() => _clearingAiCache = false);
                              }
                            }
                          },
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

