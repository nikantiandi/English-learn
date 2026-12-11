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
import '../services/preferences_service.dart' show StudyPreferences;
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import '../widgets/backend_diagnostics_controls.dart';
import '../widgets/brand_mark.dart';
import '../widgets/dialogs.dart';
import '../widgets/model_manager.dart';
import '../widgets/settings/network_download_controls.dart';
import '../widgets/settings/settings_common.dart';
import '../widgets/settings_card.dart';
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
      '选择本机转写模型和翻译服务；API Key 保存在 Windows 安全存储，不写入 config.json。',
    SettingsSection.network =>
      '配置代理与浏览器 Cookie，用于 YouTube、抖音及海外新闻站点下载；代理凭据保存在 Windows 安全存储。',
    SettingsSection.environment => '检查 BiliSub 后端、Python 环境与输出目录；更换路径后重启应用生效。',
    SettingsSection.shortcuts => '查看全局及精听页内生效的键盘操作。',
    SettingsSection.listening => '调整打开一集精听时的初始状态与播放行为。',
    SettingsSection.practice => '考研真题原件目录、默认科目、计时方式与 AI 缓存管理。',
  };
}

const List<SettingsSection> _primarySections = <SettingsSection>[
  SettingsSection.general,
  SettingsSection.appearance,
  SettingsSection.models,
  SettingsSection.network,
  SettingsSection.environment,
  SettingsSection.shortcuts,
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
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final maxWidth = math.max(0.0, screen.width - 48.0);
    final maxHeight = math.max(0.0, screen.height - 48.0);
    final width = (screen.width - 64.0)
        .clamp(math.min(640.0, maxWidth), math.min(960.0, maxWidth))
        .toDouble();
    final height = (screen.height - 64.0)
        .clamp(math.min(480.0, maxHeight), math.min(740.0, maxHeight))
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
              color: AppColors.dialogBarrier,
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
                        color: AppColors.isDark
                            ? const Color(0x88000000)
                            : const Color(0x28000000),
                        blurRadius: 36,
                        offset: const Offset(0, 14),
                      ),
                      BoxShadow(
                        color: AppColors.isDark
                            ? const Color(0x4D000000)
                            : const Color(0x14000000),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Material(
                    color: AppColors.panel,
                    surfaceTintColor: Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: AppColors.border),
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
  String? _checkedPdfDir;
  bool _checkedPdfDirExists = false;

  bool _pdfDirExists(String path) {
    if (_checkedPdfDir == path) return _checkedPdfDirExists;
    _checkedPdfDir = path;
    _checkedPdfDirExists = Directory(path).existsSync();
    return _checkedPdfDirExists;
  }

  /// 搜索框有内容或处于聚焦状态时，先清空/失焦，避免首次按 Esc 直接关闭整个设置窗口。
  bool handleEscape() {
    if (_searchController.text.isNotEmpty) {
      _searchController.clear();
      _searchFocusNode.unfocus();
      setState(() {});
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
    _schedulePendingEditorIfNeeded(app);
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
      setState(() => _section = app.settingsSection);
      if (_contentScrollController.hasClients) {
        _contentScrollController.jumpTo(0);
      }
    }
    _schedulePendingEditorIfNeeded(app);
  }

  @override
  void dispose() {
    _app?.removeListener(_handleAppStateChanged);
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
    setState(() => _section = section);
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

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 760;
        final sidebarWidth = compact ? 204.0 : 236.0;
        final horizontal = compact ? 18.0 : 28.0;

        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: sidebarWidth,
              color: AppColors.panelTint,
              child: _SettingsNav(
                section: activeSection,
                searching: searching,
                hasPractice: hasPractice,
                searchController: _searchController,
                searchFocusNode: _searchFocusNode,
                onSearchChanged: (_) => setState(() {}),
                onSearchClear: () {
                  _searchController.clear();
                  setState(() {});
                },
                onSelect: _selectSection,
              ),
            ),
            Container(width: 1, color: AppColors.cardBorder),
            Expanded(
              child: ColoredBox(
                color: AppColors.panel,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ContentHeader(
                      title: searching ? '搜索结果' : activeSection.label,
                      subtitle: searching ? '共匹配与「$query」相关的设置项' : null,
                      horizontalPadding: horizontal,
                      onClose: widget.onClose,
                    ),
                    Expanded(
                      child: Scrollbar(
                        controller: _contentScrollController,
                        child: SingleChildScrollView(
                          controller: _contentScrollController,
                          padding: EdgeInsets.fromLTRB(
                            horizontal,
                            4,
                            horizontal,
                            28,
                          ),
                          child: Align(
                            alignment: Alignment.topLeft,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 680),
                              child: searching
                                  ? _searchResultsBody(app, query)
                                  : _sectionContent(app, activeSection),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _sectionContent(AppState app, SettingsSection section) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          section.description,
          style: TextStyle(
            fontSize: 12.5,
            height: 1.55,
            color: AppColors.muted,
          ),
        ),
        const SizedBox(height: 16),
        switch (section) {
          SettingsSection.general => _generalBody(app),
          SettingsSection.appearance => _appearanceBody(app),
          SettingsSection.models => _modelsBody(app),
          SettingsSection.network => _networkBody(app),
          SettingsSection.environment => _environmentBody(app),
          SettingsSection.shortcuts => _shortcutsBody(),
          SettingsSection.listening => _listeningBody(app),
          SettingsSection.practice => _practiceBody(),
        },
      ],
    );
  }

  Widget _searchResultsBody(AppState app, String rawQuery) {
    final q = rawQuery.toLowerCase();
    final hasPractice = _hasPracticeController(context);
    final entries = <_SearchableSetting>[
      _SearchableSetting(
        section: SettingsSection.general,
        title: '版本与关于',
        keywords: const ['常规', '版本', '更新', 'update', '关于', 'english-learn'],
        builder: () => _generalBody(app),
      ),
      _SearchableSetting(
        section: SettingsSection.appearance,
        title: '界面风格',
        keywords: const [
          '界面',
          '风格',
          '主题',
          'theme',
          '亮色',
          '暗色',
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
          'api',
          'key',
          '密钥',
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
          'cookie',
          'cookies',
          'youtube',
          '抖音',
          '浏览器',
          '直连',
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
        ],
        builder: () => _environmentBody(app),
      ),
      _SearchableSetting(
        section: SettingsSection.shortcuts,
        title: '快捷键',
        keywords: const [
          '快捷键',
          '键盘',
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
          '模式',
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
            '科目',
            '英语一',
            '英语二',
            '计时',
            '倒计时',
            '正计时',
            '字号',
            '查词',
            '缓存',
          ],
          builder: _practiceBody,
        ),
    ];

    final matches = entries
        .where((entry) => entry.matches(q))
        .toList(growable: false);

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
                  setState(() {});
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
          if (i > 0) const SizedBox(height: 18),
          Row(
            children: [
              Icon(
                matches[i].section.icon,
                size: 13.5,
                color: AppColors.muted,
              ),
              const SizedBox(width: 6),
              Text(
                matches[i].section.label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => _selectSection(matches[i].section),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.greenDeep,
                  minimumSize: Size.zero,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  textStyle: const TextStyle(fontSize: 11.5),
                ),
                child: const Text('前往该分类'),
              ),
            ],
          ),
          const SizedBox(height: 6),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const UpdateControls(),
        const SizedBox(height: 18),
        _CurrentThemeSummaryCard(
          style: app.themeStyle,
          palette: palette,
          onChangeTheme: () => _selectSection(SettingsSection.appearance),
        ),
        const SizedBox(height: 14),
        SettingsCard(
          icon: Icons.info_outline,
          title: '关于本机工作台',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SettingsInfoRow('精听管线', 'BiliSub · Whisper · OpenAI 兼容'),
              const SettingsInfoRow('数据存储', '本地优先 · 无账号，密钥保存在 Windows 安全存储'),
              const SettingsInfoRow('快捷打开', '随时按 Ctrl + , 打开或关闭设置窗口'),
              const SizedBox(height: 4),
              Text(
                '音频下载与转写在本机完成；字幕翻译与 AI 讲解会调用你所选的翻译服务。',
                style: settingsCaptionStyle,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SoftActionButton(
                    icon: Icons.menu_book_outlined,
                    label: '打开使用说明',
                    onTap: () => showHelpDialog(context),
                  ),
                  SoftActionButton(
                    icon: Icons.memory,
                    label: '管理 AI 模型',
                    onTap: () => _selectSection(SettingsSection.models),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _appearanceBody(AppState app) {
    return SettingsCard(
      icon: Icons.palette_outlined,
      title: '界面风格',
      description: '共提供 4 套亮色与暗色工作台配色，点击卡片立即作用于全部页面并自动保存。',
      child: _ThemeStyleSelector(
        selected: app.themeStyle,
        onSelected: app.setThemeStyle,
      ),
    );
  }

  Widget _modelsBody(AppState app) {
    return SettingsCard(
      icon: Icons.memory,
      title: 'AI 模型',
      description: '选择本机转写模型和翻译服务；API Key 保存在 Windows 安全存储，不写入 config.json。',
      child: _AiModelControls(app: app),
    );
  }

  Widget _networkBody(AppState app) {
    return SettingsCard(
      icon: Icons.public,
      title: '下载与网络',
      description:
          '配置代理与浏览器 Cookie，用于 YouTube、抖音及海外新闻站点下载；代理凭据保存在 Windows 安全存储。',
      child: NetworkDownloadControls(
        app: app,
        onPickCookieFile: widget.onPickCookieFile,
        onPickCookieFiles: widget.onPickCookieFiles,
      ),
    );
  }

  Widget _environmentBody(AppState app) {
    return SettingsCard(
      icon: Icons.graphic_eq,
      title: '生成环境',
      description: '检查 BiliSub 后端、Python 环境与输出目录；更换路径后重启应用生效。',
      child: BackendDiagnosticsControls(config: app.config),
    );
  }

  Widget _shortcutsBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsCard(
          icon: Icons.window_outlined,
          title: '全局快捷键',
          description: '在应用任意页面均可直接使用的桌面快捷键。',
          child: const Wrap(
            spacing: 18,
            runSpacing: 12,
            children: [
              _Shortcut(keys: ['Ctrl', ','], label: '打开 / 关闭设置窗口'),
              _Shortcut(keys: ['Esc'], label: '关闭当前弹窗'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SettingsCard(
          icon: Icons.keyboard_outlined,
          title: '精听页快捷键',
          description: '在听力精听页面内生效的键盘操作。',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Wrap(
                spacing: 18,
                runSpacing: 12,
                children: [
                  _Shortcut(keys: ['空格'], label: '播放 / 暂停（逐句模式接下一句）'),
                  _Shortcut(keys: ['↑', '↓'], label: '上一句 / 下一句'),
                  _Shortcut(keys: ['←', '→'], label: '快退 / 快进 5 秒'),
                  _Shortcut(keys: ['R'], label: '重听本句'),
                  _Shortcut(keys: ['L'], label: '单句循环'),
                  _Shortcut(keys: ['V'], label: '盲听逐级看原文 / 译文'),
                  _Shortcut(keys: ['S'], label: '收藏难句'),
                  _Shortcut(keys: ['[', ']'], label: '减速 / 加速'),
                  _Shortcut(keys: ['1', '2', '3'], label: '英文 / 中英 / 盲听'),
                  _Shortcut(keys: ['Esc'], label: '返回首页'),
                ],
              ),
              const SizedBox(height: 14),
              SoftActionButton(
                icon: Icons.menu_book_outlined,
                label: '打开使用说明',
                onTap: () => showHelpDialog(context),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _listeningBody(AppState app) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsCard(
          icon: Icons.tune,
          title: '学习偏好',
          description: '打开一集精听时使用的初始状态。',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SettingsFieldLabel('默认模式'),
              const SizedBox(height: 8),
              _ModeSelector(
                selected: app.preferences.mode,
                onSelected: (mode) {
                  app.setDefaultStudyMode(mode);
                },
              ),
              const SizedBox(height: 8),
              Text('英文只看英文字幕；中英对照；盲听先隐藏文本。', style: settingsCaptionStyle),
              const SizedBox(height: 18),
              const SettingsFieldLabel('默认速度'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  for (final speed in studySpeeds)
                    _SpeedChip(
                      speed: speed,
                      selected: app.preferences.speed == speed,
                      onTap: () {
                        app.setDefaultSpeed(speed);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '在精听页里仍可临时调整，这里只决定每次打开时的初始值。',
                style: settingsCaptionStyle,
              ),
              const SizedBox(height: 14),
              SettingsToggleRow(
                label: '默认开启逐句停顿',
                hint: '每播完一句自动暂停，按空格进入下一句（适合精听复述）',
                value: app.preferences.sentenceBySentence,
                onChanged: app.setDefaultSentenceBySentence,
              ),
              SettingsToggleRow(
                label: '默认开启自动跟随',
                hint: '播放或切换句子时，列表自动平滑滚动到当前句',
                value: app.preferences.autoFollow,
                onChanged: app.setDefaultAutoFollow,
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: app.resetPreferences,
                  icon: const Icon(Icons.restart_alt, size: 14),
                  label: const Text('恢复默认偏好'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.inkSoft,
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    textStyle: const TextStyle(fontSize: 11.5),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SettingsCard(
          icon: Icons.play_circle_outline,
          title: '播放行为',
          description: '内嵌播放器的常用操作，在精听页内随时可用。',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SettingsInfoRow('单击句子', '只播放这一句，播完自动暂停'),
              const SettingsInfoRow('单句循环', '反复播放当前句，再次点击、切句或拖动进度条关闭'),
              const SettingsInfoRow('断点续听', '自动记住上次位置、已听比例与难句收藏（★）'),
              const SettingsInfoRow('盲听分层', '点「英」先看英文原文，再点「中」对照中文'),
              const SettingsInfoRow(
                '键盘操作',
                '空格 播/停 · ↑↓ 切句 · R 重播 · L 循环 · V 显隐 · S 收藏 · [ ] 倍速',
              ),
              const SizedBox(height: 4),
              Text('字幕模式与速度的初始值在上方「学习偏好」中设置。', style: settingsCaptionStyle),
            ],
          ),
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
            SettingsCard(
              icon: Icons.folder_copy_outlined,
              title: '真题原件目录',
              description: '复盘时点击「原卷 PDF」「逐年解析 PDF」将从该目录读取对应文件。',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SettingsInfoRow(
                    '当前目录',
                    hasDir ? settings.sourcePdfDir : '未设置',
                  ),
                  SettingsInfoRow(
                    '目录状态',
                    !hasDir
                        ? '未设置（可选，如需查看本地真题 PDF 请选择目录）'
                        : (dirExists ? '已找到目录' : '目录不存在'),
                    danger: hasDir && !dirExists,
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      SoftActionButton(
                        icon: Icons.drive_folder_upload_outlined,
                        label: hasDir ? '重新选择目录' : '选择目录',
                        onTap: () async {
                          final picked = await getDirectoryPath(
                            initialDirectory: dirExists
                                ? settings.sourcePdfDir
                                : null,
                          );
                          if (picked == null || picked.trim().isEmpty) return;
                          await update(
                            settings.copyWith(sourcePdfDir: picked.trim()),
                          );
                        },
                      ),
                      SoftActionButton(
                        icon: Icons.folder_open,
                        label: '打开真题目录',
                        onTap: dirExists
                            ? () => openInExplorer(settings.sourcePdfDir)
                            : null,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SettingsCard(
              icon: Icons.quiz_outlined,
              title: '刷题默认偏好',
              description: '套卷模考、专项练习与复盘的默认行为。',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SettingsFieldLabel('默认科目'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      for (final exam in ExamType.values)
                        _ChoiceChip(
                          label: exam.displayName,
                          selected: settings.defaultExamType == exam,
                          onTap: () =>
                              update(settings.copyWith(defaultExamType: exam)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const SettingsFieldLabel('套卷默认计时方式'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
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
                  const SizedBox(height: 14),
                  const SettingsFieldLabel('文章默认字号'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      for (final entry in const [
                        (size: 14.0, label: '小 (14)'),
                        (size: 15.5, label: '中 (15.5)'),
                        (size: 17.0, label: '大 (17)'),
                      ])
                        _ChoiceChip(
                          label: entry.label,
                          selected:
                              (settings.readingFontSize - entry.size).abs() <
                              0.3,
                          onTap: () => update(
                            settings.copyWith(readingFontSize: entry.size),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SettingsToggleRow(
                    label: '专项练习默认开启点词查词',
                    hint: '套卷模考始终默认关闭查词；专项练习可按需默认开启',
                    value: settings.lookupInUnitMode,
                    onChanged: (v) =>
                        update(settings.copyWith(lookupInUnitMode: v)),
                  ),
                  SettingsToggleRow(
                    label: '交卷复盘默认开启点词查词',
                    hint: '复盘时点击文章英文单词可直接查释义并收藏到积累本',
                    value: settings.lookupInReviewMode,
                    onChanged: (v) =>
                        update(settings.copyWith(lookupInReviewMode: v)),
                  ),
                  const SizedBox(height: 10),
                  SoftActionButton(
                    icon: Icons.cleaning_services_outlined,
                    label: '清空本地 AI 解析缓存',
                    onTap: () async {
                      await practice.clearAiCache();
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('已清空本地 AI 讲题与批改缓存。'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                  ),
                ],
              ),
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
    this.onClose,
  });

  final String title;
  final String? subtitle;
  final double horizontalPadding;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        16,
        onClose != null ? 14 : horizontalPadding,
        12,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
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
                      color: AppColors.ink,
                    ),
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: TextStyle(fontSize: 11.5, color: AppColors.muted),
                  ),
                ],
              ],
            ),
          ),
          if (onClose != null)
            Tooltip(
              message: '关闭 (Esc)',
              child: IconButton(
                key: const ValueKey('settings-close-button'),
                onPressed: onClose,
                icon: Icon(Icons.close, size: 17, color: AppColors.muted),
                constraints: const BoxConstraints.tightFor(
                  width: 32,
                  height: 32,
                ),
                padding: EdgeInsets.zero,
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  hoverColor: AppColors.hover,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CurrentThemeSummaryCard extends StatelessWidget {
  const _CurrentThemeSummaryCard({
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '当前界面风格',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          '自定义应用的亮暗配色与护眼画布',
          style: TextStyle(fontSize: 11.5, color: AppColors.muted),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.panelTint,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.cardBorder),
          ),
          child: Row(
            children: [
              SizedBox(width: 82, child: _ThemeStylePreview(palette: palette)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          style.label,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.panel,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: AppColors.cardBorder),
                          ),
                          child: Text(
                            style.isDark ? '暗色' : '亮色',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: AppColors.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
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
                onTap: onChangeTheme,
              ),
            ],
          ),
        ),
      ],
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
        const SettingsFieldLabel('转写模型'),
        const SizedBox(height: 8),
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
        const SizedBox(height: 6),
        Text(whisperDescription, style: settingsCaptionStyle),
        const SizedBox(height: 18),
        Row(
          children: [
            const SettingsFieldLabel('翻译服务'),
            const Spacer(),
            TextButton.icon(
              onPressed: () => showAiProviderManager(context),
              icon: const Icon(Icons.tune, size: 14),
              label: const Text('管理服务'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.greenDeep,
                minimumSize: Size.zero,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                textStyle: const TextStyle(fontSize: 11.5),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (providers.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.logBg,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: AppColors.border),
            ),
            child: Text(
              '还没有翻译服务。点击「管理服务」添加一个 OpenAI 兼容接口，'
              '或者在生成时开启「跳过翻译」只出英文。',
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
                  description: '${provider.model} · ${provider.baseUrl}',
                ),
            ],
            onSelected: selectProvider,
          ),
          if (active != null) ...[
            const SizedBox(height: 6),
            Text(
              '${active.model} · ${active.baseUrl}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: settingsCaptionStyle,
            ),
            const SizedBox(height: 3),
            Text(
              active.hasKey
                  ? '密钥已配置（保存在 Windows 安全存储，不会显示）。'
                  : active.isLocal
                  ? '本地服务可留空密钥。'
                  : '未配置密钥，翻译调用会失败。',
              style: settingsCaptionStyle.copyWith(
                color: active.hasKey || active.isLocal
                    ? AppColors.muted
                    : AppColors.danger,
              ),
            ),
          ],
        ],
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
                fontSize: 11,
                height: 1.5,
                color: AppColors.danger,
              ),
            ),
          ),
          TextButton(
            onPressed: app.reloadAiModels,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.danger,
              minimumSize: Size.zero,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              textStyle: const TextStyle(fontSize: 11),
            ),
            child: const Text('重试'),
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
      constraints: const BoxConstraints(minWidth: 280, maxWidth: 520),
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
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: item.value == value
                                ? AppColors.ink
                                : AppColors.inkSoft,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.description,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ];
      },
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: enabled ? AppColors.panel : AppColors.logBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                display,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: enabled ? AppColors.inkSoft : AppColors.muted,
                ),
              ),
            ),
            Icon(Icons.expand_more, size: 14, color: AppColors.muted),
          ],
        ),
      ),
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
                        fontSize: 11,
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
            padding: const EdgeInsets.fromLTRB(10, 2, 10, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final item in _primarySections) ...[
                  _SettingsNavTile(
                    key: ValueKey('settings-nav-${item.name}'),
                    section: item,
                    selected: !searching && item == section,
                    onTap: () => onSelect(item),
                  ),
                  const SizedBox(height: 2),
                ],
                const SizedBox(height: 10),
                Divider(height: 1, color: AppColors.cardBorder),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
                  child: Text(
                    '学习模块',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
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
      ],
    );
  }
}

class _SettingsSearchField extends StatefulWidget {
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
  State<_SettingsSearchField> createState() => _SettingsSearchFieldState();
}

class _SettingsSearchFieldState extends State<_SettingsSearchField> {
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focused = widget.focusNode.hasFocus;
    widget.focusNode.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(covariant _SettingsSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.focusNode, widget.focusNode)) {
      oldWidget.focusNode.removeListener(_onFocusChange);
      _focused = widget.focusNode.hasFocus;
      widget.focusNode.addListener(_onFocusChange);
    }
  }

  void _onFocusChange() {
    if (_focused != widget.focusNode.hasFocus) {
      setState(() => _focused = widget.focusNode.hasFocus);
    }
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocusChange);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasText = widget.controller.text.isNotEmpty;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      height: 34,
      padding: const EdgeInsets.only(left: 9, right: 4),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: _focused ? AppColors.focusRing : AppColors.border,
          width: _focused ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.search,
            size: 14.5,
            color: _focused ? AppColors.greenDeep : AppColors.muted,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: TextField(
              key: const ValueKey('settings-search-field'),
              focusNode: widget.focusNode,
              controller: widget.controller,
              onChanged: widget.onChanged,
              cursorColor: AppColors.greenDeep,
              cursorHeight: 13.5,
              style: TextStyle(fontSize: 12, color: AppColors.ink),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintText: '搜索设置...',
                hintStyle: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ),
          ),
          if (hasText)
            Semantics(
              button: true,
              label: '清除搜索',
              child: InkWell(
                key: const ValueKey('settings-search-clear'),
                borderRadius: BorderRadius.circular(5),
                onTap: widget.onClear,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(Icons.close, size: 13, color: AppColors.muted),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SettingsNavTile extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: section.label,
      child: Material(
        color: selected ? AppColors.navActive : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          hoverColor: AppColors.hover,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Icon(
                  section.icon,
                  size: 16,
                  color: selected ? AppColors.ink : AppColors.inkSoft,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    section.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: selected ? AppColors.ink : AppColors.inkSoft,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
              ],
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
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          hoverColor: AppColors.hover,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: selected ? AppColors.greenSoft : AppColors.panel,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: selected ? AppColors.greenBorder : AppColors.cardBorder,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected ? AppColors.greenDeep : AppColors.inkSoft,
              ),
            ),
          ),
        ),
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
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.logBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final mode in StudyMode.values)
            _ModeButton(
              mode: mode,
              selected: mode == selected,
              onTap: () => onSelected(mode),
            ),
        ],
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final StudyMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: mode.label,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(7),
        child: InkWell(
          borderRadius: BorderRadius.circular(7),
          hoverColor: AppColors.hover,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: selected ? AppColors.accent : Colors.transparent,
              borderRadius: BorderRadius.circular(7),
            ),
            child: Text(
              mode.label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                color: selected ? AppColors.onAccent : AppColors.inkSoft,
              ),
            ),
          ),
        ),
      ),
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
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          hoverColor: AppColors.hover,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: selected ? AppColors.greenSoft : AppColors.panel,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: selected ? AppColors.greenBorder : AppColors.cardBorder,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected ? AppColors.greenDeep : AppColors.inkSoft,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({required this.keys, required this.label});

  final List<String> keys;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final key in keys) _KeyCap(key),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(fontSize: 11.5, color: AppColors.inkSoft),
        ),
      ],
    );
  }
}

