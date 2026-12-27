import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/practice/application/practice_controller.dart';
import 'package:bilisub_studio/practice/data/database.dart';
import 'package:bilisub_studio/practice/data/kaoyan_asset_repository.dart';
import 'package:bilisub_studio/practice/domain/clock.dart';
import 'package:bilisub_studio/practice/domain/models.dart';
import 'package:bilisub_studio/practice/services/pdf_launcher_service.dart';
import 'package:bilisub_studio/practice/services/practice_ai_service.dart';
import 'package:bilisub_studio/screens/settings_view.dart';
import 'package:bilisub_studio/services/download_settings_store.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/ui_primitives.dart';
import 'package:drift/native.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class _FakeDownloadSettingsStore implements DownloadSettingsStore {
  _FakeDownloadSettingsStore([this.current = const DownloadSettings()]);

  DownloadSettings current;
  final List<DownloadSettings> saved = [];

  @override
  Future<DownloadSettings> load() async => current;

  @override
  Future<DownloadSettings> save(DownloadSettings settings) async {
    if (settings.proxyMode == ProxyMode.custom &&
        settings.proxyUrl.trim().isEmpty) {
      throw DownloadSettingsStoreException('自定义代理地址不能为空');
    }
    if (settings.cookieMode == CookieMode.file &&
        settings.cookieFile.trim().isEmpty) {
      throw DownloadSettingsStoreException('请选择 cookies.txt 文件');
    }
    current = settings;
    saved.add(settings);
    return current;
  }
}

AppState _makeState(_FakeDownloadSettingsStore store) {
  const config = AppConfig(
    bilisubRoot: r'D:\__nonexistent_bilisub_for_test__',
    outputDir: r'D:\__nonexistent_bilisub_for_test__\output',
    whisperModel: 'large-v3',
    chatModel: 'deepseek-chat',
  );
  final state = AppState(config, downloadSettingsStore: store);
  state.downloadSettings = store.current;
  state.aiModels = const AiModelSettings(
    whisperModel: 'large-v3',
    providers: [
      AiProvider(
        id: 'deepseek',
        name: 'DeepSeek',
        baseUrl: 'https://api.deepseek.com',
        model: 'deepseek-chat',
        hasKey: true,
      ),
    ],
    activeProviderId: 'deepseek',
  );
  state.libraryLoading = false;
  state.checkInsLoading = false;
  return state;
}

class _MemoryPracticeAssets implements KaoyanAssetRepository {
  @override
  Future<KaoyanManifest> loadManifest() async => KaoyanManifest(
    schemaVersion: 1,
    generatedAt: DateTime.utc(2026, 12, 1),
    papers: const [],
  );

  @override
  Future<ExamPaper> loadPaper(String paperAssetPath) =>
      Future.error(UnimplementedError());
}

class _MemoryPracticeAi implements PracticeAiService {
  @override
  Future<String> activeModelName() async => 'mock';

  @override
  Future<PracticeAiResponse> explainObjective(
    ObjectiveExplainRequest r, {
    void Function(String partial)? onPartial,
  }) => Future.error(UnimplementedError());

  @override
  Future<PracticeAiResponse> gradeSubjective(SubjectiveGradeRequest r) =>
      Future.error(UnimplementedError());

  @override
  void dispose() {}
}

class _MemoryPdfLauncher implements PdfLauncherService {
  @override
  bool existsPdf({
    required String sourceRootDir,
    required String relativePath,
  }) => false;

  @override
  Future<PdfLaunchResult> openPdf({
    required String sourceRootDir,
    required String relativePath,
  }) async => const PdfLaunchResult(opened: false);
}

