// ignore_for_file: prefer_initializing_formals

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/rendering.dart'
    show RenderBox, RenderObject, RenderParagraph, SelectedContent;
import 'package:material_ui/material_ui.dart';

import '../../../practice/services/practice_ai_service.dart';
import '../../application/reading_ai_coordinator.dart';
import '../../application/reading_controller.dart';
import '../../domain/models.dart';
import '../../domain/text_utils.dart';
import '../../services/reading_speech_coordinator.dart';
import '../../../services/word_lookup_service.dart';
import '../../../widgets/study_word_popover.dart';
import '../reader_colors.dart';
import 'reader_selection_toolbar.dart';

enum ReaderOverlayKind { lookup, selectionToolbar, selectionResult, savedWord }

/// 统一管理阅读器浮层的互斥、定位、生命周期与窗口缩放关闭。
class ReaderOverlayCoordinator extends ChangeNotifier {
  ReaderOverlayCoordinator({
    required ReadingController controller,
    required WordLookupService lookupService,
    required ReadingSpeechCoordinator speechCoordinator,
    required this.articleId,
    required ReaderColors Function() colors,
  }) : _controller = controller,
       _lookupService = lookupService,
       _speechCoordinator = speechCoordinator,
       _colors = colors;

  final ReadingController _controller;
  final WordLookupService _lookupService;
  final ReadingSpeechCoordinator _speechCoordinator;
  final String articleId;
  final ReaderColors Function() _colors;

  BuildContext? _hostContext;
  OverlayEntry? _lookupOverlay;
  OverlayEntry? _selectionToolbarOverlay;
  OverlayEntry? _selectionResultOverlay;
  OverlayEntry? _savedWordHoverOverlay;
  Timer? _savedWordHoverTimer;
  Timer? _savedWordHoverCloseTimer;
  bool _disposed = false;

  List<String> _paragraphs = const [];
  final Map<int, GlobalKey<SelectionAreaState>> _paragraphKeys = {};
  bool _isPointerDown = false;
  bool _clearingSelection = false;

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
  AiCancelToken? _lookupContextCancelToken;

  String? _selectedText;
  int? _selectedParagraphIndex;
  int? _selectedStartOffset;
  int? _selectedEndOffset;
  Offset? _selectionPointerAnchor;
  Offset? _selectionAnchor;
  Rect? _selectionRect;
  String? _selectionResultTitle;
  String? _selectionResultText;
  bool _selectionResultLoading = false;
  bool _selectionResultStructuredContext = false;
  bool _selectionResultStructuredAnalysis = false;
  bool _selectionResultIsError = false;
  int _selectionActionSeq = 0;
  AiCancelToken? _selectionActionCancelToken;
  Future<void> Function()? _selectionResultRefresh;

  bool get hasLookup => _lookupOverlay != null;
  bool get hasSelectionToolbar => _selectionToolbarOverlay != null;
  bool get hasSelectionResult => _selectionResultOverlay != null;
  bool get hasSavedWordHover => _savedWordHoverOverlay != null;
  bool get hasSelection =>
      _selectedText != null || _selectedParagraphIndex != null;
  bool get hasAnyOverlay =>
      hasLookup ||
      hasSelectionToolbar ||
      hasSelectionResult ||
      hasSavedWordHover;

  int? activeTokenIndexFor(int paragraphIndex) =>
      _lookupParagraphIndex == paragraphIndex ? _lookupTokenIndex : null;

  GlobalKey<SelectionAreaState> selectionKeyFor(int paragraphIndex) =>
      _paragraphKeys.putIfAbsent(
        paragraphIndex,
        GlobalKey<SelectionAreaState>.new,
      );