class _KeyCap extends StatelessWidget {
  const _KeyCap(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(right: 3),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 10, color: AppColors.inkSoft),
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

class _ThemeStyleTile extends StatelessWidget {
  const _ThemeStyleTile({
    required this.style,
    required this.selected,
    required this.onTap,
  });

  final AppThemeStyle style;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final preview = style.palette;
    return Semantics(
      button: true,
      selected: selected,
      label: '${style.label}，${style.isDark ? '暗色' : '亮色'}，${style.description}',
      child: Material(
        key: ValueKey('theme-style-${style.name}'),
        color: selected ? AppColors.greenSoft : AppColors.panelTint,
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          hoverColor: AppColors.hover.withValues(alpha: 0.7),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: selected ? AppColors.greenBorder : AppColors.border,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ThemeStylePreview(palette: preview),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text(
                      style.label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: selected ? AppColors.greenDeep : AppColors.ink,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.panel,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: AppColors.cardBorder),
                      ),
                      child: Text(
                        style.isDark ? '暗色' : '亮色',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (selected)
                      Icon(
                        Icons.check_circle_rounded,
                        size: 16,
                        color: AppColors.greenDeep,
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  style.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.45,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ThemeStylePreview extends StatelessWidget {
  const _ThemeStylePreview({required this.palette});

  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 54,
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
