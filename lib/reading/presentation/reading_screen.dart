import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart'
    show RenderObject, RenderParagraph, SelectedContent;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../application/reading_controller.dart';
import '../application/reading_tts_controller.dart';
import '../domain/models.dart';
import '../domain/reading_activity.dart';
import '../domain/text_utils.dart';
import '../services/reading_tts_service.dart';
import '../services/reading_speech_coordinator.dart';
import '../../services/word_lookup_service.dart';
import '../../vocabulary/services/pronunciation_service.dart';
import '../../widgets/study_word_popover.dart';
import 'reader_colors.dart';
import 'reading_markdown_text.dart';
import 'reading_tools_sheet.dart';

typedef _SearchMatch = ({int paragraphIndex, int occurrenceIndex});

class _TocEntry {
  const _TocEntry({
    required this.paragraphIndex,
    required this.title,
    required this.level,
  });

  final int paragraphIndex;
  final String title;
  final int level;
}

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
  final Map<int, GlobalKey> _paragraphKeys = {};
  final _itemScrollController = ItemScrollController();
  final _itemPositionsListener = ItemPositionsListener.create();
  final _readerFocusNode = FocusNode(debugLabel: 'reader-shortcuts');
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode(debugLabel: 'reader-search');
  late final WordLookupService _lookupService;
  late final bool _ownsLookupService;
  final _pronunciation = SystemPronunciationService();
  late final ReadingTtsService _ttsService;
  late final ReadingTtsController _ttsController;
  late final ReadingSpeechCoordinator _speechCoordinator;
  int? _lastTtsParagraphIndex;

  OverlayEntry? _lookupOverlay;
  OverlayEntry? _selectionToolbarOverlay;
  OverlayEntry? _selectionResultOverlay;
  OverlayEntry? _savedWordHoverOverlay;
  Timer? _savedWordHoverTimer;
  Timer? _savedWordHoverCloseTimer;
  Timer? _saveTimer;
  Timer? _activityTimer;
  Timer? _translationDebounce;
  DateTime _lastActivityTick = DateTime.now();
  bool _appActive = true;
  bool _recordingActivity = false;
  int _maxParagraphIndex = 0;
  int _countedWords = 0;
  bool _countedCompletion = false;
  int _lookupSeq = 0;
  String? _lookupQuery;
  String? _lookupSentence;
  int _lookupParagraphIndex = 0;
  int? _lookupTokenIndex;
  Offset? _lookupAnchor;
  bool _lookupLoading = false;
  bool _lookupSaved = false;
  bool _lookupSaving = false;
  WordLookupResult? _lookupResult;
  String? _lookupError;
  String? _lookupContextMeaning;
  bool _lookupContextLoading = false;
  String? _lookupContextError;
  bool _lookupContextSaved = false;
  bool _showTools = false;
  double? _toolsDragWidth;
  double _toolsDragStartWidth = 380;
  double _toolsDragStartX = 0;
  int _focusedParagraphIndex = 0;
  int _latestParagraphIndex = 0;
  int _toolsTabIndex = 0;
  final Set<int> _autoTranslationAttempted = {};
  bool _showSearch = false;
  String _searchQuery = '';
  List<_SearchMatch> _searchMatches = const [];
  late List<_TocEntry> _tocEntries;
  int _searchMatchIndex = 0;
  bool _restoring = true;
  String? _selectedText;
  int? _selectedParagraphIndex;
  int? _selectedStartOffset;
  int? _selectedEndOffset;
  Offset? _selectionPointerAnchor;
  Offset? _selectionAnchor;
  String? _selectionResultTitle;
  String? _selectionResultText;
  bool _selectionResultLoading = false;
  final ValueNotifier<double> _progressNotifier = ValueNotifier(0);
  double _progressPercent = 0;
  double _lastSavedPercent = -1;
  int _lastSavedParagraph = -1;

  @override
  void initState() {
    super.initState();
    _controller = context.read<ReadingController>();
    _paragraphs = splitReadingParagraphs(widget.article.content);
    _tocEntries = _buildTocEntries();
    final progress = _controller.activeProgress;
    _maxParagraphIndex = (progress?.paragraphIndex ?? 0).clamp(
      0,
      math.max(0, _paragraphs.length - 1),
    );
    _countedWords = countEnglishWords(
      _paragraphs.take(_maxParagraphIndex + 1).join('\n\n'),
    );
    _countedCompletion = progress?.completedAt != null;
    _progressPercent = progress?.percent ?? 0;
    _progressNotifier.value = _progressPercent;
    _latestParagraphIndex = _maxParagraphIndex;
    _lastSavedPercent = progress?.percent ?? -1;
    _lastSavedParagraph = progress?.paragraphIndex ?? -1;
    _ownsLookupService = widget.lookupService == null;
    _lookupService = widget.lookupService ?? WordLookupService();
    _ttsService = widget.ttsService ?? SystemReadingTtsService();
    _ttsController = ReadingTtsController(
      paragraphs: _paragraphs,
      service: _ttsService,
    )..addListener(_onTtsChanged);
    _speechCoordinator = ReadingSpeechCoordinator(
      pronunciationService: _pronunciation,
      ttsController: _ttsController,
    );
    _itemPositionsListener.itemPositions.addListener(_onItemPositionsChanged);
    WidgetsBinding.instance.addObserver(this);
    _lastActivityTick = DateTime.now();
    _activityTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(_recordActivityTick()),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final initialParagraph = _controller.initialParagraphIndex;
      if (initialParagraph != null) {
        _scrollToParagraph(initialParagraph);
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

    _closeLookup();
    _closeSelectionToolbar();
    _closeSelectionResult();
    _closeSavedWordHover();
    _translationDebounce?.cancel();
    _paragraphs = splitReadingParagraphs(widget.article.content);
    _tocEntries = _buildTocEntries();
    _paragraphKeys.clear();
    _autoTranslationAttempted.clear();
    _selectedText = null;
    _selectedParagraphIndex = null;
    _selectedStartOffset = null;
    _selectedEndOffset = null;
    _selectionPointerAnchor = null;
    _selectionAnchor = null;
    _showSearch = false;
    _searchQuery = '';
    _searchController.clear();
    _searchMatches = const [];
    _searchMatchIndex = 0;
    _focusedParagraphIndex = 0;
    _lastTtsParagraphIndex = null;
    unawaited(_ttsController.updateParagraphs(_paragraphs));

    final progress = _controller.activeProgress;
    _maxParagraphIndex = (progress?.paragraphIndex ?? 0).clamp(
      0,
      math.max(0, _paragraphs.length - 1),
    );
    _latestParagraphIndex = _maxParagraphIndex;
    _countedWords = countEnglishWords(
      _paragraphs.take(_maxParagraphIndex + 1).join('\n\n'),
    );
    _countedCompletion = progress?.completedAt != null;
    _progressPercent = progress?.percent ?? 0;
    _progressNotifier.value = _progressPercent;
    _lastSavedPercent = progress?.percent ?? -1;
    _lastSavedParagraph = progress?.paragraphIndex ?? -1;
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
      _closeLookup();
      _closeSelectionToolbar();
      _closeSelectionResult();
      _closeSavedWordHover();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _appActive = true;
      _lastActivityTick = DateTime.now();
    } else {
      _appActive = false;
      unawaited(_recordActivityTick());
    }
  }

  @override
  void dispose() {
    _appActive = false;
    _saveTimer?.cancel();
    _activityTimer?.cancel();
    _translationDebounce?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _lookupOverlay?.remove();
    _lookupOverlay?.dispose();
    _selectionToolbarOverlay?.remove();
    _selectionToolbarOverlay?.dispose();
    _selectionResultOverlay?.remove();
    _selectionResultOverlay?.dispose();
    _savedWordHoverOverlay?.remove();
    _savedWordHoverOverlay?.dispose();
    _savedWordHoverTimer?.cancel();
    _savedWordHoverCloseTimer?.cancel();
    _itemPositionsListener.itemPositions.removeListener(
      _onItemPositionsChanged,
    );
    _ttsController.removeListener(_onTtsChanged);
    _ttsController.dispose();
    unawaited(_flushActivity());
    _readerFocusNode.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    _progressNotifier.dispose();
    if (_ownsLookupService) _lookupService.dispose();
    _pronunciation.dispose();
    super.dispose();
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
    _latestParagraphIndex = paragraphIndex;
    final percent = _progressFromItemPositions(positions);
    if (paragraphIndex > _maxParagraphIndex) {
      _maxParagraphIndex = paragraphIndex;
    }
    if (percent != _progressPercent) {
      _progressPercent = percent;
      if (mounted) _progressNotifier.value = percent;
    }
    if (paragraphIndex != _focusedParagraphIndex) {
      _focusedParagraphIndex = paragraphIndex;
      if (_showTools && mounted) setState(() {});
    }
    if (_controller.settings.bilingualMode) {
      _scheduleVisibleParagraphTranslation();
    }
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 1200), _saveProgress);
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

  Future<void> _saveProgress({bool force = false}) =>
      _commitProgress(force: force);

  Future<void> _commitProgress({bool force = false}) async {
    if (_paragraphs.isEmpty) return;
    final percent = _progressPercent;
    final paragraphIndex = _latestParagraphIndex.clamp(
      0,
      _paragraphs.length - 1,
    );
    if (!force &&
        (percent - _lastSavedPercent).abs() < 0.01 &&
        paragraphIndex == _lastSavedParagraph) {
      return;
    }
    _lastSavedPercent = percent;
    _lastSavedParagraph = paragraphIndex;
    await _controller.saveProgress(
      articleId: widget.article.id,
      paragraphIndex: paragraphIndex,
      percent: percent,
    );
  }

  Future<void> _recordActivityTick() async {
    if (_recordingActivity) return;
    _recordingActivity = true;
    try {
      final now = DateTime.now();
      final seconds = _appActive
          ? now.difference(_lastActivityTick).inSeconds
          : 0;
      _lastActivityTick = now;
      final cumulativeWords = countEnglishWords(
        _paragraphs.take(_maxParagraphIndex + 1).join('\n\n'),
      );
      final delta = calculateReadingActivityDelta(
        activeSeconds: seconds,
        cumulativeWords: cumulativeWords,
        countedWords: _countedWords,
        progress: _progressPercent,
        previouslyCompleted:
            _countedCompletion ||
            _controller.activeProgress?.completedAt != null,
      );
      _countedWords += delta.wordsRead;
      if (delta.articlesCompleted > 0) {
        await _saveProgress(force: true);
        _countedCompletion = true;
      }
      if (delta.activeSeconds <= 0 &&
          delta.wordsRead <= 0 &&
          delta.articlesCompleted <= 0) {
        return;
      }
      await _controller.recordReadingActivity(
        activeSeconds: delta.activeSeconds,
        wordsRead: delta.wordsRead,
        articlesCompleted: delta.articlesCompleted,
      );
    } finally {
      _recordingActivity = false;
    }
  }

  Future<void> _flushActivity() async {
    try {
      await _commitProgress();
    } catch (_) {
      // 页面销毁时数据库可能正在关闭，保留最后一次已完成的写入。
    }
    try {
      await _recordActivityTick();
    } catch (_) {
      // 活动统计失败不应影响阅读器销毁。
    }
  }

  int _currentParagraphIndex() {
    final positions = _itemPositionsListener.itemPositions.value;
    if (positions.isEmpty) {
      return _lastSavedParagraph < 0 ? 0 : _lastSavedParagraph;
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
    _closeLookup();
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

  KeyEventResult _handleReaderKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    final controlPressed = keyboard.isControlPressed || keyboard.isMetaPressed;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      if (_lookupOverlay != null) {
        _closeLookup();
        return KeyEventResult.handled;
      }
      if (_selectionResultOverlay != null) {
        _closeSelectionResult();
        return KeyEventResult.handled;
      }
      if (_selectionToolbarOverlay != null) {
        _closeSelectionToolbar();
        return KeyEventResult.handled;
      }
      if (_savedWordHoverOverlay != null) {
        _closeSavedWordHover();
        return KeyEventResult.handled;
      }
      if (_showSearch) {
        _closeSearch();
        return KeyEventResult.handled;
      }
    }
    if (controlPressed && event.logicalKey == LogicalKeyboardKey.keyF) {
      unawaited(_openSearch());
      return KeyEventResult.handled;
    }
    if (controlPressed &&
        (event.logicalKey == LogicalKeyboardKey.equal ||
            event.logicalKey == LogicalKeyboardKey.numpadAdd)) {
      _changeFontSize(1);
      return KeyEventResult.handled;
    }
    if (controlPressed &&
        (event.logicalKey == LogicalKeyboardKey.minus ||
            event.logicalKey == LogicalKeyboardKey.numpadSubtract)) {
      _changeFontSize(-1);
      return KeyEventResult.handled;
    }
    if (!controlPressed &&
        !keyboard.isAltPressed &&
        !_searchFocusNode.hasFocus) {
      if (event.logicalKey == LogicalKeyboardKey.keyJ) {
        _scrollToParagraph(_currentParagraphIndex() + 1);
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyK) {
        _scrollToParagraph(_currentParagraphIndex() - 1);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  void _changeFontSize(double delta) {
    final settings = _controller.settings;
    final next = (settings.fontSize + delta).clamp(13, 24).toDouble();
    if (next == settings.fontSize) return;
    unawaited(_controller.updateSettings(settings.copyWith(fontSize: next)));
  }

  Future<void> _openSearch() async {
    _closeLookup();
    setState(() {
      _showSearch = true;
      _searchQuery = '';
      _searchController.clear();
      _searchMatches = const [];
      _searchMatchIndex = 0;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocusNode.requestFocus();
    });
  }

  void _closeSearch() {
    _searchFocusNode.unfocus();
    setState(() {
      _showSearch = false;
      _searchQuery = '';
      _searchController.clear();
      _searchMatches = const [];
      _searchMatchIndex = 0;
    });
    _readerFocusNode.requestFocus();
  }

  void _onSearchChanged(String value) {
    final query = value.trim();
    final matches = <_SearchMatch>[];
    if (query.isNotEmpty) {
      final needle = query.toLowerCase();
      for (
        var paragraphIndex = 0;
        paragraphIndex < _paragraphs.length;
        paragraphIndex++
      ) {
        final source = _paragraphs[paragraphIndex].toLowerCase();
        var offset = 0;
        var occurrenceIndex = 0;
        while (true) {
          final start = source.indexOf(needle, offset);
          if (start < 0) break;
          matches.add((
            paragraphIndex: paragraphIndex,
            occurrenceIndex: occurrenceIndex,
          ));
          occurrenceIndex++;
          offset = start + needle.length;
        }
      }
    }
    setState(() {
      _searchQuery = query;
      _searchMatches = matches;
      _searchMatchIndex = 0;
    });
    if (matches.isNotEmpty) {
      _scrollToParagraph(matches.first.paragraphIndex);
    }
  }

  void _jumpToSearchMatch(int delta) {
    if (_searchMatches.isEmpty) return;
    setState(() {
      _searchMatchIndex = (_searchMatchIndex + delta) % _searchMatches.length;
    });
    _scrollToParagraph(_searchMatches[_searchMatchIndex].paragraphIndex);
  }

  List<_TocEntry> _buildTocEntries() {
    final entries = <_TocEntry>[];
    final headingPattern = RegExp(r'^\s{0,3}(#{1,4})\s+(.+)$');
    for (
      var paragraphIndex = 0;
      paragraphIndex < _paragraphs.length;
      paragraphIndex++
    ) {
      for (final line in _paragraphs[paragraphIndex].split('\n')) {
        final match = headingPattern.firstMatch(line);
        if (match == null) continue;
        final title = match.group(2)!.trim();
        if (title.isNotEmpty) {
          entries.add(
            _TocEntry(
              paragraphIndex: paragraphIndex,
              title: title,
              level: match.group(1)!.length,
            ),
          );
        }
      }
    }
    return List<_TocEntry>.unmodifiable(entries);
  }

  Future<void> _openToc() async {
    if (_tocEntries.isEmpty) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('文章目录'),
        content: SizedBox(
          width: 420,
          height: 420,
          child: ListView.builder(
            itemCount: _tocEntries.length,
            itemBuilder: (context, index) {
              final entry = _tocEntries[index];
              return ListTile(
                contentPadding: EdgeInsets.only(left: 12.0 * (entry.level - 1)),
                title: Text(entry.title),
                onTap: () {
                  Navigator.of(dialogContext).pop();
                  _scrollToParagraph(entry.paragraphIndex);
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  void _jumpToParagraphFraction(double fraction) {
    if (_paragraphs.isEmpty) return;
    final index = (fraction.clamp(0.0, 1.0) * (_paragraphs.length - 1)).round();
    _itemScrollController.jumpTo(index: index + 1, alignment: 0);
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (notification.depth == 0 &&
        (notification is ScrollStartNotification ||
            notification is ScrollUpdateNotification)) {
      _closeLookup();
      _closeSelectionToolbar();
      _closeSelectionResult();
      _closeSavedWordHover();
    }
    return false;
  }

  Future<void> _back() async {
    await _ttsController.stop();
    await _flushActivity();
    if (!mounted) return;
    _controller.closeArticle();
  }

  Future<void> _onWordTap(
    int paragraphIndex,
    int tokenIndex,
    String word,
    Offset globalPosition,
  ) async {
    _closeLookup();
    _closeSavedWordHover();
    final paragraph = _paragraphs[paragraphIndex];
    final saved = _controller.savedWordFor(word);
    final seq = ++_lookupSeq;
    setState(() {
      _lookupQuery = word;
      _lookupSentence = firstSentenceContaining(paragraph, word);
      _lookupParagraphIndex = paragraphIndex;
      _lookupTokenIndex = tokenIndex;
      _lookupAnchor = globalPosition;
      _lookupLoading = saved == null;
      _lookupResult = saved == null
          ? null
          : WordLookupResult(
              query: word,
              lemma: saved.lemma,
              definition: saved.definition,
              pronunciation: saved.pronunciation,
              source: WordLookupSource.localWordbook,
              example: saved.sentence,
            );
      _lookupError = null;
      _lookupSaved = saved != null;
      _lookupSaving = false;
      _lookupContextMeaning = saved?.contextMeaning;
      _lookupContextLoading = false;
      _lookupContextError = null;
      _lookupContextSaved = saved?.contextMeaning?.isNotEmpty == true;
    });
    _insertLookupOverlay();
    if (saved != null) return;
    try {
      final result = await _lookupService.lookup(word);
      if (!mounted || seq != _lookupSeq) return;
      setState(() {
        _lookupLoading = false;
        _lookupResult = result;
        _lookupSaved = result != null && _isSavedLemma(result.lemma);
        _lookupError = result == null ? '暂未查到 “$word” 的释义' : null;
      });
      _lookupOverlay?.markNeedsBuild();
    } catch (error) {
      if (!mounted || seq != _lookupSeq) return;
      setState(() {
        _lookupLoading = false;
        _lookupError = '查词失败：$error';
      });
      _lookupOverlay?.markNeedsBuild();
    }
  }

  bool _isSavedLemma(String lemma) {
    final normalized = normalizeReadingLemma(lemma);
    return _controller.savedLemmaSet.contains(normalized);
  }

  void _insertLookupOverlay() {
    final anchor = _lookupAnchor ?? Offset.zero;
    final size = MediaQuery.sizeOf(context);
    const width = 320.0;
    const height = 380.0;
    final left = (anchor.dx - width / 2).clamp(8.0, size.width - width - 8);
    var top = anchor.dy + 18;
    if (top + height > size.height) top = anchor.dy - height - 18;
    top = top.clamp(8.0, math.max(8.0, size.height - height - 8));
    _lookupOverlay = OverlayEntry(
      builder: (context) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _closeLookup,
              child: const ColoredBox(color: Colors.transparent),
            ),
          ),
          Positioned(
            left: left,
            top: top,
            child: Material(
              color: Colors.transparent,
              child: StudyWordPopover(
                query: _lookupQuery ?? '',
                loading: _lookupLoading,
                result: _lookupResult,
                error: _lookupError,
                saved: _lookupSaved,
                saving: _lookupSaving,
                readingMode: true,
                readerColors: ReaderColors.fromTheme(
                  _controller.settings.pageTheme,
                ),
                onSpeak: () {
                  final text = _lookupResult?.lemma ?? _lookupQuery ?? '';
                  unawaited(_speechCoordinator.speakShort(text));
                },
                onSave: _saveLookupWord,
                contextMeaning: _lookupContextMeaning,
                contextMeaningLoading: _lookupContextLoading,
                contextMeaningError: _lookupContextError,
                contextMeaningSaved: _lookupContextSaved,
                onExplainContext: _explainLookupContext,
                onSaveContextMeaning: _saveLookupContextMeaning,
                onRetry: _lookupQuery == null
                    ? null
                    : () => _onWordTap(
                        _lookupParagraphIndex,
                        _lookupTokenIndex ?? 0,
                        _lookupQuery!,
                        _lookupAnchor ?? Offset.zero,
                      ),
                onClose: _closeLookup,
                onPointerEnter: () {},
                onPointerExit: () {},
              ),
            ),
          ),
        ],
      ),
    );
    Overlay.of(context).insert(_lookupOverlay!);
  }

  Future<void> _saveLookupWord() async {
    final result = _lookupResult;
    if (result == null || _lookupSaving || _lookupSaved) return;
    setState(() => _lookupSaving = true);
    _lookupOverlay?.markNeedsBuild();
    try {
      await _controller.saveLookupWord(
        result: result,
        sentence: _lookupSentence ?? result.example ?? '',
        paragraphIndex: _lookupParagraphIndex,
        contextMeaning: _lookupContextMeaning,
      );
      if (!mounted) return;
      setState(() {
        _lookupSaving = false;
        _lookupSaved = true;
        _lookupContextSaved = _lookupContextMeaning?.isNotEmpty == true;
      });
      _lookupOverlay?.markNeedsBuild();
    } catch (error) {
      if (!mounted) return;
      setState(() => _lookupSaving = false);
      _lookupOverlay?.markNeedsBuild();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('收藏到积累本失败：$error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _explainLookupContext() async {
    final result = _lookupResult;
    final sentence = _lookupSentence;
    if (result == null || sentence == null || _lookupContextLoading) return;
    setState(() {
      _lookupContextLoading = true;
      _lookupContextError = null;
    });
    _lookupOverlay?.markNeedsBuild();
    try {
      final meaning = await _controller.explainWordInContext(
        word: result.lemma,
        sentence: sentence,
      );
      if (!mounted || _lookupResult != result) return;
      setState(() {
        _lookupContextMeaning = meaning;
        _lookupContextLoading = false;
      });
      _lookupOverlay?.markNeedsBuild();
    } catch (error) {
      if (!mounted || _lookupResult != result) return;
      setState(() {
        _lookupContextLoading = false;
        _lookupContextError = '$error';
      });
      _lookupOverlay?.markNeedsBuild();
    }
  }

  Future<void> _saveLookupContextMeaning() async {
    final result = _lookupResult;
    final meaning = _lookupContextMeaning;
    if (result == null || meaning == null || _lookupContextSaved) return;
    setState(() => _lookupSaving = true);
    _lookupOverlay?.markNeedsBuild();
    try {
      await _controller.saveLookupWord(
        result: result,
        sentence: _lookupSentence ?? result.example ?? '',
        paragraphIndex: _lookupParagraphIndex,
        contextMeaning: meaning,
      );
      if (!mounted) return;
      setState(() {
        _lookupSaving = false;
        _lookupSaved = true;
        _lookupContextSaved = true;
      });
      _lookupOverlay?.markNeedsBuild();
    } catch (error) {
      if (!mounted) return;
      setState(() => _lookupSaving = false);
      _lookupOverlay?.markNeedsBuild();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('保存语境义失败：$error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _closeLookup() {
    final hadLookup = _lookupOverlay != null || _lookupQuery != null;
    _lookupSeq++;
    _lookupOverlay?.remove();
    _lookupOverlay?.dispose();
    _lookupOverlay = null;
    _lookupTokenIndex = null;
    _lookupSentence = null;
    _lookupAnchor = null;
    if (hadLookup && mounted) {
      setState(() {
        _lookupQuery = null;
        _lookupResult = null;
        _lookupError = null;
        _lookupLoading = false;
        _lookupSaved = false;
        _lookupSaving = false;
        _lookupContextMeaning = null;
        _lookupContextLoading = false;
        _lookupContextError = null;
        _lookupContextSaved = false;
      });
    }
  }

  void _onWordHoverEnter(
    int paragraphIndex,
    int tokenIndex,
    String word,
    Offset position,
  ) {
    final saved = _controller.savedWordFor(word);
    if (saved == null) return;
    _savedWordHoverTimer?.cancel();
    _savedWordHoverCloseTimer?.cancel();
    _savedWordHoverTimer = Timer(const Duration(milliseconds: 450), () {
      if (!mounted) return;
      _showSavedWordHover(saved, position);
    });
  }

  void _onWordHoverExit(int tokenIndex) {
    _savedWordHoverTimer?.cancel();
    _savedWordHoverCloseTimer?.cancel();
    _savedWordHoverCloseTimer = Timer(
      const Duration(milliseconds: 180),
      _closeSavedWordHover,
    );
  }

  void _showSavedWordHover(SavedWordContext saved, Offset position) {
    _closeSavedWordHover();
    final size = MediaQuery.sizeOf(context);
    const width = 280.0;
    const height = 170.0;
    final left = (position.dx + 14)
        .clamp(8.0, math.max(8.0, size.width - width - 8))
        .toDouble();
    var top = position.dy + 14;
    if (top + height > size.height) top = position.dy - height - 14;
    top = top.clamp(8.0, math.max(8.0, size.height - height - 8)).toDouble();
    _savedWordHoverOverlay = OverlayEntry(
      builder: (context) => Stack(
        children: [
          Positioned(
            left: left,
            top: top,
            child: MouseRegion(
              onEnter: (_) => _savedWordHoverCloseTimer?.cancel(),
              onExit: (_) => _onWordHoverExit(-1),
              child: _SavedWordHoverCard(
                saved: saved,
                colors: ReaderColors.fromTheme(_controller.settings.pageTheme),
              ),
            ),
          ),
        ],
      ),
    );
    Overlay.of(context).insert(_savedWordHoverOverlay!);
  }

  void _closeSavedWordHover() {
    _savedWordHoverTimer?.cancel();
    _savedWordHoverCloseTimer?.cancel();
    _savedWordHoverOverlay?.remove();
    _savedWordHoverOverlay?.dispose();
    _savedWordHoverOverlay = null;
  }

  void _onSelectionChanged(int paragraphIndex, SelectedContent? content) {
    final text = content?.plainText.trim() ?? '';
    if (text.isEmpty) {
      _closeSelectionToolbar();
      _closeSelectionResult();
      if (mounted) {
        setState(() {
          _selectedText = null;
          _selectedParagraphIndex = null;
          _selectedStartOffset = null;
          _selectedEndOffset = null;
          _selectionPointerAnchor = null;
          _selectionAnchor = null;
        });
      }
      return;
    }
    setState(() {
      _selectedText = text;
      _selectedParagraphIndex = paragraphIndex;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _selectedText != text) return;
      final range = _selectionRangeFor(
        paragraphIndex,
        text,
        _selectionPointerAnchor,
      );
      final fallbackStart = _paragraphs[paragraphIndex].indexOf(text);
      _selectedStartOffset =
          range?.$1 ?? (fallbackStart < 0 ? null : fallbackStart);
      _selectedEndOffset =
          range?.$2 ?? (fallbackStart < 0 ? null : fallbackStart + text.length);
      final anchor = range?.$3 ?? _selectionPointerAnchor;
      if (anchor != null) {
        _selectionAnchor = anchor;
        _insertSelectionToolbar(anchor);
      }
    });
  }

  void _onSelectionPointerUp(int paragraphIndex, Offset position) {
    _selectionPointerAnchor = position;
    final text = _selectedText;
    if (!mounted || text == null || _selectedParagraphIndex != paragraphIndex) {
      return;
    }
    setState(() {
      final range = _selectionRangeFor(paragraphIndex, text, position);
      final fallbackStart = _paragraphs[paragraphIndex].indexOf(text);
      _selectedStartOffset =
          range?.$1 ?? (fallbackStart < 0 ? null : fallbackStart);
      _selectedEndOffset =
          range?.$2 ?? (fallbackStart < 0 ? null : fallbackStart + text.length);
      _selectionAnchor = position;
    });
    _insertSelectionToolbar(position);
  }

  (int, int, Offset)? _selectionRangeFor(
    int paragraphIndex,
    String selectedText,
    Offset? pointer,
  ) {
    final key = _paragraphKeys[paragraphIndex];
    final renderObject = key?.currentContext?.findRenderObject();
    if (renderObject is! RenderObject || paragraphIndex >= _paragraphs.length) {
      return null;
    }
    final renderParagraphs = <RenderParagraph>[];
    void visit(RenderObject child) {
      if (child is RenderParagraph) renderParagraphs.add(child);
      child.visitChildren(visit);
    }

    renderObject.visitChildren(visit);
    final blocks = _renderedParagraphBlocks(_paragraphs[paragraphIndex]);
    (int, int, Offset)? best;
    var bestDistance = double.infinity;
    for (final block in blocks) {
      final renderParagraph = renderParagraphs
          .where((item) => item.text.toPlainText() == block.text)
          .firstOrNull;
      if (renderParagraph == null) continue;
      var localStart = block.text.indexOf(selectedText);
      while (localStart >= 0) {
        final boxes = renderParagraph.getBoxesForSelection(
          TextSelection(
            baseOffset: localStart,
            extentOffset: localStart + selectedText.length,
          ),
        );
        if (boxes.isNotEmpty) {
          final rect = boxes.first.toRect();
          final anchor = renderParagraph.localToGlobal(rect.topLeft);
          final center = renderParagraph.localToGlobal(rect.center);
          final distance = pointer == null
              ? localStart.toDouble()
              : (center - pointer).distance;
          if (distance < bestDistance) {
            bestDistance = distance;
            final rawStart = block.rawOffsets[localStart];
            final rawEnd =
                block.rawOffsets[localStart + selectedText.length - 1] + 1;
            best = (rawStart, rawEnd, anchor);
          }
        }
        localStart = block.text.indexOf(selectedText, localStart + 1);
      }
    }
    return best;
  }

  List<({String text, List<int> rawOffsets})> _renderedParagraphBlocks(
    String paragraph,
  ) {
    final blocks = <({String text, List<int> rawOffsets})>[];
    final lines = paragraph.split('\n');
    var lineStart = 0;
    for (var i = 0; i < lines.length; i++) {
      var line = lines[i];
      final heading = RegExp(r'^(#{1,4})\s+(.*)$').firstMatch(line);
      if (heading != null) {
        final content = heading.group(2)!;
        final start = line.indexOf(content, heading.start);
        blocks.add(
          _inlineRenderedBlock(line.substring(start), lineStart + start),
        );
        lineStart += line.length + 1;
        continue;
      }
      final quote = RegExp(r'^>\s?').firstMatch(line);
      if (quote != null) {
        final buffer = StringBuffer();
        final offsets = <int>[];
        var currentLineStart = lineStart;
        var contentStart = quote.end;
        var content = line.substring(contentStart);
        while (true) {
          _appendInlineRendered(
            buffer,
            offsets,
            content,
            currentLineStart + contentStart,
          );
          if (i + 1 >= lines.length ||
              !RegExp(r'^>\s?').hasMatch(lines[i + 1])) {
            break;
          }
          i++;
          currentLineStart += line.length + 1;
          line = lines[i];
          final nextQuote = RegExp(r'^>\s?').firstMatch(line)!;
          contentStart = nextQuote.end;
          content = line.substring(contentStart);
          offsets.add(currentLineStart + contentStart - 1);
          buffer.write('\n');
        }
        blocks.add((text: buffer.toString(), rawOffsets: offsets));
        lineStart = currentLineStart + line.length + 1;
        continue;
      }
      final listItem = RegExp(r'^\s*([-*+]|\d+\.)\s+(.*)$').firstMatch(line);
      if (listItem != null) {
        final content = listItem.group(2)!;
        final start = line.indexOf(content, listItem.start);
        blocks.add(
          _inlineRenderedBlock(line.substring(start), lineStart + start),
        );
      } else {
        blocks.add(_inlineRenderedBlock(line, lineStart));
      }
      lineStart += line.length + 1;
    }
    return blocks;
  }

  ({String text, List<int> rawOffsets}) _inlineRenderedBlock(
    String content,
    int rawStart,
  ) {
    final buffer = StringBuffer();
    final offsets = <int>[];
    _appendInlineRendered(buffer, offsets, content, rawStart);
    return (text: buffer.toString(), rawOffsets: offsets);
  }

  void _appendInlineRendered(
    StringBuffer buffer,
    List<int> offsets,
    String content,
    int rawStart,
  ) {
    final pattern = RegExp(r'\*\*([^*]+)\*\*|\*([^*]+)\*|`([^`]+)`');
    var cursor = 0;
    for (final match in pattern.allMatches(content)) {
      for (var i = cursor; i < match.start; i++) {
        buffer.write(content[i]);
        offsets.add(rawStart + i);
      }
      final group = match.group(1) != null
          ? 1
          : match.group(2) != null
          ? 2
          : 3;
      final value = match.group(group)!;
      final start = content.indexOf(value, match.start);
      for (var i = 0; i < value.length; i++) {
        buffer.write(value[i]);
        offsets.add(rawStart + start + i);
      }
      cursor = match.end;
    }
    for (var i = cursor; i < content.length; i++) {
      buffer.write(content[i]);
      offsets.add(rawStart + i);
    }
  }

  void _insertSelectionToolbar(Offset anchor) {
    _closeSelectionToolbar();
    final size = MediaQuery.sizeOf(context);
    const width = 610.0;
    const height = 52.0;
    final left = (anchor.dx - 40)
        .clamp(8.0, math.max(8.0, size.width - width - 8))
        .toDouble();
    var top = anchor.dy - height - 10;
    if (top < 8) top = anchor.dy + 14;
    top = top.clamp(8.0, math.max(8.0, size.height - height - 8)).toDouble();
    _selectionToolbarOverlay = OverlayEntry(
      builder: (context) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _closeSelectionToolbar,
              child: const ColoredBox(color: Colors.transparent),
            ),
          ),
          Positioned(
            left: left,
            top: top,
            child: ReadingSelectionToolbar(
              colors: ReaderColors.fromTheme(_controller.settings.pageTheme),
              onExplain: _explainSelection,
              onTranslate: _translateSelection,
              onAnalyze: _analyzeSelection,
              onSpeak: _speakSelection,
              onHighlight: _highlightSelection,
              onSave: _saveSelection,
              onClose: _closeSelectionToolbar,
            ),
          ),
        ],
      ),
    );
    Overlay.of(context).insert(_selectionToolbarOverlay!);
  }

  void _closeSelectionToolbar() {
    _selectionToolbarOverlay?.remove();
    _selectionToolbarOverlay?.dispose();
    _selectionToolbarOverlay = null;
  }

  Future<void> _editAnnotation(ReadingAnnotation annotation) async {
    final noteController = TextEditingController(text: annotation.note ?? '');
    final colors = ReaderColors.fromTheme(_controller.settings.pageTheme);
    var selectedColor = annotation.color ?? readingHighlightPalette.first.value;
    final result = await showDialog<({String note, String color, bool delete})>(
      context: context,
      builder: (dialogContext) => Theme(
        data: readingDialogTheme(colors),
        child: StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text(
              annotation.kind == ReadingAnnotationKind.phrase
                  ? '编辑划线与批注'
                  : '编辑批注',
            ),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (annotation.selectedText?.isNotEmpty == true) ...[
                    Text(
                      annotation.selectedText!,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.5,
                        color: colors.secondary,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: noteController,
                    minLines: 3,
                    maxLines: 6,
                    decoration: const InputDecoration(
                      hintText: '添加批注、理解或提醒…',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final item in readingHighlightPalette)
                        ChoiceChip(
                          label: Text(
                            item.label,
                            style: TextStyle(
                              color: selectedColor == item.value
                                  ? colors.accent
                                  : colors.text,
                            ),
                          ),
                          selected: selectedColor == item.value,
                          onSelected: (_) =>
                              setDialogState(() => selectedColor = item.value),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () =>
                    Navigator.of(dialogContext)
                        .pop((note: '', color: selectedColor, delete: true)),
                child: const Text('删除高亮'),
              ),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop((
                  note: noteController.text,
                  color: selectedColor,
                  delete: false,
                )),
                child: const Text('保存'),
              ),
            ],
          ),
        ),
      ),
    );
    noteController.dispose();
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
    final controller = TextEditingController(text: existing?.note ?? '');
    final colors = ReaderColors.fromTheme(_controller.settings.pageTheme);
    final note = await showDialog<String>(
      context: context,
      builder: (dialogContext) => Theme(
        data: readingDialogTheme(colors),
        child: AlertDialog(
          title: Text(existing == null ? '添加段落笔记' : '编辑段落笔记'),
          content: TextField(
            controller: controller,
            minLines: 4,
            maxLines: 8,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: '记录理解、疑问或值得复盘的表达…',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(controller.text),
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (note == null || !mounted) return;
    await _controller.saveNote(
      articleId: widget.article.id,
      paragraphIndex: paragraphIndex,
      paragraphText: paragraphText,
      note: note,
    );
  }

  Future<void> _openSettings() async {
    final next = await showDialog<ReadingSettings>(
      context: context,
      builder: (_) => _ReadingSettingsDialog(settings: _controller.settings),
    );
    if (next != null) {
      if (next.focusMode && mounted) setState(() => _showTools = false);
      await _controller.updateSettings(next);
    }
  }

  Future<void> _openParagraphTools(int index) async {
    setState(() {
      _focusedParagraphIndex = index;
      _toolsTabIndex = 0;
      _showTools = true;
    });
  }

  void _onToolsResizeStart(DragStartDetails details) {
    _toolsDragStartWidth = _controller.settings.toolsPanelWidth;
    _toolsDragStartX = details.globalPosition.dx;
  }

  void _onToolsResizeUpdate(DragUpdateDetails details) {
    final width =
        (_toolsDragStartWidth - (details.globalPosition.dx - _toolsDragStartX))
            .clamp(300.0, 560.0)
            .toDouble();
    setState(() => _toolsDragWidth = width);
  }

  Future<void> _onToolsResizeEnd() async {
    final width = _toolsDragWidth;
    setState(() => _toolsDragWidth = null);
    if (width == null) return;
    await _controller.updateSettings(
      _controller.settings.copyWith(toolsPanelWidth: width),
    );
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
    final noteController = TextEditingController(text: word.note ?? '');
    final colors = ReaderColors.fromTheme(_controller.settings.pageTheme);
    final note = await showDialog<String>(
      context: context,
      builder: (dialogContext) => Theme(
        data: readingDialogTheme(colors),
        child: AlertDialog(
          title: Text('编辑 ${word.lemma} 的语境笔记'),
          content: TextField(
            controller: noteController,
            minLines: 3,
            maxLines: 6,
            decoration: const InputDecoration(
              hintText: '记录这个词在本文中的理解…',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(noteController.text),
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    noteController.dispose();
    if (note == null || !mounted) return;
    await _controller.updateSavedWordNote(word.id, note);
  }

  String? get _selectedSentence {
    final text = _selectedText;
    final paragraphIndex = _selectedParagraphIndex;
    if (text == null || paragraphIndex == null) return null;
    return firstSentenceContaining(_paragraphs[paragraphIndex], text);
  }

  Future<void> _explainSelection() async {
    final text = _selectedText;
    final sentence = _selectedSentence;
    if (text == null || sentence == null) return;
    await _runSelectionAction(
      'AI 语境义',
      () => _controller.explainWordInContext(word: text, sentence: sentence),
    );
  }

  Future<void> _translateSelection() async {
    final text = _selectedText;
    if (text == null) return;
    await _runSelectionAction('选区翻译', () => _controller.translateText(text));
  }

  Future<void> _analyzeSelection() async {
    final sentence = _selectedSentence;
    if (sentence == null) return;
    await _runSelectionAction(
      '长难句分析',
      () => _controller.analyzeSentence(sentence),
    );
  }

  Future<void> _speakSelection() async {
    final text = _selectedText;
    if (text == null) return;
    _closeSelectionToolbar();
    await _speechCoordinator.speakShort(text);
  }

  Future<void> _highlightSelection(String color) async {
    final text = _selectedText;
    final paragraphIndex = _selectedParagraphIndex;
    if (text == null || paragraphIndex == null) return;
    await _controller.savePhrase(
      articleId: widget.article.id,
      paragraphIndex: paragraphIndex,
      text: text,
      color: color,
      startOffset: _selectedStartOffset,
      endOffset: _selectedEndOffset,
    );
    if (!mounted) return;
    _closeSelectionToolbar();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('已添加划线高亮'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _saveSelection() async {
    final text = _selectedText;
    final paragraphIndex = _selectedParagraphIndex;
    if (text == null || paragraphIndex == null) return;
    await _controller.savePhrase(
      articleId: widget.article.id,
      paragraphIndex: paragraphIndex,
      text: text,
      startOffset: _selectedStartOffset,
      endOffset: _selectedEndOffset,
    );
    if (!mounted) return;
    _closeSelectionToolbar();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('已收藏到本篇短语与句子'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _runSelectionAction(
    String title,
    Future<String> Function() action,
  ) async {
    final anchor = _selectionAnchor;
    _closeSelectionToolbar();
    if (!mounted) return;
    setState(() {
      _selectionResultTitle = title;
      _selectionResultText = null;
      _selectionResultLoading = true;
    });
    _insertSelectionResult(anchor ?? Offset(80, 120));
    try {
      final result = await action();
      if (!mounted) return;
      setState(() {
        _selectionResultText = result;
        _selectionResultLoading = false;
      });
      _selectionResultOverlay?.markNeedsBuild();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _selectionResultText = '$error';
        _selectionResultLoading = false;
      });
      _selectionResultOverlay?.markNeedsBuild();
    }
  }

  void _insertSelectionResult(Offset anchor) {
    _closeSelectionResult();
    final size = MediaQuery.sizeOf(context);
    const width = 360.0;
    const height = 300.0;
    final left = (anchor.dx - 40)
        .clamp(8.0, math.max(8.0, size.width - width - 8))
        .toDouble();
    var top = anchor.dy - height - 10;
    if (top < 8) top = anchor.dy + 14;
    top = top.clamp(8.0, math.max(8.0, size.height - height - 8)).toDouble();
    _selectionResultOverlay = OverlayEntry(
      builder: (context) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _closeSelectionResult,
              child: const ColoredBox(color: Colors.transparent),
            ),
          ),
          Positioned(
            left: left,
            top: top,
            child: _SelectionResultCard(
              title: _selectionResultTitle ?? '精读结果',
              text: _selectionResultText,
              loading: _selectionResultLoading,
              colors: ReaderColors.fromTheme(_controller.settings.pageTheme),
              onClose: _closeSelectionResult,
            ),
          ),
        ],
      ),
    );
    Overlay.of(context).insert(_selectionResultOverlay!);
  }

  void _closeSelectionResult() {
    _selectionResultOverlay?.remove();
    _selectionResultOverlay?.dispose();
    _selectionResultOverlay = null;
    _selectionResultTitle = null;
    _selectionResultText = null;
    _selectionResultLoading = false;
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.read<ReadingController>();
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
    final metadata = [
      '${countEnglishWords(widget.article.content)} 词',
      '约 ${estimateReadingMinutes(widget.article.content)} 分钟',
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
    return Focus(
      focusNode: _readerFocusNode,
      autofocus: true,
      onKeyEvent: _handleReaderKeyEvent,
      child: ColoredBox(
        color: colors.background,
        child: Column(
          children: [
            if (!settings.focusMode)
              ValueListenableBuilder<double>(
                valueListenable: _progressNotifier,
                builder: (context, percent, _) => _ReaderToolbar(
                  title: widget.article.title,
                  percent: percent,
                  settings: settings,
                  colors: colors,
                  showTools: _showTools,
                  onBack: _back,
                  onReadAll: () => unawaited(_speechCoordinator.playFrom(0, 0)),
                  onFontChanged: _changeFontSize,
                  onWidthChanged: (width) => _controller.updateSettings(
                    settings.copyWith(contentWidth: width),
                  ),
                  onToggleLookup: () => _controller.updateSettings(
                    settings.copyWith(lookupEnabled: !settings.lookupEnabled),
                  ),
                  onToggleNotes: () => setState(() => _showTools = !_showTools),
                  onToggleBilingual: _toggleBilingual,
                  onOpenSettings: _openSettings,
                  onSearch: () => unawaited(_openSearch()),
                  onOpenToc: () => unawaited(_openToc()),
                  hasToc: _tocEntries.isNotEmpty,
                ),
              ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final reader = Stack(
                    children: [
                      Positioned.fill(
                        child: NotificationListener<ScrollNotification>(
                          onNotification: _onScrollNotification,
                          child: ScrollablePositionedList.builder(
                            itemScrollController: _itemScrollController,
                            itemPositionsListener: _itemPositionsListener,
                            itemCount: _paragraphs.length + 2,
                            padding: EdgeInsets.zero,
                            itemBuilder: (context, index) {
                              final isParagraph =
                                  index > 0 && index <= _paragraphs.length;
                              Widget child;
                              if (index == 0) {
                                child = Padding(
                                  padding: const EdgeInsets.only(top: 26),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Text(
                                        widget.article.title,
                                        style: TextStyle(
                                          fontSize: 25,
                                          height: 1.35,
                                          fontWeight: FontWeight.w600,
                                          fontFamily: settings.font.fontFamily,
                                          color: colors.text,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        metadata,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: colors.muted,
                                        ),
                                      ),
                                      const SizedBox(height: 26),
                                    ],
                                  ),
                                );
                              } else if (index <= _paragraphs.length) {
                                final paragraphIndex = index - 1;
                                final currentSearchMatch =
                                    _showSearch &&
                                        _searchMatchIndex <
                                            _searchMatches.length
                                    ? _searchMatches[_searchMatchIndex]
                                    : null;
                                child =
                                    Selector<
                                      ReadingController,
                                      ({
                                        String? translation,
                                        bool loading,
                                        String? error,
                                      })
                                    >(
                                      selector: (context, value) => (
                                        translation: value
                                            .activeTranslations[paragraphIndex],
                                        loading: value.translationLoading
                                            .contains(paragraphIndex),
                                        error: value
                                            .translationErrors[paragraphIndex],
                                      ),
                                      builder: (context, state, _) => _ParagraphBlock(
                                        key: ValueKey(
                                          'reading-paragraph-$paragraphIndex',
                                        ),
                                        index: paragraphIndex,
                                        text: _paragraphs[paragraphIndex],
                                        fontSize: settings.fontSize,
                                        lineHeight: settings.lineHeight,
                                        fontFamily: settings.font.fontFamily,
                                        colors: colors,
                                        focusMode: settings.focusMode,
                                        contentWidth: settings.contentWidth,
                                        lookupEnabled: settings.lookupEnabled,
                                        activeTokenIndex:
                                            _lookupParagraphIndex ==
                                                paragraphIndex
                                            ? _lookupTokenIndex
                                            : null,
                                        highlightQuery:
                                            _showSearch &&
                                                _searchQuery.isNotEmpty
                                            ? _searchQuery
                                            : null,
                                        highlightMatchIndex:
                                            currentSearchMatch
                                                    ?.paragraphIndex ==
                                                paragraphIndex
                                            ? currentSearchMatch!
                                                  .occurrenceIndex
                                            : null,
                                        speechHighlightQuery:
                                            _ttsController.hasActiveSession &&
                                                _ttsController
                                                        .currentParagraphIndex ==
                                                    paragraphIndex
                                            ? _ttsController.currentSentenceText
                                            : null,
                                        bilingualMode: settings.bilingualMode,
                                        translation: state.translation,
                                        translationLoading: state.loading,
                                        translationError: state.error,
                                        onTranslate: () => unawaited(
                                          controller.translateParagraph(
                                            paragraphIndex,
                                            _paragraphs[paragraphIndex],
                                          ),
                                        ),
                                        annotations: activeAnnotations
                                            .where(
                                              (item) =>
                                                  item.paragraphIndex ==
                                                  paragraphIndex,
                                            )
                                            .toList(growable: false),
                                        savedLemmas: savedLemmas,
                                        highlightSavedWords:
                                            settings.highlightSavedWords,
                                        selectionKey: _paragraphKeys
                                            .putIfAbsent(
                                              paragraphIndex,
                                              GlobalKey.new,
                                            ),
                                        onAnnotationTap: _editAnnotation,
                                        onWordHoverEnter:
                                            (tokenIndex, word, position) =>
                                                _onWordHoverEnter(
                                                  paragraphIndex,
                                                  tokenIndex,
                                                  word,
                                                  position,
                                                ),
                                        onWordHoverExit: _onWordHoverExit,
                                        onWordTap:
                                            (tokenIndex, word, position) =>
                                                _onWordTap(
                                                  paragraphIndex,
                                                  tokenIndex,
                                                  word,
                                                  position,
                                                ),
                                        onToggleBookmark: () =>
                                            _controller.toggleBookmark(
                                              articleId: widget.article.id,
                                              paragraphIndex: paragraphIndex,
                                              paragraphText:
                                                  _paragraphs[paragraphIndex],
                                            ),
                                        onEditNote: () => _editNote(
                                          paragraphIndex,
                                          _paragraphs[paragraphIndex],
                                        ),
                                        onSpeak: () => unawaited(
                                          _speechCoordinator.playFrom(
                                            paragraphIndex,
                                            0,
                                          ),
                                        ),
                                        onOpenTools: () =>
                                            _openParagraphTools(paragraphIndex),
                                        onSelectionChanged: (content) =>
                                            _onSelectionChanged(
                                              paragraphIndex,
                                              content,
                                            ),
                                        onSelectionPointerUp: (position) =>
                                            _onSelectionPointerUp(
                                              paragraphIndex,
                                              position,
                                            ),
                                      ),
                                    );
                              } else {
                                child = const SizedBox(height: 80);
                              }
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 28,
                                ),
                                child: isParagraph
                                    ? child
                                    : Center(
                                        child: ConstrainedBox(
                                          constraints: BoxConstraints(
                                            maxWidth: settings.contentWidth,
                                          ),
                                          child: child,
                                        ),
                                      ),
                              );
                            },
                          ),
                        ),
                      ),
                      if (_paragraphs.length > 1)
                        Positioned(
                          top: 76,
                          bottom: 76,
                          right: 2,
                          width: 18,
                          child: _ParagraphLocator(
                            key: const ValueKey('reading-paragraph-locator'),
                            progress: _progressNotifier,
                            colors: colors,
                            onJump: _jumpToParagraphFraction,
                          ),
                        ),
                      if (_showSearch)
                        Positioned(
                          top: 8,
                          left: 28,
                          right: settings.focusMode ? 76 : 28,
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 560),
                              child: _ReaderSearchBar(
                                controller: _searchController,
                                focusNode: _searchFocusNode,
                                colors: colors,
                                query: _searchQuery,
                                matchCount: _searchMatches.length,
                                currentMatch: _searchMatchIndex,
                                onChanged: _onSearchChanged,
                                onClose: _closeSearch,
                                onPrevious: () => _jumpToSearchMatch(-1),
                                onNext: () => _jumpToSearchMatch(1),
                              ),
                            ),
                          ),
                        ),
                      if (settings.focusMode)
                        Positioned(
                          top: 12,
                          right: 12,
                          child: _FocusExitButton(
                            colors: colors,
                            onPressed: () => _controller.updateSettings(
                              settings.copyWith(focusMode: false),
                            ),
                          ),
                        ),
                    ],
                  );
                  final toolsPanel = ReadingToolsPanel(
                    article: widget.article,
                    paragraphs: _paragraphs,
                    focusedParagraphIndex: _focusedParagraphIndex,
                    tabIndex: _toolsTabIndex,
                    colors: colors,
                    onTabChanged: (index) =>
                        setState(() => _toolsTabIndex = index),
                    onClose: () => setState(() => _showTools = false),
                    onJump: _scrollToParagraph,
                    onWordTap: _onWordTap,
                    onEditAnnotation: _editAnnotation,
                    onEditWord: _editWord,
                    onSpeak: (text) =>
                        unawaited(_speechCoordinator.speakShort(text)),
                  );
                  final panelWidth =
                      (_toolsDragWidth ?? settings.toolsPanelWidth)
                          .clamp(300.0, 560.0)
                          .toDouble();
                  if (constraints.maxWidth < 1080) {
                    return Stack(
                      children: [
                        Positioned.fill(child: reader),
                        if (_showTools)
                          Positioned(
                            top: 0,
                            bottom: 0,
                            right: 0,
                            width: panelWidth,
                            child: DecoratedBox(
                              decoration: const BoxDecoration(
                                boxShadow: [
                                  BoxShadow(
                                    color: Color(0x33000000),
                                    blurRadius: 18,
                                    offset: Offset(-4, 0),
                                  ),
                                ],
                              ),
                              child: toolsPanel,
                            ),
                          ),
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: reader),
                      if (_showTools) ...[
                        MouseRegion(
                          cursor: SystemMouseCursors.resizeColumn,
                          child: GestureDetector(
                            key: const ValueKey('reading-tools-resizer'),
                            behavior: HitTestBehavior.opaque,
                            onHorizontalDragStart: _onToolsResizeStart,
                            onHorizontalDragUpdate: _onToolsResizeUpdate,
                            onHorizontalDragEnd: (_) =>
                                unawaited(_onToolsResizeEnd()),
                            child: SizedBox(
                              width: 8,
                              child: ColoredBox(color: colors.border),
                            ),
                          ),
                        ),
                        SizedBox(width: panelWidth, child: toolsPanel),
                      ],
                    ],
                  );
                },
              ),
            ),
            if (_ttsController.hasActiveSession)
              _ReaderTtsBar(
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
    );
  }
}

class ReadingSelectionToolbar extends StatelessWidget {
  const ReadingSelectionToolbar({
    super.key,
    required this.colors,
    required this.onExplain,
    required this.onTranslate,
    required this.onAnalyze,
    required this.onSpeak,
    required this.onHighlight,
    required this.onSave,
    required this.onClose,
  });

  final ReaderColors colors;
  final VoidCallback onExplain;
  final VoidCallback onTranslate;
  final VoidCallback onAnalyze;
  final VoidCallback onSpeak;
  final ValueChanged<String> onHighlight;
  final VoidCallback onSave;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(10),
      color: colors.panel,
      child: Container(
        width: 610,
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colors.border),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _ToolbarAction(
                key: const ValueKey('reading-selection-explain'),
                icon: Icons.auto_awesome_outlined,
                label: 'AI 语境义',
                colors: colors,
                onTap: onExplain,
              ),
              _ToolbarAction(
                key: const ValueKey('reading-selection-translate'),
                icon: Icons.translate,
                label: '翻译',
                colors: colors,
                onTap: onTranslate,
              ),
              _ToolbarAction(
                key: const ValueKey('reading-selection-analyze'),
                icon: Icons.account_tree_outlined,
                label: '难句分析',
                colors: colors,
                onTap: onAnalyze,
              ),
              _ToolbarAction(
                key: const ValueKey('reading-selection-speak'),
                icon: Icons.volume_up_outlined,
                label: '朗读',
                colors: colors,
                onTap: onSpeak,
              ),
              PopupMenuButton<String>(
                key: const ValueKey('reading-selection-highlight'),
                tooltip: '划线高亮',
                color: colors.panel,
                icon: Icon(
                  Icons.highlight_outlined,
                  size: 18,
                  color: colors.secondary,
                ),
                itemBuilder: (context) => [
                  for (final item in readingHighlightPalette)
                    PopupMenuItem(
                      value: item.value,
                      child: Row(
                        children: [
                          Container(
                            width: 16,
                            height: 16,
                            decoration: BoxDecoration(
                              color: item.color,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: colors.border),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            item.label,
                            style: TextStyle(color: colors.text),
                          ),
                        ],
                      ),
                    ),
                ],
                onSelected: onHighlight,
              ),
              _ToolbarAction(
                key: const ValueKey('reading-selection-save'),
                icon: Icons.bookmark_add_outlined,
                label: '收藏',
                colors: colors,
                onTap: onSave,
              ),
              IconButton(
                tooltip: '关闭',
                onPressed: onClose,
                icon: Icon(Icons.close, size: 18, color: colors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolbarAction extends StatelessWidget {
  const _ToolbarAction({
    super.key,
    required this.icon,
    required this.label,
    required this.colors,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final ReaderColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        hoverColor: colors.hover,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          child: Row(
            children: [
              Icon(icon, size: 17, color: colors.secondary),
              const SizedBox(width: 5),
              Text(label, style: TextStyle(fontSize: 11.5, color: colors.text)),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectionResultCard extends StatelessWidget {
  const _SelectionResultCard({
    required this.title,
    required this.text,
    required this.loading,
    required this.colors,
    required this.onClose,
  });

  final String title;
  final String? text;
  final bool loading;
  final ReaderColors colors;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(10),
      color: colors.panel,
      child: Container(
        width: 360,
        constraints: const BoxConstraints(maxHeight: 300),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colors.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: colors.text,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: onClose,
                    icon: Icon(Icons.close, size: 17, color: colors.muted),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: colors.cardBorder),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: loading
                    ? Row(
                        children: [
                          SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.8,
                              color: colors.accent,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '正在生成…',
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.secondary,
                            ),
                          ),
                        ],
                      )
                    : SelectableText(
                        text ?? '',
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.65,
                          color: colors.text,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SavedWordHoverCard extends StatelessWidget {
  const _SavedWordHoverCard({required this.saved, required this.colors});

  final SavedWordContext saved;
  final ReaderColors colors;

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(10),
      color: colors.panel,
      child: Container(
        width: 280,
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colors.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    saved.lemma,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: colors.text,
                    ),
                  ),
                ),
                Icon(Icons.bookmark, size: 15, color: colors.accent),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              saved.contextMeaning?.isNotEmpty == true
                  ? saved.contextMeaning!
                  : saved.definition,
              style: TextStyle(fontSize: 12, height: 1.5, color: colors.text),
            ),
            const SizedBox(height: 7),
            Text(
              saved.sentence,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, height: 1.45, color: colors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReaderTtsBar extends StatelessWidget {
  const _ReaderTtsBar({
    required this.colors,
    required this.controller,
    required this.onPlayPause,
    required this.onStop,
    required this.onPrevious,
    required this.onNext,
    required this.onRateChanged,
    required this.onClose,
  });

  final ReaderColors colors;
  final ReadingTtsController controller;
  final VoidCallback onPlayPause;
  final VoidCallback onStop;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final ValueChanged<double> onRateChanged;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final sentence = controller.currentSentenceText ?? '';
    return Material(
      color: colors.panel,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: colors.border)),
          ),
          child: Row(
            children: [
              IconButton(
                key: const ValueKey('reading-tts-play-pause'),
                tooltip: controller.isPlaying ? '暂停朗读' : '继续朗读',
                onPressed: onPlayPause,
                icon: Icon(
                  controller.isPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  size: 22,
                  color: colors.accent,
                ),
              ),
              IconButton(
                key: const ValueKey('reading-tts-stop'),
                tooltip: '停止朗读',
                onPressed: onStop,
                icon: Icon(
                  Icons.stop_rounded,
                  size: 20,
                  color: colors.secondary,
                ),
              ),
              IconButton(
                key: const ValueKey('reading-tts-previous'),
                tooltip: '上一句',
                onPressed: onPrevious,
                icon: Icon(
                  Icons.skip_previous_rounded,
                  size: 20,
                  color: colors.secondary,
                ),
              ),
              IconButton(
                key: const ValueKey('reading-tts-next'),
                tooltip: '下一句',
                onPressed: onNext,
                icon: Icon(
                  Icons.skip_next_rounded,
                  size: 20,
                  color: colors.secondary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '第 ${controller.currentParagraphIndex + 1} 段 · '
                      '第 ${controller.currentSentenceIndex + 1} 句',
                      style: TextStyle(fontSize: 10.5, color: colors.muted),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      sentence,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: colors.text),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              PopupMenuButton<double>(
                key: const ValueKey('reading-tts-rate'),
                tooltip: '朗读语速',
                color: colors.panel,
                onSelected: onRateChanged,
                itemBuilder: (context) => [
                  for (final rate in readingTtsRates)
                    PopupMenuItem(
                      value: rate,
                      child: Text(
                        '${rate}x',
                        style: TextStyle(
                          color: controller.rate == rate
                              ? colors.accent
                              : colors.text,
                          fontWeight: controller.rate == rate
                              ? FontWeight.w700
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.speed, size: 17, color: colors.secondary),
                      const SizedBox(width: 4),
                      Text(
                        '${controller.rate}x',
                        style: TextStyle(fontSize: 11, color: colors.secondary),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('reading-tts-close'),
                tooltip: '关闭朗读控制条',
                onPressed: onClose,
                icon: Icon(Icons.close, size: 18, color: colors.secondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ParagraphLocator extends StatelessWidget {
  const _ParagraphLocator({
    super.key,
    required this.progress,
    required this.colors,
    required this.onJump,
  });

  final ValueNotifier<double> progress;
  final ReaderColors colors;
  final ValueChanged<double> onJump;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: LayoutBuilder(
        builder: (context, constraints) {
          void jump(double localY) {
            if (constraints.maxHeight <= 0) return;
            onJump(localY / constraints.maxHeight);
          }

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) => jump(details.localPosition.dy),
            onVerticalDragStart: (details) => jump(details.localPosition.dy),
            onVerticalDragUpdate: (details) => jump(details.localPosition.dy),
            child: ValueListenableBuilder<double>(
              valueListenable: progress,
              builder: (context, value, _) {
                final trackHeight = constraints.maxHeight;
                final thumbTop = ((trackHeight - 24) * value.clamp(0.0, 1.0))
                    .toDouble();
                return Stack(
                  children: [
                    Positioned(
                      top: 0,
                      bottom: 0,
                      left: 7,
                      width: 4,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.border,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Positioned(
                      top: thumbTop,
                      left: 2,
                      right: 2,
                      height: 24,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.accent,
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x33000000),
                              blurRadius: 4,
                              offset: Offset(0, 1),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _ReaderSearchBar extends StatelessWidget {
  const _ReaderSearchBar({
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

class _ReaderToolbar extends StatelessWidget {
  const _ReaderToolbar({
    required this.title,
    required this.percent,
    required this.settings,
    required this.colors,
    required this.showTools,
    required this.onBack,
    required this.onReadAll,
    required this.onFontChanged,
    required this.onWidthChanged,
    required this.onToggleLookup,
    required this.onToggleNotes,
    required this.onToggleBilingual,
    required this.onOpenSettings,
    required this.onSearch,
    required this.onOpenToc,
    required this.hasToc,
  });

  final String title;
  final double percent;
  final ReadingSettings settings;
  final ReaderColors colors;
  final bool showTools;
  final VoidCallback onBack;
  final VoidCallback onReadAll;
  final ValueChanged<double> onFontChanged;
  final ValueChanged<double> onWidthChanged;
  final VoidCallback onToggleLookup;
  final VoidCallback onToggleNotes;
  final VoidCallback onToggleBilingual;
  final VoidCallback onOpenSettings;
  final VoidCallback onSearch;
  final VoidCallback onOpenToc;
  final bool hasToc;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      decoration: BoxDecoration(
        color: colors.panel,
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: '返回文章库',
            onPressed: onBack,
            icon: Icon(Icons.arrow_back, size: 19, color: colors.secondary),
          ),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: colors.text,
              ),
            ),
          ),
          Text(
            '${(percent * 100).round()}%',
            style: TextStyle(fontSize: 11, color: colors.muted),
          ),
          const SizedBox(width: 6),
          if (hasToc)
            IconButton(
              key: const ValueKey('reading-toc-button'),
              tooltip: '文章目录',
              onPressed: onOpenToc,
              icon: Icon(
                Icons.format_list_bulleted,
                size: 18,
                color: colors.secondary,
              ),
            ),
          IconButton(
            key: const ValueKey('reading-search-button'),
            tooltip: '搜索本篇 (Ctrl+F)',
            onPressed: onSearch,
            icon: Icon(Icons.search, size: 18, color: colors.secondary),
          ),
          IconButton(
            key: const ValueKey('reading-read-all'),
            tooltip: '全文朗读',
            onPressed: onReadAll,
            icon: Icon(Icons.auto_stories, size: 18, color: colors.secondary),
          ),
          IconButton(
            tooltip: '缩小字号',
            onPressed: settings.fontSize <= 13 ? null : () => onFontChanged(-1),
            icon: Icon(Icons.text_decrease, size: 18, color: colors.secondary),
          ),
          IconButton(
            tooltip: '放大字号',
            onPressed: settings.fontSize >= 24 ? null : () => onFontChanged(1),
            icon: Icon(Icons.text_increase, size: 18, color: colors.secondary),
          ),
          PopupMenuButton<double>(
            tooltip: '阅读宽度',
            color: colors.panel,
            icon: Icon(
              Icons.view_agenda_outlined,
              size: 18,
              color: colors.secondary,
            ),
            onSelected: onWidthChanged,
            itemBuilder: (context) => [
              for (final entry in const [
                (width: 640.0, label: '窄'),
                (width: 760.0, label: '中'),
                (width: 920.0, label: '宽'),
              ])
                PopupMenuItem(
                  value: entry.width,
                  child: Text(
                    entry.label,
                    style: TextStyle(color: colors.text),
                  ),
                ),
            ],
          ),

          IconButton(
            key: const ValueKey('reading-toggle-bilingual'),
            tooltip: settings.bilingualMode ? '关闭段落双语' : '开启段落双语',
            onPressed: onToggleBilingual,
            icon: Icon(
              settings.bilingualMode
                  ? Icons.subtitles
                  : Icons.subtitles_outlined,
              size: 18,
              color: settings.bilingualMode ? colors.accent : colors.secondary,
            ),
          ),
          IconButton(
            key: const ValueKey('reading-settings-button'),
            tooltip: '阅读设置',
            onPressed: onOpenSettings,
            icon: Icon(Icons.tune, size: 18, color: colors.secondary),
          ),
          IconButton(
            tooltip: settings.lookupEnabled ? '关闭点词查词' : '开启点词查词',
            onPressed: onToggleLookup,
            icon: Icon(
              settings.lookupEnabled
                  ? Icons.translate_rounded
                  : Icons.translate_outlined,
              size: 18,
              color: settings.lookupEnabled ? colors.accent : colors.muted,
            ),
          ),
          IconButton(
            key: const ValueKey('reading-toggle-tools'),
            tooltip: '本篇笔记与生词',
            onPressed: onToggleNotes,
            icon: Icon(
              showTools ? Icons.sticky_note_2 : Icons.sticky_note_2_outlined,
              size: 18,
              color: showTools ? colors.accent : colors.secondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ParagraphBlock extends StatefulWidget {
  const _ParagraphBlock({
    super.key,
    required this.index,
    required this.text,
    required this.fontSize,
    required this.lineHeight,
    required this.fontFamily,
    required this.colors,
    required this.focusMode,
    required this.contentWidth,
    required this.lookupEnabled,
    required this.activeTokenIndex,
    this.highlightQuery,
    this.highlightMatchIndex,
    this.speechHighlightQuery,
    this.bilingualMode = false,
    this.translation,
    this.translationLoading = false,
    this.translationError,
    this.onTranslate,
    required this.annotations,
    this.savedLemmas = const {},
    this.highlightSavedWords = true,
    this.selectionKey,
    this.onAnnotationTap,
    this.onWordHoverEnter,
    this.onWordHoverExit,
    required this.onWordTap,
    required this.onToggleBookmark,
    required this.onEditNote,
    required this.onSpeak,
    required this.onOpenTools,
    required this.onSelectionChanged,
    required this.onSelectionPointerUp,
  });

  final int index;
  final String text;
  final double fontSize;
  final double lineHeight;
  final String fontFamily;
  final ReaderColors colors;
  final bool focusMode;
  final double contentWidth;
  final bool lookupEnabled;
  final int? activeTokenIndex;
  final String? highlightQuery;
  final int? highlightMatchIndex;
  final String? speechHighlightQuery;
  final bool bilingualMode;
  final String? translation;
  final bool translationLoading;
  final String? translationError;
  final VoidCallback? onTranslate;
  final List<ReadingAnnotation> annotations;
  final Set<String> savedLemmas;
  final bool highlightSavedWords;
  final GlobalKey? selectionKey;
  final ValueChanged<ReadingAnnotation>? onAnnotationTap;
  final void Function(int tokenIndex, String word, Offset position)?
  onWordHoverEnter;
  final void Function(int tokenIndex)? onWordHoverExit;
  final void Function(int tokenIndex, String word, Offset position) onWordTap;
  final VoidCallback onToggleBookmark;
  final VoidCallback onEditNote;
  final VoidCallback onSpeak;
  final VoidCallback onOpenTools;
  final ValueChanged<SelectedContent?> onSelectionChanged;
  final ValueChanged<Offset> onSelectionPointerUp;

  @override
  State<_ParagraphBlock> createState() => _ParagraphBlockState();
}

class _ParagraphBlockState extends State<_ParagraphBlock> {
  static const _actionsWidth = 192.0;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bookmark = widget.annotations.any(
      (item) => item.kind == ReadingAnnotationKind.bookmark,
    );
    final note = widget.annotations
        .where((item) => item.kind == ReadingAnnotationKind.note)
        .firstOrNull;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final contentWidth = math.min(
            widget.contentWidth,
            constraints.maxWidth,
          );
          final sideGutter = (constraints.maxWidth - contentWidth) / 2;
          final content = _buildContent();
          if (widget.focusMode) {
            return Center(
              child: SizedBox(width: contentWidth, child: content),
            );
          }
          final actions = _buildActions(bookmark: bookmark, note: note);
          if (sideGutter >= _actionsWidth + 8) {
            return Stack(
              children: [
                Center(
                  child: SizedBox(width: contentWidth, child: content),
                ),
                Positioned(
                  top: 0,
                  left: sideGutter + contentWidth + 8,
                  child: actions,
                ),
              ],
            );
          }
          return Stack(
            children: [
              Center(
                child: SizedBox(width: contentWidth, child: content),
              ),
              Positioned(
                top: 0,
                right: math.max(4.0, sideGutter - 8),
                child: IgnorePointer(
                  ignoring: !_hovered,
                  child: Opacity(
                    opacity: _hovered ? 1 : 0,
                    child: Container(
                      decoration: BoxDecoration(
                        color: widget.colors.panel,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: widget.colors.border),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x1F000000),
                            blurRadius: 10,
                            offset: Offset(0, 3),
                          ),
                        ],
                      ),
                      child: actions,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildActions({
    required bool bookmark,
    required ReadingAnnotation? note,
  }) {
    return Opacity(
      opacity: _hovered ? 1 : 0.55,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: bookmark ? '移除书签' : '收藏段落',
            onPressed: widget.onToggleBookmark,
            icon: Icon(
              bookmark ? Icons.bookmark : Icons.bookmark_border,
              size: 16,
              color: bookmark ? widget.colors.accent : widget.colors.muted,
            ),
          ),
          IconButton(
            tooltip: note == null ? '添加笔记' : '编辑笔记',
            onPressed: widget.onEditNote,
            icon: Icon(
              note == null ? Icons.note_add_outlined : Icons.note_outlined,
              size: 16,
              color: note == null ? widget.colors.muted : widget.colors.accent,
            ),
          ),
          IconButton(
            tooltip: '朗读段落',
            onPressed: widget.onSpeak,
            icon: Icon(
              Icons.volume_up_outlined,
              size: 16,
              color: widget.colors.muted,
            ),
          ),
          IconButton(
            tooltip: '段落翻译与逐句工具',
            onPressed: widget.onOpenTools,
            icon: Icon(Icons.translate, size: 16, color: widget.colors.muted),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    final note = widget.annotations
        .where((item) => item.kind == ReadingAnnotationKind.note)
        .firstOrNull;
    final style = TextStyle(
      fontSize: widget.fontSize,
      height: widget.lineHeight,
      fontFamily: widget.fontFamily,
      fontWeight: FontWeight.w400,
      color: widget.colors.text,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KeyedSubtree(
            key: widget.selectionKey,
            child: Listener(
              onPointerUp: (event) =>
                  widget.onSelectionPointerUp(event.position),
              child: SelectionArea(
                onSelectionChanged: widget.onSelectionChanged,
                child: ReadingMarkdownText(
                  text: widget.text,
                  style: style,
                  lookupEnabled: widget.lookupEnabled,
                  colors: widget.colors,
                  activeTokenIndex: widget.activeTokenIndex,
                  highlightQuery: widget.highlightQuery,
                  highlightMatchIndex: widget.highlightMatchIndex,
                  speechHighlightQuery: widget.speechHighlightQuery,
                  annotations: widget.annotations,
                  savedLemmas: widget.savedLemmas,
                  highlightSavedWords: widget.highlightSavedWords,
                  onAnnotationTap: widget.onAnnotationTap,
                  onWordHoverEnter: widget.onWordHoverEnter,
                  onWordHoverExit: widget.onWordHoverExit,
                  onWordTap: widget.onWordTap,
                ),
              ),
            ),
          ),
          if (widget.bilingualMode) ...[
            const SizedBox(height: 8),
            Container(
              key: ValueKey('reading-paragraph-translation-${widget.index}'),
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
              decoration: BoxDecoration(
                color: widget.colors.panelTint,
                borderRadius: BorderRadius.circular(8),
                border: Border(
                  left: BorderSide(color: widget.colors.accent, width: 2),
                ),
              ),
              child: widget.translationLoading
                  ? Row(
                      children: [
                        SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.5,
                            color: widget.colors.accent,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          '正在生成本段译文…',
                          style: TextStyle(
                            fontSize: 12,
                            color: widget.colors.muted,
                          ),
                        ),
                      ],
                    )
                  : widget.translationError != null
                  ? Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.translationError!,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: widget.colors.danger,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: widget.onTranslate,
                          child: const Text('重试'),
                        ),
                      ],
                    )
                  : widget.translation != null
                  ? Text(
                      widget.translation!,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.65,
                        color: widget.colors.secondary,
                      ),
                    )
                  : Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: widget.onTranslate,
                        icon: const Icon(Icons.translate, size: 14),
                        label: const Text('翻译本段'),
                      ),
                    ),
            ),
          ],
          if (note?.note?.isNotEmpty == true) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: widget.colors.panelTint,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: widget.colors.cardBorder),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.note_outlined,
                    size: 14,
                    color: widget.colors.accent,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      note!.note!,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.55,
                        color: widget.colors.secondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReadingSettingsDialog extends StatefulWidget {
  const _ReadingSettingsDialog({required this.settings});

  final ReadingSettings settings;

  @override
  State<_ReadingSettingsDialog> createState() => _ReadingSettingsDialogState();
}

class _ReadingSettingsDialogState extends State<_ReadingSettingsDialog> {
  late ReadingSettings _settings = widget.settings;

  @override
  Widget build(BuildContext context) {
    final colors = ReaderColors.fromTheme(_settings.pageTheme);
    return Theme(
      data: readingDialogTheme(colors),
      child: AlertDialog(
        backgroundColor: colors.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.border),
        ),
        title: const Text('阅读设置'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '行距 · ${_settings.lineHeight.toStringAsFixed(1)}',
                  style: TextStyle(fontSize: 12, color: colors.secondary),
                ),
                Slider(
                  value: _settings.lineHeight,
                  min: 1.3,
                  max: 2.4,
                  divisions: 11,
                  label: _settings.lineHeight.toStringAsFixed(1),
                  onChanged: (value) => setState(
                    () => _settings = _settings.copyWith(lineHeight: value),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '字体',
                  style: TextStyle(fontSize: 12, color: colors.secondary),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    for (final font in ReadingFont.values)
                      ChoiceChip(
                        label: Text(
                          font.label,
                          style: TextStyle(
                            color: _settings.font == font
                                ? colors.accent
                                : colors.text,
                          ),
                        ),
                        selected: _settings.font == font,
                        onSelected: (_) => setState(
                          () => _settings = _settings.copyWith(font: font),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  '页面主题',
                  style: TextStyle(fontSize: 12, color: colors.secondary),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    for (final theme in ReadingPageTheme.values)
                      ChoiceChip(
                        label: Text(
                          theme.label,
                          style: TextStyle(
                            color: _settings.pageTheme == theme
                                ? colors.accent
                                : colors.text,
                          ),
                        ),
                        selected: _settings.pageTheme == theme,
                        onSelected: (_) => setState(
                          () =>
                              _settings = _settings.copyWith(pageTheme: theme),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('跨文章生词标记', style: TextStyle(color: colors.text)),
                  subtitle: Text(
                    '正文用柔和虚线标出已收藏词及其语境义',
                    style: TextStyle(color: colors.muted),
                  ),
                  value: _settings.highlightSavedWords,
                  onChanged: (value) => setState(
                    () => _settings = _settings.copyWith(
                      highlightSavedWords: value,
                    ),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('段落双语对照', style: TextStyle(color: colors.text)),
                  subtitle: Text(
                    '在英文段落下显示中文译文，并按可见区域按需翻译',
                    style: TextStyle(color: colors.muted),
                  ),
                  value: _settings.bilingualMode,
                  onChanged: (value) => setState(
                    () => _settings = _settings.copyWith(bilingualMode: value),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('专注模式', style: TextStyle(color: colors.text)),
                  subtitle: Text(
                    '隐藏工具栏与段落操作，保持舒适阅读宽度',
                    style: TextStyle(color: colors.muted),
                  ),
                  value: _settings.focusMode,
                  onChanged: (value) => setState(
                    () => _settings = _settings.copyWith(focusMode: value),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_settings),
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }
}

class _FocusExitButton extends StatelessWidget {
  const _FocusExitButton({required this.colors, required this.onPressed});

  final ReaderColors colors;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: colors.panel,
      borderRadius: BorderRadius.circular(10),
      elevation: 4,
      child: IconButton(
        key: const ValueKey('reading-exit-focus'),
        tooltip: '退出专注模式',
        onPressed: onPressed,
        icon: Icon(Icons.fullscreen_exit, size: 18, color: colors.secondary),
      ),
    );
  }
}
