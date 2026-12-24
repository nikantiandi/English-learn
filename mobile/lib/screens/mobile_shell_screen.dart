import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/mobile_app_state.dart';
import '../theme/mobile_theme.dart';
import '../widgets/mini_player_bar.dart';
import 'article_reader_screen.dart';
import 'import_article_sheet.dart';
import 'listening_tab.dart';
import 'profile_tab.dart';
import 'reading_tab.dart';
import 'vocab_tab.dart';

class MobileShellScreen extends StatefulWidget {
  const MobileShellScreen({super.key});

  @override
  State<MobileShellScreen> createState() => _MobileShellScreenState();
}

class _MobileShellScreenState extends State<MobileShellScreen>
    with WidgetsBindingObserver {
  static const _shareChannel = MethodChannel('com.englishlearn.mobile/share');
  int _tabIndex = 0;
  DateTime? _lastBackPressedAt;

  static const _pages = [
    ListeningTab(),
    ReadingTab(),
    VocabTab(),
    ProfileTab(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _shareChannel.setMethodCallHandler(_handleShareCall);
    WidgetsBinding.instance.addPostFrameCallback((_) => _consumeInitialShare());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _shareChannel.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.resumed) {
      context.read<MobileAppState>().scheduleAutoSync();
    }
  }

  Future<void> _consumeInitialShare() async {
    try {
      final raw = await _shareChannel.invokeMethod<dynamic>(
        'consumeInitialSharedText',
      );
      if (!mounted || raw is! Map) return;
      final text = (raw['text'] as String?)?.trim() ?? '';
      final subject = (raw['subject'] as String?)?.trim() ?? '';
      if (text.isNotEmpty) {
        _openImportFromShare(text, subject: subject);
      }
    } catch (_) {}
  }

  Future<void> _handleShareCall(MethodCall call) async {
    if (call.method != 'onSharedText' || !mounted) return;
    final raw = call.arguments;
    if (raw is! Map) return;
    final text = (raw['text'] as String?)?.trim() ?? '';
    final subject = (raw['subject'] as String?)?.trim() ?? '';
    if (text.isNotEmpty) {
      _openImportFromShare(text, subject: subject);
    }
  }

  Future<void> _openImportFromShare(
    String sharedText, {
    String subject = '',
  }) async {
    if (!mounted) return;
    setState(() => _tabIndex = 1);
    final urlMatch = RegExp(r'https?://\S+').firstMatch(sharedText);
    final isUrlShare = urlMatch != null &&
        sharedText.trim().length <= urlMatch.group(0)!.length + 80;
    final created = await showModalBottomSheet<MobileReadingArticle>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => ImportArticleSheet(
        initialUrl: isUrlShare ? urlMatch.group(0) : null,
        initialText: isUrlShare ? null : sharedText,
        initialTitle: subject.isNotEmpty ? subject : null,
      ),
    );
    if (created != null && mounted) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ArticleReaderScreen(article: created),
        ),
      );
    }
  }

  void _handlePopInvoked(bool didPop, Object? _) {
    if (didPop) return;
    if (_tabIndex != 0) {
      setState(() => _tabIndex = 0);
      return;
    }
    final now = DateTime.now();
    if (_lastBackPressedAt != null &&
        now.difference(_lastBackPressedAt!) < const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _lastBackPressedAt = now;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      const SnackBar(
        duration: Duration(seconds: 2),
        content: Text('再按一次返回键退出应用'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = MobileAppPalette.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _handlePopInvoked,
      child: Scaffold(
        body: IndexedStack(index: _tabIndex, children: _pages),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const MiniPlayerBar(),
            DecoratedBox(
              decoration: BoxDecoration(
                color: palette.panel,
                border: Border(top: BorderSide(color: palette.cardBorder)),
              ),
              child: NavigationBar(
                selectedIndex: _tabIndex,
                onDestinationSelected: (i) => setState(() => _tabIndex = i),
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.headphones_outlined),
                    selectedIcon: Icon(Icons.headphones),
                    label: '精听',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.menu_book_outlined),
                    selectedIcon: Icon(Icons.menu_book),
                    label: '精读',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.bookmark_border),
                    selectedIcon: Icon(Icons.bookmark),
                    label: '生词',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.person_outline),
                    selectedIcon: Icon(Icons.person),
                    label: '我的',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
