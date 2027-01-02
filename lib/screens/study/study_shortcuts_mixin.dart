part of '../study_screen.dart';

mixin _StudyShortcutsMixin
    on _StudyScreenStateBase, _StudyWordLookupMixin, _StudyPlaybackMixin {
  bool get _hasEditableFocus {
    final focus = FocusManager.instance.primaryFocus;
    final focusContext = focus?.context;
    if (focusContext == null) return false;
    if (focusContext.widget is EditableText) return true;
    return focusContext.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  bool get _hasSliderFocus {
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext == null) return false;
    return focusContext.widget is Slider ||
        focusContext.findAncestorWidgetOfExactType<Slider>() != null;
  }

  bool get _hasInteractiveControlFocus {
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext == null) return false;
    return focusContext.widget is ButtonStyleButton ||
        focusContext.widget is IconButton ||
        focusContext.findAncestorWidgetOfExactType<ButtonStyleButton>() !=
            null ||
        focusContext.findAncestorWidgetOfExactType<IconButton>() != null;
  }

  bool _onHardwareKey(KeyEvent event) {
    if (_disposed || !mounted || event is! KeyDownEvent) return false;
    if (_app.view != AppView.study) return false;
    if (ModalRoute.of(context)?.isCurrent != true) return false;
    final kb = HardwareKeyboard.instance;
    final primaryModifier = kb.isControlPressed || kb.isMetaPressed;
    if (primaryModifier &&
        !kb.isAltPressed &&
        event.logicalKey == LogicalKeyboardKey.keyF) {
      if (_searchOpen) {
        _searchFocusNode.requestFocus();
      } else {
        _openSearch();
      }
      return true;
    }
    if (_hasEditableFocus) return false;
    if (kb.isControlPressed || kb.isMetaPressed || kb.isAltPressed) {
      return false;
    }

    final key = event.logicalKey;
    if (_hasSliderFocus &&
        (key == LogicalKeyboardKey.arrowLeft ||
            key == LogicalKeyboardKey.arrowRight)) {
      return false;
    }
    if (key == LogicalKeyboardKey.space) {
      if (_hasInteractiveControlFocus) return false;
      _togglePlay();
      return true;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _stepSentence(-1);
      return true;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _stepSentence(1);
      return true;
    }
    if (key == LogicalKeyboardKey.keyR) {
      _playLine(_active.value);
      return true;
    }
    if (key == LogicalKeyboardKey.keyL) {
      _toggleLoop(_active.value);
      return true;
    }
    if (key == LogicalKeyboardKey.keyV) {
      _cycleReveal(_active.value);
      return true;
    }
    if (key == LogicalKeyboardKey.keyS) {
      _toggleStar(_active.value);
      return true;
    }
    if (key == LogicalKeyboardKey.keyP) {
      _toggleSentenceBySentence();
      return true;
    }
    if (key == LogicalKeyboardKey.keyF) {
      _toggleAutoFollow();
      return true;
    }
    if (key == LogicalKeyboardKey.keyD) {
      _toggleWordLookup();
      return true;
    }
    if (key == LogicalKeyboardKey.bracketLeft) {
      unawaited(_changeRate(stepPlaybackSpeed(_rate, -1)));
      return true;
    }
    if (key == LogicalKeyboardKey.bracketRight) {
      unawaited(_changeRate(stepPlaybackSpeed(_rate, 1)));
      return true;
    }
    if (key == LogicalKeyboardKey.digit1) {
      setState(() => _mode = StudyMode.en);
      return true;
    }
    if (key == LogicalKeyboardKey.digit2) {
      setState(() => _mode = StudyMode.bilingual);
      return true;
    }
    if (key == LogicalKeyboardKey.digit3) {
      _dismissWordLookup();
      setState(() => _mode = StudyMode.blind);
      return true;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _nudge(-5);
      return true;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _nudge(5);
      return true;
    }
    if (key == LogicalKeyboardKey.home) {
      _scrollToTop();
      return true;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (_lookupQuery != null) {
        _dismissWordLookup();
      } else if (_searchOpen) {
        _closeSearch();
      } else {
        _app.leaveStudy();
      }
      return true;
    }
    return false;
  }
}
