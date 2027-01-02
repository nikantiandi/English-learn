import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';

import '../application/reading_controller.dart';
import '../application/reading_tts_controller.dart';
import '../application/reader_activity_tracker.dart';
import '../domain/models.dart';
import '../domain/text_utils.dart';
import '../domain/vocab_review.dart';
import '../services/reading_tts_service.dart';
import '../services/reading_speech_coordinator.dart';
import '../services/vocab_review_store.dart';
import '../../services/app_http_client.dart';
import '../../services/offline_dictionary_service.dart';
import '../../services/pronunciation_service.dart';
import '../../services/word_lookup_service.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import 'reader_colors.dart';
import 'reading_tools_sheet.dart';
import 'vocab_flashcard_dialog.dart';
import 'widgets/reader_toolbar.dart';
import 'widgets/reader_tts_bar.dart';
import 'widgets/reader_overlay_coordinator.dart';
import 'widgets/reader_edit_dialogs.dart';
import 'widgets/reader_navigation.dart';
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
    this.active = true,
    this.lookupService,
    this.ttsService,
  });

  final ReadingArticle article;
  final bool active;
  final WordLookupService? lookupService;
  final ReadingTtsService? ttsService;

  @override
  State<ReadingScreen> createState() => _ReadingScreenState();
}