  void updateParagraphs(List<String> paragraphs) {
    closeAll();
    _paragraphs = List<String>.unmodifiable(paragraphs);
    _paragraphKeys.clear();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _markLookupNeedsBuild() => _lookupOverlay?.markNeedsBuild();

  void _showOverlay(ReaderOverlayKind kind, OverlayEntry entry) {
    final context = _hostContext;
    if (context == null || !context.mounted || _disposed) return;
    _closeOthers(kind);
    switch (kind) {
      case ReaderOverlayKind.lookup:
        _removeLookupOverlay();
        _lookupOverlay = entry;
      case ReaderOverlayKind.selectionToolbar:
        _removeSelectionToolbarOverlay();
        _selectionToolbarOverlay = entry;
      case ReaderOverlayKind.selectionResult:
        _removeSelectionResultOverlay();
        _selectionResultOverlay = entry;
      case ReaderOverlayKind.savedWord:
        _removeSavedWordHoverOverlay();
        _savedWordHoverOverlay = entry;
    }
    Overlay.of(context).insert(entry);
    _notify();
  }

  void _closeOthers(ReaderOverlayKind kind) {
    if (kind != ReaderOverlayKind.lookup) {
      _cancelLookupContext();
      _removeLookupOverlay();
    }
    if (kind != ReaderOverlayKind.selectionToolbar) {
      _removeSelectionToolbarOverlay();
    }
    if (kind != ReaderOverlayKind.selectionResult) {
      _cancelSelectionAction();
      _removeSelectionResultOverlay();
    }
    if (kind != ReaderOverlayKind.savedWord) {
      _savedWordHoverTimer?.cancel();
      _savedWordHoverCloseTimer?.cancel();
      _removeSavedWordHoverOverlay();
    }
  }

  void _cancelLookupContext() {
    _lookupContextCancelToken?.cancel();
    _lookupContextCancelToken = null;
  }

  void _cancelSelectionAction() {
    _selectionActionCancelToken?.cancel();
    _selectionActionCancelToken = null;
  }

  void _removeLookupOverlay() {
    _lookupOverlay?.remove();
    _lookupOverlay?.dispose();
    _lookupOverlay = null;
  }

  void _removeSelectionToolbarOverlay() {
    _selectionToolbarOverlay?.remove();
    _selectionToolbarOverlay?.dispose();
    _selectionToolbarOverlay = null;
  }

  void _removeSelectionResultOverlay() {
    _selectionResultOverlay?.remove();
    _selectionResultOverlay?.dispose();
    _selectionResultOverlay = null;
  }

  void _removeSavedWordHoverOverlay() {
    _savedWordHoverOverlay?.remove();
    _savedWordHoverOverlay?.dispose();
    _savedWordHoverOverlay = null;
  }

  void closeLookup() {
    final hadLookup = hasLookup || _lookupQuery != null;
    _lookupSeq++;
    _cancelLookupContext();
    _removeLookupOverlay();
    _lookupTokenIndex = null;
    _lookupSentence = null;
    _lookupAnchor = null;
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
    if (hadLookup) _notify();
  }

  void closeSelectionToolbar() {
    final hadToolbar = hasSelectionToolbar;
    _removeSelectionToolbarOverlay();
    if (hadToolbar) _notify();
  }

  void _clearNativeSelectionFor(int paragraphIndex) {
    final state = _paragraphKeys[paragraphIndex]?.currentState;
    if (state == null || !state.mounted) return;
    final region = state.selectableRegion;
    region.hideToolbar();
    region.clearSelection();
  }

  void clearSelection({bool closeResult = true}) {
    if (_clearingSelection) return;
    final selectedParagraph = _selectedParagraphIndex;
    final hadState =
        hasSelectionToolbar ||
        (closeResult && hasSelectionResult) ||
        _selectedText != null ||
        selectedParagraph != null;
    if (!hadState) return;
    _clearingSelection = true;
    try {
      _removeSelectionToolbarOverlay();
      if (closeResult) {
        _selectionActionSeq++;
        _cancelSelectionAction();
        _removeSelectionResultOverlay();
        _selectionResultTitle = null;
        _selectionResultText = null;
        _selectionResultLoading = false;
        _selectionResultStructuredContext = false;
        _selectionResultStructuredAnalysis = false;
        _selectionResultIsError = false;
        _selectionResultRefresh = null;
      }
      _selectedText = null;
      _selectedParagraphIndex = null;
      _selectedStartOffset = null;
      _selectedEndOffset = null;
      _selectionPointerAnchor = null;
      _selectionAnchor = null;
      _selectionRect = null;
      if (selectedParagraph != null) {
        _clearNativeSelectionFor(selectedParagraph);
      }
      _notify();
    } finally {
      _clearingSelection = false;
    }
  }

  void closeSelectionResult() {
    clearSelection();
  }

  void closeSavedWordHover() {
    _savedWordHoverTimer?.cancel();
    _savedWordHoverCloseTimer?.cancel();
    final hadHover = hasSavedWordHover;
    _removeSavedWordHoverOverlay();
    if (hadHover) _notify();
  }

  void closeAll() {
    closeLookup();
    clearSelection();
    closeSavedWordHover();
  }

  void onReaderPointerDown(Offset position) {
    _isPointerDown = true;
    _savedWordHoverTimer?.cancel();
    final selectedParagraph = _selectedParagraphIndex;
    if (selectedParagraph != null &&
        !hasSelectionToolbar &&
        !hasSelectionResult) {
      final renderObject = _paragraphKeys[selectedParagraph]?.currentContext
          ?.findRenderObject();
      if (renderObject is RenderBox && renderObject.attached) {
        final rect =
            renderObject.localToGlobal(Offset.zero) & renderObject.size;
        if (!rect.contains(position)) {
          clearSelection();
        }
      }
    }
  }

  void onReaderPointerUp(Offset position) {
    _isPointerDown = false;
    final paragraphIndex = _selectedParagraphIndex;
    final context = _hostContext;
    if (context == null ||
        !context.mounted ||
        paragraphIndex == null ||
        _selectedText == null ||
        hasSelectionToolbar ||
        hasSelectionResult) {
      return;
    }
    _showSelectionToolbarFor(paragraphIndex, position);
  }

  void onReaderPointerCancel() {
    _isPointerDown = false;
  }

  /// 计算尽量不遮挡 [avoidRect] 的浮层初始位置：
  /// 优先放在下方，其次上方、右侧、左侧；均放不下时取重叠面积最小的夹紧位置。
  @visibleForTesting
  static Offset positionAvoidingRect({
    required Rect avoidRect,
    required Size viewportSize,
    required Size cardSize,
    double margin = 8.0,
    double gap = 12.0,
  }) {
    final cardWidth = math.min(
      cardSize.width,
      math.max(0.0, viewportSize.width - margin * 2),
    );
    final cardHeight = math.min(
      cardSize.height,
      math.max(0.0, viewportSize.height - margin * 2),
    );
    final minX = margin;
    final maxX = math.max(margin, viewportSize.width - margin - cardWidth);
    final minY = margin;
    final maxY = math.max(margin, viewportSize.height - margin - cardHeight);

    final centeredX =
        (avoidRect.center.dx - cardWidth / 2).clamp(minX, maxX).toDouble();
    final alignedY = avoidRect.top.clamp(minY, maxY).toDouble();

    final belowTop = avoidRect.bottom + gap;
    final aboveTop = avoidRect.top - gap - cardHeight;
    final rightLeft = avoidRect.right + gap;
    final leftLeft = avoidRect.left - gap - cardWidth;

    final candidates = <Offset>[
      Offset(centeredX, belowTop),
      Offset(centeredX, aboveTop),
      Offset(rightLeft, alignedY),
      Offset(leftLeft, alignedY),
    ];

    for (final candidate in candidates) {
      final fitsX = candidate.dx >= minX && candidate.dx <= maxX;
      final fitsY = candidate.dy >= minY && candidate.dy <= maxY;
      if (fitsX && fitsY) {
        return candidate;
      }
    }

    var best = Offset(
      candidates.first.dx.clamp(minX, maxX).toDouble(),
      candidates.first.dy.clamp(minY, maxY).toDouble(),
    );
    var bestOverlap = double.infinity;
    for (final candidate in candidates) {
      final clamped = Offset(
        candidate.dx.clamp(minX, maxX).toDouble(),
        candidate.dy.clamp(minY, maxY).toDouble(),
      );
      final overlap = (clamped & Size(cardWidth, cardHeight)).intersect(
        avoidRect,
      );
      final area = overlap.isEmpty ? 0.0 : overlap.width * overlap.height;
      if (area < bestOverlap) {
        bestOverlap = area;
        best = clamped;
      }
    }
    return best;
  }

  Offset _positionForAnchor(
    Offset anchor,
    Size size,
    double width,
    double height, {
    required bool preferAbove,
  }) {
    final left = (anchor.dx - width / 2)
        .clamp(8.0, math.max(8.0, size.width - width - 8))
        .toDouble();
    var top = preferAbove ? anchor.dy - height - 10 : anchor.dy + 18;
    if (preferAbove && top < 8) top = anchor.dy + 14;
    if (!preferAbove && top + height > size.height) {
      top = anchor.dy - height - 18;
    }
    top = top.clamp(8.0, math.max(8.0, size.height - height - 8)).toDouble();
    return Offset(left, top);
  }

  void _showMessage(String message) {
    final context = _hostContext;
    if (context == null || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  SavedWordContext? _activeSavedWordByLemma(String lemma) {
    final target = normalizeReadingLemma(lemma);
    if (target.isEmpty) return null;
    for (final item in _controller.activeSavedWords) {
      if (normalizeReadingLemma(item.lemma) == target) {
        return item;
      }
    }
    return null;
  }

  WordLookupResult _applyActiveArticleContext(
    WordLookupResult result,
    SavedWordContext? savedInArticle,
  ) {
    if (result.source != WordLookupSource.localWordbook &&
        savedInArticle == null) {
      return result;
    }
    final activeSentence = savedInArticle?.sentence.trim();
    final hasActiveSentence =
        activeSentence != null && activeSentence.isNotEmpty;
    final contextSentence = hasActiveSentence
        ? activeSentence
        : _lookupSentence?.trim();
    final contextTranslation = hasActiveSentence
        ? savedInArticle?.sentenceTranslation
        : null;
    if (contextSentence == null || contextSentence.isEmpty) {
      return result;
    }
    final dictionaryExamples = result.examples
        .where((item) => item.source != 'saved')
        .toList(growable: false);
    final mergedExamples = mergeWordLookupExamples(
      primaryExample: contextSentence,
      primaryTranslation: contextTranslation,
      dictionaryExamples: dictionaryExamples,
      primarySense: savedInArticle != null ? '收藏例句' : '当前语境',
      primarySource: 'saved',
    );
    return result.copyWith(
      example: mergedExamples.isNotEmpty
          ? mergedExamples.first.en
          : contextSentence,
      exampleTranslation: mergedExamples.isNotEmpty
          ? mergedExamples.first.zh
          : contextTranslation,
      examples: mergedExamples,
    );
  }

  Future<void> onWordTap(
    BuildContext context,
    int paragraphIndex,
    int tokenIndex,
    String word,
    Offset globalPosition, {
    String? sentenceOverride,
  }) async {
    _hostContext = context;
    closeLookup();
    clearSelection();
    closeSavedWordHover();
    final paragraph = _paragraphs[paragraphIndex];
    final activeSaved = _controller.activeSavedWordFor(word);
    final cachedWord = activeSaved ?? _controller.savedWordFor(word);
    final seq = ++_lookupSeq;
    _lookupQuery = word;
    final trimmedOverride = sentenceOverride?.trim();
    _lookupSentence = (trimmedOverride != null && trimmedOverride.isNotEmpty)
        ? trimmedOverride
        : firstSentenceContaining(paragraph, word);
    _lookupParagraphIndex = paragraphIndex;
    _lookupTokenIndex = tokenIndex >= 0 ? tokenIndex : null;
    _lookupAnchor = globalPosition;

    final instantRaw = _lookupService.peekSync(word);
    final savedForInstant = instantRaw == null
        ? null
        : _activeSavedWordByLemma(instantRaw.lemma);
    final instantResult = instantRaw == null
        ? null
        : _applyActiveArticleContext(instantRaw, savedForInstant);

    _lookupLoading = instantResult == null;
    _lookupResult = instantResult;
    _lookupError = null;
    _lookupSaved = savedForInstant != null;
    _lookupSaving = false;
    _lookupContextMeaning = savedForInstant?.contextMeaning;
    _lookupContextLoading = false;
    _lookupContextError = null;
    _lookupContextSaved = savedForInstant?.contextMeaning?.isNotEmpty == true;
    _notify();
    _insertLookupOverlay();
    if (instantResult != null) return;
    try {
      final lookedUp = await _lookupService.lookup(word);
      if (_disposed || seq != _lookupSeq) return;
      final resolved =
          lookedUp ??
          (cachedWord != null
              ? WordLookupResult(
                  query: word,
                  lemma: cachedWord.lemma,
                  definition: cachedWord.definition,
                  pronunciation: cachedWord.pronunciation,
                  source: WordLookupSource.localWordbook,
                  example: activeSaved?.sentence ?? _lookupSentence,
                  exampleTranslation: activeSaved?.sentenceTranslation,
                )
              : null);
      final savedInArticle = resolved == null
          ? null
          : _activeSavedWordByLemma(resolved.lemma);
      final finalResult = resolved == null
          ? null
          : _applyActiveArticleContext(resolved, savedInArticle);
      _lookupLoading = false;
      _lookupResult = finalResult;
      _lookupSaved = savedInArticle != null;
      _lookupContextMeaning = savedInArticle?.contextMeaning;
      _lookupContextSaved = savedInArticle?.contextMeaning?.isNotEmpty == true;
      _lookupError = finalResult == null ? '暂未查到 “$word” 的释义' : null;
      _markLookupNeedsBuild();
    } catch (error) {
      if (_disposed || seq != _lookupSeq) return;
      final exactCached =
          cachedWord != null &&
              normalizeReadingLemma(cachedWord.lemma) ==
                  normalizeLookupWord(word)
          ? cachedWord
          : null;
      if (exactCached != null) {
        final savedInArticle = _activeSavedWordByLemma(exactCached.lemma);
        final fallback = _applyActiveArticleContext(
          WordLookupResult(
            query: word,
            lemma: exactCached.lemma,
            definition: exactCached.definition,
            pronunciation: exactCached.pronunciation,
            source: WordLookupSource.localWordbook,
            example: savedInArticle?.sentence ?? _lookupSentence,
            exampleTranslation: savedInArticle?.sentenceTranslation,
          ),
          savedInArticle,
        );
        _lookupLoading = false;
        _lookupResult = fallback;
        _lookupSaved = savedInArticle != null;
        _lookupContextMeaning = savedInArticle?.contextMeaning;
        _lookupContextSaved =
            savedInArticle?.contextMeaning?.isNotEmpty == true;
        _lookupError = null;
        _markLookupNeedsBuild();
        return;
      }
      _lookupLoading = false;
      _lookupError = '查词失败：$error';
      _markLookupNeedsBuild();
    }
  }

  void _insertLookupOverlay() {
    final context = _hostContext;
    if (context == null || !context.mounted) return;
    final anchor = _lookupAnchor ?? Offset.zero;
    final position = _positionForAnchor(
      anchor,
      MediaQuery.sizeOf(context),
      320,
      380,
      preferAbove: false,
    );
    _showOverlay(
      ReaderOverlayKind.lookup,
      OverlayEntry(
        builder: (context) => Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: closeLookup,
                child: const ColoredBox(color: Colors.transparent),
              ),
            ),
            _DraggableOverlayCard(
              initial: position,
              colors: _colors(),
              showTopHandle: false,
              builder: (context, onDragUpdate) => Material(
                color: Colors.transparent,
                child: StudyWordPopover(
                  query: _lookupQuery ?? '',
                  loading: _lookupLoading,
                  result: _lookupResult,
                  error: _lookupError,
                  saved: _lookupSaved,
                  saving: _lookupSaving,
                  readingMode: true,
                  readerColors: _colors(),
                  onSpeak: () {
                    final text = _lookupResult?.lemma ?? _lookupQuery ?? '';
                    unawaited(_speechCoordinator.speakShort(text));
                  },
                  onSave: _saveLookupWord,
                  onUnsave: _unsaveLookupWord,
                  contextMeaning: _lookupContextMeaning,
                  contextMeaningLoading: _lookupContextLoading,
                  contextMeaningError: _lookupContextError,
                  contextMeaningSaved: _lookupContextSaved,
                  onExplainContext: _explainLookupContext,
                  onSaveContextMeaning: _saveLookupContextMeaning,
                  onDragUpdate: onDragUpdate,
                  onRetry: _lookupQuery == null
                      ? null
                      : () => _onWordTap(
                          _lookupParagraphIndex,
                          _lookupTokenIndex ?? 0,
                          _lookupQuery!,
                          _lookupAnchor ?? Offset.zero,
                        ),
                  onClose: closeLookup,
                  onPointerEnter: () {},
                  onPointerExit: () {},
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _onWordTap(
    int paragraphIndex,
    int tokenIndex,
    String word,
    Offset position,
  ) {
    final context = _hostContext;
    if (context == null) return Future<void>.value();
    return onWordTap(context, paragraphIndex, tokenIndex, word, position);
  }

  Future<void> _unsaveLookupWord() async {
    final result = _lookupResult;
    if (result == null || _lookupSaving) return;
    final saved = _activeSavedWordByLemma(result.lemma);
    if (saved == null) return;
    final seq = _lookupSeq;
    _lookupSaving = true;
    _markLookupNeedsBuild();
    try {
      await _controller.deleteSavedWord(saved.id);
      if (_disposed || seq != _lookupSeq) return;
      _lookupSaved = false;
      _lookupContextSaved = false;
    } catch (error) {
      if (!_disposed && seq == _lookupSeq) _showMessage('取消收藏失败：$error');
    } finally {
      if (!_disposed && seq == _lookupSeq) {
        _lookupSaving = false;
        _markLookupNeedsBuild();
      }
    }
  }

  Future<void> _saveLookupWord() async {
    final result = _lookupResult;
    if (result == null || _lookupSaving || _lookupSaved) return;
    final seq = _lookupSeq;
    _lookupSaving = true;
    _markLookupNeedsBuild();
    try {
      await _controller.saveLookupWord(
        result: result,
        sentence: _lookupSentence ?? result.example ?? '',
        paragraphIndex: _lookupParagraphIndex,
        contextMeaning: _lookupContextMeaning,
      );
      if (_disposed || seq != _lookupSeq) return;
      final savedInArticle = _activeSavedWordByLemma(result.lemma);
      if (_lookupResult == result) {
        _lookupResult = _applyActiveArticleContext(
          result.copyWith(
            source: WordLookupSource.localWordbook,
            localWordId: savedInArticle?.id,
          ),
          savedInArticle,
        );
      }
      _lookupSaving = false;
      _lookupSaved = true;
      _lookupContextSaved = _lookupContextMeaning?.isNotEmpty == true;
      _markLookupNeedsBuild();
    } catch (error) {
      if (_disposed || seq != _lookupSeq) return;
      _lookupSaving = false;
      _markLookupNeedsBuild();
      _showMessage('收藏到积累本失败：$error');
    }
  }

  Future<void> _explainLookupContext() async {
    final result = _lookupResult;
    final sentence = _lookupSentence;
    if (result == null || sentence == null || _lookupContextLoading) return;
    final seq = _lookupSeq;
    final forceRefresh = _lookupContextMeaning != null;
    _lookupContextCancelToken?.cancel();
    final cancelToken = AiCancelToken();
    _lookupContextCancelToken = cancelToken;
    _lookupContextLoading = true;
    _lookupContextError = null;
    _lookupContextSaved = false;
    if (forceRefresh) _lookupContextMeaning = null;
    _markLookupNeedsBuild();
    try {
      final meaning = await _controller.explainWordInContext(
        word: result.lemma,
        sentence: sentence,
        forceRefresh: forceRefresh,
        onPartial: (partial) {
          if (_disposed || seq != _lookupSeq || _lookupResult != result) return;
          _lookupContextMeaning = partial;
          _markLookupNeedsBuild();
        },
        cancelToken: cancelToken,
      );
      if (_disposed || seq != _lookupSeq || _lookupResult != result) return;
      _lookupContextMeaning = meaning;
      _lookupContextLoading = false;
      _lookupContextSaved = false;
      _markLookupNeedsBuild();
    } on AiCancelledException {
      if (_disposed || seq != _lookupSeq || _lookupResult != result) return;
      _lookupContextLoading = false;
      _markLookupNeedsBuild();
    } catch (error) {
      if (_disposed || seq != _lookupSeq || _lookupResult != result) return;
      _lookupContextLoading = false;
      _lookupContextError = '$error';
      _markLookupNeedsBuild();
    } finally {
      if (identical(_lookupContextCancelToken, cancelToken)) {
        _lookupContextCancelToken = null;
      }
    }
  }

  Future<void> _saveLookupContextMeaning() async {
    final result = _lookupResult;
    final meaning = _lookupContextMeaning;
    if (result == null || meaning == null || _lookupContextSaved) return;
    _lookupSaving = true;
    _markLookupNeedsBuild();
    try {
      await _controller.saveLookupWord(
        result: result,
        sentence: _lookupSentence ?? result.example ?? '',
        paragraphIndex: _lookupParagraphIndex,
        contextMeaning: meaning,
      );
      if (_disposed) return;
      _lookupSaving = false;
      _lookupSaved = true;
      _lookupContextSaved = true;
      _markLookupNeedsBuild();
    } catch (error) {
      if (_disposed) return;
      _lookupSaving = false;
      _markLookupNeedsBuild();
      _showMessage('保存语境义失败：$error');
    }
  }

  void onWordHoverEnter(
    BuildContext context,
    int paragraphIndex,
    int tokenIndex,
    String word,
    Offset position,
  ) {
    _hostContext = context;
    if (_isPointerDown ||
        hasLookup ||
        hasSelectionToolbar ||
        hasSelectionResult) {
      return;
    }
    final saved =
        _controller.activeSavedWordFor(word) ?? _controller.savedWordFor(word);
    if (saved == null) return;
    _savedWordHoverTimer?.cancel();
    _savedWordHoverCloseTimer?.cancel();
    _savedWordHoverTimer = Timer(const Duration(milliseconds: 450), () {
      if (!_disposed &&
          context.mounted &&
          !_isPointerDown &&
          !hasLookup &&
          !hasSelectionToolbar &&
          !hasSelectionResult) {
        _showSavedWordHover(saved, position);
      }
    });
  }

  void onWordHoverExit(BuildContext context, int tokenIndex) {
    _savedWordHoverTimer?.cancel();
    _savedWordHoverCloseTimer?.cancel();
    _savedWordHoverCloseTimer = Timer(
      const Duration(milliseconds: 180),
      closeSavedWordHover,
    );
  }

  void _showSavedWordHover(SavedWordContext saved, Offset position) {
    final context = _hostContext;
    if (context == null || !context.mounted) return;
    closeSavedWordHover();
    final size = MediaQuery.sizeOf(context);
    const width = 280.0;
    const height = 170.0;
    final left = (position.dx + 14)
        .clamp(8.0, math.max(8.0, size.width - width - 8))
        .toDouble();
    var top = position.dy + 14;
    if (top + height > size.height) top = position.dy - height - 14;
    top = top.clamp(8.0, math.max(8.0, size.height - height - 8)).toDouble();
    _showOverlay(
      ReaderOverlayKind.savedWord,
      OverlayEntry(
        builder: (context) => Stack(
          children: [
            Positioned(
              left: left,
              top: top,
              child: MouseRegion(
                onEnter: (_) => _savedWordHoverCloseTimer?.cancel(),
                onExit: (_) => onWordHoverExit(context, -1),
                child: ReaderSavedWordHoverCard(
                  saved: saved,
                  colors: _colors(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void onSelectionChanged(
    BuildContext context,
    int paragraphIndex,
    SelectedContent? content,
  ) {
    if (_clearingSelection) return;
    _hostContext = context;
    final text = content?.plainText.trim() ?? '';
    if (text.isEmpty) {
      if (_selectedParagraphIndex != null &&
          _selectedParagraphIndex != paragraphIndex) {
        return;
      }
      final hadState =
          hasSelectionToolbar ||
          hasSelectionResult ||
          _selectedText != null ||
          _selectedParagraphIndex != null;
      _removeSelectionToolbarOverlay();
      _removeSelectionResultOverlay();
      _selectionResultTitle = null;
      _selectionResultText = null;
      _selectionResultLoading = false;
      _selectionResultStructuredContext = false;
      _selectionResultStructuredAnalysis = false;
      _selectionResultIsError = false;
      _selectedText = null;
      _selectedParagraphIndex = null;
      _selectedStartOffset = null;
      _selectedEndOffset = null;
      _selectionPointerAnchor = null;
      _selectionAnchor = null;
      _selectionRect = null;
      if (hadState) _notify();
      return;
    }
    final previousParagraph = _selectedParagraphIndex;
    if (previousParagraph != null && previousParagraph != paragraphIndex) {
      _clearingSelection = true;
      try {
        _clearNativeSelectionFor(previousParagraph);
      } finally {
        _clearingSelection = false;
      }
    }
    _selectedText = text;
    _selectedParagraphIndex = paragraphIndex;
    _notify();
    if (_isPointerDown) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed ||
          _isPointerDown ||
          _selectedText != text ||
          _selectedParagraphIndex != paragraphIndex ||
          !context.mounted) {
        return;
      }
      _showSelectionToolbarFor(paragraphIndex, _selectionPointerAnchor);
    });
  }

  void onSelectionPointerUp(
    BuildContext context,
    int paragraphIndex,
    Offset position,
  ) {
    _hostContext = context;
    _isPointerDown = false;
    _selectionPointerAnchor = position;
    final text = _selectedText;
    if (!context.mounted ||
        text == null ||
        _selectedParagraphIndex != paragraphIndex) {
      return;
    }
    _showSelectionToolbarFor(paragraphIndex, position);
  }

  void _showSelectionToolbarFor(int paragraphIndex, Offset? pointerPosition) {
    final text = _selectedText;
    if (text == null || _selectedParagraphIndex != paragraphIndex) return;
    final range = _selectionRangeFor(paragraphIndex, text, pointerPosition);
    final fallbackStart = _paragraphs[paragraphIndex].indexOf(text);
    _selectedStartOffset =
        range?.$1 ?? (fallbackStart < 0 ? null : fallbackStart);
    _selectedEndOffset =
        range?.$2 ?? (fallbackStart < 0 ? null : fallbackStart + text.length);
    final anchor = range?.$3 ?? pointerPosition;
    if (anchor == null) return;
    _selectionAnchor = anchor;
    _selectionRect = range?.$4;
    _notify();
    _insertSelectionToolbar(
      anchor,
      _controller.savedPhraseFor(articleId, paragraphIndex, text),
    );
  }

  (int, int, Offset, Rect)? _selectionRangeFor(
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
    (int, int, Offset, Rect)? best;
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
          final firstRect = boxes.first.toRect();
          final anchor = renderParagraph.localToGlobal(
            Offset(firstRect.center.dx, firstRect.top),
          );
          final unionRect = _unionGlobalRect(renderParagraph, boxes);
          final center = renderParagraph.localToGlobal(firstRect.center);
          final distance = pointer == null
              ? localStart.toDouble()
              : (center - pointer).distance;
          if (distance < bestDistance) {
            bestDistance = distance;
            final rawStart = block.rawOffsets[localStart];
            final rawEnd =
                block.rawOffsets[localStart + selectedText.length - 1] + 1;
            best = (rawStart, rawEnd, anchor, unionRect);
          }
        }
        localStart = block.text.indexOf(selectedText, localStart + 1);
      }
    }
    return best;
  }

  Rect _unionGlobalRect(RenderParagraph renderParagraph, List<TextBox> boxes) {
    var localRect = boxes.first.toRect();
    for (final box in boxes.skip(1)) {
      localRect = localRect.expandToInclude(box.toRect());
    }
    return Rect.fromPoints(
      renderParagraph.localToGlobal(localRect.topLeft),
      renderParagraph.localToGlobal(localRect.bottomRight),
    );
  }

  Rect? _sentenceBoundsFor(int? paragraphIndex, String sentence) {
    if (paragraphIndex == null ||
        paragraphIndex < 0 ||
        paragraphIndex >= _paragraphs.length) {
      return null;
    }
    final paragraph = _paragraphs[paragraphIndex];
    final targetStart = _selectedStartOffset;
    var rawStart = -1;
    var searchFrom = 0;
    while (true) {
      final candidate = paragraph.indexOf(sentence, searchFrom);
      if (candidate < 0) break;
      final candidateEnd = candidate + sentence.length;
      if (targetStart != null &&
          targetStart >= candidate &&
          targetStart < candidateEnd) {
        rawStart = candidate;
        break;
      }
      if (rawStart < 0) rawStart = candidate;
      searchFrom = candidate + 1;
    }
    if (rawStart < 0) return null;
    final rawEnd = rawStart + sentence.length;

    final key = _paragraphKeys[paragraphIndex];
    final renderObject = key?.currentContext?.findRenderObject();
    if (renderObject is! RenderObject) return null;
    final renderParagraphs = <RenderParagraph>[];
    void visit(RenderObject child) {
      if (child is RenderParagraph) renderParagraphs.add(child);
      child.visitChildren(visit);
    }

    renderObject.visitChildren(visit);
    Rect? union;
    for (final block in _renderedParagraphBlocks(paragraph)) {
      var localStart = -1;
      var localEnd = -1;
      for (var i = 0; i < block.rawOffsets.length; i++) {
        final rawOffset = block.rawOffsets[i];
        if (rawOffset >= rawStart && rawOffset < rawEnd) {
          if (localStart < 0) localStart = i;
          localEnd = i + 1;
        }
      }
      if (localStart < 0 || localEnd <= localStart) continue;
      final renderParagraph = renderParagraphs
          .where((item) => item.text.toPlainText() == block.text)
          .firstOrNull;
      if (renderParagraph == null) continue;
      final boxes = renderParagraph.getBoxesForSelection(
        TextSelection(baseOffset: localStart, extentOffset: localEnd),
      );
      if (boxes.isEmpty) continue;
      final blockRect = _unionGlobalRect(renderParagraph, boxes);
      union = union == null ? blockRect : union.expandToInclude(blockRect);
    }
    return union;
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

  void _insertSelectionToolbar(Offset anchor, ReadingAnnotation? saved) {
    final context = _hostContext;
    if (context == null || !context.mounted) return;
    final size = MediaQuery.sizeOf(context);
    final estimatedWidth = math.min(460.0, math.max(200.0, size.width - 16.0));
    final position = _positionForAnchor(
      anchor,
      size,
      estimatedWidth,
      48,
      preferAbove: true,
    );
    _showOverlay(
      ReaderOverlayKind.selectionToolbar,
      OverlayEntry(
        builder: (context) => Stack(
          children: [
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (_) => clearSelection(),
                onPointerSignal: (event) {
                  if (event is PointerScrollEvent) {
                    clearSelection();
                  }
                },
                child: const ColoredBox(color: Colors.transparent),
              ),
            ),
            Positioned(
              left: position.dx,
              top: position.dy,
              child: ReadingSelectionToolbar(
                colors: _colors(),
                onExplain: _explainSelection,
                onTranslate: _translateSelection,
                onAnalyze: _analyzeSelection,
                onSpeak: _speakSelection,
                saved: saved != null,
                onSave: () => _toggleSelection(saved),
                onClose: clearSelection,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String? get _selectedSentence {
    final text = _selectedText;
    final paragraphIndex = _selectedParagraphIndex;
    if (text == null || paragraphIndex == null) return null;
    return firstSentenceContaining(_paragraphs[paragraphIndex], text);
  }

  String? _selectionTranslationContext(int? paragraphIndex, String selected) {
    if (paragraphIndex == null ||
        paragraphIndex < 0 ||
        paragraphIndex >= _paragraphs.length) {
      return null;
    }
    final paragraph = _paragraphs[paragraphIndex];
    final start = _selectedStartOffset ?? paragraph.indexOf(selected);
    if (start > 0) {
      final prefix = paragraph.substring(0, start.clamp(0, paragraph.length));
      final extracted = ReadingAiCoordinator.extractTrailingContext(prefix);
      if (extracted != null) return extracted;
    }
    if (paragraphIndex > 0) {
      return ReadingAiCoordinator.extractTrailingContext(
        _paragraphs[paragraphIndex - 1],
      );
    }
    return null;
  }

  Future<void> _explainSelection({bool forceRefresh = false}) async {
    final text = _selectedText;
    final sentence = _selectedSentence;
    if (text == null || sentence == null) return;
    await _runSelectionAction(
      'AI 语境义',
      (onPartial, cancelToken) => _controller.explainWordInContext(
        word: text,
        sentence: sentence,
        forceRefresh: forceRefresh,
        onPartial: onPartial,
        cancelToken: cancelToken,
      ),
      structuredContextMeaning: true,
      avoidRect: _selectionRect,
      onRefresh: () => _runSelectionAction(
        'AI 语境义',
        (onPartial, cancelToken) => _controller.explainWordInContext(
          word: text,
          sentence: sentence,
          forceRefresh: true,
          onPartial: onPartial,
          cancelToken: cancelToken,
        ),
        structuredContextMeaning: true,
        avoidRect: _selectionRect,
      ),
    );
  }

  Future<void> _translateSelection({bool forceRefresh = false}) async {
    final text = _selectedText;
    if (text == null) return;
    final previousContext = _selectionTranslationContext(
      _selectedParagraphIndex,
      text,
    );
    await _runSelectionAction(
      '选区翻译',
      (onPartial, cancelToken) => _controller.translateText(
        text,
        previousContext: previousContext,
        forceRefresh: forceRefresh,
        onPartial: onPartial,
        cancelToken: cancelToken,
      ),
      avoidRect: _selectionRect,
      onRefresh: () => _runSelectionAction(
        '选区翻译',
        (onPartial, cancelToken) => _controller.translateText(
          text,
          previousContext: previousContext,
          forceRefresh: true,
          onPartial: onPartial,
          cancelToken: cancelToken,
        ),
        avoidRect: _selectionRect,
      ),
    );
  }

  Future<void> _analyzeSelection({bool forceRefresh = false}) async {
    final sentence = _selectedSentence;
    if (sentence == null) return;
    final avoidRect =
        _sentenceBoundsFor(_selectedParagraphIndex, sentence) ?? _selectionRect;
    await _runSelectionAction(
      '长难句分析',
      (onPartial, cancelToken) => _controller.analyzeSentence(
        sentence,
        forceRefresh: forceRefresh,
        onPartial: onPartial,
        cancelToken: cancelToken,
      ),
      structuredSentenceAnalysis: true,
      avoidRect: avoidRect,
      onRefresh: () => _runSelectionAction(
        '长难句分析',
        (onPartial, cancelToken) => _controller.analyzeSentence(
          sentence,
          forceRefresh: true,
          onPartial: onPartial,
          cancelToken: cancelToken,
        ),
        structuredSentenceAnalysis: true,
        avoidRect: avoidRect,
      ),
    );
  }

  Future<void> _speakSelection() async {
    final text = _selectedText;
    if (text == null) return;
    clearSelection();
    await _speechCoordinator.speakShort(text);
  }

  Future<void> _toggleSelection(ReadingAnnotation? saved) async {
    final text = _selectedText;
    final paragraphIndex = _selectedParagraphIndex;
    if (text == null || paragraphIndex == null) return;
    if (saved != null) {
      await _controller.deleteAnnotation(saved.id);
    } else {
      await _controller.savePhrase(
        articleId: articleId,
        paragraphIndex: paragraphIndex,
        text: text,
        startOffset: _selectedStartOffset,
        endOffset: _selectedEndOffset,
      );
    }
    if (_disposed) return;
    clearSelection();
    _showMessage(saved == null ? '已收藏到本篇短语与句子' : '已取消收藏');
  }

  Future<void> _runSelectionAction(
    String title,
    Future<String> Function(
      void Function(String partial) onPartial,
      AiCancelToken cancelToken,
    )
    action, {
    Future<void> Function()? onRefresh,
    Rect? avoidRect,
    bool structuredContextMeaning = false,
    bool structuredSentenceAnalysis = false,
  }) async {
    final anchor = _selectionAnchor;
    final seq = ++_selectionActionSeq;
    _selectionActionCancelToken?.cancel();
    final cancelToken = AiCancelToken();
    _selectionActionCancelToken = cancelToken;
    closeSelectionToolbar();
    if (_disposed) {
      cancelToken.cancel();
      return;
    }
    _selectionResultTitle = title;
    _selectionResultText = null;
    _selectionResultLoading = true;
    _selectionResultStructuredContext = structuredContextMeaning;
    _selectionResultStructuredAnalysis = structuredSentenceAnalysis;
    _selectionResultIsError = false;
    if (onRefresh != null) {
      _selectionResultRefresh = onRefresh;
    }
    _notify();
    if (_selectionResultOverlay == null) {
      _insertSelectionResult(
        anchor ?? const Offset(80, 120),
        avoidRect: avoidRect,
      );
    } else {
      _selectionResultOverlay?.markNeedsBuild();
    }
    try {
      final result = await action((partial) {
        if (_disposed || seq != _selectionActionSeq) return;
        _selectionResultText = partial;
        _selectionResultOverlay?.markNeedsBuild();
      }, cancelToken);
      if (_disposed || seq != _selectionActionSeq) return;
      _selectionResultText = result;
      _selectionResultLoading = false;
      _selectionResultIsError = false;
      _selectionResultOverlay?.markNeedsBuild();
    } on AiCancelledException {
      if (_disposed || seq != _selectionActionSeq) return;
      _selectionResultLoading = false;
      _selectionResultOverlay?.markNeedsBuild();
    } catch (error) {
      if (_disposed || seq != _selectionActionSeq) return;
      _selectionResultText = '$error';
      _selectionResultLoading = false;
      _selectionResultIsError = true;
      _selectionResultOverlay?.markNeedsBuild();
    } finally {
      if (identical(_selectionActionCancelToken, cancelToken)) {
        _selectionActionCancelToken = null;
      }
    }
  }

  void _insertSelectionResult(Offset anchor, {Rect? avoidRect}) {
    final context = _hostContext;
    if (context == null || !context.mounted) return;
    final viewportSize = MediaQuery.sizeOf(context);
    final cardWidth = math.min(
      360.0,
      math.max(240.0, viewportSize.width - 16.0),
    );
    final targetRect =
        avoidRect ?? Rect.fromCenter(center: anchor, width: 1, height: 24);
    final position = positionAvoidingRect(
      avoidRect: targetRect,
      viewportSize: viewportSize,
      cardSize: Size(cardWidth, 300),
    );
    _showOverlay(
      ReaderOverlayKind.selectionResult,
      OverlayEntry(
        builder: (context) => Stack(
          children: [
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (_) => clearSelection(),
                onPointerSignal: (event) {
                  if (event is PointerScrollEvent) {
                    clearSelection();
                  }
                },
                child: const ColoredBox(color: Colors.transparent),
              ),
            ),
            _DraggableOverlayCard(
              initial: position,
              colors: _colors(),
              showTopHandle: false,
              builder: (context, onDragUpdate) => ReaderSelectionResultCard(
                title: _selectionResultTitle ?? '精读结果',
                text: _selectionResultText,
                loading: _selectionResultLoading,
                colors: _colors(),
                structuredContextMeaning: _selectionResultStructuredContext,
                structuredSentenceAnalysis: _selectionResultStructuredAnalysis,
                isError: _selectionResultIsError,
                onDragUpdate: onDragUpdate,
                onRefresh: _selectionResultRefresh == null
                    ? null
                    : () => unawaited(_selectionResultRefresh!()),
                onClose: clearSelection,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _cancelLookupContext();
    _cancelSelectionAction();
    _savedWordHoverTimer?.cancel();
    _savedWordHoverCloseTimer?.cancel();
    _removeLookupOverlay();
    _removeSelectionToolbarOverlay();
    _removeSelectionResultOverlay();
    _removeSavedWordHoverOverlay();
    super.dispose();
  }
}

/// 可拖动的浮层容器，位置在重建（流式更新）时保持不变。
class _DraggableOverlayCard extends StatefulWidget {
  const _DraggableOverlayCard({
    required this.initial,
    required this.colors,
    this.child,
    this.builder,
    this.showTopHandle = true,
  }) : assert(child != null || builder != null);

  final Offset initial;
  final ReaderColors colors;
  final Widget? child;
  final Widget Function(
    BuildContext context,
    GestureDragUpdateCallback onDragUpdate,
  )?
  builder;
  final bool showTopHandle;

  @override
  State<_DraggableOverlayCard> createState() => _DraggableOverlayCardState();
}

class _DraggableOverlayCardState extends State<_DraggableOverlayCard> {
  late Offset _offset = widget.initial;

  Offset _clampOffset(Offset raw, Size size) {
    return Offset(
      raw.dx.clamp(0.0, math.max(0.0, size.width - 80.0)).toDouble(),
      raw.dy.clamp(0.0, math.max(0.0, size.height - 44.0)).toDouble(),
    );
  }

  void _handleDragUpdate(DragUpdateDetails details, Size size) {
    setState(() {
      _offset = _clampOffset(_offset + details.delta, size);
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final displayOffset = _clampOffset(_offset, size);
    final content =
        widget.builder?.call(
          context,
          (details) => _handleDragUpdate(details, size),
        ) ??
        widget.child!;
    return Positioned.fill(
      child: Stack(
        children: [
          Positioned(
            left: displayOffset.dx,
            top: displayOffset.dy,
            child: Material(
              color: Colors.transparent,
              child: widget.showTopHandle
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        MouseRegion(
                          cursor: SystemMouseCursors.grab,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onPanUpdate: (details) =>
                                _handleDragUpdate(details, size),
                            child: SizedBox(
                              height: 18,
                              child: Center(
                                child: Container(
                                  width: 44,
                                  height: 5,
                                  decoration: BoxDecoration(
                                    color: widget.colors.muted.withValues(
                                      alpha: 0.48,
                                    ),
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        content,
                      ],
                    )
                  : content,
            ),
          ),
        ],
      ),
    );
  }
}
