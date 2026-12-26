import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../services/mobile_tts_service.dart';
import '../state/mobile_app_state.dart';
import '../theme/mobile_theme.dart';
import '../widgets/reader_annotation_dialogs.dart';
import '../widgets/reader_bars.dart';
import '../widgets/reader_display_settings_sheet.dart';
import '../widgets/reader_markdown_text.dart';
import '../widgets/reader_tools_sheet.dart';
import '../widgets/word_lookup_sheet.dart';

const _ttsRates = [0.75, 0.9, 1.0, 1.15, 1.25, 1.5];

class ArticleReaderScreen extends StatefulWidget {
  const ArticleReaderScreen({
    super.key,
    required this.article,
    this.initialParagraphIndex,
  });

  final MobileReadingArticle article;
  final int? initialParagraphIndex;

  @override
  State<ArticleReaderScreen> createState() => _ArticleReaderScreenState();
}

class _ArticleReaderScreenState extends State<ArticleReaderScreen>
    with WidgetsBindingObserver {
  final _scrollCtrl = ScrollController();
  final _searchCtrl = TextEditingController();
  late final MobileTtsService _tts;
  late final MobileAppState _appState;
  late MobileReadingArticle _article;
  late List<String> _paragraphs;
  late List<GlobalKey> _paraKeys;
  late List<MobileTocEntry> _tocEntries;

  List<MobileReadingAnnotation> _annotations = const [];
  List<MobileAiCacheEntry> _aiCache = const [];
  Map<int, String> _paragraphTranslations = const {};
  double _scrollPercent = 0.0;
  double _lastSavedScrollPercent = 0.0;
  bool _restoredPosition = false;
  bool _suppressScrollProgress = false;
  bool _progressDirty = false;
  bool _focusMode = false;
  DateTime? _readingSessionStartedAt;

  // In-article search state
  bool _showSearch = false;
  String _searchQuery = '';
  List<MobileSearchMatch> _searchMatches = const [];
  int _searchMatchIndex = 0;

  // Active tapped-word lookup feedback
  int? _activeLookupParagraph;
  String? _activeLookupWord;

  // TTS state
  bool _ttsActive = false;
  bool _ttsPlaying = false;
  int _ttsParagraphIndex = 0;
  double _ttsRate = 1.0;
  String? _activeUtteranceId;

  @override
  void initState() {
    super.initState();
    _appState = context.read<MobileAppState>();
    _tts = _appState.tts;
    _ttsRate = _appState.ttsRate;
    _article = widget.article;
    _paragraphs = _article.paragraphs;
    _paraKeys = List<GlobalKey>.generate(
      _paragraphs.length,
      (i) => GlobalKey(debugLabel: 'mobile-para-$i'),
    );
    _tocEntries = buildMobileTocEntries(_paragraphs);
    _scrollCtrl.addListener(_onScroll);
    WidgetsBinding.instance.addObserver(this);
    _readingSessionStartedAt = DateTime.now();
    _loadExtras();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _flushReadingDuration();
      _flushPendingProgress();
    } else if (state == AppLifecycleState.resumed) {
      _readingSessionStartedAt ??= DateTime.now();
    }
  }

  void _flushReadingDuration() {
    final started = _readingSessionStartedAt;
    _readingSessionStartedAt = null;
    if (started == null) return;
    final secs = DateTime.now().difference(started).inSeconds;
    if (secs >= 5) {
      // Cap single uninterrupted chunk to 30 minutes to guard idle wake-ups.
      unawaited(_appState.recordReadingDuration(secs.clamp(5, 1800)));
    }
  }

  void _flushPendingProgress() {
    if (!_scrollCtrl.hasClients || _paragraphs.isEmpty) return;
    final max = _scrollCtrl.position.maxScrollExtent;
    if (max <= 0) return;
    final pct = (_scrollCtrl.offset / max).clamp(0.0, 1.0);
    if ((pct - _lastSavedScrollPercent).abs() < 0.002) return;
    _lastSavedScrollPercent = pct;
    _scrollPercent = pct;
    _progressDirty = true;
    final pIdx = (pct * (_paragraphs.length - 1)).round();
    unawaited(
      _appState.updateReadingProgress(
        articleId: widget.article.id,
        paragraphIndex: pIdx,
        percent: pct,
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _flushReadingDuration();
    _flushPendingProgress();
    _tts.onDone = null;
    _tts.onError = null;
    _tts.stop();
    _scrollCtrl.removeListener(_onScroll);
    _scrollCtrl.dispose();
    _searchCtrl.dispose();
    if (_progressDirty) {
      _appState.scheduleAutoSync();
    }
    super.dispose();
  }

  Map<int, String> _buildParagraphTranslations(
    List<MobileAiCacheEntry> aiCache,
    List<String> paragraphs,
  ) {
    final map = <int, String>{};
    if (aiCache.isEmpty || paragraphs.isEmpty) return map;
    String norm(String raw) => raw.replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase();
    for (final entry in aiCache) {
      final kind = entry.kind.trim().isNotEmpty
          ? entry.kind.trim()
          : (entry.key.contains('|') ? entry.key.split('|').first : '');
      if (kind != 'translate') continue;
      final content = entry.content.trim();
      if (content.isEmpty) continue;
      final sep = entry.key.indexOf('|');
      final keyText = sep >= 0 && sep + 1 < entry.key.length
          ? entry.key.substring(sep + 1).trim()
          : '';
      if (keyText.isEmpty) continue;
      final normKey = norm(keyText);
      for (var i = 0; i < paragraphs.length; i++) {
        if (map.containsKey(i)) continue;
        final pTrim = paragraphs[i].trim();
        if (pTrim == keyText || norm(pTrim) == normKey) {
          map[i] = content;
          break;
        }
      }
    }
    return map;
  }

  Future<void> _loadExtras() async {
    final store = _appState.store;
    if (store == null || !store.db.isOpen) return;
    try {
      final anns = await store.listAnnotations(widget.article.id);
      if (!mounted || !store.db.isOpen) return;
      final ai = await store.listAiCacheForArticle(
        widget.article.id,
        paragraphs: _paragraphs,
      );
      if (!mounted || !store.db.isOpen) return;
      final prog = await store.getProgress(widget.article.id);
      if (!mounted) return;
      final initialPct = prog?.percent ?? 0.0;
      setState(() {
        _annotations = anns;
        _aiCache = ai;
        _paragraphTranslations = _buildParagraphTranslations(ai, _paragraphs);
        _scrollPercent = initialPct;
        _lastSavedScrollPercent = initialPct;
      });
      if (!_restoredPosition) {
        _restoredPosition = true;
        final targetPara = widget.initialParagraphIndex ??
            (prog != null && prog.paragraphIndex > 0
                ? prog.paragraphIndex
                : null);
        if (targetPara != null &&
            targetPara > 0 &&
            targetPara < _paragraphs.length) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _jumpToParagraph(
                targetPara,
                animate: false,
                suppressProgress: true,
              );
            }
          });
        }
      }
    } catch (e, st) {
      if (mounted && store.db.isOpen) {
        debugPrint('[ArticleReaderScreen] loadExtras failed: $e\n$st');
      }
    }
  }

  void _onScroll() {
    if (_suppressScrollProgress || !_scrollCtrl.hasClients) return;
    final max = _scrollCtrl.position.maxScrollExtent;
    if (max <= 0) return;
    final pct = (_scrollCtrl.offset / max).clamp(0.0, 1.0);
    if ((pct - _scrollPercent).abs() >= 0.03 ||
        (pct >= 0.995 && _lastSavedScrollPercent < 0.995)) {
      setState(() => _scrollPercent = pct);
      _lastSavedScrollPercent = pct;
      _progressDirty = true;
      final pIdx =
          _paragraphs.isNotEmpty ? (pct * (_paragraphs.length - 1)).round() : 0;
      _appState.updateReadingProgress(
        articleId: widget.article.id,
        paragraphIndex: pIdx,
        percent: pct,
      );
    }
  }

  int _currentVisibleParagraphIndex() {
    if (_paragraphs.isEmpty) return 0;
    final topEdge = MediaQuery.paddingOf(context).top + 72.0;
    var bestIdx = -1;
    var bestDist = double.infinity;
    for (var i = 0; i < _paraKeys.length; i++) {
      final ctx = _paraKeys[i].currentContext;
      if (ctx == null) continue;
      final ro = ctx.findRenderObject();
      if (ro is! RenderBox || !ro.hasSize) continue;
      final dy = ro.localToGlobal(Offset.zero).dy;
      final bottom = dy + ro.size.height;
      if (bottom < topEdge) continue;
      final dist = (dy - topEdge).abs();
      if (dist < bestDist) {
        bestDist = dist;
        bestIdx = i;
      }
    }
    if (bestIdx >= 0) return bestIdx;
    return (_scrollPercent * (_paragraphs.length - 1))
        .round()
        .clamp(0, _paragraphs.length - 1);
  }

  Future<void> _jumpToParagraph(
    int index, {
    bool animate = true,
    bool suppressProgress = false,
  }) async {
    if (_paragraphs.isEmpty) return;
    final clamped = index.clamp(0, _paragraphs.length - 1);
    if (suppressProgress) {
      _suppressScrollProgress = true;
    }
    try {
      final ctx = _paraKeys[clamped].currentContext;
      if (ctx != null) {
        await Scrollable.ensureVisible(
          ctx,
          duration: animate ? const Duration(milliseconds: 260) : Duration.zero,
          curve: Curves.easeOutCubic,
          alignment: 0.12,
        );
        return;
      }
      if (!_scrollCtrl.hasClients) return;
      final max = _scrollCtrl.position.maxScrollExtent;
      if (max <= 0) return;
      final targetOffset =
          (_paragraphs.length <= 1 ? 0.0 : clamped / (_paragraphs.length - 1)) *
              max;
      if (animate) {
        await _scrollCtrl.animateTo(
          targetOffset,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        );
      } else {
        _scrollCtrl.jumpTo(targetOffset);
      }
    } finally {
      if (suppressProgress) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _suppressScrollProgress = false;
        });
      }
    }
  }

  // ------------------------------------------------------------------
  // In-Article Search
  // ------------------------------------------------------------------

  void _toggleSearch() {
    setState(() {
      _showSearch = !_showSearch;
      if (!_showSearch) {
        _searchCtrl.clear();
        _searchQuery = '';
        _searchMatches = const [];
        _searchMatchIndex = 0;
      }
    });
  }

  void _onSearchChanged(String raw) {
    final matches = findMobileSearchMatches(_paragraphs, raw);
    setState(() {
      _searchQuery = raw;
      _searchMatches = matches;
      _searchMatchIndex = 0;
    });
    if (matches.isNotEmpty) {
      _jumpToParagraph(matches.first.paragraphIndex);
    }
  }

  void _stepSearch(int delta) {
    if (_searchMatches.isEmpty) return;
    final next =
        (_searchMatchIndex + delta + _searchMatches.length) %
            _searchMatches.length;
    setState(() => _searchMatchIndex = next);
    _jumpToParagraph(_searchMatches[next].paragraphIndex);
  }

  // ------------------------------------------------------------------
  // Native Offline TTS (Paragraph & Full Article)
  // ------------------------------------------------------------------

  String _plainTextForTts(String markdown) {
    return markdown
        .replaceAll(RegExp(r'^#{1,4}\s+', multiLine: true), '')
        .replaceAll(RegExp(r'^>\s?', multiLine: true), '')
        .replaceAll(RegExp(r'\*\*([^*]+)\*\*'), r'$1')
        .replaceAll(RegExp(r'\*([^*]+)\*'), r'$1')
        .replaceAll('`', '')
        .trim();
  }

  Future<void> _startTtsFrom(int paragraphIndex) async {
    if (_paragraphs.isEmpty) return;
    final clamped = paragraphIndex.clamp(0, _paragraphs.length - 1);
    final tts = _tts;
    tts.onDone = (uttId) {
      if (!mounted || !_ttsPlaying || uttId != _activeUtteranceId) return;
      if (_ttsParagraphIndex + 1 < _paragraphs.length) {
        _startTtsFrom(_ttsParagraphIndex + 1);
      } else {
        setState(() => _ttsPlaying = false);
      }
    };
    tts.onError = (uttId, reason) {
      if (!mounted) return;
      setState(() {
        _ttsPlaying = false;
        _ttsActive = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            reason?.isNotEmpty == true
                ? reason!
                : '离线语音朗读失败，请检查手机系统英语 TTS 语音包。',
          ),
        ),
      );
    };
    setState(() {
      _ttsActive = true;
      _ttsPlaying = true;
      _ttsParagraphIndex = clamped;
    });
    _jumpToParagraph(clamped);
    final text = _plainTextForTts(_paragraphs[clamped]);
    final id = await tts.speak(
      text,
      rate: _ttsRate,
      uk: _appState.preferUkAccent,
    );
    if (!mounted) return;
    if (id == null) {
      setState(() {
        _ttsPlaying = false;
        _ttsActive = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('当前设备语音朗读不可用，请检查系统文字转语音（TTS）设置。'),
        ),
      );
      return;
    }
    _activeUtteranceId = id;
  }

  Future<void> _toggleTtsPlayPause() async {
    if (_ttsPlaying) {
      _activeUtteranceId = null;
      await _tts.stop();
      if (mounted) setState(() => _ttsPlaying = false);
    } else {
      await _startTtsFrom(_ttsParagraphIndex);
    }
  }

  Future<void> _stopTts() async {
    _activeUtteranceId = null;
    await _tts.stop();
    if (mounted) {
      setState(() {
        _ttsActive = false;
        _ttsPlaying = false;
      });
    }
  }

  Future<void> _cycleTtsRate() async {
    final idx = _ttsRates.indexOf(_ttsRate);
    final next = _ttsRates[(idx + 1) % _ttsRates.length];
    setState(() => _ttsRate = next);
    await _appState.setTtsRate(next);
    if (_ttsPlaying) {
      await _startTtsFrom(_ttsParagraphIndex);
    }
  }

  // ------------------------------------------------------------------
  // Bookmarks, Notes & Paragraph Actions
  // ------------------------------------------------------------------

  MobileReadingAnnotation? _bookmarkForParagraph(int pIdx) {
    for (final ann in _annotations) {
      if (ann.paragraphIndex == pIdx && ann.kind == 'bookmark') return ann;
    }
    return null;
  }

  Future<void> _toggleBookmark(int pIdx, String para) async {
    final existing = _bookmarkForParagraph(pIdx);
    if (existing != null) {
      await _appState.deleteAnnotation(existing.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已取消第 ${pIdx + 1} 段书签')),
        );
      }
    } else {
      await _appState.addAnnotation(
        articleId: widget.article.id,
        paragraphIndex: pIdx,
        kind: 'bookmark',
        selectedText: para.length > 140 ? para.substring(0, 140) : para,
        note: '',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已收藏第 ${pIdx + 1} 段为书签')),
        );
      }
    }
    await _loadExtras();
  }

  Future<void> _openParagraphActions(
    BuildContext sheetContext,
    int pIdx,
    String para,
  ) {
    return showParagraphActionsSheet(
      context: sheetContext,
      paragraphIndex: pIdx,
      hasBookmark: _bookmarkForParagraph(pIdx) != null,
      onSpeakFromHere: () => _startTtsFrom(pIdx),
      onToggleBookmark: () => _toggleBookmark(pIdx, para),
      onAddNote: () => _openParagraphNoteDialog(sheetContext, pIdx, para),
      onSelectPhrase: () => showPhraseSelectionSheet(
        context: sheetContext,
        paragraphIndex: pIdx,
        paragraph: para,
        onLookupPhrase: (phrase) => showWordLookupSheet(
          context: sheetContext,
          word: phrase,
          sourceType: 'reading',
          sentence: para,
          articleId: _article.id,
          sourceTitle: _article.title,
          paragraphIndex: pIdx,
        ),
        onAnnotatePhrase: (phrase) => _openParagraphNoteDialog(
          sheetContext,
          pIdx,
          para,
          initialSnippet: phrase,
        ),
      ),
      onCopyText: () {
        Clipboard.setData(ClipboardData(text: para));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已复制段落内容')),
        );
      },
    );
  }

  Future<void> _openParagraphNoteDialog(
    BuildContext dialogContext,
    int pIndex,
    String paragraph, {
    MobileReadingAnnotation? editing,
    String? initialSnippet,
  }) async {
    final result = await showParagraphNoteDialog(
      context: dialogContext,
      paragraphIndex: pIndex,
      paragraph: paragraph,
      editing: editing,
      initialSnippet: initialSnippet,
    );
    if (!mounted || result == null) return;
    if (result.action == 'save') {
      if (editing != null) {
        await _appState.updateAnnotation(
          editing,
          note: result.note,
          selectedText: result.snippet,
          color: result.color,
        );
      } else {
        await _appState.addAnnotation(
          articleId: widget.article.id,
          paragraphIndex: pIndex,
          kind: result.note.trim().isEmpty ? 'highlight' : 'note',
          selectedText: result.snippet,
          note: result.note,
          color: result.color,
        );
      }
      await _loadExtras();
    } else if (result.action == 'delete' && editing != null) {
      await _appState.deleteAnnotation(editing.id);
      await _loadExtras();
    }
  }

  Future<void> _openToolsSheet(BuildContext sheetContext, {int initialTab = 0}) {
    return showReaderToolsSheet(
      context: sheetContext,
      articleId: widget.article.id,
      paragraphs: _paragraphs,
      getAnnotations: () => _annotations,
      getAiCache: () => _aiCache,
      initialTab: initialTab,
      onJumpToParagraph: _jumpToParagraph,
      onEditAnnotation: (pIdx, paraText, ann) {
        _openParagraphNoteDialog(sheetContext, pIdx, paraText, editing: ann);
      },
      onDeleteAnnotation: (annId) async {
        await _appState.deleteAnnotation(annId);
        await _loadExtras();
      },
    );
  }

  Future<void> _editArticle(BuildContext dialogContext) async {
    final result = await showEditArticleDialog(
      context: dialogContext,
      article: _article,
    );
    if (result == null || !mounted) return;
    final updated = await _appState.updateArticle(
      _article,
      title: result.title,
      content: result.content,
      folder: result.folder,
      tags: result.tags,
    );
    if (updated == null || !mounted) return;
    final nextParas = updated.paragraphs;
    setState(() {
      _article = updated;
      _paragraphs = nextParas;
      _paraKeys = List<GlobalKey>.generate(
        nextParas.length,
        (i) => GlobalKey(debugLabel: 'mobile-para-$i'),
      );
      _tocEntries = buildMobileTocEntries(nextParas);
      _paragraphTranslations =
          _buildParagraphTranslations(_aiCache, nextParas);
      if (_showSearch && _searchQuery.trim().isNotEmpty) {
        _searchMatches = findMobileSearchMatches(nextParas, _searchQuery);
        _searchMatchIndex = 0;
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已保存文章修改')),
    );
  }

  Future<void> _confirmDelete(BuildContext dialogContext) async {
    final ok = await showDeleteArticleConfirmDialog(dialogContext);
    if (ok && mounted) {
      await _appState.deleteArticle(_article.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

  String _articleMetaLine() {
    final parts = <String>[];
    if (_article.siteName.isNotEmpty) parts.add(_article.siteName);
    if (_article.author.isNotEmpty) parts.add(_article.author);
    final wc = _article.wordCount;
    parts.add('$wc 词');
    final mins = math.max(1, (wc / 180).ceil());
    parts.add('约 $mins 分钟');
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<MobileAppState>();
    final appPalette = MobileAppPalette.of(context);
    final settings = state.readerSettings;
    final colors = MobileReaderColors.resolve(settings.themeMode, appPalette);
    final prog = state.readingProgress[widget.article.id];
    final effectivePct = prog?.isCompleted == true ? 1.0 : _scrollPercent;

    final annsByPara = <int, List<MobileReadingAnnotation>>{};
    for (final ann in _annotations) {
      annsByPara.putIfAbsent(ann.paragraphIndex, () => []).add(ann);
    }

    final currentSearchMatch = _showSearch &&
            _searchMatches.isNotEmpty &&
            _searchMatchIndex < _searchMatches.length
        ? _searchMatches[_searchMatchIndex]
        : null;

    final overlayTheme = resolveReaderOverlayTheme(context, settings.themeMode);
    final overlayStyle = colors.isDark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;

    return PopScope(
      canPop: !_focusMode,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _focusMode) {
          setState(() => _focusMode = false);
        }
      },
      child: Theme(
        data: overlayTheme,
        child: Builder(
          builder: (themedCtx) => AnnotatedRegion<SystemUiOverlayStyle>(
            value: overlayStyle,
            child: Scaffold(
              backgroundColor: colors.background,
              appBar: _focusMode
                  ? null
                  : AppBar(
                      backgroundColor: colors.panel,
                      foregroundColor: colors.text,
                      systemOverlayStyle: overlayStyle,
                      elevation: 0,
                      titleSpacing: 4,
                      title: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _article.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w600,
                                color: colors.text,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colors.panelTint,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: colors.cardBorder),
                            ),
                            child: Text(
                              '${(effectivePct * 100).round()}%',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                                color: colors.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                      actions: [
                        IconButton(
                          tooltip: '搜索本篇',
                          onPressed: _toggleSearch,
                          icon: Icon(
                            _showSearch ? Icons.search_off : Icons.search,
                            color: _showSearch ? colors.accent : colors.secondary,
                          ),
                        ),
                        PopupMenuButton<String>(
                          tooltip: '更多操作',
                          icon: Icon(Icons.more_vert, color: colors.secondary),
                          onSelected: (action) {
                            if (action == 'focus') {
                              setState(() => _focusMode = true);
                            } else if (action == 'edit') {
                              _editArticle(themedCtx);
                            } else if (action == 'delete') {
                              _confirmDelete(themedCtx);
                            }
                          },
                          itemBuilder: (_) => [
                            const PopupMenuItem(
                              value: 'focus',
                              child: Row(
                                children: [
                                  Icon(Icons.fullscreen, size: 18),
                                  SizedBox(width: 8),
                                  Text('进入专注模式'),
                                ],
                              ),
                            ),
                            const PopupMenuItem(
                              value: 'edit',
                              child: Row(
                                children: [
                                  Icon(Icons.edit_outlined, size: 18),
                                  SizedBox(width: 8),
                                  Text('编辑文章'),
                                ],
                              ),
                            ),
                            const PopupMenuDivider(),
                            PopupMenuItem(
                              value: 'delete',
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                    color: colors.danger,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '删除文章',
                                    style: TextStyle(color: colors.danger),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                      bottom: PreferredSize(
                        preferredSize: const Size.fromHeight(2),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: effectivePct.clamp(0.0, 1.0),
                            child: Container(
                              height: 2,
                              color: colors.accent.withValues(alpha: 0.78),
                            ),
                          ),
                        ),
                      ),
                    ),
              body: Stack(
                children: [
                  Column(
                    children: [
                      if (_showSearch && !_focusMode)
                        ReaderSearchBar(
                          colors: colors,
                          controller: _searchCtrl,
                          query: _searchQuery,
                          matchIndex: _searchMatchIndex,
                          matchCount: _searchMatches.length,
                          onChanged: _onSearchChanged,
                          onPrevious: _searchMatches.isEmpty
                              ? null
                              : () => _stepSearch(-1),
                          onNext: _searchMatches.isEmpty
                              ? null
                              : () => _stepSearch(1),
                          onClose: _toggleSearch,
                        ),
                      Expanded(
                        child: ListView.builder(
                          controller: _scrollCtrl,
                          padding: EdgeInsets.fromLTRB(
                            20,
                            _focusMode
                                ? MediaQuery.paddingOf(themedCtx).top + 20
                                : 18,
                            20,
                            40,
                          ),
                          itemCount: _paragraphs.length + 1,
                          itemBuilder: (itemCtx, index) {
                            final content = index == 0
                                ? _buildArticleHeader(colors, settings)
                                : _buildParagraphItem(
                                    sheetContext: themedCtx,
                                    pIdx: index - 1,
                                    para: _paragraphs[index - 1],
                                    paraAnns:
                                        annsByPara[index - 1] ?? const [],
                                    state: state,
                                    appPalette: MobileAppPalette.of(themedCtx),
                                    settings: settings,
                                    colors: colors,
                                    currentSearchMatch: currentSearchMatch,
                                  );
                            return Center(
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 680),
                                child: SizedBox(
                                  width: double.infinity,
                                  child: content,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      if (_ttsActive)
                        ReaderTtsBar(
                          colors: colors,
                          paragraphIndex: _ttsParagraphIndex,
                          totalParagraphs: _paragraphs.length,
                          isPlaying: _ttsPlaying,
                          rate: _ttsRate,
                          onPrevious: _ttsParagraphIndex > 0
                              ? () => _startTtsFrom(_ttsParagraphIndex - 1)
                              : null,
                          onTogglePlayPause: _toggleTtsPlayPause,
                          onNext: _ttsParagraphIndex + 1 < _paragraphs.length
                              ? () => _startTtsFrom(_ttsParagraphIndex + 1)
                              : null,
                          onCycleRate: _cycleTtsRate,
                          onStop: _stopTts,
                        ),
                      if (!_focusMode)
                        ReaderBottomBar(
                          colors: colors,
                          hasToc: _tocEntries.isNotEmpty,
                          ttsActive: _ttsActive,
                          ttsPlaying: _ttsPlaying,
                          hasTools:
                              _annotations.isNotEmpty || _aiCache.isNotEmpty,
                          hasTranslations: _paragraphTranslations.isNotEmpty,
                          bilingualMode: settings.bilingualMode,
                          onToggleBilingual: () => state.updateReaderSettings(
                            settings.copyWith(
                              bilingualMode: !settings.bilingualMode,
                            ),
                          ),
                          completed: prog?.isCompleted == true,
                          onOpenToc: () => showReaderTocSheet(
                            context: themedCtx,
                            entries: _tocEntries,
                            onJumpToParagraph: _jumpToParagraph,
                          ),
                          onToggleTts: () {
                            if (_ttsActive) {
                              _toggleTtsPlayPause();
                            } else {
                              _startTtsFrom(_currentVisibleParagraphIndex());
                            }
                          },
                          onOpenTools: () => _openToolsSheet(themedCtx),
                          onOpenDisplaySettings: () =>
                              showReaderDisplaySettingsSheet(
                            themedCtx,
                            focusMode: _focusMode,
                            onFocusModeChanged: (v) {
                              if (mounted) setState(() => _focusMode = v);
                            },
                          ),
                          onMarkCompleted: () async {
                            _progressDirty = true;
                            final currentlyDone = prog?.isCompleted == true;
                            if (currentlyDone) {
                              final currentP = _currentVisibleParagraphIndex();
                              final pct = _scrollPercent.clamp(0.0, 0.99);
                              await _appState.updateReadingProgress(
                                articleId: _article.id,
                                paragraphIndex: currentP,
                                percent: pct,
                                clearCompleted: true,
                              );
                              if (themedCtx.mounted) {
                                ScaffoldMessenger.of(themedCtx).showSnackBar(
                                  const SnackBar(content: Text('已取消读完标记')),
                                );
                              }
                            } else {
                              await _appState.updateReadingProgress(
                                articleId: _article.id,
                                paragraphIndex: _paragraphs.isEmpty
                                    ? 0
                                    : _paragraphs.length - 1,
                                percent: 1.0,
                                markCompleted: true,
                              );
                              if (themedCtx.mounted) {
                                ScaffoldMessenger.of(themedCtx).showSnackBar(
                                  const SnackBar(content: Text('已标记为读完')),
                                );
                              }
                            }
                          },
                        ),
                    ],
                  ),
                  if (_focusMode)
                    Positioned(
                      top: MediaQuery.paddingOf(themedCtx).top + 6,
                      right: 12,
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          customBorder: const StadiumBorder(),
                          onTap: () => setState(() => _focusMode = false),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            child: Center(
                              widthFactor: 1.0,
                              heightFactor: 1.0,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.panel.withValues(alpha: 0.94),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: colors.border),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.fullscreen_exit,
                                      size: 16,
                                      color: colors.accent,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '退出专注',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: colors.text,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildArticleHeader(
    MobileReaderColors colors,
    MobileReaderSettings settings,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _article.title,
            style: TextStyle(
              color: colors.text,
              fontFamily: settings.fontStyle.fontFamily,
              fontSize: settings.fontSize + 6,
              fontWeight: FontWeight.w700,
              height: 1.32,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _articleMetaLine(),
            style: TextStyle(color: colors.muted, fontSize: 12.5),
          ),
          const SizedBox(height: 4),
          Text(
            settings.lookupEnabled
                ? '点击单词离线查词 · 长按段落可朗读/书签/笔记'
                : '已暂停点词查词 · 长按段落可朗读/书签/笔记',
            style: TextStyle(
              color: colors.muted.withValues(alpha: 0.85),
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 16),
          Divider(height: 1, color: colors.cardBorder),
        ],
      ),
    );
  }

  Widget _buildParagraphItem({
    required BuildContext sheetContext,
    required int pIdx,
    required String para,
    required List<MobileReadingAnnotation> paraAnns,
    required MobileAppState state,
    required MobileAppPalette appPalette,
    required MobileReaderSettings settings,
    required MobileReaderColors colors,
    required MobileSearchMatch? currentSearchMatch,
  }) {
    final hasBookmark = paraAnns.any((a) => a.kind == 'bookmark');
    final noteAnns = paraAnns.where((a) => a.kind != 'bookmark').toList();
    final isSpeakingThis = _ttsActive && _ttsParagraphIndex == pIdx;

    return GestureDetector(
      key: _paraKeys[pIdx],
      onLongPress: () => _openParagraphActions(sheetContext, pIdx, para),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.only(bottom: 16),
        padding: (isSpeakingThis || hasBookmark || noteAnns.isNotEmpty)
            ? const EdgeInsets.all(12)
            : const EdgeInsets.symmetric(vertical: 2),
        decoration: isSpeakingThis
            ? BoxDecoration(
                color: colors.accentSoft,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.accentBorder),
              )
            : (hasBookmark || noteAnns.isNotEmpty)
                ? BoxDecoration(
                    color: colors.noteTint,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.border),
                  )
                : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (hasBookmark || isSpeakingThis)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    if (isSpeakingThis) ...[
                      Icon(Icons.graphic_eq, size: 14, color: colors.accent),
                      const SizedBox(width: 4),
                      Text(
                        '正在朗读',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: colors.accent,
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    if (hasBookmark) ...[
                      Icon(
                        Icons.bookmark,
                        size: 14,
                        color: appPalette.starActive,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '已加书签',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: appPalette.starActive,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            MobileReaderMarkdownText(
              text: para,
              colors: colors,
              lookupEnabled: settings.lookupEnabled,
              savedLemmas: state.savedWordLemmas,
              highlightSavedWords: settings.highlightSavedWords,
              annotations: noteAnns,
              highlightQuery: _showSearch && _searchQuery.isNotEmpty
                  ? _searchQuery
                  : null,
              activeMatchIndex: currentSearchMatch?.paragraphIndex == pIdx
                  ? currentSearchMatch!.occurrenceIndex
                  : null,
              activeHighlightWord: _activeLookupParagraph == pIdx
                  ? _activeLookupWord
                  : null,
              style: TextStyle(
                color: colors.text,
                fontFamily: settings.fontStyle.fontFamily,
                fontSize: settings.fontSize,
                height: settings.lineHeight,
              ),
              onWordTap: (word) async {
                setState(() {
                  _activeLookupParagraph = pIdx;
                  _activeLookupWord = word;
                });
                try {
                  await showWordLookupSheet(
                    context: sheetContext,
                    word: word,
                    sourceType: 'reading',
                    sentence: para,
                    articleId: _article.id,
                    sourceTitle: _article.title,
                    paragraphIndex: pIdx,
                  );
                } finally {
                  if (mounted) {
                    setState(() {
                      _activeLookupParagraph = null;
                      _activeLookupWord = null;
                    });
                  }
                }
              },
            ),
            if (settings.bilingualMode &&
                _paragraphTranslations[pIdx]?.isNotEmpty == true)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
                  decoration: BoxDecoration(
                    color: colors.panelTint,
                    borderRadius: BorderRadius.circular(8),
                    border: Border(
                      left: BorderSide(
                        color: colors.accent.withValues(alpha: 0.55),
                        width: 2.5,
                      ),
                    ),
                  ),
                  child: Text(
                    _paragraphTranslations[pIdx]!,
                    style: TextStyle(
                      color: colors.secondary,
                      fontSize: (settings.fontSize - 2.0).clamp(13.0, 20.0),
                      height: 1.5,
                    ),
                  ),
                ),
              ),
            for (final ann in noteAnns)
              if (ann.note.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => _openParagraphNoteDialog(
                      sheetContext,
                      pIdx,
                      para,
                      editing: ann,
                    ),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: colors.panel,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: colors.cardBorder),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.edit_note,
                            size: 16,
                            color: colors.accent,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              ann.note,
                              style: TextStyle(
                                color: colors.secondary,
                                fontSize: 13,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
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
