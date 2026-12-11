import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../application/reading_controller.dart';
import '../application/reading_tts_controller.dart';
import '../application/reader_activity_tracker.dart';
import '../domain/models.dart';
import '../domain/text_utils.dart';
import '../services/reading_tts_service.dart';
import '../services/reading_speech_coordinator.dart';
import '../../services/app_http_client.dart';
import '../../services/pronunciation_service.dart';
import '../../services/word_lookup_service.dart';
import 'reader_colors.dart';
import 'reading_tools_sheet.dart';
import 'widgets/reader_toolbar.dart';
import 'widgets/reader_tts_bar.dart';
import 'widgets/reader_overlay_coordinator.dart';
import 'widgets/reader_edit_dialogs.dart';
import 'widgets/reader_navigation_controller.dart';
import 'widgets/reader_workspace.dart';
import 'widgets/reader_tools_panel_controller.dart';
import 'widgets/reader_keyboard_controller.dart';
import 'widgets/reader_settings_dialog.dart';

export 'widgets/reader_selection_toolbar.dart';

class ReadingScreen extends StatefulWidget {
  const ReadingScreen({
    super.key,
    required this.article,
    this.lookupService,
    this.ttsService,
  });

  final ReadingArticle article;
  final WordLookupService? lookupService;
  final ReadingTtsService? ttsService;

  @override
  State<ReadingScreen> createState() => _ReadingScreenState();
}