class _ReadingScreenState extends State<ReadingScreen>
    with WidgetsBindingObserver {
  late final ReadingController _controller;
  late List<String> _paragraphs;
  final _scrollController = ScrollController();
  late List<GlobalKey> _paragraphKeys;
  final Map<int, double> _paragraphOffsets = {};
  final Map<int, double> _paragraphExtents = {};
  bool _scrollSyncScheduled = false;
  Timer? _scrollGeometryThrottleTimer;
  bool _scrollGeometryPending = false;
  final _readerFocusNode = FocusNode(debugLabel: 'reader-shortcuts');
  late final WordLookupService _lookupService;
  late final bool _ownsLookupService;
  late final PronunciationService _pronunciation;
  late final bool _ownsPronunciation;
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
  int _programmaticScrollDepth = 0;
  bool _restoring = true;
  bool _appLifecycleResumed = true;
  final ValueNotifier<double> _progressNotifier = ValueNotifier(0);
  AppPalette _palette = AppColors.current;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _palette = context.palette;
  }

  @override
  void initState() {
    super.initState();
    _controller = context.read<ReadingController>();
    _paragraphs = splitReadingParagraphs(widget.article.content);
    _paragraphKeys = List<GlobalKey>.generate(
      _paragraphs.length,
      (index) => GlobalKey(debugLabel: 'reading-paragraph-$index'),
    );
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
    OfflineDictionary? offlineDictionary;
    try {
      offlineDictionary = context.read<OfflineDictionary>();
    } catch (_) {
      offlineDictionary = null;
    }
    WordLookupService? sharedLookupService;
    if (widget.lookupService == null) {
      try {
        sharedLookupService = context.read<WordLookupService>();
      } catch (_) {
        sharedLookupService = null;
      }
    }
    _ownsLookupService =
        widget.lookupService == null && sharedLookupService == null;
    _lookupService =
        widget.lookupService ??
        sharedLookupService ??
        WordLookupService(
          localLookup: _controller.lookupSavedWordByCandidates,
          localLookupSync: _controller.lookupSavedWordByCandidatesSync,
          offlineDictionary: offlineDictionary,
          persistentCacheRead: _controller.getCachedWordLookup,
          persistentCacheWrite: _controller.cacheWordLookup,
          httpClientFactory: httpClientFactory,
        );
    PronunciationService? sharedPronunciation;
    try {
      sharedPronunciation = context.read<PronunciationService>();
    } catch (_) {
      sharedPronunciation = null;
    }
    _ownsPronunciation = sharedPronunciation == null;
    _pronunciation = sharedPronunciation ?? SystemPronunciationService();
    final ttsService = widget.ttsService ?? SystemReadingTtsService();
    _ttsController = ReadingTtsController(
      paragraphs: _paragraphs,
      service: ttsService,
      initialRate: _controller.settings.ttsRate,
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
      colors: () => ReaderColors.fromTheme(_controller.settings.pageTheme, _palette),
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
    _scrollController.addListener(_scheduleScrollSync);
    WidgetsBinding.instance.addObserver(this);
    _activityTracker.setAppActive(widget.active);
    _activityTracker.start();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_restoreInitialPosition());
    });
  }

  @override
  void didUpdateWidget(covariant ReadingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) {
      _activityTracker.setAppActive(widget.active && _appLifecycleResumed);
      if (!widget.active) {
        unawaited(_activityTracker.flush());
        if (_ttsController.isPlaying) {
          unawaited(_ttsController.pause());
        }
        unawaited(_pronunciation.stop());
      }
    }
    final articleChanged = oldWidget.article.id != widget.article.id;
    final contentChanged = oldWidget.article.content != widget.article.content;
    final metadataChanged =
        oldWidget.article.updatedAt != widget.article.updatedAt;
    if (!articleChanged && !contentChanged && !metadataChanged) return;

    _translationDebounce?.cancel();
    final paragraphsChanged = articleChanged || contentChanged;
    _paragraphs = splitReadingParagraphs(widget.article.content);
    if (paragraphsChanged) {
      _paragraphKeys = List<GlobalKey>.generate(
        _paragraphs.length,
        (index) => GlobalKey(debugLabel: 'reading-paragraph-$index'),
      );
      _paragraphOffsets.clear();
      _paragraphExtents.clear();
    }
    _overlayCoordinator.updateParagraphs(_paragraphs);
    _navigation.updateParagraphs(_paragraphs);
    _autoTranslationAttempted.clear();
    if (articleChanged || contentChanged) _toolsPanelController.resetFocus();
    _lastTtsParagraphIndex = null;
    unawaited(_ttsController.updateParagraphs(_paragraphs));
    _activityTracker.updateParagraphs(_paragraphs, _controller.activeProgress);
    _restoring = articleChanged;
    if (articleChanged) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_restoreInitialPosition());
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
    _appLifecycleResumed = state == AppLifecycleState.resumed;
    _activityTracker.setAppActive(widget.active && _appLifecycleResumed);
  }

  @override
  void dispose() {
    _translationDebounce?.cancel();
    _scrollGeometryThrottleTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _overlayCoordinator.removeListener(_onOverlayChanged);
    _overlayCoordinator.dispose();
    _scrollController.removeListener(_scheduleScrollSync);
    _scrollController.dispose();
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
    if (_ownsPronunciation) {
      _pronunciation.dispose();
    } else {
      unawaited(_pronunciation.stop());
    }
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

  Future<void> _restoreInitialPosition() async {
    final initial = _controller.initialParagraphIndex;
    if (initial != null) {
      _controller.initialParagraphIndex = null;
      await _scrollToParagraph(initial, animate: false);
    } else {
      final progress = _controller.activeProgress;
      if (progress != null && progress.paragraphIndex > 0) {
        await _scrollToParagraph(progress.paragraphIndex, animate: false);
      }
    }
    if (!mounted) return;
    _restoring = false;
    _syncParagraphGeometry();
    _handleScrollChange();
  }

  void _scheduleScrollSync() {
    if (_restoring) return;
    if (_scrollGeometryThrottleTimer != null) {
      _scrollGeometryPending = true;
      return;
    }
    _scrollGeometryThrottleTimer = Timer(
      const Duration(milliseconds: 80),
      () {
        _scrollGeometryThrottleTimer = null;
        if (!mounted || _restoring || !_scrollGeometryPending) return;
        _scrollGeometryPending = false;
        _scheduleScrollSyncFrame();
      },
    );
    _scheduleScrollSyncFrame();
  }

  void _scheduleScrollSyncFrame() {
    if (_scrollSyncScheduled) return;
    _scrollSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollSyncScheduled = false;
      if (!mounted || _restoring) return;
      _syncParagraphGeometry();
      _handleScrollChange();
    });
  }

  void _handleScrollChange() {
    if (_paragraphs.isEmpty) return;
    final paragraphIndex = _currentParagraphIndex();
    _toolsPanelController.updateFocusedParagraph(
      paragraphIndex,
      notify: _toolsPanelController.showTools,
    );
    if (_controller.settings.bilingualMode) {
      _scheduleVisibleParagraphTranslation();
    }
    _activityTracker.updatePosition(paragraphIndex, _scrollPercent());
  }

  void _syncParagraphGeometry() {
    final built = <int>{};
    for (var index = 0; index < _paragraphKeys.length; index++) {
      final paragraphContext = _paragraphKeys[index].currentContext;
      if (paragraphContext == null) continue;
      final box = paragraphContext.findRenderObject();
      if (box is! RenderBox || !box.hasSize) continue;
      final viewport = RenderAbstractViewport.maybeOf(box);
      if (viewport == null) continue;
      final offset = viewport.getOffsetToReveal(box, 0).offset;
      if (!offset.isFinite) continue;
      built.add(index);
      _paragraphOffsets[index] = offset;
      _paragraphExtents[index] = box.size.height;
    }
    // 字号、窗口宽度或译文变化会让旧高度失效，只保留当前已布局段落的数据。
    _paragraphOffsets.removeWhere((index, _) => !built.contains(index));
    _paragraphExtents.removeWhere((index, _) => !built.contains(index));
  }

  void _scheduleVisibleParagraphTranslation() {
    _translationDebounce?.cancel();
    _translationDebounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted || !_controller.settings.bilingualMode) return;
      _translateVisibleParagraphs(_visibleParagraphIndexes());
    });
  }

  void _translateVisibleParagraphs(List<int> indexes) {
    for (final index in indexes) {
      if (index < 0 || index >= _paragraphs.length) continue;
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

  double _scrollPercent() {
    if (!_scrollController.hasClients) return 0;
    final position = _scrollController.position;
    if (!position.hasContentDimensions) return 0;
    final max = position.maxScrollExtent;
    if (max <= 0) return 1;
    return (position.pixels / max).clamp(0.0, 1.0);
  }

  List<int> _visibleParagraphIndexes() {
    if (!_scrollController.hasClients) return const [];
    final position = _scrollController.position;
    final viewportTop = position.pixels;
    final viewportBottom = viewportTop + position.viewportDimension;
    final indexes = <int>[];
    for (var index = 0; index < _paragraphs.length; index++) {
      final offset = _paragraphOffsets[index];
      final extent = _paragraphExtents[index];
      if (offset == null || extent == null) continue;
      if (offset >= viewportBottom) break;
      if (offset + extent <= viewportTop) continue;
      indexes.add(index);
    }
    return indexes;
  }

  int _currentParagraphIndex() {
    if (!_scrollController.hasClients) {
      return _activityTracker.latestParagraphIndex;
    }
    final position = _scrollController.position;
    return resolveFocusedParagraphIndex(
      viewportTop: position.pixels,
      viewportHeight: position.viewportDimension,
      offsets: _paragraphOffsets,
      extents: _paragraphExtents,
      fallback: _activityTracker.latestParagraphIndex,
    );
  }

  double _estimateParagraphOffset(int index) {
    final position = _scrollController.position;
    if (_paragraphOffsets.isEmpty) {
      final itemCount = _paragraphs.length + 2;
      return (position.maxScrollExtent * (index + 1) / itemCount)
          .clamp(0.0, position.maxScrollExtent);
    }
    var anchorIndex = -1;
    var anchorOffset = 0.0;
    var firstIndex = _paragraphOffsets.keys.first;
    for (final entry in _paragraphOffsets.entries) {
      if (entry.key < firstIndex) firstIndex = entry.key;
      if (entry.key <= index && entry.key > anchorIndex) {
        anchorIndex = entry.key;
        anchorOffset = entry.value;
      }
    }
    if (anchorIndex < 0) {
      anchorIndex = firstIndex;
      anchorOffset = _paragraphOffsets[firstIndex] ?? 0;
    }
    return (anchorOffset + _averageParagraphExtent() * (index - anchorIndex))
        .clamp(0.0, position.maxScrollExtent);
  }

  double _averageParagraphExtent() {
    if (_paragraphExtents.isEmpty) return 120;
    final total = _paragraphExtents.values.reduce((a, b) => a + b);
    return total / _paragraphExtents.length;
  }

  Future<void> _scrollToParagraph(
    int index, {
    bool animate = true,
    bool dismissLookup = true,
  }) async {
    if (_paragraphs.isEmpty) return;
    final target = index.clamp(0, _paragraphs.length - 1);
    if (dismissLookup) {
      _overlayCoordinator.closeLookup();
    }
    _programmaticScrollDepth++;
    try {
      for (var attempt = 0; attempt < 5; attempt++) {
        if (!mounted || !_scrollController.hasClients) return;
        final paragraphContext = _paragraphKeys[target].currentContext;
        if (paragraphContext != null && paragraphContext.mounted) {
          await Scrollable.ensureVisible(
            paragraphContext,
            alignment: 0,
            duration: animate
                ? const Duration(milliseconds: 280)
                : Duration.zero,
            curve: Curves.easeOutCubic,
          );
          return;
        }
        final position = _scrollController.position;
        if (!position.hasContentDimensions) return;
        _scrollController.jumpTo(_estimateParagraphOffset(target));
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return;
        _syncParagraphGeometry();
      }
      final paragraphContext = _paragraphKeys[target].currentContext;
      if (paragraphContext == null || !paragraphContext.mounted) return;
      await Scrollable.ensureVisible(
        paragraphContext,
        alignment: 0,
        duration: Duration.zero,
      );
    } finally {
      _programmaticScrollDepth--;
    }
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
          _scrollToParagraph(paragraphIndex, dismissLookup: false);
        }
      });
    }
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (_programmaticScrollDepth > 0) return false;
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
    final colors = ReaderColors.fromTheme(
      _controller.settings.pageTheme,
      _palette,
    );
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
    final colors = ReaderColors.fromTheme(
      _controller.settings.pageTheme,
      _palette,
    );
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
    final colors = ReaderColors.fromTheme(
      _controller.settings.pageTheme,
      _palette,
    );
    final isDark =
        ThemeData.estimateBrightnessForColor(colors.background) ==
        Brightness.dark;
    await showDialog<void>(
      context: context,
      barrierColor: isDark ? Colors.black54 : Colors.black26,
      builder: (_) => ReaderSettingsDialog(
        settings: _controller.settings,
        onChanged: _applySettings,
      ),
    );
  }

  void _resetUntranslatedAutoAttempts() {
    _autoTranslationAttempted.removeWhere(
      (index) => !_controller.activeTranslations.containsKey(index),
    );
  }

  Future<void> _applySettings(ReadingSettings next) async {
    final bilingualChanged =
        next.bilingualMode != _controller.settings.bilingualMode;
    if (next.focusMode && mounted) _toolsPanelController.close();
    await _controller.updateSettings(next);
    if (!mounted || !bilingualChanged) return;
    _resetUntranslatedAutoAttempts();
    if (!next.bilingualMode) {
      _translationDebounce?.cancel();
      return;
    }
    _scheduleVisibleParagraphTranslation();
  }

  Future<void> _toggleBilingual() async {
    final enabled = !_controller.settings.bilingualMode;
    await _controller.updateSettings(
      _controller.settings.copyWith(bilingualMode: enabled),
    );
    if (!mounted) return;
    _resetUntranslatedAutoAttempts();
    if (!enabled) {
      _translationDebounce?.cancel();
      return;
    }
    _scheduleVisibleParagraphTranslation();
  }

  Future<void> _openArticleFlashcards() async {
    final activeWords = _controller.activeSavedWords;
    if (activeWords.isEmpty) return;
    final articleItem = _controller.articles
        .where((item) => item.article.id == widget.article.id)
        .firstOrNull;
    final entries = [
      for (final word in activeWords)
        SavedWordEntry(article: articleItem, word: word),
    ];
    VocabReviewStore? providedStore;
    try {
      providedStore = context.read<VocabReviewStore>();
    } catch (_) {
      providedStore = null;
    }
    final ownsStore = providedStore == null;
    final store = providedStore ?? VocabReviewStore();
    try {
      final states = await store.load();
      if (!mounted) return;
      await showDialog<Map<String, VocabReviewState>>(
        context: context,
        barrierColor: context.palette.dialogBarrier,
        builder: (_) => VocabFlashcardDialog(
          words: entries,
          initialReviewStates: states,
          pronunciation: _pronunciation,
          onRecordReview: (wordId, {required mastered}) =>
              store.recordReview(wordId, mastered: mastered),
        ),
      );
    } finally {
      if (ownsStore) {
        store.dispose();
      }
    }
  }

  Future<void> _editWord(SavedWordContext word) async {
    final colors = ReaderColors.fromTheme(
      _controller.settings.pageTheme,
      _palette,
    );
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
    final colors = ReaderColors.fromTheme(settings.pageTheme, context.palette);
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
      selectedParagraphs: _toolsPanelController.selectedParagraphs,
      onRemoveParagraph: _toolsPanelController.removeParagraph,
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
      onStartFlashcards: () => unawaited(_openArticleFlashcards()),
      isPinned: _toolsPanelController.isPinned,
      onStepParagraph: (delta) {
        final target = _toolsPanelController.stepParagraph(
          delta,
          _paragraphs.length,
        );
        if (target != null) {
          unawaited(_scrollToParagraph(target));
        }
      },
      onTogglePin: () {
        if (_toolsPanelController.isPinned) {
          _toolsPanelController.unpinAll();
        } else {
          _toolsPanelController.pinCurrent();
        }
      },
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
                  onReadAll: () => unawaited(
                    _speechCoordinator.playFrom(_currentParagraphIndex(), 0),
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
                scrollController: _scrollController,
                paragraphKeys: _paragraphKeys,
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
                focusedParagraphIndices:
                    _toolsPanelController.selectedParagraphs.isEmpty
                    ? [_toolsPanelController.focusedParagraphIndex]
                    : _toolsPanelController.selectedParagraphs,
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
                onRateChanged: (rate) {
                  unawaited(_ttsController.setRate(rate));
                  unawaited(
                    _controller.updateSettings(
                      _controller.settings.copyWith(ttsRate: rate),
                    ),
                  );
                },
                onAccentChanged: (accent) {
                  unawaited(_ttsController.setAccent(accent));
                  try {
                    unawaited(
                      context.read<AppState>().setPronunciationAccent(accent),
                    );
                  } catch (_) {
                    // 独立阅读测试未挂载 AppState 时仅更新朗读控制器。
                  }
                },
                onClose: () => unawaited(_ttsController.stop()),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