Widget _wrap(AppState state, Widget child, {PracticeController? practice}) {
  final practiceController =
      practice ??
      (PracticeController(
        db: PracticeDatabase(NativeDatabase.memory()),
        assets: _MemoryPracticeAssets(),
        aiService: _MemoryPracticeAi(),
        pdfLauncher: _MemoryPdfLauncher(),
        clock: FixedPracticeClock(DateTime.utc(2026, 12, 1, 9)),
      )..init());
  if (practice == null) addTearDown(practiceController.dispose);
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AppState>.value(value: state),
      ChangeNotifierProvider<PracticeController>.value(
        value: practiceController,
      ),
    ],
    child: Selector<AppState, AppThemeStyle>(
      selector: (_, app) => app.themeStyle,
      builder: (_, themeStyle, _) => MaterialApp(
        theme: buildAppTheme(themeStyle),
        themeAnimationDuration: Duration.zero,
        home: Scaffold(body: child),
      ),
    ),
  );
}

void main() {
  testWidgets('在基础设置中展示下载与网络卡片并支持切换代理模式与国内直连', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final store = _FakeDownloadSettingsStore();
    final state = _makeState(store);
    await tester.pumpWidget(
      _wrap(
        state,
        const SettingsView(initialSection: SettingsSection.network),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('下载与网络'), findsWidgets);
    expect(
      find.byKey(const ValueKey('network-bypass-cn-switch')),
      findsOneWidget,
    );

    await tester.ensureVisible(
      find.byKey(const ValueKey('network-proxy-mode-custom')),
    );
    await tester.tap(find.byKey(const ValueKey('network-proxy-mode-custom')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('network-proxy-url-field')),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const ValueKey('network-proxy-url-field')),
      'http://127.0.0.1:7890',
    );
    await tester.tap(find.byKey(const ValueKey('network-proxy-save')));
    await tester.pumpAndSettle();

    expect(store.current.proxyMode, ProxyMode.custom);
    expect(store.current.proxyUrl, 'http://127.0.0.1:7890');

    await tester.ensureVisible(
      find.byKey(const ValueKey('network-bypass-cn-switch')),
    );
    await tester.tap(find.byKey(const ValueKey('network-bypass-cn-switch')));
    await tester.pumpAndSettle();
    expect(store.current.bypassCnDirect, isFalse);

    await tester.ensureVisible(
      find.byKey(const ValueKey('network-proxy-mode-none')),
    );
    await tester.tap(find.byKey(const ValueKey('network-proxy-mode-none')));
    await tester.pumpAndSettle();
    expect(store.current.proxyMode, ProxyMode.none);
    expect(
      find.byKey(const ValueKey('network-bypass-cn-switch')),
      findsNothing,
    );
  });

  testWidgets('带凭据的代理显示已保存代理认证提示', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final store = _FakeDownloadSettingsStore(
      const DownloadSettings(
        proxyMode: ProxyMode.custom,
        proxyUrl: 'http://127.0.0.1:7890',
        hasProxyAuth: true,
      ),
    );
    final state = _makeState(store);
    await tester.pumpWidget(
      _wrap(
        state,
        const SettingsView(initialSection: SettingsSection.network),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('已保存代理认证'), findsOneWidget);
  });

  testWidgets('支持切换浏览器 Cookie 与选择 cookies.txt 文件', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final store = _FakeDownloadSettingsStore();
    final state = _makeState(store);
    await tester.pumpWidget(
      _wrap(
        state,
        SettingsView(
          initialSection: SettingsSection.network,
          onPickCookieFile: () async => XFile(r'D:\cookies.txt'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.byKey(const ValueKey('network-cookie-mode-browser')),
    );
    await tester.tap(find.byKey(const ValueKey('network-cookie-mode-browser')));
    await tester.pumpAndSettle();
    expect(store.current.cookieMode, CookieMode.browser);

    await tester.ensureVisible(
      find.byKey(const ValueKey('network-cookie-browser-firefox')),
    );
    await tester.tap(
      find.byKey(const ValueKey('network-cookie-browser-firefox')),
    );
    await tester.pumpAndSettle();
    expect(store.current.cookieBrowser, 'firefox');
    expect(find.textContaining('Firefox'), findsWidgets);

    await tester.ensureVisible(
      find.byKey(const ValueKey('network-cookie-mode-file')),
    );
    await tester.tap(find.byKey(const ValueKey('network-cookie-mode-file')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.byKey(const ValueKey('network-cookie-file-pick')),
    );
    await tester.tap(find.byKey(const ValueKey('network-cookie-file-pick')));
    await tester.pumpAndSettle();

    expect(store.current.cookieMode, CookieMode.file);
    expect(store.current.cookieFile, r'D:\cookies.txt');
  });

  testWidgets('异步加载或重载网络配置后，代理与 Cookie 分段按钮同步更新且不覆盖未保存代理输入', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final store = _FakeDownloadSettingsStore(
      const DownloadSettings(
        proxyMode: ProxyMode.custom,
        proxyUrl: 'http://127.0.0.1:7890',
        cookieMode: CookieMode.browser,
        cookieBrowser: 'firefox',
      ),
    );
    final state = _makeState(store);
    // 模拟界面先于配置异步加载完成挂载（仍处于初始默认值）
    state.downloadSettings = const DownloadSettings();

    await tester.pumpWidget(
      _wrap(
        state,
        const SettingsView(initialSection: SettingsSection.network),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('network-proxy-url-field')), findsNothing);

    // 异步加载完成后，自定义代理输入框和浏览器芯片应同步显现
    await state.reloadDownloadSettings();
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('network-proxy-url-field')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('network-cookie-browser-firefox')),
      findsOneWidget,
    );

    // 在代理框里输入未保存内容后切换 Cookie 浏览器，不应丢失代理框未保存文本
    await tester.enterText(
      find.byKey(const ValueKey('network-proxy-url-field')),
      'http://127.0.0.1:9999',
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('network-cookie-browser-chrome')),
    );
    await tester.tap(
      find.byKey(const ValueKey('network-cookie-browser-chrome')),
    );
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('network-proxy-url-field')),
    );
    expect(field.controller?.text, 'http://127.0.0.1:9999');
  });

  testWidgets('支持同时添加多个 cookies.txt 文件并可单独移除', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final store = _FakeDownloadSettingsStore();
    final state = _makeState(store);
    var callCount = 0;
    await tester.pumpWidget(
      _wrap(
        state,
        SettingsView(
          initialSection: SettingsSection.network,
          onPickCookieFiles: () async {
            callCount++;
            if (callCount == 1) {
              return [XFile(r'D:\douyin_cookies.txt')];
            }
            return [XFile(r'D:\youtube_cookies.txt')];
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.byKey(const ValueKey('network-cookie-mode-file')),
    );
    await tester.tap(find.byKey(const ValueKey('network-cookie-mode-file')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.byKey(const ValueKey('network-cookie-file-pick')),
    );
    await tester.tap(find.byKey(const ValueKey('network-cookie-file-pick')));
    await tester.pumpAndSettle();
    expect(store.current.cookieFiles, [r'D:\douyin_cookies.txt']);

    await tester.tap(find.byKey(const ValueKey('network-cookie-file-pick')));
    await tester.pumpAndSettle();
    expect(store.current.cookieFiles, [
      r'D:\douyin_cookies.txt',
      r'D:\youtube_cookies.txt',
    ]);

    await tester.ensureVisible(
      find.byKey(const ValueKey('network-cookie-file-remove-0')),
    );
    await tester.tap(
      find.byKey(const ValueKey('network-cookie-file-remove-0')),
    );
    await tester.pumpAndSettle();
    expect(store.current.cookieFiles, [r'D:\youtube_cookies.txt']);
  });

  testWidgets('在题目练习设置中支持修改默认科目与计时方式', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final store = _FakeDownloadSettingsStore();
    final state = _makeState(store);
    final practice = PracticeController(
      db: PracticeDatabase(NativeDatabase.memory()),
      assets: _MemoryPracticeAssets(),
      aiService: _MemoryPracticeAi(),
      pdfLauncher: _MemoryPdfLauncher(),
      clock: FixedPracticeClock(DateTime.utc(2026, 12, 1, 9)),
    );
    await practice.init();
    addTearDown(practice.dispose);

    await tester.pumpWidget(
      _wrap(state, const SettingsView(), practice: practice),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('settings-nav-practice')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('英语二'));
    await tester.pumpAndSettle();
    expect(practice.settings.defaultExamType, ExamType.english2);

    await tester.tap(find.text('正计时'));
    await tester.pumpAndSettle();
    expect(practice.settings.defaultTimerMode, TimerMode.stopwatch);
  });

  testWidgets('在界面风格设置中支持切换四种风格并立即作用于全局主题', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 960));
    addTearDown(() {
      AppColors.apply(AppThemeStyle.classic);
      return tester.binding.setSurfaceSize(null);
    });

    final store = _FakeDownloadSettingsStore();
    final state = _makeState(store);
    await tester.pumpWidget(_wrap(state, const SettingsView()));
    await tester.pumpAndSettle();

    // 从常规页的当前风格预览卡片点击「切换风格」进入界面风格页
    expect(find.text('当前界面风格'), findsOneWidget);
    await tester.tap(find.text('切换风格'));
    await tester.pumpAndSettle();

    expect(find.text('界面风格'), findsWidgets);
    expect(find.text('经典原色'), findsOneWidget);
    expect(find.text('松纸亮色'), findsOneWidget);
    expect(find.text('石墨暗色'), findsOneWidget);
    expect(find.text('暖碳羊皮'), findsOneWidget);
    expect(state.themeStyle, AppThemeStyle.classic);

    await tester.tap(find.byKey(const ValueKey('theme-style-graphiteDark')));
    await tester.pumpAndSettle();
    expect(state.themeStyle, AppThemeStyle.graphiteDark);
    expect(AppColors.currentStyle, AppThemeStyle.graphiteDark);
    expect(AppColors.isDark, isTrue);
    var theme = Theme.of(tester.element(find.byType(SettingsView)));
    expect(theme.brightness, Brightness.dark);
    expect(theme.scaffoldBackgroundColor, AppPalette.graphiteDark.bg);

    await tester.tap(find.byKey(const ValueKey('theme-style-warmCharcoal')));
    await tester.pumpAndSettle();
    expect(state.themeStyle, AppThemeStyle.warmCharcoal);
    theme = Theme.of(tester.element(find.byType(SettingsView)));
    expect(theme.brightness, Brightness.dark);
    expect(theme.scaffoldBackgroundColor, AppPalette.warmCharcoal.bg);

    await tester.tap(find.byKey(const ValueKey('theme-style-pinePaper')));
    await tester.pumpAndSettle();
    expect(state.themeStyle, AppThemeStyle.pinePaper);
    theme = Theme.of(tester.element(find.byType(SettingsView)));
    expect(theme.brightness, Brightness.light);
    expect(theme.scaffoldBackgroundColor, AppPalette.pinePaper.bg);

    await tester.tap(find.byKey(const ValueKey('theme-style-classic')));
    await tester.pumpAndSettle();
    expect(state.themeStyle, AppThemeStyle.classic);
    expect(AppColors.bg, AppPalette.classic.bg);
  });

  testWidgets('支持在设置窗口左侧实时搜索设置项并跳转到对应分类', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final store = _FakeDownloadSettingsStore();
    final state = _makeState(store);
    await tester.pumpWidget(_wrap(state, const SettingsView()));
    await tester.pumpAndSettle();

    final searchField = find.byKey(const ValueKey('settings-search-field'));
    expect(searchField, findsOneWidget);

    await tester.enterText(searchField, '代理');
    await tester.pumpAndSettle();
    expect(find.text('搜索结果'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('network-proxy-mode-custom')),
      findsOneWidget,
    );

    await tester.tap(find.text('前往该分类'));
    await tester.pumpAndSettle();
    expect(state.settingsSection, SettingsSection.network);
    expect(find.text('搜索结果'), findsNothing);

    await tester.enterText(searchField, '不存在的关键词xyz');
    await tester.pumpAndSettle();
    expect(find.text('未找到与「不存在的关键词xyz」相关的设置'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('settings-search-clear')));
    await tester.pumpAndSettle();
    expect(find.text('搜索结果'), findsNothing);
  });

  testWidgets('独立设置弹窗内按 Esc 先清空搜索再关闭，且弹窗内 SnackBar 挂载在弹窗自身信使上', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final store = _FakeDownloadSettingsStore();
    final state = _makeState(store);

    await tester.pumpWidget(
      _wrap(
        state,
        Builder(
          builder: (context) => Center(
            child: FilledButton(
              key: const ValueKey('open-settings-test-btn'),
              onPressed: () => showSettingsDialog(context),
              child: const Text('打开设置'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('open-settings-test-btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-modal-window')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('settings-modal-messenger')),
      findsOneWidget,
    );

    // 在搜索框输入内容后，首次按 Esc 只清空搜索，不关闭弹窗
    final searchField = find.byKey(const ValueKey('settings-search-field'));
    await tester.tap(searchField);
    await tester.enterText(searchField, '代理');
    await tester.pumpAndSettle();
    expect(find.text('搜索结果'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-modal-window')), findsOneWidget);
    expect(find.text('搜索结果'), findsNothing);

    // 程序化切分区在有搜索词时也不应触发 build 阶段异常
    await tester.enterText(searchField, '外观');
    await tester.pumpAndSettle();
    state.openNetworkSettings();
    await tester.pumpAndSettle();
    expect(state.settingsSection, SettingsSection.network);
    expect(find.text('搜索结果'), findsNothing);

    // 弹窗内触发的 SnackBar 归属于设置弹窗内部的 ScaffoldMessenger，位于遮罩之上
    final settingsContext = tester.element(find.byType(SettingsView));
    ScaffoldMessenger.of(settingsContext).showSnackBar(
      const SnackBar(content: Text('弹窗内提示')),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('settings-modal-messenger')),
        matching: find.text('弹窗内提示'),
      ),
      findsOneWidget,
    );

    // 搜索框为空且未聚焦时再次按 Esc，关闭设置弹窗
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-modal-window')), findsNothing);
  });

  testWidgets('未注入 PracticeController 时设置导航隐藏题目练习入口且不崩溃', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final store = _FakeDownloadSettingsStore();
    final state = _makeState(store);
    state.selectSettingsSection(SettingsSection.practice);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(body: SettingsView()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('settings-nav-practice')), findsNothing);
    expect(find.byKey(const ValueKey('settings-nav-general')), findsOneWidget);
  });

  testWidgets('搜索“关于”展示关于本机工作台，题目练习默认选中 15.5 字号且未设目录时禁用打开按钮', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final store = _FakeDownloadSettingsStore();
    final state = _makeState(store);

    await tester.pumpWidget(
      _wrap(
        state,
        const SettingsView(initialSection: SettingsSection.practice),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('未设置'), findsOneWidget);
    expect(find.text('目录不存在'), findsNothing);
    final openDirBtn = tester.widget<AppButton>(
      find.ancestor(
        of: find.text('打开真题目录'),
        matching: find.byType(AppButton),
      ),
    );
    expect(openDirBtn.onPressed, isNull);

    final searchField = find.byKey(const ValueKey('settings-search-field'));
    await tester.enterText(searchField, '关于');
    await tester.pumpAndSettle();
    expect(find.text('关于本机工作台'), findsOneWidget);
    expect(find.text('打开使用说明'), findsOneWidget);
  });

  testWidgets('设置弹窗切换暗色主题时外框立即同步更新，且支持 Ctrl+F 聚焦搜索框', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 820));
    addTearDown(() {
      AppColors.apply(AppThemeStyle.classic);
      return tester.binding.setSurfaceSize(null);
    });

    final store = _FakeDownloadSettingsStore();
    final state = _makeState(store);

    await tester.pumpWidget(
      _wrap(
        state,
        Builder(
          builder: (context) => Center(
            child: FilledButton(
              key: const ValueKey('open-settings-theme-btn'),
              onPressed: () => showSettingsDialog(context),
              child: const Text('打开设置'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('open-settings-theme-btn')));
    await tester.pumpAndSettle();

    // 切到界面风格并切换至石墨暗色，验证弹窗外框 Material 背景与边框已同步到暗色色板
    await tester.tap(find.byKey(const ValueKey('settings-nav-appearance')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('theme-style-graphiteDark')));
    await tester.pumpAndSettle();

    final modalMaterial = tester.widget<Material>(
      find
          .descendant(
            of: find.byKey(const ValueKey('settings-modal-window')),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(modalMaterial.color, AppPalette.graphiteDark.panel);

    // 按 Ctrl+F 聚焦搜索框
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    final editable = tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(const ValueKey('settings-search-field')),
        matching: find.byType(EditableText),
      ),
    );
    expect(editable.focusNode.hasFocus, isTrue);
  });

  testWidgets('快捷键页区分组合键(+)与并列键(/)，听力默认重置与练习缓存清空均有反馈和保护', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final store = _FakeDownloadSettingsStore();
    final state = _makeState(store);
    final practice = PracticeController(
      db: PracticeDatabase(NativeDatabase.memory()),
      assets: _MemoryPracticeAssets(),
      aiService: _MemoryPracticeAi(),
      pdfLauncher: _MemoryPdfLauncher(),
      clock: FixedPracticeClock(DateTime.utc(2026, 12, 1, 9)),
    );
    await practice.init();
    await practice.updateSettings(
      practice.settings.copyWith(sourcePdfDir: r'D:\__nonexistent_pdf_dir__'),
    );
    addTearDown(practice.dispose);

    await tester.pumpWidget(
      _wrap(
        state,
        const SettingsView(initialSection: SettingsSection.shortcuts),
        practice: practice,
      ),
    );
    await tester.pumpAndSettle();

    // 全局组合键使用 +，精听并列单键使用 /
    expect(find.text('+'), findsWidgets);
    expect(find.text('/'), findsWidgets);

    // 听力精听：初始状态为默认，禁用恢复默认按钮；修改偏好后可恢复并弹提示
    await tester.tap(find.byKey(const ValueKey('settings-nav-listening')));
    await tester.pumpAndSettle();
    var resetBtn = tester.widget<AppButton>(
      find.byKey(const ValueKey('listening-reset-prefs')),
    );
    expect(resetBtn.onPressed, isNull);

    await tester.tap(find.text('1.25×'));
    await tester.pumpAndSettle();
    resetBtn = tester.widget<AppButton>(
      find.byKey(const ValueKey('listening-reset-prefs')),
    );
    expect(resetBtn.onPressed, isNotNull);
    await tester.tap(find.byKey(const ValueKey('listening-reset-prefs')));
    await tester.pumpAndSettle();
    expect(state.preferences.speed, 1.0);
    expect(find.text('已恢复默认听力精听偏好。'), findsOneWidget);

    // 题目练习：可清除已配置的 PDF 目录，清空 AI 缓存前弹出确认框
    await tester.tap(find.byKey(const ValueKey('settings-nav-practice')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('practice-clear-pdf-dir')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('practice-clear-pdf-dir')));
    await tester.pumpAndSettle();
    expect(practice.settings.sourcePdfDir, isEmpty);

    await tester.ensureVisible(
      find.byKey(const ValueKey('practice-clear-ai-cache')),
    );
    await tester.tap(find.byKey(const ValueKey('practice-clear-ai-cache')));
    await tester.pumpAndSettle();
    expect(find.text('清空本地 AI 解析缓存？'), findsOneWidget);
    await tester.tap(find.text('清空缓存'));
    await tester.pumpAndSettle();
    expect(find.text('已清空本地 AI 讲题与批改缓存。'), findsOneWidget);
  });

  testWidgets('常规设置提供运行后台任务时关闭最小化到托盘开关', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final store = _FakeDownloadSettingsStore();
    final state = _makeState(store);

    await tester.pumpWidget(
      _wrap(state, const SettingsView(initialSection: SettingsSection.general)),
    );
    await tester.pumpAndSettle();

    final toggle = find.byKey(const ValueKey('setting-minimize-to-tray-switch'));
    expect(toggle, findsOneWidget);
    expect(state.preferences.minimizeToTrayWhenRunning, isFalse);

    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(state.preferences.minimizeToTrayWhenRunning, isTrue);
  });
}
