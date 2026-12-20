import 'package:material_ui/material_ui.dart';

/// 管理精读栏显隐、页签、当前段落与拖拽宽度。
class ReaderToolsPanelController extends ChangeNotifier {
  ReaderToolsPanelController({
    required double initialWidth,
    required this.persistWidth,
  }) : _width = initialWidth;

  final Future<void> Function(double width) persistWidth;
  double _width;
  bool _showTools = false;
  double? _dragWidth;
  double _startWidth = 380;
  double _startX = 0;
  int _visibleParagraphIndex = 0;
  List<int> _selectedParagraphs = const [];
  int _tabIndex = 0;

  bool get showTools => _showTools;
  double? get dragWidth => _dragWidth;
  double get panelWidth => _dragWidth ?? _width;
  List<int> get selectedParagraphs => _selectedParagraphs;
  bool get isPinned => _selectedParagraphs.isNotEmpty;
  int get focusedParagraphIndex => _selectedParagraphs.isEmpty
      ? _visibleParagraphIndex
      : _selectedParagraphs.first;
  int get tabIndex => _tabIndex;

  void toggle() {
    _showTools = !_showTools;
    notifyListeners();
  }

  void open(int paragraphIndex) {
    _selectedParagraphs = [
      paragraphIndex,
      ..._selectedParagraphs.where((i) => i != paragraphIndex),
    ];
    _tabIndex = 0;
    _showTools = true;
    notifyListeners();
  }

  void removeParagraph(int index) {
    _selectedParagraphs = _selectedParagraphs.where((i) => i != index).toList();
    notifyListeners();
  }

  void pinCurrent() {
    _selectedParagraphs = [_visibleParagraphIndex];
    notifyListeners();
  }

  void unpinAll() {
    if (_selectedParagraphs.isEmpty) return;
    _selectedParagraphs = const [];
    notifyListeners();
  }

  int? stepParagraph(int delta, int totalParagraphs) {
    if (totalParagraphs <= 0) return null;
    final current = focusedParagraphIndex;
    final target = (current + delta).clamp(0, totalParagraphs - 1);
    if (target == current) return null;
    _visibleParagraphIndex = target;
    if (_selectedParagraphs.length == 1) {
      _selectedParagraphs = [target];
    } else if (_selectedParagraphs.length > 1) {
      _selectedParagraphs = [
        target,
        ..._selectedParagraphs.where((i) => i != target),
      ];
    }
    notifyListeners();
    return target;
  }

  void close() {
    _showTools = false;
    notifyListeners();
  }

  void setTab(int index) {
    if (_tabIndex == index) return;
    _tabIndex = index;
    notifyListeners();
  }

  void resetFocus() {
    _visibleParagraphIndex = 0;
    _selectedParagraphs = const [];
    notifyListeners();
  }

  void updateFocusedParagraph(int index, {required bool notify}) {
    if (_visibleParagraphIndex == index) return;
    _visibleParagraphIndex = index;
    if (notify && _selectedParagraphs.isEmpty) notifyListeners();
  }

  void onResizeStart(DragStartDetails details) {
    _startWidth = _width;
    _startX = details.globalPosition.dx;
  }

  void onResizeUpdate(DragUpdateDetails details) {
    _dragWidth = (_startWidth - (details.globalPosition.dx - _startX))
        .clamp(300.0, 560.0)
        .toDouble();
    notifyListeners();
  }

  Future<void> onResizeEnd(DragEndDetails details) async {
    final width = _dragWidth;
    _dragWidth = null;
    if (width == null) return;
    _width = width;
    notifyListeners();
    await persistWidth(width);
  }
}