class _ReadingScreenState extends State<ReadingScreen>
    with WidgetsBindingObserver {
  late final ReadingController _controller;
  late List<String> _paragraphs;
  final _itemScrollController = ItemScrollController();
  final _itemPositionsListener = ItemPositionsListener.create();
  final _readerFocusNode = FocusNode(debugLabel: 'reader-shortcuts');
  late final WordLookupService _lookupService;
  late final bool _ownsLookupService;
  final _pronunciation = SystemPronunciationService();
  late final ReadingTtsController _ttsController;
  late final ReadingSpeechCoordinator _speechCoordinator;
  late final ReaderOverlayCoordinator _overlayCoordinator;
  late final ReaderActivityTracker _activityTracker;
  late final ReaderNavigationController _navigation;
  late final ReaderToolsPanelController _toolsPanelController;
  late final ReaderKeyboardController _keyboardController;
  int? _lastTtsParagraphIndex;

  Timer? _translationDebounce;
  final Set<int> _autoTranslationAttempted = {};
  bool _restoring = true;
  final ValueNotifier<double> _progressNotifier = ValueNotifier(0);

  @override
  void initState() {
    super.initState();
    _controller = context.read<ReadingController>();
    _paragraphs = splitReadingParagraphs(widget.article.content);
    final progress = _controller.activeProgress;
    _activityTracker = ReaderActivityTracker(
      controller: _controller,
      articleId: widget.article.id,
      paragraphs: _paragraphs,
      progress: progress,
      progressNotifier: _progressNotifier,
    );
    AppHttpClientFactory? httpClientFactory;
    try {
      httpClientFactory = context.read<AppHttpClientFactory>();
    } catch (_) {
      httpClientFactory = null;
    }
    _ownsLookupService = widget.lookupService == null;
    _lookupService =
        widget.lookupService ??
        WordLookupService(
          localLookup: _controller.lookupSavedWordByCandidates,
          httpClientFactory: httpClientFactory,
        );
    final ttsService = widget.ttsService ?? SystemReadingTtsService();
    _ttsController = ReadingTtsController(
      paragraphs: _paragraphs,
      service: ttsService,
    )..addListener(_onTtsChanged);
    _speechCoordinator = ReadingSpeechCoordinator(
      pronunciationService: _pronunciation,
      ttsController: _ttsController,
    );
    _overlayCoordinator = ReaderOverlayCoordinator(
      controller: _controller,
      lookupService: _lookupService,
      speechCoordinator: _speechCoordinator,
      articleId: widget.article.id,
      colors: () => ReaderColors.fromTheme(_controller.settings.pageTheme),
    )..addListener(_onOverlayChanged);
    _overlayCoordinator.updateParagraphs(_paragraphs);
    _toolsPanelController = ReaderToolsPanelController(
      initialWidth: _controller.settings.toolsPanelWidth,
      persistWidth: (width) => _controller.updateSettings(
        _controller.settings.copyWith(toolsPanelWidth: width),
      ),
    )..addListener(_onToolsPanelChanged);
    _navigation = ReaderNavigationController(
      paragraphs: _paragraphs,
      scrollToParagraph: _scrollToParagraph,
      closeLookup: () => _overlayCoordinator.closeLookup(),
      requestReaderFocus: () => _readerFocusNode.requestFocus(),
    )..addListener(_onNavigationChanged);
    _keyboardController = ReaderKeyboardController(
      navigation: _navigation,
      overlayCoordinator: _overlayCoordinator,
      currentParagraphIndex: _currentParagraphIndex,
      scrollToParagraph: _scrollToParagraph,
      changeFontSize: (delta) => changeReaderFontSize(_controller, delta),
    );
    _itemPositionsListener.itemPositions.addListener(_onItemPositionsChanged);
    WidgetsBinding.instance.addObserver(this);
    _activityTracker.start();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final initial = _controller.initialParagraphIndex;
      if (initial != null) {
        _scrollToParagraph(initial);
        _controller.initialParagraphIndex = null;
      } else {
        _restoreProgress();
      }
      _restoring = false;
    });
  }

  @override
  void didUpdateWidget(covariant ReadingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final articleChanged = oldWidget.article.id != widget.article.id;
    final contentChanged = oldWidget.article.content != widget.article.content;
    final metadataChanged =
        oldWidget.article.updatedAt != widget.article.updatedAt;
    if (!articleChanged && !contentChanged && !metadataChanged) return;

    _translationDebounce?.cancel();
    _paragraphs = splitReadingParagraphs(widget.article.content);
    _overlayCoordinator.updateParagraphs(_paragraphs);
    _navigation.updateParagraphs(_paragraphs);
    _autoTranslationAttempted.clear();
    _toolsPanelController.resetFocus();
    _lastTtsParagraphIndex = null;
    unawaited(_ttsController.updateParagraphs(_paragraphs));
    _activityTracker.updateParagraphs(_paragraphs, _controller.activeProgress);
    _restoring = articleChanged;
    if (articleChanged) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final initial = _controller.initialParagraphIndex;
        if (initial != null) {
          _scrollToParagraph(initial);
          _controller.initialParagraphIndex = null;
        } else {
          _restoreProgress();
        }
        _restoring = false;
      });
    }
  }

  @override
  void didChangeMetrics() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _overlayCoordinator.closeAll();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _activityTracker.setAppActive(state == AppLifecycleState.resumed);
  }

  @override
  void dispose() {
    _translationDebounce?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _overlayCoordinator.removeListener(_onOverlayChanged);
    _overlayCoordinator.dispose();
    _itemPositionsListener.itemPositions.removeListener(
      _onItemPositionsChanged,
    );
    _ttsController.removeListener(_onTtsChanged);
    _ttsController.dispose();
    unawaited(_activityTracker.flush());
    _activityTracker.dispose();
    _toolsPanelController.removeListener(_onToolsPanelChanged);
    _toolsPanelController.dispose();
    _navigation.removeListener(_onNavigationChanged);
    _navigation.dispose();
    _readerFocusNode.dispose();
    _progressNotifier.dispose();
    if (_ownsLookupService) _lookupService.dispose();
    _pronunciation.dispose();
    super.dispose();
  }

  void _onOverlayChanged() {
    if (mounted) setState(() {});
  }

  void _onNavigationChanged() {
    if (mounted) setState(() {});
  }

  void _onToolsPanelChanged() {
    if (mounted) setState(() {});
  }

  void _restoreProgress() {
    final progress = _controller.activeProgress;
    if (progress == null ||
        progress.paragraphIndex <= 0 ||
        !_itemScrollController.isAttached) {
      return;
    }
    _itemScrollController.jumpTo(
      index: progress.paragraphIndex + 1,
      alignment: 0,
    );
  }

  void _onItemPositionsChanged() {
    if (_restoring || _paragraphs.isEmpty) return;
    final positions = _itemPositionsListener.itemPositions.value;
    if (positions.isEmpty) return;
    final paragraphIndex = _currentParagraphIndex();
    final percent = _progressFromItemPositions(positions);
    _toolsPanelController.updateFocusedParagraph(
      paragraphIndex,
      notify: _toolsPanelController.showTools,
    );
    if (_controller.settings.bilingualMode) {
      _scheduleVisibleParagraphTranslation();
    }
    _activityTracker.updatePosition(paragraphIndex, percent);
  }

  void _scheduleVisibleParagraphTranslation() {
    _translationDebounce?.cancel();
    _translationDebounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted || !_controller.settings.bilingualMode) return;
      _translateVisibleParagraphs(_itemPositionsListener.itemPositions.value);
    });
  }

  void _translateVisibleParagraphs(Iterable<ItemPosition> positions) {
    for (final position in positions) {
      if (position.index < 1 || position.index > _paragraphs.length) continue;
      if (position.itemTrailingEdge <= 0 || position.itemLeadingEdge >= 1) {
        continue;
      }
      final index = position.index - 1;
      if (_autoTranslationAttempted.contains(index) ||
          _controller.activeTranslations.containsKey(index) ||
          _controller.translationLoading.contains(index) ||
          _controller.translationErrors.containsKey(index)) {
        continue;
      }
      _autoTranslationAttempted.add(index);
      unawaited(
        _controller.translateParagraph(index, _paragraphs[index], auto: true),
      );
    }
  }

  double _progressFromItemPositions(Iterable<ItemPosition> positions) {
    if (positions.any((position) => position.index == _paragraphs.length + 1)) {
      return 1;
    }
    final visible =
        positions
            .where(
              (position) =>
                  position.index >= 1 && position.index <= _paragraphs.length,
            )
            .toList()
          ..sort((a, b) => a.itemLeadingEdge.compareTo(b.itemLeadingEdge));
    if (visible.isEmpty) return 0;
    final first = visible.first;
    final visibleFraction = first.itemLeadingEdge < 0
        ? (-first.itemLeadingEdge).clamp(0.0, 1.0)
        : 0.0;
    return ((first.index - 1 + visibleFraction) / _paragraphs.length).clamp(
      0.0,
      1.0,
    );
  }

  int _currentParagraphIndex() {
    final positions = _itemPositionsListener.itemPositions.value;
    if (positions.isEmpty) {
      return _activityTracker.latestParagraphIndex;
    }
    final visible =
        positions
            .where(
              (position) =>
                  position.index >= 1 && position.index <= _paragraphs.length,
            )
            .toList()
          ..sort((a, b) => a.itemLeadingEdge.compareTo(b.itemLeadingEdge));
    if (visible.isNotEmpty) return visible.first.index - 1;
    if (positions.any((position) => position.index == 0)) return 0;
    return _paragraphs.length - 1;
  }

  void _scrollToParagraph(int index) {
    if (!_itemScrollController.isAttached || _paragraphs.isEmpty) return;
    _overlayCoordinator.closeLookup();
    unawaited(
      _itemScrollController.scrollTo(
        index: index.clamp(0, _paragraphs.length - 1) + 1,
        alignment: 0,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
      ),
    );
  }

  void _onTtsChanged() {
    if (!mounted) return;
    setState(() {});
    final paragraphIndex = _ttsController.currentParagraphIndex;
    if (_ttsController.hasActiveSession &&
        paragraphIndex != _lastTtsParagraphIndex) {
      _lastTtsParagraphIndex = paragraphIndex;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _ttsController.hasActiveSession) {
          _scrollToParagraph(paragraphIndex);
        }
      });
    }
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (notification.depth == 0 &&
        (notification is ScrollStartNotification ||
            notification is ScrollUpdateNotification)) {
      _overlayCoordinator.closeAll();
    }
    return false;
  }

  Future<void> _back() async {
    await _ttsController.stop();
    await _activityTracker.flush();
    if (!mounted) return;
    _controller.closeArticle();
  }

  Future<void> _editAnnotation(ReadingAnnotation annotation) async {
    final colors = ReaderColors.fromTheme(_controller.settings.pageTheme);
    final result = await showReaderAnnotationDialog(
      context,
      annotation,
      colors,
    );
    if (result == null || !mounted) return;
    if (result.delete) {
      await _controller.deleteAnnotation(annotation.id);
    } else {
      await _controller.updateAnnotation(
        id: annotation.id,
        note: result.note,
        color: result.color,
        clearNote: result.note.trim().isEmpty,
      );
    }
  }

  Future<void> _editNote(int paragraphIndex, String paragraphText) async {
    final existing = _controller.activeAnnotations
        .where(
          (item) =>
              item.paragraphIndex == paragraphIndex &&
              item.kind == ReadingAnnotationKind.note,
        )
        .firstOrNull;
    final colors = ReaderColors.fromTheme(_controller.settings.pageTheme);
    final note = await showReaderNoteDialog(context, existing?.note, colors);
    if (note == null || !mounted) return;
    await _controller.saveNote(
      articleId: widget.article.id,
      paragraphIndex: paragraphIndex,
      paragraphText: paragraphText,
      note: note,
    );
  }

  Future<void> _openSettings() async {
    final wasBilingual = _controller.settings.bilingualMode;
    final next = await showDialog<ReadingSettings>(
      context: context,
      builder: (_) => ReaderSettingsDialog(settings: _controller.settings),
    );
    if (next != null) {
      if (next.focusMode && mounted) _toolsPanelController.close();
      await _controller.updateSettings(next);
      if (!mounted) return;
      if (next.bilingualMode && !wasBilingual) {
        _scheduleVisibleParagraphTranslation();
      } else if (!next.bilingualMode && wasBilingual) {
        _translationDebounce?.cancel();
      }
    }
  }

  Future<void> _toggleBilingual() async {
    final enabled = !_controller.settings.bilingualMode;
    await _controller.updateSettings(
      _controller.settings.copyWith(bilingualMode: enabled),
    );
    if (!mounted) return;
    if (!enabled) {
      _translationDebounce?.cancel();
      return;
    }
    _scheduleVisibleParagraphTranslation();
  }

  Future<void> _editWord(SavedWordContext word) async {
    final colors = ReaderColors.fromTheme(_controller.settings.pageTheme);
    final note = await showReaderWordDialog(context, word, colors);
    if (note == null || !mounted) return;
    await _controller.updateSavedWordNote(word.id, note);
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.select(
      (ReadingController value) => value.settings,
    );
    final activeAnnotations = context.select(
      (ReadingController value) => value.activeAnnotations,
    );
    final savedLemmas = context.select(
      (ReadingController value) => value.savedLemmaSet,
    );
    final colors = ReaderColors.fromTheme(settings.pageTheme);
    final wordCount = widget.article.wordCount > 0
        ? widget.article.wordCount
        : countEnglishWords(widget.article.content);
    final metadata = [
      '$wordCount 词',
      '约 ${estimateReadingMinutesForWords(wordCount)} 分钟',
      widget.article.difficulty.label,
      widget.article.difficulty.examLabel,
      if (widget.article.siteName?.isNotEmpty == true) widget.article.siteName!,
      if (widget.article.author?.isNotEmpty == true) widget.article.author!,
      if (widget.article.publishedAt != null)
        '${widget.article.publishedAt!.year}-'
            '${widget.article.publishedAt!.month.toString().padLeft(2, '0')}-'
            '${widget.article.publishedAt!.day.toString().padLeft(2, '0')}',
      widget.article.sourceType.label,
    ].join(' · ');
    final toolsPanel = ReadingToolsPanel(
      article: widget.article,
      paragraphs: _paragraphs,
      focusedParagraphIndex: _toolsPanelController.focusedParagraphIndex,
      tabIndex: _toolsPanelController.tabIndex,
      colors: colors,
      onTabChanged: _toolsPanelController.setTab,
      onClose: _toolsPanelController.close,
      onJump: _scrollToParagraph,
      onWordTap: (paragraphIndex, tokenIndex, word, position, {sentence}) =>
          unawaited(
            _overlayCoordinator.onWordTap(
              context,
              paragraphIndex,
              tokenIndex,
              word,
              position,
              sentenceOverride: sentence,
            ),
          ),
      onEditAnnotation: _editAnnotation,
      onEditWord: _editWord,
      onSpeak: (text) => unawaited(_speechCoordinator.speakShort(text)),
      onPlayParagraph: (index) => unawaited(_speechCoordinator.playFrom(index, 0)),
    );
    final callbacks = ReaderWorkspaceCallbacks(
      onScrollNotification: _onScrollNotification,
      onSearchChanged: _navigation.onSearchChanged,
      onCloseSearch: _navigation.closeSearch,
      onPreviousSearch: () => _navigation.jump(-1),
      onNextSearch: () => _navigation.jump(1),
      onOpenParagraphTools: _toolsPanelController.open,
      onToolsTabChanged: _toolsPanelController.setTab,
      onCloseTools: _toolsPanelController.close,
      onTranslateParagraph: (index, text) =>
          unawaited(_controller.translateParagraph(index, text)),
      onRetranslateParagraph: (index, text) => unawaited(
        _controller.translateParagraph(index, text, forceRefresh: true),
      ),
      onToggleBookmark: (paragraphIndex, paragraphText) => unawaited(
        _controller.toggleBookmark(
          articleId: widget.article.id,
          paragraphIndex: paragraphIndex,
          paragraphText: paragraphText,
        ),
      ),
      onEditNote: _editNote,
      onEditAnnotation: _editAnnotation,
      onEditWord: _editWord,
      onPlayFrom: (index) => unawaited(_speechCoordinator.playFrom(index, 0)),
      onSpeakShort: (text) => unawaited(_speechCoordinator.speakShort(text)),
      onUpdateSettings: (next) => unawaited(_controller.updateSettings(next)),
      onToolsResizeStart: _toolsPanelController.onResizeStart,
      onToolsResizeUpdate: _toolsPanelController.onResizeUpdate,
      onToolsResizeEnd: (details) =>
          unawaited(_toolsPanelController.onResizeEnd(details)),
    );
    return Focus(
      focusNode: _readerFocusNode,
      autofocus: true,
      onKeyEvent: _keyboardController.handle,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (event) =>
            _overlayCoordinator.onReaderPointerDown(event.position),
        onPointerUp: (event) =>
            _overlayCoordinator.onReaderPointerUp(event.position),
        onPointerCancel: (_) => _overlayCoordinator.onReaderPointerCancel(),
        child: ColoredBox(
          color: colors.background,
          child: Column(
            children: [
            if (!settings.focusMode)
              ValueListenableBuilder<double>(
                valueListenable: _progressNotifier,
                builder: (context, percent, _) => ReaderToolbar(
                  title: widget.article.title,
                  percent: percent,
                  settings: settings,
                  colors: colors,
                  showTools: _toolsPanelController.showTools,
                  onBack: _back,
                  onReadAll: () => unawaited(_speechCoordinator.playFrom(0, 0)),
                  onFontChanged: (delta) =>
                      changeReaderFontSize(_controller, delta),
                  onWidthChanged: (width) => _controller.updateSettings(
                    settings.copyWith(contentWidth: width),
                  ),
                  onToggleLookup: () => _controller.updateSettings(
                    settings.copyWith(lookupEnabled: !settings.lookupEnabled),
                  ),
                  onToggleNotes: _toolsPanelController.toggle,
                  onToggleBilingual: _toggleBilingual,
                  onOpenSettings: _openSettings,
                  onSearch: _navigation.openSearch,
                  onOpenToc: () => unawaited(_navigation.openToc(context)),
                  hasToc: _navigation.tocEntries.isNotEmpty,
                ),
              ),
            Expanded(
              child: ReaderWorkspace(
                article: widget.article,
                paragraphs: _paragraphs,
                metadata: metadata,
                settings: settings,
                colors: colors,
                itemScrollController: _itemScrollController,
                itemPositionsListener: _itemPositionsListener,
                progressNotifier: _progressNotifier,
                ttsController: _ttsController,
                speechCoordinator: _speechCoordinator,
                overlayCoordinator: _overlayCoordinator,
                activeAnnotations: activeAnnotations,
                savedLemmas: savedLemmas,
                showTools: _toolsPanelController.showTools,
                toolsPanelWidth: _toolsPanelController.panelWidth,
                focusedParagraphIndex:
                    _toolsPanelController.focusedParagraphIndex,
                toolsTabIndex: _toolsPanelController.tabIndex,
                toolsPanel: toolsPanel,
                showSearch: _navigation.showSearch,
                searchQuery: _navigation.query,
                searchMatches: _navigation.matches,
                searchMatchIndex: _navigation.matchIndex,
                searchController: _navigation.searchController,
                searchFocusNode: _navigation.searchFocusNode,
                callbacks: callbacks,
              ),
            ),
            if (_ttsController.hasActiveSession)
              ReaderTtsBar(
                colors: colors,
                controller: _ttsController,
                onPlayPause: () {
                  if (_ttsController.isPlaying) {
                    unawaited(_ttsController.pause());
                  } else {
                    unawaited(_ttsController.resume());
                  }
                },
                onStop: () => unawaited(_ttsController.stop()),
                onPrevious: () => unawaited(_ttsController.previousSentence()),
                onNext: () => unawaited(_ttsController.nextSentence()),
                onRateChanged: (rate) =>
                    unawaited(_ttsController.setRate(rate)),
                onClose: () => unawaited(_ttsController.stop()),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
