// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../theme/mobile_theme.dart';
import '../widgets/mini_player_bar.dart';
import 'listening_tab.dart';
import 'profile_tab.dart';
import 'reading_tab.dart';
import 'vocab_tab.dart';

class MobileShellScreen extends StatefulWidget {
  const MobileShellScreen({super.key});

  @override
  State<MobileShellScreen> createState() => _MobileShellScreenState();
}

class _MobileShellScreenState extends State<MobileShellScreen> {
  int _tabIndex = 0;

  static const _pages = [
    ListeningTab(),
    ReadingTab(),
    VocabTab(),
    ProfileTab(),
  ];

  @override
  Widget build(BuildContext context) {
    final palette = MobileAppPalette.of(context);
    return Scaffold(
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
    );
  }
}
