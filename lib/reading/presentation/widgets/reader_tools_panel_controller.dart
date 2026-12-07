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
  int _focusedParagraphIndex = 0;
  int _tabIndex = 0;

  bool get showTools => _showTools;
  double? get dragWidth => _dragWidth;
  double get panelWidth => _dragWidth ?? _width;
  int get focusedParagraphIndex => _focusedParagraphIndex;
  int get tabIndex => _tabIndex;

  void toggle() {
    _showTools = !_showTools;
    notifyListeners();
  }

  void open(int paragraphIndex) {
    _focusedParagraphIndex = paragraphIndex;
    _tabIndex = 0;
    _showTools = true;
    notifyListeners();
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
    _focusedParagraphIndex = 0;
    notifyListeners();
  }

  void updateFocusedParagraph(int index, {required bool notify}) {
    if (_focusedParagraphIndex == index) return;
    _focusedParagraphIndex = index;
    if (notify) notifyListeners();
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
    notifyListeners();
    if (width == null) return;
    _width = width;
    await persistWidth(width);
  }
}
