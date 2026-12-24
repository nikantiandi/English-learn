import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../services/mobile_tts_service.dart';
import '../state/mobile_app_state.dart';
import '../theme/mobile_theme.dart';
import '../widgets/reader_markdown_text.dart';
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

class _ArticleReaderScreenState extends State<ArticleReaderScreen> {
  final _scrollCtrl = ScrollController();
  final _searchCtrl = TextEditingController();
  late final MobileTtsService _tts;
  late final MobileAppState _appState;
  late List<String> _paragraphs;
  late List<GlobalKey> _paraKeys;
  late List<MobileTocEntry> _tocEntries;

  List<MobileReadingAnnotation> _annotations = const [];
  List<MobileAiCacheEntry> _aiCache = const [];
  double _scrollPercent = 0.0;
  bool _restoredPosition = false;
  bool _progressDirty = false;

  // In-article search state
  bool _showSearch = false;
  String _searchQuery = '';
  List<MobileSearchMatch> _searchMatches = const [];
  int _searchMatchIndex = 0;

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
    _paragraphs = widget.article.paragraphs;
    _paraKeys = List<GlobalKey>.generate(
      _paragraphs.length,
      (i) => GlobalKey(debugLabel: 'mobile-para-$i'),
    );
    _tocEntries = buildMobileTocEntries(_paragraphs);
    _scrollCtrl.addListener(_onScroll);
    _loadExtras();
  }

  @override
  void dispose() {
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

  Future<void> _loadExtras() async {
    final state = context.read<MobileAppState>();
    final store = state.store;
    if (store == null || !store.db.isOpen) return;
    try {
      final anns = await store.listAnnotations(widget.article.id);
      if (!mounted || !store.db.isOpen) return;
      final ai = await store.listAiCacheForArticle(widget.article.id);
      if (!mounted || !store.db.isOpen) return;
      final prog = await store.getProgress(widget.article.id);
      if (!mounted) return;
      setState(() {
        _annotations = anns;
        _aiCache = ai;
        _scrollPercent = prog?.percent ?? 0.0;
      });
      if (!_restoredPosition) {
        _restoredPosition = true;
        final targetPara = widget.initialParagraphIndex ??
            (prog != null && prog.paragraphIndex > 0 ? prog.paragraphIndex : null);
        if (targetPara != null && targetPara > 0 && targetPara < _paragraphs.length) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _jumpToParagraph(targetPara, animate: false);
          });
        }
      }
    } catch (_) {}
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    final max = _scrollCtrl.position.maxScrollExtent;
    if (max <= 0) return;
    final pct = (_scrollCtrl.offset / max).clamp(0.0, 1.0);
    if ((pct - _scrollPercent).abs() >= 0.03) {
      setState(() => _scrollPercent = pct);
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

  Future<void> _jumpToParagraph(int index, {bool animate = true}) async {
    if (_paragraphs.isEmpty) return;
    final clamped = index.clamp(0, _paragraphs.length - 1);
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
        (_searchMatchIndex + delta + _searchMatches.length) % _searchMatches.length;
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
        setState(() {
          _ttsPlaying = false;
        });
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
    final id = await tts.speak(text, rate: _ttsRate);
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
    final state = context.read<MobileAppState>();
    final existing = _bookmarkForParagraph(pIdx);
    if (existing != null) {
      await state.deleteAnnotation(existing.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已取消第 ${pIdx + 1} 段书签')),
        );
      }
    } else {
      await state.addAnnotation(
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

  Future<void> _openParagraphActions(int pIdx, String para) async {
    final palette = MobileAppPalette.of(context);
    final hasBookmark = _bookmarkForParagraph(pIdx) != null;

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: Text(
                  '第 ${pIdx + 1} 段操作',
                  style: Theme.of(ctx).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: palette.ink,
                      ),
                ),
              ),
              ListTile(
                leading: Icon(Icons.volume_up_outlined, color: palette.greenDeep),
                title: const Text('从本段开始朗读'),
                subtitle: const Text('离线英语语音朗读并自动连读下一段'),
                onTap: () {
                  Navigator.pop(ctx);
                  _startTtsFrom(pIdx);
                },
              ),
              ListTile(
                leading: Icon(
                  hasBookmark ? Icons.bookmark : Icons.bookmark_border,
                  color: hasBookmark ? palette.starActive : palette.greenDeep,
                ),
                title: Text(hasBookmark ? '取消本段书签' : '添加段落书签'),
                onTap: () {
                  Navigator.pop(ctx);
                  _toggleBookmark(pIdx, para);
                },
              ),
              ListTile(
                leading: Icon(Icons.edit_note, color: palette.greenDeep),
                title: const Text('添加高亮与笔记'),
                onTap: () {
                  Navigator.pop(ctx);
                  _openParagraphNoteDialog(pIdx, para);
                },
              ),
              ListTile(
                leading: Icon(Icons.copy_outlined, color: palette.inkSoft),
                title: const Text('复制本段文本'),
                onTap: () {
                  Navigator.pop(ctx);
                  Clipboard.setData(ClipboardData(text: para));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('已复制段落内容')),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openParagraphNoteDialog(
    int pIndex,
    String paragraph, {
    MobileReadingAnnotation? editing,
  }) async {
    final defaultSnippet = editing?.selectedText.isNotEmpty == true
        ? editing!.selectedText
        : (paragraph.length > 140 ? paragraph.substring(0, 140) : paragraph);
    final snippetCtrl = TextEditingController(text: defaultSnippet);
    final noteCtrl = TextEditingController(text: editing?.note ?? '');
    var selectedColor = editing?.color.isNotEmpty == true
        ? editing!.color
        : 'yellow';

    const colorOptions = <(String, String, Color)>[
      ('yellow', '暖黄', Color(0xFFF6D96B)),
      ('green', '松绿', Color(0xFF8CC48A)),
      ('blue', '雾蓝', Color(0xFF87BBE8)),
      ('pink', '浅樱', Color(0xFFEBA0BC)),
    ];

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            editing == null
                ? '第 ${pIndex + 1} 段 · 高亮与笔记'
                : '第 ${pIndex + 1} 段 · 编辑标注',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: snippetCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: '高亮摘录片段（正文中自动标色）',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final (code, label, swatch) in colorOptions)
                      ChoiceChip(
                        selected: selectedColor == code,
                        avatar: CircleAvatar(
                          backgroundColor: swatch,
                          radius: 7,
                        ),
                        label: Text(label),
                        onSelected: (_) =>
                            setDialogState(() => selectedColor = code),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  maxLines: 4,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: '笔记 / 句意理解 / 语法拆解',
                    alignLabelWithHint: true,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            if (editing != null)
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'delete'),
                style: TextButton.styleFrom(
                  foregroundColor: MobileAppPalette.of(ctx).danger,
                ),
                child: const Text('删除'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'cancel'),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'save'),
              child: const Text('保存标注'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) {
      snippetCtrl.dispose();
      noteCtrl.dispose();
      return;
    }
    final state = context.read<MobileAppState>();
    if (action == 'save') {
      final snippet = snippetCtrl.text.trim().isNotEmpty
          ? snippetCtrl.text.trim()
          : (paragraph.length > 160 ? paragraph.substring(0, 160) : paragraph);
      if (editing != null) {
        await state.updateAnnotation(
          editing,
          note: noteCtrl.text,
          selectedText: snippet,
          color: selectedColor,
        );
      } else {
        await state.addAnnotation(
          articleId: widget.article.id,
          paragraphIndex: pIndex,
          kind: noteCtrl.text.trim().isEmpty ? 'highlight' : 'note',
          selectedText: snippet,
          note: noteCtrl.text,
          color: selectedColor,
        );
      }
      await _loadExtras();
    } else if (action == 'delete' && editing != null) {
      await state.deleteAnnotation(editing.id);
      await _loadExtras();
    }
    snippetCtrl.dispose();
    noteCtrl.dispose();
  }

  // ------------------------------------------------------------------
  // Display & Reading Settings Sheet (Persisted, Desktop-Aligned)
  // ------------------------------------------------------------------

  Future<void> _openDisplaySettings() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => Consumer<MobileAppState>(
        builder: (ctx, state, _) {
          final settings = state.readerSettings;
          final palette = MobileAppPalette.of(ctx);
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '页面阅读设置',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 14),
                Text(
                  '页面主题',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: palette.inkSoft,
                  ),
                ),
                const SizedBox(height: 8),
                SegmentedButton<ReaderThemeMode>(
                  segments: const [
                    ButtonSegment(
                      value: ReaderThemeMode.paper,
                      label: Text('护眼'),
                    ),
                    ButtonSegment(
                      value: ReaderThemeMode.white,
                      label: Text('纯白'),
                    ),
                    ButtonSegment(
                      value: ReaderThemeMode.dark,
                      label: Text('深色'),
                    ),
                  ],
                  selected: {settings.themeMode},
                  onSelectionChanged: (sel) => state.updateReaderSettings(
                    settings.copyWith(themeMode: sel.first),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Text(
                      '字号 ${settings.fontSize.round()}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: palette.inkSoft,
                      ),
                    ),
                    Expanded(
                      child: Slider(
                        min: 14,
                        max: 24,
                        divisions: 10,
                        value: settings.fontSize,
                        onChanged: (v) => state.updateReaderSettings(
                          settings.copyWith(fontSize: v),
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Text(
                      '行距 ${settings.lineHeight.toStringAsFixed(1)}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: palette.inkSoft,
                      ),
                    ),
                    Expanded(
                      child: Slider(
                        min: 1.3,
                        max: 2.2,
                        divisions: 9,
                        value: settings.lineHeight,
                        onChanged: (v) => state.updateReaderSettings(
                          settings.copyWith(
                            lineHeight: double.parse(v.toStringAsFixed(1)),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '字体风格',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: palette.inkSoft,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final f in ReaderFontStyle.values)
                      ChoiceChip(
                        label: Text(f.label),
                        selected: settings.fontStyle == f,
                        onSelected: (_) => state.updateReaderSettings(
                          settings.copyWith(fontStyle: f),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                const Divider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('点词离线查词'),
                  subtitle: const Text('关闭后可自由滑动阅读，避免误触'),
                  value: settings.lookupEnabled,
                  onChanged: (v) => state.updateReaderSettings(
                    settings.copyWith(lookupEnabled: v),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('跨文章生词标记'),
                  subtitle: const Text('正文用柔和虚线标出生词本中已收藏词'),
                  value: settings.highlightSavedWords,
                  onChanged: (v) => state.updateReaderSettings(
                    settings.copyWith(highlightSavedWords: v),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('专注模式'),
                  subtitle: const Text('隐藏顶部栏与底栏，沉浸式长文阅读'),
                  value: settings.focusMode,
                  onChanged: (v) => state.updateReaderSettings(
                    settings.copyWith(focusMode: v),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ------------------------------------------------------------------
  // TOC Sheet
  // ------------------------------------------------------------------

  Future<void> _openTocSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: SizedBox(
          height: 380,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: Text(
                  '文章目录 (${_tocEntries.length})',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: _tocEntries.length,
                  itemBuilder: (_, i) {
                    final entry = _tocEntries[i];
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.only(
                        left: 12.0 * (entry.level - 1) + 8.0,
                        right: 8,
                      ),
                      title: Text(
                        entry.title,
                        style: TextStyle(
                          fontWeight: entry.level == 1
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                      trailing: Text(
                        'P${entry.paragraphIndex + 1}',
                        style: Theme.of(ctx).textTheme.labelSmall,
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        _jumpToParagraph(entry.paragraphIndex);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------------
  // Article Tools Sheet: Notes & Bookmarks / Article Words / AI Cache
  // ------------------------------------------------------------------

  Future<void> _openToolsSheet({int initialTab = 0}) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final state = ctx.watch<MobileAppState>();
          final palette = MobileAppPalette.of(ctx);
          final articleWords = state.savedWords
              .where((w) => w.articleId == widget.article.id)
              .toList();

          return DefaultTabController(
            length: 3,
            initialIndex: initialTab.clamp(0, 2),
            child: SizedBox(
              height: MediaQuery.sizeOf(ctx).height * 0.68,
              child: Column(
                children: [
                  TabBar(
                    tabs: [
                      Tab(text: '笔记与书签 (${_annotations.length})'),
                      Tab(text: '本篇生词 (${articleWords.length})'),
                      Tab(text: 'AI 精读 (${_aiCache.length})'),
                    ],
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        // Tab 1: Annotations & Bookmarks
                        _annotations.isEmpty
                            ? Center(
                                child: Text(
                                  '长按任意段落即可添加书签或笔记',
                                  style: TextStyle(color: palette.muted),
                                ),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.all(16),
                                itemCount: _annotations.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 10),
                                itemBuilder: (_, i) {
                                  final ann = _annotations[i];
                                  final isBookmark = ann.kind == 'bookmark';
                                  final paraText = ann.paragraphIndex >= 0 &&
                                          ann.paragraphIndex <
                                              _paragraphs.length
                                      ? _paragraphs[ann.paragraphIndex]
                                      : ann.selectedText;
                                  return Card(
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(14),
                                      onTap: () {
                                        Navigator.pop(ctx);
                                        _jumpToParagraph(ann.paragraphIndex);
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.all(12),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Icon(
                                                  isBookmark
                                                      ? Icons.bookmark
                                                      : Icons.edit_note,
                                                  size: 16,
                                                  color: isBookmark
                                                      ? palette.starActive
                                                      : palette.greenDeep,
                                                ),
                                                const SizedBox(width: 6),
                                                Text(
                                                  '第 ${ann.paragraphIndex + 1} 段 · ${isBookmark ? '书签' : '笔记'}',
                                                  style: TextStyle(
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w600,
                                                    color: palette.greenDeep,
                                                  ),
                                                ),
                                                const Spacer(),
                                                if (!isBookmark)
                                                  IconButton(
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                    tooltip: '编辑笔记',
                                                    onPressed: () {
                                                      Navigator.pop(ctx);
                                                      _openParagraphNoteDialog(
                                                        ann.paragraphIndex,
                                                        paraText,
                                                        editing: ann,
                                                      );
                                                    },
                                                    icon: const Icon(
                                                      Icons.edit_outlined,
                                                      size: 17,
                                                    ),
                                                  ),
                                                IconButton(
                                                  visualDensity:
                                                      VisualDensity.compact,
                                                  tooltip: '删除标注',
                                                  onPressed: () async {
                                                    await state
                                                        .deleteAnnotation(
                                                      ann.id,
                                                    );
                                                    await _loadExtras();
                                                    if (ctx.mounted) {
                                                      setSheetState(() {});
                                                    }
                                                  },
                                                  icon: const Icon(
                                                    Icons.delete_outline,
                                                    size: 17,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            if (ann.note.isNotEmpty) ...[
                                              const SizedBox(height: 6),
                                              Text(
                                                ann.note,
                                                style: TextStyle(
                                                  color: palette.ink,
                                                  height: 1.45,
                                                ),
                                              ),
                                            ],
                                            if (ann.selectedText.isNotEmpty) ...[
                                              const SizedBox(height: 6),
                                              Text(
                                                ann.selectedText,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: palette.muted,
                                                  fontStyle: FontStyle.italic,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                        // Tab 2: Saved words from this article
                        articleWords.isEmpty
                            ? Center(
                                child: Text(
                                  '在正文中点击单词即可查词并收藏到本篇生词',
                                  style: TextStyle(color: palette.muted),
                                ),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.all(16),
                                itemCount: articleWords.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (_, i) {
                                  final w = articleWords[i];
                                  return Card(
                                    child: ListTile(
                                      title: Row(
                                        children: [
                                          Text(
                                            w.lemma,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          if (w.pronunciation.isNotEmpty) ...[
                                            const SizedBox(width: 8),
                                            Flexible(
                                              child: Text(
                                                w.pronunciation,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: palette.greenDeep,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      subtitle: Text(
                                        w.contextMeaning.isNotEmpty
                                            ? w.contextMeaning
                                            : w.definition,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      trailing: Text(
                                        'P${w.paragraphIndex + 1}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: palette.muted,
                                        ),
                                      ),
                                      onTap: () {
                                        Navigator.pop(ctx);
                                        _jumpToParagraph(w.paragraphIndex);
                                      },
                                    ),
                                  );
                                },
                              ),
                        // Tab 3: Synced PC AI Notes
                        _aiCache.isEmpty
                            ? Center(
                                child: Text(
                                  '暂无电脑端同步的 AI 精读笔记',
                                  style: TextStyle(color: palette.muted),
                                ),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.all(16),
                                itemCount: _aiCache.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 10),
                                itemBuilder: (_, i) {
                                  final item = _aiCache[i];
                                  return Card(
                                    child: Padding(
                                      padding: const EdgeInsets.all(14),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: palette.greenSoft,
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                            child: Text(
                                              item.kind.isEmpty
                                                  ? 'AI 解析'
                                                  : item.kind,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                                color: palette.greenDeep,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          SelectableText(
                                            item.content,
                                            style: const TextStyle(height: 1.5),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除文章'),
        content: const Text('确定删除这篇文章吗？删除操作会同步到云端与电脑端。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await context.read<MobileAppState>().deleteArticle(widget.article.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

  String _articleMetaLine() {
    final parts = <String>[];
    if (widget.article.siteName.isNotEmpty) parts.add(widget.article.siteName);
    if (widget.article.author.isNotEmpty) parts.add(widget.article.author);
    final wc = widget.article.wordCount;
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

    final currentSearchMatch =
        _showSearch && _searchMatches.isNotEmpty && _searchMatchIndex < _searchMatches.length
            ? _searchMatches[_searchMatchIndex]
            : null;

    final overlayStyle = colors.isDark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: Scaffold(
        backgroundColor: colors.background,
        appBar: settings.focusMode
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
                        widget.article.title,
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
                      padding:
                          const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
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
                        state.updateReaderSettings(
                          settings.copyWith(focusMode: true),
                        );
                      } else if (action == 'delete') {
                        _confirmDelete();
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
                      const PopupMenuDivider(),
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(Icons.delete_outline,
                                size: 18, color: colors.danger),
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
        body: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onDoubleTap: settings.focusMode
              ? () => state.updateReaderSettings(
                    settings.copyWith(focusMode: false),
                  )
              : null,
          child: Stack(
            children: [
              Column(
                children: [
                  if (_showSearch && !settings.focusMode)
                    _buildSearchBar(colors),
                  Expanded(
                    child: ListView.builder(
                      controller: _scrollCtrl,
                      padding: EdgeInsets.fromLTRB(
                        20,
                        settings.focusMode
                            ? MediaQuery.paddingOf(context).top + 20
                            : 18,
                        20,
                        40,
                      ),
                      itemCount: _paragraphs.length + 1,
                      itemBuilder: (context, index) {
                        if (index == 0) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.article.title,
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
                                  style: TextStyle(
                                    color: colors.muted,
                                    fontSize: 12.5,
                                  ),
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

                        final pIdx = index - 1;
                        final para = _paragraphs[pIdx];
                        final paraAnns = annsByPara[pIdx] ?? const [];
                        final hasBookmark =
                            paraAnns.any((a) => a.kind == 'bookmark');
                        final noteAnns = paraAnns
                            .where((a) => a.kind != 'bookmark')
                            .toList();
                        final isSpeakingThis =
                            _ttsActive && _ttsParagraphIndex == pIdx;

                        return GestureDetector(
                          key: _paraKeys[pIdx],
                          onLongPress: () => _openParagraphActions(pIdx, para),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            margin: const EdgeInsets.only(bottom: 16),
                            padding: (isSpeakingThis ||
                                    hasBookmark ||
                                    noteAnns.isNotEmpty)
                                ? const EdgeInsets.all(12)
                                : const EdgeInsets.symmetric(vertical: 2),
                            decoration: isSpeakingThis
                                ? BoxDecoration(
                                    color: colors.accentSoft,
                                    borderRadius: BorderRadius.circular(12),
                                    border:
                                        Border.all(color: colors.accentBorder),
                                  )
                                : (hasBookmark || noteAnns.isNotEmpty)
                                    ? BoxDecoration(
                                        color: colors.noteTint,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: colors.border,
                                        ),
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
                                          Icon(
                                            Icons.graphic_eq,
                                            size: 14,
                                            color: colors.accent,
                                          ),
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
                                  highlightSavedWords:
                                      settings.highlightSavedWords,
                                  annotations: noteAnns,
                                  highlightQuery:
                                      _showSearch && _searchQuery.isNotEmpty
                                          ? _searchQuery
                                          : null,
                                  activeMatchIndex:
                                      currentSearchMatch?.paragraphIndex == pIdx
                                          ? currentSearchMatch!.occurrenceIndex
                                          : null,
                                  style: TextStyle(
                                    color: colors.text,
                                    fontFamily: settings.fontStyle.fontFamily,
                                    fontSize: settings.fontSize,
                                    height: settings.lineHeight,
                                  ),
                                  onWordTap: (word) {
                                    showWordLookupSheet(
                                      context: context,
                                      word: word,
                                      sourceType: 'reading',
                                      sentence: para,
                                      articleId: widget.article.id,
                                      sourceTitle: widget.article.title,
                                      paragraphIndex: pIdx,
                                    );
                                  },
                                ),
                                for (final ann in noteAnns)
                                  if (ann.note.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 8),
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(8),
                                        onTap: () => _openParagraphNoteDialog(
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
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            border: Border.all(
                                              color: colors.cardBorder,
                                            ),
                                          ),
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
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
                      },
                    ),
                  ),
                  if (_ttsActive) _buildTtsBar(colors),
                  if (!settings.focusMode) _buildBottomBar(colors, prog),
                ],
              ),
              if (settings.focusMode)
                Positioned(
                  top: MediaQuery.paddingOf(context).top + 10,
                  right: 14,
                  child: Material(
                    color: colors.panel.withValues(alpha: 0.94),
                    elevation: 2,
                    shape: const StadiumBorder(),
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: () => state.updateReaderSettings(
                        settings.copyWith(focusMode: false),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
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
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchBar(MobileReaderColors colors) {
    final countText = _searchQuery.trim().isEmpty
        ? ''
        : _searchMatches.isEmpty
            ? '0/0'
            : '${_searchMatchIndex + 1}/${_searchMatches.length}';
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: BoxDecoration(
        color: colors.panel,
        border: Border(bottom: BorderSide(color: colors.cardBorder)),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              key: const ValueKey('reader_search_field'),
              controller: _searchCtrl,
              autofocus: true,
              onChanged: _onSearchChanged,
              style: TextStyle(color: colors.text, fontSize: 14),
              decoration: InputDecoration(
                hintText: '搜索文章关键词…',
                hintStyle: TextStyle(color: colors.muted),
                prefixIcon: Icon(Icons.search, size: 18, color: colors.muted),
                filled: true,
                fillColor: colors.panelTint,
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              ),
            ),
          ),
          if (countText.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                countText,
                style: TextStyle(
                  fontSize: 12,
                  color: colors.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          IconButton(
            tooltip: '上一处',
            onPressed: _searchMatches.isEmpty ? null : () => _stepSearch(-1),
            icon: Icon(Icons.keyboard_arrow_up, color: colors.secondary),
          ),
          IconButton(
            tooltip: '下一处',
            onPressed: _searchMatches.isEmpty ? null : () => _stepSearch(1),
            icon: Icon(Icons.keyboard_arrow_down, color: colors.secondary),
          ),
          IconButton(
            tooltip: '关闭搜索',
            onPressed: _toggleSearch,
            icon: Icon(Icons.close, size: 18, color: colors.muted),
          ),
        ],
      ),
    );
  }

  Widget _buildTtsBar(MobileReaderColors colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: colors.accentSoft,
        border: Border(top: BorderSide(color: colors.accentBorder)),
      ),
      child: Row(
        children: [
          Icon(Icons.record_voice_over_outlined, size: 18, color: colors.accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '朗读第 ${_ttsParagraphIndex + 1} / ${_paragraphs.length} 段',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: colors.text,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: '上一段',
            onPressed: _ttsParagraphIndex > 0
                ? () => _startTtsFrom(_ttsParagraphIndex - 1)
                : null,
            icon: Icon(Icons.skip_previous, color: colors.text),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: _ttsPlaying ? '暂停朗读' : '继续朗读',
            onPressed: _toggleTtsPlayPause,
            icon: Icon(
              _ttsPlaying ? Icons.pause_circle_filled : Icons.play_circle_filled,
              size: 28,
              color: colors.accent,
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: '下一段',
            onPressed: _ttsParagraphIndex + 1 < _paragraphs.length
                ? () => _startTtsFrom(_ttsParagraphIndex + 1)
                : null,
            icon: Icon(Icons.skip_next, color: colors.text),
          ),
          TextButton(
            onPressed: _cycleTtsRate,
            child: Text(
              '${_ttsRate}x',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: colors.accent,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: '停止朗读',
            onPressed: _stopTts,
            icon: Icon(Icons.close, size: 18, color: colors.muted),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar(
    MobileReaderColors colors,
    MobileReadingProgress? prog,
  ) {
    final completed = prog?.isCompleted == true;
    final hasTools = _annotations.isNotEmpty || _aiCache.isNotEmpty;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 4, 12, 6),
        decoration: BoxDecoration(
          color: colors.panel,
          border: Border(top: BorderSide(color: colors.cardBorder)),
        ),
        child: Row(
          children: [
            if (_tocEntries.isNotEmpty)
              IconButton(
                tooltip: '文章目录',
                onPressed: _openTocSheet,
                icon: Icon(
                  Icons.format_list_bulleted,
                  color: colors.secondary,
                ),
              ),
            IconButton(
              tooltip: '全文朗读',
              onPressed: () {
                if (_ttsActive) {
                  _toggleTtsPlayPause();
                } else {
                  _startTtsFrom(_currentVisibleParagraphIndex());
                }
              },
              icon: Icon(
                _ttsPlaying
                    ? Icons.pause_circle_outline
                    : Icons.auto_stories_outlined,
                color: _ttsActive ? colors.accent : colors.secondary,
              ),
            ),
            IconButton(
              tooltip: '本篇笔记与生词',
              onPressed: () => _openToolsSheet(),
              icon: Icon(
                Icons.sticky_note_2_outlined,
                color: hasTools ? colors.accent : colors.secondary,
              ),
            ),
            IconButton(
              tooltip: '排版与护眼主题',
              onPressed: _openDisplaySettings,
              icon: Icon(Icons.tune, color: colors.secondary),
            ),
            const Spacer(),
            FilledButton.icon(
              onPressed: completed
                  ? null
                  : () async {
                      _progressDirty = true;
                      await _appState.updateReadingProgress(
                            articleId: widget.article.id,
                            paragraphIndex: _paragraphs.isEmpty
                                ? 0
                                : _paragraphs.length - 1,
                            percent: 1.0,
                            markCompleted: true,
                          );
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('已标记为读完')),
                        );
                      }
                    },
              style: FilledButton.styleFrom(
                backgroundColor: colors.action,
                foregroundColor: colors.onAction,
              ),
              icon: Icon(
                completed ? Icons.check_circle : Icons.done_all,
                size: 18,
              ),
              label: Text(completed ? '已读完' : '标记已读'),
            ),
          ],
        ),
      ),
    );
  }
}
