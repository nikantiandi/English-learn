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
import '../services/pronunciation_service.dart' show PronunciationAccent;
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
    final palette = AppColors.of(context);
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

    final sidebarBg = AppColors.isDark ? AppColors.panel : AppColors.panelTint;
    final canvasBg = AppColors.isDark ? AppColors.bg : AppColors.logBg;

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
            Container(width: 1, color: AppColors.cardBorder),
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
              Icon(Icons.search_off_rounded, size: 34, color: AppColors.muted),
              const SizedBox(height: 10),
              Text(
                '未找到与「$rawQuery」相关的设置',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: AppColors.inkSoft,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '试试搜索「主题」「模型」「代理」「Cookie」「倍速」或「真题」。',
                style: settingsCaptionStyle,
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
                color: AppColors.greenDeep,
              ),
              const SizedBox(width: 6),
              Text(
                matches[i].section.label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.inkSoft,
                ),
              ),
              const Spacer(),
              AppButton(
                label: '前往该分类',
                variant: AppButtonVariant.ghost,
                size: AppButtonSize.compact,
                foregroundColor: AppColors.greenDeep,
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
      _ShortcutEntry(['Ctrl', '1'], '切换到首页总览'),
      _ShortcutEntry(['Ctrl', '2'], '切换到听力精听'),
      _ShortcutEntry(['Ctrl', '3'], '切换到文本阅读'),
      _ShortcutEntry(['Ctrl', '4'], '切换到题目练习'),
      _ShortcutEntry(['Ctrl', 'B'], '收起 / 展开左侧边栏'),
      _ShortcutEntry(['Ctrl', ','], '打开 / 关闭设置窗口'),
      _ShortcutEntry(['Ctrl', 'F'], '设置窗口内聚焦搜索'),
      _ShortcutEntry(['Esc'], '清空搜索或关闭当前弹窗'),
    ];
    const studyShortcuts = <_ShortcutEntry>[
      _ShortcutEntry(['空格'], '播放 / 暂停（逐句模式接下一句）'),
      _ShortcutEntry(['↑', '↓'], '上一句 / 下一句', chord: false),
      _ShortcutEntry(['←', '→'], '快退 / 快进 5 秒', chord: false),
      _ShortcutEntry(['R'], '重听本句'),
      _ShortcutEntry(['L'], '单句循环'),
      _ShortcutEntry(['V'], '盲听逐级看原文 / 译文'),
      _ShortcutEntry(['S'], '收藏难句'),
      _ShortcutEntry(['[', ']'], '减速 / 加速', chord: false),
      _ShortcutEntry(['1', '2', '3'], '英文 / 中英 / 盲听', chord: false),
      _ShortcutEntry(['Esc'], '返回首页'),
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
      ],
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
        prefs.pronunciationAccent == defaults.pronunciationAccent;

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
            foregroundColor: AppColors.greenDeep,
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
                          color: AppColors.logBg,
                          borderRadius: BorderRadius.circular(AppRadii.sm),
                          border: Border.all(
                            color: hasDir && !dirExists
                                ? AppColors.dangerBorder
                                : AppColors.cardBorder,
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
                                  ? AppColors.danger
                                  : AppColors.muted,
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
                                            ? AppColors.ink
                                            : AppColors.danger)
                                      : AppColors.muted,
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
                                color: AppColors.muted,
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
                              foregroundColor: AppColors.danger,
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
                          color: AppColors.logBg,
                          borderRadius: BorderRadius.circular(AppRadii.sm),
                          border: Border.all(color: AppColors.cardBorder),
                        ),
                        child: Text(
                          'Reading preview: Consistent daily practice builds durable vocabulary and comprehension.',
                          style: TextStyle(
                            fontSize: settings.readingFontSize,
                            height: 1.55,
                            color: AppColors.inkSoft,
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

class _SearchableSetting {
  const _SearchableSetting({
    required this.section,
    required this.title,
    required this.keywords,
    required this.builder,
  });

  final SettingsSection section;
  final String title;
  final List<String> keywords;
  final Widget Function() builder;

  bool matches(String query) {
    if (title.toLowerCase().contains(query)) return true;
    if (section.label.toLowerCase().contains(query)) return true;
    if (section.description.toLowerCase().contains(query)) return true;
    for (final keyword in keywords) {
      if (keyword.toLowerCase().contains(query)) return true;
    }
    return false;
  }
}

class _ContentHeader extends StatelessWidget {
  const _ContentHeader({
    required this.title,
    required this.horizontalPadding,
    this.subtitle,
    this.showDivider = false,
    this.onClose,
  });

  final String title;
  final String? subtitle;
  final double horizontalPadding;
  final bool showDivider;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        16,
        onClose != null ? 14 : horizontalPadding,
        14,
      ),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: showDivider ? AppColors.cardBorder : Colors.transparent,
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.45,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (onClose != null) ...[
            const SizedBox(width: 10),
            AppIconButton(
              key: const ValueKey('settings-close-button'),
              icon: Icons.close,
              tooltip: '关闭 (Esc)',
              semanticLabel: '关闭设置',
              size: 34,
              iconSize: 16,
              color: AppColors.muted,
              onPressed: onClose,
            ),
          ],
        ],
      ),
    );
  }
}

