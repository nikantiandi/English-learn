import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../services/mobile_offline_dictionary.dart';
import '../services/mobile_vocab_exporter.dart';
import '../state/mobile_app_state.dart';
import '../theme/mobile_theme.dart';
import '../widgets/mascot_art.dart';
import '../widgets/sync_error_banner.dart';
import '../widgets/word_lookup_sheet.dart';
import 'article_reader_screen.dart';
import 'listening_player_screen.dart';

enum _VocabSort {
  recent('最近添加'),
  alpha('字母 A–Z'),
  dueFirst('待复习优先');

  const _VocabSort(this.label);
  final String label;
}

class VocabTab extends StatefulWidget {
  const VocabTab({super.key});

  @override
  State<VocabTab> createState() => _VocabTabState();
}

class _VocabTabState extends State<VocabTab> {
  final _searchCtrl = TextEditingController();
  Timer? _searchDebounce;
  String _query = '';
  String _sourceFilter = 'all';
  _VocabSort _sort = _VocabSort.recent;
  bool _onlyDueFlashcards = false;
  bool _flashcardMode = false;
  int _cardIndex = 0;
  bool _revealed = false;
  bool _roundCompleted = false;

  // In-session flashcard deck ordering & mastery tracking
  List<String> _deckIds = const [];
  final Set<String> _masteredIds = <String>{};
  int _reviewAgainCount = 0;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String raw) {
    _searchDebounce?.cancel();
    if (raw.isEmpty) {
      setState(() {
        _query = '';
        _cardIndex = 0;
        _revealed = false;
        _roundCompleted = false;
      });
      return;
    }
    setState(() {});
    _searchDebounce = Timer(const Duration(milliseconds: 180), () {
      if (!mounted) return;
      setState(() {
        _query = raw;
        _cardIndex = 0;
        _revealed = false;
        _roundCompleted = false;
      });
    });
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchCtrl.clear();
    setState(() {
      _query = '';
      _cardIndex = 0;
      _revealed = false;
      _roundCompleted = false;
    });
  }

  void _resetFilters() {
    _searchDebounce?.cancel();
    _searchCtrl.clear();
    setState(() {
      _query = '';
      _sourceFilter = 'all';
      _onlyDueFlashcards = false;
      _cardIndex = 0;
      _revealed = false;
      _roundCompleted = false;
    });
  }

  String _srcLabel(String src) => switch (src) {
        'reading' => '阅读',
        'listening' => '精听',
        'manual' => '词典',
        _ => src,
      };

  List<MobileSavedWord> _orderedCardsFrom(List<MobileSavedWord> pool) {
    final byId = {for (final w in pool) w.id: w};
    final result = <MobileSavedWord>[];
    final seen = <String>{};
    for (final id in _deckIds) {
      final w = byId[id];
      if (w != null && seen.add(id)) {
        result.add(w);
      }
    }
    for (final w in pool) {
      if (seen.add(w.id)) {
        result.add(w);
      }
    }
    return result;
  }

  void _shuffleDeck(List<MobileSavedWord> filtered) {
    HapticFeedback.lightImpact();
    final ids = [for (final w in filtered) w.id]..shuffle(math.Random());
    setState(() {
      _deckIds = ids;
      _cardIndex = 0;
      _revealed = false;
      _roundCompleted = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        duration: Duration(milliseconds: 1200),
        content: Text('已随机打乱闪卡顺序'),
      ),
    );
  }

  void _restartFlashcardRound(
    List<MobileSavedWord> words, {
    bool? onlyDue,
  }) {
    setState(() {
      if (onlyDue != null) {
        _onlyDueFlashcards = onlyDue;
      }
      _deckIds = [for (final w in words) w.id];
      _cardIndex = 0;
      _revealed = false;
      _roundCompleted = false;
      _masteredIds.clear();
      _reviewAgainCount = 0;
    });
  }

  Future<void> _openStandaloneDictionaryDialog([String initial = '']) async {
    final word = await showDialog<String>(
      context: context,
      builder: (_) => _StandaloneDictionaryDialog(initialQuery: initial),
    );
    if (word == null || word.isEmpty || !mounted) return;
    await showWordLookupSheet(
      context: context,
      word: word,
      sourceType: 'manual',
      sourceTitle: '离线词典查询',
    );
  }

  Future<void> _editNote(MobileSavedWord word) async {
    final ctrl = TextEditingController(text: word.note);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('编辑笔记 · ${word.lemma}'),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: '个人记忆笔记',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await context.read<MobileAppState>().updateSavedWordNote(word, ctrl.text);
    }
    ctrl.dispose();
  }

  Future<void> _deleteWordWithUndo(MobileSavedWord word) async {
    final state = context.read<MobileAppState>();
    await state.deleteSavedWord(word.id);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text('已删除生词「${word.lemma}」'),
        action: SnackBarAction(
          label: '撤销',
          onPressed: () {
            state.restoreSavedWord(word);
          },
        ),
      ),
    );
  }

  void _openWordSource(MobileAppState state, MobileSavedWord word) {
    if (word.sourceType == 'reading' && word.articleId.isNotEmpty) {
      for (final art in state.articles) {
        if (art.id == word.articleId) {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ArticleReaderScreen(
                article: art,
                initialParagraphIndex: word.paragraphIndex,
              ),
            ),
          );
          return;
        }
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('来源文章已删除或尚未同步')),
      );
      return;
    }
    if (word.sourceType == 'listening' && word.sourceId.isNotEmpty) {
      for (final ep in state.episodes) {
        if (ep.id == word.sourceId) {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ListeningPlayerScreen(
                episode: ep,
                initialSentenceIndex: word.paragraphIndex,
              ),
            ),
          );
          return;
        }
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('来源精听剧集已删除或尚未同步')),
      );
    }
  }

  Future<void> _exportWords(
    MobileAppState state,
    List<MobileSavedWord> words,
    MobileVocabExportFormat format,
  ) async {
    if (words.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('当前列表没有可导出的生词')),
      );
      return;
    }
    try {
      final content = MobileVocabExporter.build(format, words);
      final shared = await state.shareTextFile(
        fileName: format.fileName,
        content: content,
        mimeType: format.mimeType,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            shared
                ? '已生成 ${format.label}（共 ${words.length} 词）'
                : '已将 ${format.label} 复制到剪贴板（共 ${words.length} 词）',
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('导出失败：$e')),
        );
      }
    }
  }

  Future<void> _openSavedWordDetail(MobileSavedWord word) {
    return showWordLookupSheet(
      context: context,
      word: word.lemma,
      sourceType: word.sourceType,
      sentence: word.sentence,
      sentenceTranslation: word.sentenceTranslation,
      articleId: word.articleId,
      sourceId: word.sourceId,
      sourceTitle: word.sourceTitle,
      paragraphIndex: word.paragraphIndex,
      existingSavedWord: word,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<MobileAppState>();
    final palette = MobileAppPalette.of(context);
    final q = _query.trim().toLowerCase();

    final filtered = state.savedWords.where((w) {
      if (_sourceFilter != 'all' &&
          w.sourceType.toLowerCase() != _sourceFilter) {
        return false;
      }
      if (q.isNotEmpty) {
        return w.lemma.toLowerCase().contains(q) ||
            w.definition.toLowerCase().contains(q) ||
            w.sentence.toLowerCase().contains(q) ||
            w.sentenceTranslation.toLowerCase().contains(q) ||
            w.sourceTitle.toLowerCase().contains(q) ||
            w.note.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    filtered.sort((a, b) {
      return switch (_sort) {
        _VocabSort.recent => b.createdAt.compareTo(a.createdAt),
        _VocabSort.alpha =>
          a.lemma.toLowerCase().compareTo(b.lemma.toLowerCase()),
        _VocabSort.dueFirst => () {
            final aDue = state.isWordDueForReview(a.id) ? 0 : 1;
            final bDue = state.isWordDueForReview(b.id) ? 0 : 1;
            if (aDue != bDue) return aDue.compareTo(bDue);
            final aNext = state.vocabReviewStates[a.id]?.nextReviewAt ?? '';
            final bNext = state.vocabReviewStates[b.id]?.nextReviewAt ?? '';
            final cmp = aNext.compareTo(bNext);
            if (cmp != 0) return cmp;
            return b.createdAt.compareTo(a.createdAt);
          }(),
      };
    });

    final flashcardPool = _flashcardMode && _onlyDueFlashcards
        ? filtered
            .where(
              (w) =>
                  state.isWordDueForReview(w.id) || _masteredIds.contains(w.id),
            )
            .toList()
        : filtered;

    final orderedCards = _orderedCardsFrom(flashcardPool);
    final activeList = _flashcardMode ? orderedCards : filtered;

    return Scaffold(
      appBar: AppBar(
        title: Text('生词本 (${filtered.length})'),
        actions: [
          PopupMenuButton<_VocabSort>(
            tooltip: '排序方式',
            initialValue: _sort,
            onSelected: (v) => setState(() {
              _sort = v;
              _deckIds = const [];
              _cardIndex = 0;
              _revealed = false;
            }),
            itemBuilder: (_) => [
              for (final s in _VocabSort.values)
                PopupMenuItem(
                  value: s,
                  child: Row(
                    children: [
                      if (_sort == s)
                        Icon(Icons.check, size: 16, color: palette.greenDeep)
                      else
                        const SizedBox(width: 16),
                      const SizedBox(width: 8),
                      Text(s.label),
                    ],
                  ),
                ),
            ],
            icon: Icon(Icons.sort, color: palette.inkSoft),
          ),
          PopupMenuButton<MobileVocabExportFormat>(
            key: const ValueKey('vocab_export_button'),
            tooltip: '导出词表',
            enabled: filtered.isNotEmpty,
            onSelected: (fmt) => _exportWords(state, filtered, fmt),
            itemBuilder: (_) => [
              for (final fmt in MobileVocabExportFormat.values)
                PopupMenuItem(
                  value: fmt,
                  child: Text('导出 ${fmt.label}'),
                ),
            ],
            icon: Icon(
              Icons.ios_share_outlined,
              color: filtered.isNotEmpty ? palette.inkSoft : palette.muted,
            ),
          ),
          IconButton(
            tooltip: '查词典',
            onPressed: () => _openStandaloneDictionaryDialog(_query.trim()),
            icon: Icon(Icons.menu_book_outlined, color: palette.greenDeep),
          ),
          IconButton(
            tooltip: '同步云端',
            onPressed: state.isSyncing
                ? null
                : () async {
                    try {
                      await state.syncNow();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('已同步最新生词本')),
                        );
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('$e')),
                        );
                      }
                    }
                  },
            icon: state.isSyncing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(Icons.sync, color: palette.inkSoft),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: palette.cardBorder),
        ),
      ),
      body: Column(
        children: [
          const SyncErrorBanner(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.view_list_outlined, size: 17),
                    label: Text('列表'),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.style_outlined, size: 17),
                    label: Text('闪卡'),
                  ),
                ],
                selected: {_flashcardMode},
                onSelectionChanged: (sel) {
                  setState(() {
                    _flashcardMode = sel.first;
                    _cardIndex = 0;
                    _revealed = false;
                    _roundCompleted = false;
                  });
                },
              ),
            ),
          ),
          if (!_flashcardMode)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: TextField(
                key: const ValueKey('vocab_search_field'),
                controller: _searchCtrl,
                onChanged: _onSearchChanged,
                decoration: InputDecoration(
                  hintText: '搜索生词、释义、例句或来源…',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          tooltip: '清空搜索',
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          onPressed: _clearSearch,
                          icon: const Icon(Icons.close, size: 18),
                        )
                      : null,
                ),
              ),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                for (final (key, label) in const [
                  ('all', '全部'),
                  ('reading', '阅读'),
                  ('listening', '精听'),
                  ('manual', '词典'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      selected: _sourceFilter == key,
                      label: Text(label),
                      onSelected: (_) => setState(() {
                        _sourceFilter = key;
                        _cardIndex = 0;
                        _revealed = false;
                        _roundCompleted = false;
                      }),
                    ),
                  ),
                if (_flashcardMode && _query.trim().isNotEmpty) ...[
                  Container(
                    width: 1,
                    height: 18,
                    margin: const EdgeInsets.only(right: 8),
                    color: palette.border,
                  ),
                  InputChip(
                    label: Text('搜索：${_query.trim()}'),
                    onDeleted: _clearSearch,
                  ),
                ],
                if (_flashcardMode) ...[
                  Container(
                    width: 1,
                    height: 18,
                    margin: const EdgeInsets.only(right: 8),
                    color: palette.border,
                  ),
                  FilterChip(
                    selected: _onlyDueFlashcards,
                    label: Text('待复习 (${state.dueVocabCount})'),
                    onSelected: (v) => setState(() {
                      _onlyDueFlashcards = v;
                      _cardIndex = 0;
                      _revealed = false;
                      _roundCompleted = false;
                    }),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: activeList.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const MascotCatSticker(size: 74),
                          const SizedBox(height: 8),
                          Text(
                            _flashcardMode && _onlyDueFlashcards
                                ? '当前筛选下待复习生词已全部完成！'
                                : _query.trim().isNotEmpty
                                    ? '生词本中未找到「${_query.trim()}」'
                                    : '暂无生词，在听力或阅读中点击英文单词即可查词并收藏。',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: palette.muted),
                          ),
                          if (_flashcardMode && _onlyDueFlashcards) ...[
                            const SizedBox(height: 14),
                            FilledButton.tonalIcon(
                              onPressed: () => setState(() {
                                _onlyDueFlashcards = false;
                                _cardIndex = 0;
                                _revealed = false;
                                _roundCompleted = false;
                              }),
                              icon: const Icon(Icons.replay, size: 18),
                              label: const Text('复习全部生词'),
                            ),
                          ] else if (_query.trim().isNotEmpty) ...[
                            const SizedBox(height: 14),
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              alignment: WrapAlignment.center,
                              children: [
                                FilledButton.tonalIcon(
                                  onPressed: () => showWordLookupSheet(
                                    context: context,
                                    word: _query.trim(),
                                    sourceType: 'manual',
                                    sourceTitle: '离线词典查询',
                                  ),
                                  icon: const Icon(Icons.search, size: 18),
                                  label: Text('在离线词典中查询「${_query.trim()}」'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: _resetFilters,
                                  icon: const Icon(
                                    Icons.filter_alt_off_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('重置筛选'),
                                ),
                              ],
                            ),
                          ] else if (state.savedWords.isNotEmpty &&
                              _sourceFilter != 'all') ...[
                            const SizedBox(height: 14),
                            OutlinedButton.icon(
                              onPressed: _resetFilters,
                              icon: const Icon(
                                Icons.filter_alt_off_outlined,
                                size: 18,
                              ),
                              label: const Text('重置筛选'),
                            ),
                          ] else ...[
                            const SizedBox(height: 14),
                            OutlinedButton.icon(
                              onPressed: () => _openStandaloneDictionaryDialog(),
                              icon:
                                  const Icon(Icons.menu_book_outlined, size: 18),
                              label: const Text('打开离线词典查词'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  )
                : _flashcardMode
                    ? _buildFlashcardView(context, state, orderedCards)
                    : _buildListView(context, state, filtered),
          ),
        ],
      ),
    );
  }

  Widget _buildListView(
    BuildContext context,
    MobileAppState state,
    List<MobileSavedWord> words,
  ) {
    final palette = MobileAppPalette.of(context);
    final tts = state.tts;

    return RefreshIndicator(
      onRefresh: () async {
        try {
          await state.syncNow();
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('$e')),
            );
          }
        }
      },
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: words.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final w = words[index];
          final canJumpSource =
              (w.sourceType == 'reading' && w.articleId.isNotEmpty) ||
                  (w.sourceType == 'listening' && w.sourceId.isNotEmpty);

          return Card(
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => _openSavedWordDetail(w),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 10, 6),
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              w.lemma,
                              style: TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                color: palette.ink,
                              ),
                            ),
                            if (w.pronunciation.isNotEmpty)
                              Text(
                                w.pronunciation,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: palette.greenDeep,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(right: 4, top: 2),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: palette.greenSoft,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: palette.greenBorder),
                          ),
                          child: Text(
                            _srcLabel(w.sourceType),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: palette.greenDeep,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Text(
                      w.contextMeaning.isNotEmpty
                          ? w.contextMeaning
                          : w.definition,
                      style: TextStyle(
                        fontSize: 14,
                        color: palette.ink,
                        height: 1.45,
                      ),
                    ),
                  ),
                  if (w.sentence.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(right: 4),
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: palette.panelTint,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: palette.cardBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            w.sentence,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: palette.inkSoft,
                              fontStyle: FontStyle.italic,
                              height: 1.4,
                            ),
                          ),
                          if (w.sentenceTranslation.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              w.sentenceTranslation,
                              style: TextStyle(
                                fontSize: 12,
                                color: palette.muted,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  if (w.note.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Text(
                        '笔记：${w.note}',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: palette.greenDeep,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Expanded(
                        child: (w.sourceTitle.isNotEmpty || canJumpSource)
                            ? InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: canJumpSource
                                    ? () => _openWordSource(state, w)
                                    : null,
                                child: ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(minHeight: 48),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        w.sourceType == 'listening'
                                            ? Icons.headphones_outlined
                                            : Icons.menu_book_outlined,
                                        size: 14,
                                        color: canJumpSource
                                            ? palette.greenDeep
                                            : palette.muted,
                                      ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          w.sourceTitle.isNotEmpty
                                              ? w.sourceTitle
                                              : (w.sourceType == 'listening'
                                                  ? '回到原精听剧集'
                                                  : '回到原文章'),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: canJumpSource
                                                ? palette.greenDeep
                                                : palette.muted,
                                            fontWeight: canJumpSource
                                                ? FontWeight.w600
                                                : FontWeight.w400,
                                          ),
                                        ),
                                      ),
                                      if (canJumpSource) ...[
                                        const SizedBox(width: 2),
                                        Icon(
                                          Icons.chevron_right,
                                          size: 15,
                                          color: palette.greenDeep,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                      IconButton(
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        tooltip: '朗读单词',
                        onPressed: () => tts.speakWord(
                          w.lemma,
                          uk: state.preferUkAccent,
                        ),
                        icon: Icon(
                          Icons.volume_up_outlined,
                          size: 20,
                          color: palette.greenDeep,
                        ),
                      ),
                      IconButton(
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        tooltip: '编辑笔记',
                        onPressed: () => _editNote(w),
                        icon: Icon(
                          Icons.edit_outlined,
                          size: 20,
                          color: palette.inkSoft,
                        ),
                      ),
                      IconButton(
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        tooltip: '删除生词',
                        onPressed: () => _deleteWordWithUndo(w),
                        icon: Icon(
                          Icons.delete_outline,
                          size: 20,
                          color: palette.muted,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            ),
          );
        },
      ),
    );
  }

  void _stepCard(int delta, int total) {
    if (total <= 0) return;
    final next = (_cardIndex + delta).clamp(0, total - 1);
    setState(() {
      _cardIndex = next;
      _revealed = false;
      _roundCompleted = false;
    });
  }

  void _markMastered(
    MobileAppState state,
    MobileSavedWord word,
    int total,
  ) {
    HapticFeedback.lightImpact();
    state.recordVocabReview(word.id, mastered: true);
    setState(() {
      _masteredIds.add(word.id);
      _revealed = false;
      if (_cardIndex < total - 1) {
        _cardIndex++;
      } else {
        _roundCompleted = true;
      }
    });
  }

  void _reviewAgain(
    MobileAppState state,
    MobileSavedWord word,
    List<MobileSavedWord> currentOrdered,
  ) {
    HapticFeedback.lightImpact();
    state.recordVocabReview(word.id, mastered: false);
    setState(() {
      _masteredIds.remove(word.id);
      _reviewAgainCount++;
      final nextDeck = [for (final w in currentOrdered) w.id];
      final currentIdx = _cardIndex.clamp(0, nextDeck.length - 1);
      if (nextDeck.length > 1) {
        final item = nextDeck.removeAt(currentIdx);
        final insertAt = math.min(currentIdx + 3, nextDeck.length);
        nextDeck.insert(insertAt, item);
        _deckIds = nextDeck;
      }
      _revealed = false;
    });
  }

  Widget _buildFlashcardView(
    BuildContext context,
    MobileAppState state,
    List<MobileSavedWord> words,
  ) {
    final safeIdx = _cardIndex.clamp(0, words.length - 1);
    final word = words[safeIdx];
    final palette = MobileAppPalette.of(context);
    final tts = state.tts;
    final masteredCount =
        words.where((w) => _masteredIds.contains(w.id)).length;
    final reviewState = state.vocabReviewStates[word.id];
    final isMastered = _masteredIds.contains(word.id) ||
        (reviewState != null && !state.isWordDueForReview(word.id));

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
      child: Column(
        children: [
          Row(
            children: [
              Text(
                '${safeIdx + 1} / ${words.length}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: palette.inkSoft,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                decoration: BoxDecoration(
                  color: palette.greenSoft,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: palette.greenBorder),
                ),
                child: Text(
                  '已掌握 $masteredCount',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: palette.greenDeep,
                  ),
                ),
              ),
              if (_reviewAgainCount > 0) ...[
                const SizedBox(width: 6),
                Text(
                  '重练 $_reviewAgainCount',
                  style: TextStyle(fontSize: 11.5, color: palette.muted),
                ),
              ],
              const Spacer(),
              TextButton.icon(
                onPressed: () => _shuffleDeck(words),
                icon: const Icon(Icons.shuffle, size: 17),
                label: const Text('打乱'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: _roundCompleted ? 1.0 : (safeIdx + 1) / words.length,
              minHeight: 3.5,
            ),
          ),
          const SizedBox(height: 12),
          if (_roundCompleted)
            Expanded(
              child: Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(color: palette.greenBorder, width: 1.4),
                ),
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const MascotPoseArt(
                          pose: MascotPose.cheer,
                          height: 108,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          '本轮复习完成',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: palette.ink,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '共复习 ${words.length} 个生词 · 本轮掌握 $masteredCount 个 · 重练 $_reviewAgainCount 次',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: palette.inkSoft,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          state.dueVocabCount > 0
                              ? '当前仍有 ${state.dueVocabCount} 个生词待复习，复习进度已自动保存在本机。'
                              : '所有生词均已按记忆曲线安排下次复习！',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: palette.muted,
                          ),
                        ),
                        const SizedBox(height: 22),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          alignment: WrapAlignment.center,
                          children: [
                            FilledButton.icon(
                              onPressed: () => _restartFlashcardRound(words),
                              icon: const Icon(Icons.replay, size: 18),
                              label: const Text('再来一轮'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => setState(() {
                                _flashcardMode = false;
                                _roundCompleted = false;
                              }),
                              icon: const Icon(Icons.view_list_outlined, size: 18),
                              label: const Text('返回列表'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          else ...[
          Expanded(
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _revealed = !_revealed);
              },
              onHorizontalDragEnd: (details) {
                final v = details.primaryVelocity ?? 0;
                if (v < -260 && safeIdx < words.length - 1) {
                  HapticFeedback.selectionClick();
                  _stepCard(1, words.length);
                } else if (v > 260 && safeIdx > 0) {
                  HapticFeedback.selectionClick();
                  _stepCard(-1, words.length);
                }
              },
              child: AnimatedSwitcher(
                key: const ValueKey('vocab_flashcard_switcher'),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: Card(
                  key: ValueKey('${word.id}|$_revealed|$isMastered'),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(
                      color: isMastered ? palette.green : palette.border,
                      width: isMastered ? 1.5 : 1.0,
                    ),
                  ),
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isMastered)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Chip(
                                avatar: Icon(
                                  Icons.check_circle,
                                  size: 16,
                                  color: palette.greenDeep,
                                ),
                                label: const Text('本轮已掌握'),
                              ),
                            ),
                          Text(
                            word.lemma,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w700,
                              color: palette.ink,
                            ),
                          ),
                          if (word.pronunciation.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              word.pronunciation,
                              style: TextStyle(
                                fontSize: 14.5,
                                color: palette.greenDeep,
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: () => tts.speakWord(
                              word.lemma,
                              uk: state.preferUkAccent,
                            ),
                            icon: const Icon(Icons.volume_up_outlined, size: 17),
                            label: const Text('发音'),
                          ),
                          const SizedBox(height: 20),
                          if (!_revealed)
                            Text(
                              '点击卡片显示释义与语境',
                              style: TextStyle(color: palette.muted),
                            )
                          else ...[
                            Text(
                              word.contextMeaning.isNotEmpty
                                  ? word.contextMeaning
                                  : word.definition,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 16.5,
                                color: palette.ink,
                                height: 1.5,
                              ),
                            ),
                            if (word.sentence.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: palette.highlight,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: palette.highlightBorder,
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Text(
                                      word.sentence,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        color: palette.inkSoft,
                                        fontStyle: FontStyle.italic,
                                        height: 1.45,
                                      ),
                                    ),
                                    if (word.sentenceTranslation.isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      Text(
                                        word.sentenceTranslation,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: palette.muted,
                                          height: 1.4,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                            if (word.sourceTitle.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Text(
                                '来源：${word.sourceTitle}',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: palette.muted,
                                ),
                              ),
                            ],
                            if (word.note.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                '笔记：${word.note}',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: palette.greenDeep,
                                ),
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (_revealed)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _reviewAgain(state, word, words),
                    icon: const Icon(Icons.replay, size: 18),
                    label: const Text('再练一次'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _markMastered(state, word, words.length),
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text('已掌握'),
                  ),
                ),
              ],
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                OutlinedButton.icon(
                  onPressed:
                      safeIdx > 0 ? () => _stepCard(-1, words.length) : null,
                  icon: const Icon(Icons.arrow_back, size: 18),
                  label: const Text('上一个'),
                ),
                TextButton(
                  onPressed: () => setState(() => _revealed = true),
                  child: const Text('显示答案'),
                ),
                FilledButton.icon(
                  onPressed: safeIdx < words.length - 1
                      ? () => _stepCard(1, words.length)
                      : null,
                  icon: const Icon(Icons.arrow_forward, size: 18),
                  label: const Text('下一个'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _StandaloneDictionaryDialog extends StatefulWidget {
  const _StandaloneDictionaryDialog({this.initialQuery = ''});

  final String initialQuery;

  @override
  State<_StandaloneDictionaryDialog> createState() =>
      _StandaloneDictionaryDialogState();
}

class _StandaloneDictionaryDialogState
    extends State<_StandaloneDictionaryDialog> {
  late final TextEditingController _ctrl;
  List<MobileDictionarySuggestion> _suggestions = const [];
  int _requestSeq = 0;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialQuery);
    if (widget.initialQuery.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadSuggestions(_ctrl.text);
      });
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _loadSuggestions(String raw) async {
    final seq = ++_requestSeq;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      if (mounted) setState(() => _suggestions = const []);
      return;
    }
    try {
      final list = await context
          .read<MobileAppState>()
          .dictionary
          .suggestPrefix(trimmed, limit: 8);
      if (!mounted || seq != _requestSeq) return;
      setState(() => _suggestions = list);
    } catch (_) {
      if (!mounted || seq != _requestSeq) return;
      setState(() => _suggestions = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<MobileAppState>();
    final palette = MobileAppPalette.of(context);
    final query = _ctrl.text.trim();
    final history = state.recentLookupWords;

    return AlertDialog(
      title: const Text('离线英汉词典'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                key: const ValueKey('standalone_dict_field'),
                controller: _ctrl,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onChanged: _loadSuggestions,
                onSubmitted: (v) => Navigator.pop(context, v.trim()),
                decoration: InputDecoration(
                  labelText: '输入英文单词',
                  hintText: '如 consolidate、ephemeral…',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: query.isNotEmpty
                      ? IconButton(
                          tooltip: '清空',
                          onPressed: () {
                            _ctrl.clear();
                            _loadSuggestions('');
                          },
                          icon: const Icon(Icons.close, size: 18),
                        )
                      : null,
                ),
              ),
              if (query.isNotEmpty && _suggestions.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (final s in _suggestions)
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    title: Text(
                      s.word,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: palette.ink,
                      ),
                    ),
                    subtitle: s.translation.isNotEmpty
                        ? Text(
                            s.translation,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: palette.muted,
                            ),
                          )
                        : null,
                    onTap: () => Navigator.pop(context, s.word),
                  ),
              ] else if (query.isEmpty && history.isNotEmpty) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(
                      '最近查词',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: palette.muted,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => state.clearLookupHistory(),
                      child: const Text('清空'),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final w in history.take(12))
                      ActionChip(
                        label: Text(w),
                        onPressed: () => Navigator.pop(context, w),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _ctrl.text.trim()),
          child: const Text('查词'),
        ),
      ],
    );
  }
}
