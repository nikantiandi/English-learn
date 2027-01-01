import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/reading_controller.dart';
import 'reader_navigation_controller.dart';
import 'reader_overlay_coordinator.dart';

/// 处理阅读器桌面快捷键，避免主屏堆积按键分支。
void changeReaderFontSize(ReadingController controller, double delta) {
  final settings = controller.settings;
  final next = (settings.fontSize + delta).clamp(13, 24).toDouble();
  if (next == settings.fontSize) return;
  unawaited(controller.updateSettings(settings.copyWith(fontSize: next)));
}

class ReaderKeyboardController {
  const ReaderKeyboardController({
    required this.navigation,
    required this.overlayCoordinator,
    required this.currentParagraphIndex,
    required this.scrollToParagraph,
    required this.changeFontSize,
  });

  final ReaderNavigationController navigation;
  final ReaderOverlayCoordinator overlayCoordinator;
  final int Function() currentParagraphIndex;
  final ValueChanged<int> scrollToParagraph;
  final ValueChanged<double> changeFontSize;

  static ({bool isEditingText, bool isComposing}) _inspectTextFocus() {
    final primaryContext = FocusManager.instance.primaryFocus?.context;
    final editableState = primaryContext?.widget is EditableText
        ? (primaryContext is StatefulElement &&
                  primaryContext.state is EditableTextState
              ? primaryContext.state as EditableTextState
              : primaryContext?.findAncestorStateOfType<EditableTextState>())
        : primaryContext?.findAncestorStateOfType<EditableTextState>();
    final composing = editableState?.textEditingValue.composing;
    final isComposing =
        composing != null && composing.isValid && !composing.isCollapsed;
    return (isEditingText: editableState != null, isComposing: isComposing);
  }

  KeyEventResult handle(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final focusState = _inspectTextFocus();
    if (focusState.isComposing) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    final controlPressed = keyboard.isControlPressed || keyboard.isMetaPressed;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      if (overlayCoordinator.hasLookup) {
        overlayCoordinator.closeLookup();
        return KeyEventResult.handled;
      }
      if (overlayCoordinator.hasSelectionResult ||
          overlayCoordinator.hasSelectionToolbar ||
          overlayCoordinator.hasSelection) {
        overlayCoordinator.clearSelection();
        return KeyEventResult.handled;
      }
      if (overlayCoordinator.hasSavedWordHover) {
        overlayCoordinator.closeSavedWordHover();
        return KeyEventResult.handled;
      }
      if (navigation.showSearch) {
        navigation.closeSearch();
        return KeyEventResult.handled;
      }
    }
    if (controlPressed && event.logicalKey == LogicalKeyboardKey.keyF) {
      navigation.openSearch();
      return KeyEventResult.handled;
    }
    if (controlPressed &&
        (event.logicalKey == LogicalKeyboardKey.equal ||
            event.logicalKey == LogicalKeyboardKey.numpadAdd)) {
      changeFontSize(1);
      return KeyEventResult.handled;
    }
    if (controlPressed &&
        (event.logicalKey == LogicalKeyboardKey.minus ||
            event.logicalKey == LogicalKeyboardKey.numpadSubtract)) {
      changeFontSize(-1);
      return KeyEventResult.handled;
    }
    if (!controlPressed &&
        !keyboard.isAltPressed &&
        !navigation.searchFocusNode.hasFocus &&
        !focusState.isEditingText) {
      if (event.logicalKey == LogicalKeyboardKey.keyJ) {
        scrollToParagraph(currentParagraphIndex() + 1);
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyK) {
        scrollToParagraph(currentParagraphIndex() - 1);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }
}