class _CurrentThemeSummaryRow extends StatelessWidget {
  const _CurrentThemeSummaryRow({
    required this.style,
    required this.palette,
    required this.onChangeTheme,
  });

  final AppThemeStyle style;
  final AppPalette palette;
  final VoidCallback onChangeTheme;

  @override
  Widget build(BuildContext context) {
    final swatches = <Color>[
      palette.bg,
      palette.accent,
      palette.green,
      palette.highlight,
      palette.starActive,
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        children: [
          SizedBox(width: 82, child: _ThemeStylePreview(palette: palette)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '当前界面风格',
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        style.label,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.panelTint,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: AppColors.cardBorder),
                      ),
                      child: Text(
                        style.isDark ? '暗色' : '亮色',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    for (var i = 0; i < swatches.length; i++) ...[
                      if (i > 0) const SizedBox(width: 4),
                      Container(
                        width: 11,
                        height: 11,
                        decoration: BoxDecoration(
                          color: swatches[i],
                          borderRadius: BorderRadius.circular(3),
                          border: Border.all(
                            color: AppColors.border.withValues(alpha: 0.8),
                            width: 0.8,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SoftActionButton(
            icon: Icons.palette_outlined,
            label: '切换风格',
            compact: true,
            onTap: onChangeTheme,
          ),
        ],
      ),
    );
  }
}

class _AiModelControls extends StatelessWidget {
  const _AiModelControls({required this.app});

  final AppState app;

  @override
  Widget build(BuildContext context) {
    final models = app.aiModels;
    final whisper = models?.whisperModel ?? app.config.whisperModel;
    final whisperOptions = <WhisperModelOption>[
      ...whisperModelOptions,
      if (!whisperModelOptions.any((option) => option.id == whisper))
        WhisperModelOption(whisper, '当前配置中的自定义模型'),
    ];
    final whisperDescription = whisperOptions
        .firstWhere(
          (option) => option.id == whisper,
          orElse: () => whisperOptions.first,
        )
        .description;
    final providers = models?.providers ?? const <AiProvider>[];
    final active = models?.activeProvider;

    Future<void> selectWhisper(String value) async {
      final error = await app.setWhisperModel(value);
      if (!context.mounted || error == null) return;
      _showModelError(context, '切换转写模型失败', error);
    }

    Future<void> selectProvider(String id) async {
      final error = await app.setActiveAiProvider(id);
      if (!context.mounted || error == null) return;
      _showModelError(context, '切换翻译服务失败', error);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (app.aiModelsLoading && models == null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 1.5),
                ),
                const SizedBox(width: 8),
                Text('正在读取模型配置…', style: settingsCaptionStyle),
              ],
            ),
          ),
        if (app.aiModelsError != null) _errorBanner(context),
        SettingsGroupCard(
          icon: Icons.graphic_eq,
          title: '本地转写模型 (Whisper)',
          subtitle: '音频转文字在本地离线完成，模型越大精度越高、显存/内存占用也越高',
          trailing: StatusPill(whisper, active: true),
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SettingDropdown<String>(
                    key: const ValueKey('whisper-model-select'),
                    value: whisper,
                    display: whisper,
                    enabled: !app.aiModelsLoading,
                    items: [
                      for (final option in whisperOptions)
                        _SettingOption(
                          value: option.id,
                          label: option.id,
                          description: option.description,
                        ),
                    ],
                    onSelected: selectWhisper,
                  ),
                  const SizedBox(height: 8),
                  Text(whisperDescription, style: settingsCaptionStyle),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        SettingsGroupCard(
          icon: Icons.hub_outlined,
          title: '云端翻译与 AI 服务',
          subtitle: '用于字幕翻译、阅读导读、词义精讲与真题 AI 批改',
          trailing: Wrap(
            spacing: 4,
            children: [
              AppButton(
                label: '管理服务',
                icon: Icons.tune,
                variant: AppButtonVariant.ghost,
                size: AppButtonSize.compact,
                foregroundColor: AppColors.greenDeep,
                onPressed: () => showAiProviderManager(context),
              ),
              AppButton(
                label: '添加服务',
                icon: Icons.add,
                variant: AppButtonVariant.secondary,
                size: AppButtonSize.compact,
                onPressed: () => showAiProviderEditor(context),
              ),
            ],
          ),
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (providers.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.logBg,
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                        border: Border.all(color: AppColors.cardBorder),
                      ),
                      child: Text(
                        '还没有翻译服务。点击右上角「添加服务」接入 OpenAI 兼容接口，'
                        '然后粘贴 API Key；也可以先在生成选项里开启「跳过翻译」只出英文。',
                        style: settingsCaptionStyle,
                      ),
                    )
                  else ...[
                    _SettingDropdown<String>(
                      key: const ValueKey('provider-select'),
                      value: active?.id ?? '',
                      display: active?.name ?? '选择翻译服务',
                      enabled: !app.aiModelsLoading,
                      items: [
                        for (final provider in providers)
                          _SettingOption(
                            value: provider.id,
                            label: provider.name,
                            description:
                                '${provider.model} · ${provider.baseUrl}',
                          ),
                      ],
                      onSelected: selectProvider,
                    ),
                    if (active != null) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${active.model} · ${active.baseUrl}',
                              style: settingsCaptionStyle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          AppButton(
                            label: '编辑服务',
                            icon: Icons.edit_outlined,
                            variant: AppButtonVariant.ghost,
                            size: AppButtonSize.compact,
                            foregroundColor: AppColors.inkSoft,
                            onPressed: () => showAiProviderEditor(
                              context,
                              provider: active,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      AiProviderKeyPanel(
                        key: ValueKey('ai-key-panel-${active.id}'),
                        provider: active,
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        const _AiUsageSummaryCard(),
      ],
    );
  }

  Widget _errorBanner(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: AppColors.dangerSoft,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AppColors.dangerBorder),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, size: 14, color: AppColors.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '读取模型配置失败：${ellipsize(app.aiModelsError ?? '', 100)}',
              style: TextStyle(
                fontSize: 12,
                height: 1.5,
                color: AppColors.danger,
              ),
            ),
          ),
          AppButton(
            label: '重试',
            variant: AppButtonVariant.ghost,
            size: AppButtonSize.compact,
            foregroundColor: AppColors.danger,
            onPressed: app.reloadAiModels,
          ),
        ],
      ),
    );
  }
}

