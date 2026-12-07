import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../reader_colors.dart';

class ReaderSearchBar extends StatelessWidget {
  const ReaderSearchBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.colors,
    required this.query,
    required this.matchCount,
    required this.currentMatch,
    required this.onChanged,
    required this.onClose,
    required this.onPrevious,
    required this.onNext,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ReaderColors colors;
  final String query;
  final int matchCount;
  final int currentMatch;
  final ValueChanged<String> onChanged;
  final VoidCallback onClose;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final countText = query.isEmpty
        ? 'Ctrl+F'
        : matchCount == 0
        ? '无匹配'
        : '${currentMatch + 1} / $matchCount 处';
    return Material(
      color: colors.panel,
      elevation: 6,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          children: [
            Icon(Icons.search, size: 18, color: colors.muted),
            const SizedBox(width: 8),
            Expanded(
              child: Focus(
                onKeyEvent: (node, event) {
                  if (event is KeyDownEvent &&
                      event.logicalKey == LogicalKeyboardKey.enter) {
                    if (HardwareKeyboard.instance.isShiftPressed) {
                      onPrevious();
                    } else {
                      onNext();
                    }
                    return KeyEventResult.handled;
                  }
                  return KeyEventResult.ignored;
                },
                child: TextField(
                  key: const ValueKey('reading-search-field'),
                  controller: controller,
                  focusNode: focusNode,
                  onChanged: onChanged,
                  onSubmitted: (_) => onNext(),
                  textInputAction: TextInputAction.search,
                  style: TextStyle(fontSize: 13, color: colors.text),
                  cursorColor: colors.accent,
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: '在本篇中搜索…',
                    hintStyle: TextStyle(fontSize: 13, color: colors.muted),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              countText,
              style: TextStyle(fontSize: 11, color: colors.muted),
            ),
            IconButton(
              tooltip: '上一个匹配',
              onPressed: matchCount == 0 ? null : onPrevious,
              icon: Icon(
                Icons.keyboard_arrow_up,
                size: 18,
                color: colors.secondary,
              ),
            ),
            IconButton(
              tooltip: '下一个匹配',
              onPressed: matchCount == 0 ? null : onNext,
              icon: Icon(
                Icons.keyboard_arrow_down,
                size: 18,
                color: colors.secondary,
              ),
            ),
            IconButton(
              tooltip: '关闭搜索 (Esc)',
              onPressed: onClose,
              icon: Icon(Icons.close, size: 18, color: colors.secondary),
            ),
          ],
        ),
      ),
    );
  }
}
