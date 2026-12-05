import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme.dart';
import '../application/vocabulary_controller.dart';
import '../domain/local_date.dart';
import '../domain/models.dart';
import '../domain/read_models.dart';
import 'deck_switcher.dart';
import 'definition_lines_view.dart';
import 'vocabulary_data_dialog.dart';

class WordbookView extends StatefulWidget {
  const WordbookView({super.key});

  @override
  State<WordbookView> createState() => _WordbookViewState();
}

class _WordbookViewState extends State<WordbookView> {
  static const int _pageSize = 200;

  final TextEditingController _search = TextEditingController();
  CurriculumState? _stateFilter;
  String? _posFilter;
  List<WordListItem> _words = const [];
  DeckCounts? _counts;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  String? _error;
  String? _loadedDeckId;
  int? _loadedRevision;
  int _reloadSeq = 0;
  bool _reloading = false;
  bool _reloadQueued = false;
  bool _queuedRefreshCounts = false;

  @override
  void initState() {
    super.initState();
    final controller = context.read<VocabularyController>();
    _loadedDeckId = controller.selectedDeckId;
    _loadedRevision = controller.vocabularyRevision;
    _reload(refreshCounts: true);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _reload({bool refreshCounts = true}) async {
    if (_reloading) {
      _reloadQueued = true;
      _queuedRefreshCounts = _queuedRefreshCounts || refreshCounts;
      return;
    }
    final deckId = _loadedDeckId;
    if (deckId == null) {
      setState(() {
        _words = const [];
        _counts = null;
        _hasMore = false;
        _loading = false;
      });
      return;
    }
    final controller = context.read<VocabularyController>();
    final seq = ++_reloadSeq;
    _reloading = true;
    if (_words.isEmpty && !_loading) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else if (_error != null) {
      setState(() => _error = null);
    }
    try {
      final wordsFuture = controller.listWords(
        deckId,
        query: _search.text,
        stateFilter: _stateFilter,
        partOfSpeech: _posFilter,
        limit: _pageSize,
        offset: 0,
      );
      final countsFuture = (refreshCounts || _counts == null)
          ? controller.deckCounts(deckId)
          : Future<DeckCounts?>.value(_counts);
      final words = await wordsFuture;
      final counts = await countsFuture;
      if (!mounted || seq != _reloadSeq) return;
      setState(() {
        _words = words;
        _counts = counts;
        _hasMore = words.length == _pageSize;
        _loading = false;
      });
    } catch (err) {
      if (!mounted || seq != _reloadSeq) return;
      setState(() {
        _error = '$err';
        _loading = false;
      });
    } finally {
      _reloading = false;
      if (_reloadQueued && mounted) {
        final nextRefreshCounts = _queuedRefreshCounts;
        _reloadQueued = false;
        _queuedRefreshCounts = false;
        _reload(refreshCounts: nextRefreshCounts);
      }
    }
  }

  Future<void> _loadMore() async {
    final deckId = _loadedDeckId;
    if (deckId == null || _loadingMore || !_hasMore) return;
    final controller = context.read<VocabularyController>();
    setState(() => _loadingMore = true);
    try {
      final next = await controller.listWords(
        deckId,
        query: _search.text,
        stateFilter: _stateFilter,
        partOfSpeech: _posFilter,
        limit: _pageSize,
        offset: _words.length,
      );
      if (!mounted) return;
      setState(() {
        _words = [..._words, ...next];
        _hasMore = next.length == _pageSize;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final deckState = context
        .select<
          VocabularyController,
          ({String? selectedDeckId, bool hasDecks, int revision})
        >(
          (c) => (
            selectedDeckId: c.selectedDeckId,
            hasDecks: c.deckSummaries.isNotEmpty,
            revision: c.vocabularyRevision,
          ),
        );
    if (deckState.selectedDeckId != _loadedDeckId ||
        deckState.revision != _loadedRevision) {
      _loadedDeckId = deckState.selectedDeckId;
      _loadedRevision = deckState.revision;
      Future.microtask(() {
        if (mounted) _reload(refreshCounts: true);
      });
    }
    if (!deckState.hasDecks) {
      return const EmptyWordbookState();
    }
    final controller = context.read<VocabularyController>();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 4, 32, 10),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 980),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const DeckSwitcherButton(),
                      const SizedBox(width: 8),
                      _ImportButton(controller: controller),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        key: const ValueKey('vocabulary-data-button'),
                        onPressed: () =>
                            showVocabularyDataDialog(context, controller),
                        icon: const Icon(Icons.storage_outlined, size: 15),
                        label: const Text('数据'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.inkSoft,
                          side: const BorderSide(color: AppColors.border),
                          minimumSize: const Size(0, 34),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(9),
                          ),
                          textStyle: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                      const Spacer(),
                      SizedBox(
                        width: 240,
                        height: 34,
                        child: TextField(
                          key: const ValueKey('vocabulary-search-field'),
                          controller: _search,
                          onChanged: (_) => _reload(refreshCounts: false),
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.ink,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: '搜索词形或释义',
                            hintStyle: const TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                            prefixIcon: const Icon(
                              Icons.search,
                              size: 15,
                              color: AppColors.muted,
                            ),
                            filled: true,
                            fillColor: Colors.white,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: const BorderSide(
                                color: AppColors.border,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: const BorderSide(
                                color: AppColors.border,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 5),
                        child: SizedBox(
                          width: 34,
                          child: Text(
                            '状态',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.muted,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _FilterChip(
                              label: '全部状态',
                              selected: _stateFilter == null,
                              onTap: () {
                                setState(() => _stateFilter = null);
                                _reload(refreshCounts: false);
                              },
                            ),
                            for (final state in [
                              CurriculumState.unseen,
                              CurriculumState.learning,
                              CurriculumState.learned,
                              CurriculumState.relearning,
                              CurriculumState.known,
                              CurriculumState.suspended,
                              CurriculumState.mastered,
                            ])
                              _FilterChip(
                                label: _stateLabel(state),
                                selected: _stateFilter == state,
                                onTap: () {
                                  setState(() => _stateFilter = state);
                                  _reload(refreshCounts: false);
                                },
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 5),
                        child: SizedBox(
                          width: 34,
                          child: Text(
                            '词性',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.muted,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _FilterChip(
                              label: '全部词性',
                              selected: _posFilter == null,
                              onTap: () {
                                setState(() => _posFilter = null);
                                _reload(refreshCounts: false);
                              },
                            ),
                            for (final pos in ['n.', 'v.', 'adj.', 'adv.'])
                              _FilterChip(
                                label: pos,
                                selected: _posFilter == pos,
                                onTap: () {
                                  setState(() => _posFilter = pos);
                                  _reload(refreshCounts: false);
                                },
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        const Divider(height: 1, color: AppColors.cardBorder),
        if (_counts != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 8, 32, 6),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '共 ${_counts!.total} 词 · 未学 ${_counts!.unseen} · '
                    '学习中 ${_counts!.learning} · 在学 ${_counts!.learned + _counts!.relearning}'
                    '${_counts!.known > 0 ? ' · 标熟 ${_counts!.known}' : ''}'
                    '${_counts!.suspended > 0 ? ' · 暂停 ${_counts!.suspended}' : ''}'
                    '${_counts!.mastered > 0 ? ' · 掌握 ${_counts!.mastered}' : ''}',
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: AppColors.muted,
                    ),
                  ),
                ),
              ),
            ),
          ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
              : _error != null
              ? Center(
                  child: Text(
                    '词库读取失败：$_error',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.danger,
                    ),
                  ),
                )
              : _words.isEmpty
              ? const Center(
                  child: Text(
                    '没有匹配的词',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                )
              : Scrollbar(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(32, 4, 32, 24),
                    itemCount: _words.length + (_hasMore ? 1 : 0),
                    separatorBuilder: (_, _) => Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 980),
                        child: const Divider(
                          height: 1,
                          color: AppColors.cardBorder,
                        ),
                      ),
                    ),
                    itemBuilder: (context, index) {
                      if (index == _words.length) {
                        return Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 980),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              child: Center(
                                child: OutlinedButton(
                                  key: const ValueKey('wordbook-load-more'),
                                  onPressed: _loadingMore ? null : _loadMore,
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.inkSoft,
                                    side: const BorderSide(
                                      color: AppColors.border,
                                    ),
                                    minimumSize: const Size(0, 34),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 18,
                                    ),
                                    textStyle: const TextStyle(fontSize: 12),
                                  ),
                                  child: _loadingMore
                                      ? const SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 1.6,
                                          ),
                                        )
                                      : Text('加载更多（已显示 ${_words.length} 词）'),
                                ),
                              ),
                            ),
                          ),
                        );
                      }
                      final word = _words[index];
                      return Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 980),
                          child: _WordRow(
                            word: word,
                            stateLabel: _stateLabel(word.state),
                            onTap: () => _showDetail(word),
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Future<void> _showDetail(WordListItem item) async {
    final controller = context.read<VocabularyController>();
    final detail = await controller.wordDetail(item.id);
    if (!mounted || detail == null) return;
    final progress = detail.progress;
    final state = progress?.curriculumState ?? CurriculumState.unseen;
    final retr =
        progress != null &&
            (state == CurriculumState.learned ||
                state == CurriculumState.relearning)
        ? (controller.wordRetrievability(progress) * 100).round()
        : null;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        Future<void> updateStatus(CurriculumState target) async {
          await controller.setWordStatus(detail.word.id, target);
          if (dialogContext.mounted) {
            Navigator.of(dialogContext).pop();
          }
          if (mounted) {
            await _reload();
          }
        }

        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              Flexible(
                child: Text(
                  detail.word.lemma,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                detail.word.partOfSpeech,
                style: const TextStyle(fontSize: 11, color: AppColors.muted),
              ),
              const SizedBox(width: 6),
              IconButton(
                tooltip: '朗读发音',
                onPressed: () => controller.speakWord(detail.word.lemma),
                icon: const Icon(
                  Icons.volume_up_outlined,
                  size: 18,
                  color: AppColors.greenDeep,
                ),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (detail.word.pronunciation != null)
                    Text(
                      detail.word.pronunciation!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                  const SizedBox(height: 12),
                  for (final sense in detail.senses) ...[
                    DefinitionLinesView(
                      definition: sense.definition,
                      bodyStyle: const TextStyle(
                        fontSize: 14,
                        height: 1.6,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    if (sense.example != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        sense.example!,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.7,
                          color: AppColors.inkSoft,
                        ),
                      ),
                    ],
                    if (sense.exampleTranslation != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        sense.exampleTranslation!,
                        style: const TextStyle(
                          fontSize: 11.5,
                          height: 1.7,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                  ],
                  if (progress != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.panelTint,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: AppColors.cardBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '状态：${_stateLabel(state)}'
                            '${progress.dueDate == null ? '' : ' · 下次 ${_dueLabel(progress.dueDate!)}'}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.inkSoft,
                            ),
                          ),
                          if (progress.fsrsStability != null ||
                              progress.intervalDays > 0) ...[
                            const SizedBox(height: 4),
                            Text(
                              'FSRS 稳定性 ${(progress.fsrsStability ?? progress.intervalDays.toDouble()).toStringAsFixed(1)} 天'
                              '${progress.fsrsDifficulty == null ? '' : ' · 难度 ${progress.fsrsDifficulty!.toStringAsFixed(1)}'}'
                              '${retr == null ? '' : ' · 当前记忆概率 $retr%'}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  if (detail.family.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final family in detail.family)
                          Chip(
                            label: Text(
                              family.lemma,
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: AppColors.inkSoft,
                              ),
                            ),
                            backgroundColor: AppColors.greenSoft,
                            side: BorderSide.none,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            if (state != CurriculumState.known)
              TextButton(
                key: const ValueKey('word-detail-mark-known'),
                onPressed: () => updateStatus(CurriculumState.known),
                child: const Text('标熟'),
              ),
            if (state == CurriculumState.learned ||
                state == CurriculumState.relearning ||
                state == CurriculumState.learning)
              TextButton(
                key: const ValueKey('word-detail-suspend'),
                onPressed: () => updateStatus(CurriculumState.suspended),
                child: const Text('暂停'),
              ),
            if (state == CurriculumState.suspended)
              TextButton(
                key: const ValueKey('word-detail-resume'),
                onPressed: () => updateStatus(CurriculumState.learned),
                child: const Text('恢复复习'),
              ),
            if (state != CurriculumState.unseen)
              TextButton(
                key: const ValueKey('word-detail-reset'),
                onPressed: () => updateStatus(CurriculumState.unseen),
                child: const Text('重置未学'),
              ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('关闭'),
            ),
          ],
        );
      },
    );
  }

  String _stateLabel(CurriculumState state) {
    return switch (state) {
      CurriculumState.unseen => '未学',
      CurriculumState.learning => '学习中',
      CurriculumState.learned => '已学',
      CurriculumState.relearning => '重学中',
      CurriculumState.suspended => '已暂停',
      CurriculumState.known => '标熟',
      CurriculumState.mastered => '已掌握',
    };
  }

  String _dueLabel(LocalDate due) {
    final today = LocalDate.today(context.read<VocabularyController>().clock);
    if (due == today) return '今天';
    if (due == today.addDays(1)) return '明天';
    if (due.isBefore(today)) return '已逾期';
    final days = due.daysSince(today);
    return '$days 天后';
  }
}

class _ImportButton extends StatelessWidget {
  const _ImportButton({required this.controller});

  final VocabularyController controller;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      key: const ValueKey('vocabulary-import-wordbook'),
      onPressed: () => showImportWordbookFlow(context, controller),
      icon: const Icon(Icons.add, size: 15),
      label: const Text('导入词书'),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.inkSoft,
        side: const BorderSide(color: AppColors.border),
        minimumSize: const Size(0, 34),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        textStyle: const TextStyle(fontSize: 11.5),
      ),
    );
  }
}

class _WordRow extends StatelessWidget {
  const _WordRow({
    required this.word,
    required this.stateLabel,
    required this.onTap,
  });

  final WordListItem word;
  final String stateLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      hoverColor: AppColors.hover,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Row(
          children: [
            SizedBox(
              width: 170,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    word.lemma,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                  if (word.pronunciation != null)
                    Text(
                      word.pronunciation!,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.muted,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                word.primaryDefinition ?? '缺少释义',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.inkSoft,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              word.partOfSpeech,
              style: const TextStyle(fontSize: 10.5, color: AppColors.muted),
            ),
            if (word.state != CurriculumState.unseen) ...[
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color:
                      word.state == CurriculumState.known ||
                          word.state == CurriculumState.mastered
                      ? AppColors.greenSoft
                      : AppColors.panelTint,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.cardBorder),
                ),
                child: Text(
                  stateLabel,
                  style: TextStyle(
                    fontSize: 10,
                    color:
                        word.state == CurriculumState.known ||
                            word.state == CurriculumState.mastered
                        ? AppColors.greenDeep
                        : AppColors.muted,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(7),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? AppColors.navActive : Colors.white,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            color: selected ? AppColors.ink : AppColors.muted,
          ),
        ),
      ),
    );
  }
}