void _showModelError(BuildContext context, String title, String error) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text('$title：${ellipsize(error, 120)}'),
        duration: const Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
      ),
    );
}

class _SettingOption<T> {
  const _SettingOption({
    required this.value,
    required this.label,
    required this.description,
  });

  final T value;
  final String label;
  final String description;
}

class _SettingDropdown<T> extends StatelessWidget {
  const _SettingDropdown({
    super.key,
    required this.value,
    required this.display,
    required this.items,
    required this.onSelected,
    this.enabled = true,
  });

  final T value;
  final String display;
  final List<_SettingOption<T>> items;
  final ValueChanged<T> onSelected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final menuWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth.clamp(240.0, 640.0).toDouble()
            : 360.0;
        return PopupMenuButton<T>(
          enabled: enabled && items.isNotEmpty,
          tooltip: '',
          position: PopupMenuPosition.under,
          offset: const Offset(0, 4),
          color: AppColors.panel,
          surfaceTintColor: Colors.transparent,
          elevation: 8,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: AppColors.border),
          ),
          constraints: BoxConstraints(
            minWidth: menuWidth,
            maxWidth: menuWidth,
          ),
          onSelected: onSelected,
          itemBuilder: (context) {
            return [
              for (final item in items)
                PopupMenuItem<T>(
                  value: item.value,
                  height: 52,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 18,
                        child: item.value == value
                            ? Icon(
                                Icons.check,
                                size: 14,
                                color: AppColors.greenDeep,
                              )
                            : null,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.label,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: item.value == value
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: item.value == value
                                    ? AppColors.ink
                                    : AppColors.inkSoft,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              item.description,
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.muted,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ];
          },
          child: SizedBox(
            width: double.infinity,
            height: AppControlSizes.input,
            child: AppDropdownTrigger(
              label: display,
              expand: true,
              enabled: enabled && items.isNotEmpty,
              tooltip: display,
            ),
          ),
        );
      },
    );
  }
}

