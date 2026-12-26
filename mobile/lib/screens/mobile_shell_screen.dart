import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../state/mobile_app_state.dart';
import '../theme/mobile_theme.dart';
import '../widgets/mini_player_bar.dart';
import '../widgets/word_lookup_sheet.dart';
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
  int _tabIndex = 0;
  DateTime? _lastBackPressedAt;
  MobileAppState? _appState;
  bool _handlingProcessText = false;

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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _appState = context.read<MobileAppState>();
      _appState!.addListener(_checkPendingProcessText);
      _checkPendingProcessText();
    });
  }

  @override
  void dispose() {
    _appState?.removeListener(_checkPendingProcessText);
    WidgetsBinding.instance.removeObserver(this);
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

  void _checkPendingProcessText() {
    if (!mounted || _handlingProcessText) return;
    final lookupText = _appState?.consumePendingProcessText();
    if (lookupText != null) {
      _handlingProcessText = true;
      _openLookupFromProcessText(lookupText).whenComplete(() {
        _handlingProcessText = false;
        if (mounted && _appState?.pendingProcessText != null) {
          _checkPendingProcessText();
        }
      });
    }
  }

  Future<void> _openLookupFromProcessText(String text) async {
    if (!mounted) return;
    final cleaned = text.trim();
    if (cleaned.isEmpty) return;
    await showWordLookupSheet(
      context: context,
      word: cleaned,
      sourceType: 'manual',
      sourceTitle: '系统划词查词',
    );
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
    final dueVocabCount =
        context.select<MobileAppState, int>((s) => s.dueVocabCount);
    Widget vocabIcon(IconData icon) {
      if (dueVocabCount <= 0) return Icon(icon);
      return Badge(
        label: Text(dueVocabCount > 99 ? '99+' : '$dueVocabCount'),
        child: Icon(icon),
      );
    }

    final stack = IndexedStack(
      index: _tabIndex,
      children: [
        for (var i = 0; i < _pages.length; i++)
          RepaintBoundary(
            child: TickerMode(
              enabled: i == _tabIndex,
              child: _pages[i],
            ),
          ),
      ],
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _handlePopInvoked,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 840;
          if (isWide) {
            return Scaffold(
              body: Row(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: palette.panel,
                      border: Border(
                        right: BorderSide(color: palette.cardBorder),
                      ),
                    ),
                    child: SafeArea(
                      right: false,
                      child: NavigationRail(
                        backgroundColor: palette.panel,
                        selectedIndex: _tabIndex,
                        onDestinationSelected: (i) =>
                            setState(() => _tabIndex = i),
                        labelType: NavigationRailLabelType.all,
                        destinations: [
                          const NavigationRailDestination(
                            icon: Icon(Icons.headphones_outlined),
                            selectedIcon: Icon(Icons.headphones),
                            label: Text('精听'),
                          ),
                          const NavigationRailDestination(
                            icon: Icon(Icons.menu_book_outlined),
                            selectedIcon: Icon(Icons.menu_book),
                            label: Text('精读'),
                          ),
                          NavigationRailDestination(
                            icon: vocabIcon(Icons.bookmark_border),
                            selectedIcon: vocabIcon(Icons.bookmark),
                            label: const Text('生词'),
                          ),
                          const NavigationRailDestination(
                            icon: Icon(Icons.person_outline),
                            selectedIcon: Icon(Icons.person),
                            label: Text('我的'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        Expanded(child: stack),
                        const MiniPlayerBar(),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }

          return Scaffold(
            body: stack,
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
                    destinations: [
                      const NavigationDestination(
                        icon: Icon(Icons.headphones_outlined),
                        selectedIcon: Icon(Icons.headphones),
                        label: '精听',
                      ),
                      const NavigationDestination(
                        icon: Icon(Icons.menu_book_outlined),
                        selectedIcon: Icon(Icons.menu_book),
                        label: '精读',
                      ),
                      NavigationDestination(
                        icon: vocabIcon(Icons.bookmark_border),
                        selectedIcon: vocabIcon(Icons.bookmark),
                        label: '生词',
                      ),
                      const NavigationDestination(
                        icon: Icon(Icons.person_outline),
                        selectedIcon: Icon(Icons.person),
                        label: '我的',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
