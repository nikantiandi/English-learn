import 'package:material_ui/material_ui.dart';

import 'reader_navigation.dart';
import 'reader_toc_panel.dart';

/// 管理篇内搜索状态、命中实例与文章目录，主屏只消费状态和动作。
class ReaderNavigationController extends ChangeNotifier {
  ReaderNavigationController({
    required List<String> paragraphs,
    required this.scrollToParagraph,
    required this.closeLookup,
    required this.requestReaderFocus,
  }) : _paragraphs = List<String>.unmodifiable(paragraphs),
       _tocEntries = buildReaderTocEntries(paragraphs);

  List<String> _paragraphs;
  final ValueChanged<int> scrollToParagraph;
  final VoidCallback closeLookup;
  final VoidCallback requestReaderFocus;
  final searchController = TextEditingController();
  final searchFocusNode = FocusNode(debugLabel: 'reader-search');

  bool _showSearch = false;
  String _query = '';
  List<ReaderSearchMatch> _matches = const [];
  int _matchIndex = 0;
  late List<ReaderTocEntry> _tocEntries;

  bool get showSearch => _showSearch;
  String get query => _query;
  List<ReaderSearchMatch> get matches => _matches;
  int get matchIndex => _matchIndex;
  List<ReaderTocEntry> get tocEntries => _tocEntries;

  void updateParagraphs(List<String> paragraphs) {
    _paragraphs = List<String>.unmodifiable(paragraphs);
    _tocEntries = buildReaderTocEntries(paragraphs);
    _showSearch = false;
    _query = '';
    searchController.clear();
    _matches = const [];
    _matchIndex = 0;
  }

  void openSearch() {
    closeLookup();
    _showSearch = true;
    _query = '';
    searchController.clear();
    _matches = const [];
    _matchIndex = 0;
    notifyListeners();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      searchFocusNode.requestFocus();
    });
  }

  void closeSearch() {
    searchFocusNode.unfocus();
    _showSearch = false;
    _query = '';
    searchController.clear();
    _matches = const [];
    _matchIndex = 0;
    notifyListeners();
    requestReaderFocus();
  }

  void onSearchChanged(String value) {
    final query = value.trim();
    final matches = findReaderSearchMatches(_paragraphs, query);
    _query = query;
    _matches = matches;
    _matchIndex = 0;
    notifyListeners();
    if (matches.isNotEmpty) {
      scrollToParagraph(matches.first.paragraphIndex);
    }
  }

  void jump(int delta) {
    if (_matches.isEmpty) return;
    _matchIndex = (_matchIndex + delta) % _matches.length;
    notifyListeners();
    scrollToParagraph(_matches[_matchIndex].paragraphIndex);
  }

  Future<void> openToc(BuildContext context) async {
    if (_tocEntries.isEmpty) return;
    await showReaderTocPanel(context, _tocEntries, (paragraphIndex) {
      Navigator.of(context).pop();
      scrollToParagraph(paragraphIndex);
    });
  }

  @override
  void dispose() {
    searchController.dispose();
    searchFocusNode.dispose();
    super.dispose();
  }
}