class _SettingsNav extends StatelessWidget {
  const _SettingsNav({
    required this.section,
    required this.searching,
    required this.hasPractice,
    required this.searchController,
    required this.searchFocusNode,
    required this.onSearchChanged,
    required this.onSearchClear,
    required this.onSelect,
  });

  final SettingsSection section;
  final bool searching;
  final bool hasPractice;
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onSearchClear;
  final ValueChanged<SettingsSection> onSelect;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
          child: Row(
            children: [
              const BrandMark(size: 32),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'English-learn',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '本机设置',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: _SettingsSearchField(
            controller: searchController,
            focusNode: searchFocusNode,
            onChanged: onSearchChanged,
            onClear: onSearchClear,
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _NavGroupHeader('应用'),
                for (final item in _appSections) ...[
                  _SettingsNavTile(
                    key: ValueKey('settings-nav-${item.name}'),
                    section: item,
                    selected: !searching && item == section,
                    onTap: () => onSelect(item),
                  ),
                  const SizedBox(height: 2),
                ],
                const SizedBox(height: 10),
                const _NavGroupHeader('服务与环境'),
                for (final item in _serviceSections) ...[
                  _SettingsNavTile(
                    key: ValueKey('settings-nav-${item.name}'),
                    section: item,
                    selected: !searching && item == section,
                    onTap: () => onSelect(item),
                  ),
                  const SizedBox(height: 2),
                ],
                const SizedBox(height: 10),
                const _NavGroupHeader('学习模块'),
                for (final item in _moduleSections)
                  if (hasPractice || item != SettingsSection.practice) ...[
                    _SettingsNavTile(
                      key: ValueKey('settings-nav-${item.name}'),
                      section: item,
                      selected: !searching && item == section,
                      onTap: () => onSelect(item),
                    ),
                    const SizedBox(height: 2),
                  ],
              ],
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: AppColors.cardBorder)),
          ),
          child: Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AppKeyCap('Ctrl+F', fontSize: 10),
                  const SizedBox(width: 4),
                  Text(
                    '搜索',
                    style: TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AppKeyCap('Esc', fontSize: 10),
                  const SizedBox(width: 4),
                  Text(
                    '关闭',
                    style: TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _NavGroupHeader extends StatelessWidget {
  const _NavGroupHeader(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: AppColors.muted,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

class _SettingsSearchField extends StatelessWidget {
  const _SettingsSearchField({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return AppSearchField(
      key: const ValueKey('settings-search-field'),
      controller: controller,
      focusNode: focusNode,
      hintText: '搜索设置…',
      clearTooltip: '清除搜索',
      clearButtonKey: const ValueKey('settings-search-clear'),
      semanticLabel: '搜索设置',
      backgroundColor: AppColors.isDark ? AppColors.bg : AppColors.panel,
      onChanged: onChanged,
      onClear: onClear,
    );
  }
}

class _SettingsNavTile extends StatefulWidget {
  const _SettingsNavTile({
    super.key,
    required this.section,
    required this.selected,
    required this.onTap,
  });

  final SettingsSection section;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_SettingsNavTile> createState() => _SettingsNavTileState();
}

class _SettingsNavTileState extends State<_SettingsNavTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.section.label,
      child: TactilePress(
        pressedScale: 0.98,
        child: Material(
          color: widget.selected ? AppColors.navActive : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          child: InkWell(
            borderRadius: BorderRadius.circular(9),
            splashFactory: NoSplash.splashFactory,
            hoverColor: AppColors.hover.withValues(alpha: 0.72),
            highlightColor: AppColors.hover,
            onFocusChange: (f) {
              if (_focused != f) setState(() => _focused = f);
            },
            onTap: widget.onTap,
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: _focused
                  ? BoxDecoration(
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: AppColors.focusRing,
                        width: 2.0,
                      ),
                    )
                  : const BoxDecoration(),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 38),
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 160),
                      curve: Curves.easeOutCubic,
                      left: 0,
                      top: widget.selected ? 7 : 15,
                      bottom: widget.selected ? 7 : 15,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 140),
                        opacity: widget.selected ? 1 : 0,
                        child: Container(
                          width: 3,
                          decoration: BoxDecoration(
                            color: AppColors.accent,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            widget.section.icon,
                            size: 16,
                            color: widget.selected
                                ? AppColors.ink
                                : AppColors.inkSoft,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              widget.section.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: widget.selected
                                    ? AppColors.ink
                                    : AppColors.inkSoft,
                                fontWeight: widget.selected
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChoiceChip extends StatelessWidget {
  const _ChoiceChip({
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
      child: AppChoiceChip(
        label: label,
        selected: selected,
        onTap: onTap,
        compact: true,
      ),
    );
  }
}

class _ModeSelector extends StatelessWidget {
  const _ModeSelector({required this.selected, required this.onSelected});

  final StudyMode selected;
  final ValueChanged<StudyMode> onSelected;

  @override
  Widget build(BuildContext context) {
    return SlidingSegmentedControl<StudyMode>(
      value: selected,
      compact: true,
      onChanged: onSelected,
      options: [
        for (final mode in StudyMode.values)
          SegmentedOption<StudyMode>(value: mode, label: mode.label),
      ],
    );
  }
}

class _SpeedChip extends StatelessWidget {
  const _SpeedChip({
    required this.speed,
    required this.selected,
    required this.onTap,
  });

  final double speed;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = _speedLabel(speed);
    return Semantics(
      button: true,
      selected: selected,
      label: '默认速度 $label',
      child: AppChoiceChip(
        label: label,
        selected: selected,
        onTap: onTap,
        showDot: false,
        compact: true,
      ),
    );
  }
}

class _ShortcutEntry {
  const _ShortcutEntry(this.keys, this.label, {this.chord = true});

  final List<String> keys;
  final String label;

  /// `true` 表示组合键（如 Ctrl + K），`false` 表示并列单键（如 ↑ / ↓）。
  final bool chord;
}

class _ShortcutGrid extends StatelessWidget {
  const _ShortcutGrid({required this.items});

  final List<_ShortcutEntry> items;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final twoCols = constraints.maxWidth >= 500;
          final cellWidth = twoCols
              ? (constraints.maxWidth - 10) / 2
              : constraints.maxWidth;
          return Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              for (final item in items)
                SizedBox(
                  width: cellWidth,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.logBg,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: AppColors.cardBorder),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.label,
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.35,
                              color: AppColors.inkSoft,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0; i < item.keys.length; i++) ...[
                              if (i > 0)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2.5,
                                  ),
                                  child: Text(
                                    item.chord ? '+' : '/',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w500,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ),
                              AppKeyCap(item.keys[i], fontSize: 10.5),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

String _speedLabel(double speed) {
  if (speed == 1.0) return '1.0×';
  final text = speed.toStringAsFixed(2);
  return '${text.endsWith('0') ? text.substring(0, text.length - 1) : text}×';
}

class _ThemeStyleSelector extends StatelessWidget {
  const _ThemeStyleSelector({
    required this.selected,
    required this.onSelected,
  });

  final AppThemeStyle selected;
  final ValueChanged<AppThemeStyle> onSelected;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoColumns = constraints.maxWidth >= 460;
        final itemWidth = twoColumns
            ? (constraints.maxWidth - 10) / 2
            : constraints.maxWidth;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final style in AppThemeStyle.values)
              SizedBox(
                width: itemWidth,
                child: _ThemeStyleTile(
                  style: style,
                  selected: style == selected,
                  onTap: () => onSelected(style),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ThemeStyleTile extends StatefulWidget {
  const _ThemeStyleTile({
    required this.style,
    required this.selected,
    required this.onTap,
  });

  final AppThemeStyle style;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_ThemeStyleTile> createState() => _ThemeStyleTileState();
}

class _ThemeStyleTileState extends State<_ThemeStyleTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    final selected = widget.selected;
    final preview = style.palette;
    final swatches = <Color>[
      preview.bg,
      preview.accent,
      preview.green,
      preview.highlight,
    ];
    return Semantics(
      button: true,
      selected: selected,
      label: '${style.label}，${style.isDark ? '暗色' : '亮色'}，${style.description}',
      child: TactilePress(
        pressedScale: 0.985,
        child: Material(
          key: ValueKey('theme-style-${style.name}'),
          color: selected ? AppColors.greenSoft : AppColors.panelTint,
          borderRadius: BorderRadius.circular(11),
          child: InkWell(
            borderRadius: BorderRadius.circular(11),
            splashFactory: NoSplash.splashFactory,
            hoverColor: AppColors.hover.withValues(alpha: 0.7),
            onFocusChange: (focused) {
              if (_focused != focused) setState(() => _focused = focused);
            },
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: _focused
                      ? AppColors.focusRing
                      : (selected ? AppColors.greenBorder : AppColors.border),
                  width: _focused ? 2.0 : (selected ? 1.5 : 1.0),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ThemeStylePreview(palette: preview, height: 66),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                style.label,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: selected
                                      ? AppColors.greenDeep
                                      : AppColors.ink,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.panel,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: AppColors.cardBorder),
                              ),
                              child: Text(
                                style.isDark ? '暗色' : '亮色',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (selected)
                        Icon(
                          Icons.check_circle_rounded,
                          size: 16,
                          color: AppColors.greenDeep,
                        )
                      else
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0; i < swatches.length; i++) ...[
                              if (i > 0) const SizedBox(width: 3),
                              Container(
                                width: 9,
                                height: 9,
                                decoration: BoxDecoration(
                                  color: swatches[i],
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: AppColors.border.withValues(
                                      alpha: 0.9,
                                    ),
                                    width: 0.7,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    style.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.45,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ThemeStylePreview extends StatelessWidget {
  const _ThemeStylePreview({required this.palette, this.height = 54});

  final AppPalette palette;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: palette.bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: palette.bg,
              borderRadius: BorderRadius.circular(5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 6,
                  decoration: BoxDecoration(
                    color: palette.navActive,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  height: 4,
                  width: 16,
                  decoration: BoxDecoration(
                    color: palette.muted.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 3),
                Container(
                  height: 4,
                  width: 20,
                  decoration: BoxDecoration(
                    color: palette.muted.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 5),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: palette.panel,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Container(
                          width: 24,
                          height: 5,
                          decoration: BoxDecoration(
                            color: palette.ink.withValues(alpha: 0.78),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Container(
                        width: 12,
                        height: 6,
                        decoration: BoxDecoration(
                          color: palette.accent,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ],
                  ),
                  Container(
                    height: 14,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: palette.highlight,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: palette.highlightBorder),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 2,
                          height: 8,
                          decoration: BoxDecoration(
                            color: palette.accent,
                            borderRadius: BorderRadius.circular(1),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Container(
                            height: 4,
                            decoration: BoxDecoration(
                              color: palette.inkSoft.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AiUsageSummaryCard extends StatelessWidget {
  const _AiUsageSummaryCard();

  static String _formatTokens(int value) {
    if (value >= 1000000) {
      return '${(value / 1000000).toStringAsFixed(2)}M';
    }
    if (value >= 1000) {
      return '${(value / 1000).toStringAsFixed(1)}K';
    }
    return '$value';
  }

  @override
  Widget build(BuildContext context) {
    AiUsageStore? store;
    try {
      store = context.watch<AiUsageStore>();
    } catch (_) {
      return const SizedBox.shrink();
    }
    final snapshot = store.snapshot;
    final today = snapshot.todayFor(DateTime.now());
    final total = snapshot.total;
    final hasEstimate = total.estimatedRequestCount > 0;

    return SettingsGroupCard(
      icon: Icons.data_usage_outlined,
      title: '本机 AI 用量统计',
      subtitle: hasEstimate
          ? '记录本机发起的阅读与真题 AI 请求（流式接口未返回 usage 时按字符数估算）'
          : '记录本机发起的阅读与真题 AI 请求与 Token 消耗（仅保存在本机）',
      trailing: AppButton(
        key: const ValueKey('ai-usage-reset'),
        label: '清零统计',
        icon: Icons.restart_alt,
        variant: AppButtonVariant.ghost,
        size: AppButtonSize.compact,
        onPressed: total.requestCount == 0 ? null : () => store?.reset(),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Wrap(
            spacing: 24,
            runSpacing: 10,
            children: [
              _UsageMetricTile(
                label: '今日请求',
                value: '${today.requestCount} 次',
              ),
              _UsageMetricTile(
                label: '今日 Token',
                value: _formatTokens(today.totalTokens),
              ),
              _UsageMetricTile(
                label: '累计请求',
                value: '${total.requestCount} 次',
              ),
              _UsageMetricTile(
                label: '累计 Token',
                value: _formatTokens(total.totalTokens),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _UsageMetricTile extends StatelessWidget {
  const _UsageMetricTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(fontSize: 11.5, color: AppColors.muted),
        ),
      ],
    );
  }
}
