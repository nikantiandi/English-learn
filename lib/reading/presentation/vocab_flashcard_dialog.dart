import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/pronunciation_service.dart';
import '../../theme.dart';
import '../../widgets/mascot_art.dart';
import '../../widgets/ui_primitives.dart';
import '../domain/context_meaning.dart';
import '../domain/models.dart';
import '../domain/text_utils.dart';
import '../domain/vocab_review.dart';
import '../services/vocab_review_store.dart';

DateTime _parseReviewTimestamp(VocabReviewState state) {
  final raw = state.updatedAt.isNotEmpty
      ? state.updatedAt
      : state.lastReviewedAt;
  return DateTime.tryParse(raw.trim())?.toUtc() ??
      DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}

bool _preferCandidateForLemma(
  SavedWordEntry candidate,
  SavedWordEntry current,
  Map<String, VocabReviewState> reviewStates,
) {
  final candState = reviewStates[candidate.word.id];
  final currState = reviewStates[current.word.id];
  if (candState != null && currState == null) return true;
  if (candState == null && currState != null) return false;
  if (candState != null && currState != null) {
    final candTs = _parseReviewTimestamp(candState);
    final currTs = _parseReviewTimestamp(currState);
    if (candTs.isAfter(currTs)) return true;
    if (candTs.isBefore(currTs)) return false;
    if (candState.reviewCount != currState.reviewCount) {
      return candState.reviewCount > currState.reviewCount;
    }
  }
  final candHasDef = candidate.word.definition.trim().isNotEmpty;
  final currHasDef = current.word.definition.trim().isNotEmpty;
  if (candHasDef != currHasDef) return candHasDef;
  return false;
}

/// 按归一化词元对闪卡去重，避免同一词在多篇文章收藏时生成重复卡片与割裂的复习排期。
List<SavedWordEntry> deduplicateFlashcardEntries(
  List<SavedWordEntry> words,
  Map<String, VocabReviewState> reviewStates,
) {
  if (words.length <= 1) return words;
  final order = <String>[];
  final bestByKey = <String, SavedWordEntry>{};
  for (final entry in words) {
    final lemmaKey = normalizeReadingLemma(entry.word.lemma);
    final key = lemmaKey.isEmpty ? entry.word.id : lemmaKey;
    final existing = bestByKey[key];
    if (existing == null) {
      order.add(key);
      bestByKey[key] = entry;
    } else if (_preferCandidateForLemma(entry, existing, reviewStates)) {
      bestByKey[key] = entry;
    }
  }
  return [for (final key in order) bestByKey[key]!];
}

/// 桌面端生词闪卡（SM-2 间隔重复）复习弹窗。
///
/// 快捷键：
/// - `Space` / `Enter`：翻面显示释义与语境
/// - `1`：记不清，本轮重练
/// - `2`：已掌握，按记忆曲线排期
/// - `R`：朗读当前单词
/// - `←` / `→`：上一张 / 下一张
class VocabFlashcardDialog extends StatefulWidget {
  const VocabFlashcardDialog({
    super.key,
    required this.words,
    required this.initialReviewStates,
    required this.onRecordReview,
    required this.pronunciation,
    this.initialOnlyDue = true,
  });

  final List<SavedWordEntry> words;
  final Map<String, VocabReviewState> initialReviewStates;
  final Future<VocabReviewState> Function(String wordId, {required bool mastered})
  onRecordReview;
  final PronunciationService pronunciation;
  final bool initialOnlyDue;

  @override
  State<VocabFlashcardDialog> createState() => _VocabFlashcardDialogState();
}

class _VocabFlashcardDialogState extends State<VocabFlashcardDialog> {
  final _focusNode = FocusNode();
  late Map<String, VocabReviewState> _reviewStates;
  late List<SavedWordEntry> _uniqueWords;
  late bool _onlyDue;
  List<String> _deckIds = const [];
  final Set<String> _masteredIds = <String>{};
  int _cardIndex = 0;
  int _reviewAgainCount = 0;
  bool _revealed = false;
  bool _roundCompleted = false;
  bool _submittingReview = false;

  @override
  void initState() {
    super.initState();
    _reviewStates = Map<String, VocabReviewState>.of(widget.initialReviewStates);
    _uniqueWords = deduplicateFlashcardEntries(widget.words, _reviewStates);
    final hasDue = VocabReviewStore.countDue(
          _uniqueWords.map((e) => e.word.id),
          _reviewStates,
        ) >
        0;
    _onlyDue = widget.initialOnlyDue && hasDue;
    _deckIds = _buildPool().map((e) => e.word.id).toList();
  }

  @override
  void didUpdateWidget(covariant VocabFlashcardDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.words, widget.words)) {
      _uniqueWords = deduplicateFlashcardEntries(widget.words, _reviewStates);
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  List<SavedWordEntry> _buildPool() {
    if (!_onlyDue) return _uniqueWords;
    return _uniqueWords
        .where(
          (entry) =>
              VocabReviewStore.isWordDue(entry.word.id, _reviewStates) ||
              _masteredIds.contains(entry.word.id),
        )
        .toList(growable: false);
  }

  List<SavedWordEntry> _orderedCards() {
    final pool = _buildPool();
    final byId = {for (final entry in pool) entry.word.id: entry};
    final ordered = <SavedWordEntry>[];
    final seen = <String>{};
    for (final id in _deckIds) {
      final entry = byId[id];
      if (entry != null && seen.add(id)) ordered.add(entry);
    }
    for (final entry in pool) {
      if (seen.add(entry.word.id)) ordered.add(entry);
    }
    return ordered;
  }

  void _refocusDialog() {
    if (mounted) {
      _focusNode.requestFocus();
    }
  }

  void _shuffle(List<SavedWordEntry> cards) {
    if (_submittingReview) return;
    final ids = [for (final c in cards) c.word.id]..shuffle(math.Random());
    setState(() {
      _deckIds = ids;
      _cardIndex = 0;
      _revealed = false;
      _roundCompleted = false;
    });
    _refocusDialog();
  }

  void _restart({bool? onlyDue}) {
    if (_submittingReview) return;
    setState(() {
      if (onlyDue != null) _onlyDue = onlyDue;
      _masteredIds.clear();
      _reviewAgainCount = 0;
      _cardIndex = 0;
      _revealed = false;
      _roundCompleted = false;
      _deckIds = _buildPool().map((e) => e.word.id).toList();
    });
    _refocusDialog();
  }

  void _step(int delta, int total) {
    if (_submittingReview || total <= 0) return;
    setState(() {
      _cardIndex = (_cardIndex + delta).clamp(0, total - 1);
      _revealed = false;
      _roundCompleted = false;
    });
    _refocusDialog();
  }

  Future<void> _markMastered(SavedWordEntry entry, int total) async {
    if (_submittingReview) return;
    if (_masteredIds.contains(entry.word.id)) {
      setState(() {
        _revealed = false;
        if (_cardIndex < total - 1) {
          _cardIndex++;
        } else {
          _roundCompleted = true;
        }
      });
      _refocusDialog();
      return;
    }
    setState(() => _submittingReview = true);
    try {
      final updated = await widget.onRecordReview(
        entry.word.id,
        mastered: true,
      );
      if (!mounted) return;
      setState(() {
        _reviewStates[entry.word.id] = updated;
        _masteredIds.add(entry.word.id);
        _revealed = false;
        if (_cardIndex < total - 1) {
          _cardIndex++;
        } else {
          _roundCompleted = true;
        }
      });
    } finally {
      if (mounted) {
        setState(() => _submittingReview = false);
        _refocusDialog();
      }
    }
  }

  Future<void> _reviewAgain(
    SavedWordEntry entry,
    List<SavedWordEntry> cards,
  ) async {
    if (_submittingReview) return;
    setState(() => _submittingReview = true);
    try {
      final updated = await widget.onRecordReview(
        entry.word.id,
        mastered: false,
      );
      if (!mounted) return;
      setState(() {
        _reviewStates[entry.word.id] = updated;
        _masteredIds.remove(entry.word.id);
        _reviewAgainCount++;
        final nextDeck = [for (final c in cards) c.word.id];
        final currentIdx = _cardIndex.clamp(0, nextDeck.length - 1);
        if (nextDeck.length > 1) {
          final item = nextDeck.removeAt(currentIdx);
          final insertAt = math.min(currentIdx + 3, nextDeck.length);
          nextDeck.insert(insertAt, item);
          _deckIds = nextDeck;
          if (currentIdx == nextDeck.length - 1) {
            final otherUnmastered = nextDeck.indexWhere(
              (id) => id != item && !_masteredIds.contains(id),
            );
            if (otherUnmastered >= 0) {
              _cardIndex = otherUnmastered;
            }
          }
        }
        _revealed = false;
      });
    } finally {
      if (mounted) {
        setState(() => _submittingReview = false);
        _refocusDialog();
      }
    }
  }

  KeyEventResult _handleKeyEvent(
    FocusNode node,
    KeyEvent event,
    List<SavedWordEntry> cards,
  ) {
    if (event is! KeyDownEvent || cards.isEmpty || _roundCompleted) {
      return KeyEventResult.ignored;
    }
    final safeIdx = _cardIndex.clamp(0, cards.length - 1);
    final current = cards[safeIdx];
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.enter) {
      if (!_submittingReview) {
        setState(() => _revealed = !_revealed);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyR) {
      unawaited(widget.pronunciation.speak(current.word.lemma));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _step(-1, cards.length);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _step(1, cards.length);
      return KeyEventResult.handled;
    }
    if (_revealed && key == LogicalKeyboardKey.digit1) {
      unawaited(_reviewAgain(current, cards));
      return KeyEventResult.handled;
    }
    if (_revealed && key == LogicalKeyboardKey.digit2) {
      unawaited(_markMastered(current, cards.length));
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final cards = _orderedCards();
    final dueCount = VocabReviewStore.countDue(
      _uniqueWords.map((e) => e.word.id),
      _reviewStates,
    );
    final masteredInDeck = cards
        .where((entry) => _masteredIds.contains(entry.word.id))
        .length;

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: (node, event) => _handleKeyEvent(node, event, cards),
      child: Dialog(
        backgroundColor: context.palette.panel,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.dialog),
          side: BorderSide(color: context.palette.border),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680, maxHeight: 620),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.style_outlined,
                      size: 19,
                      color: context.palette.greenDeep,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '生词闪卡复习',
                        style: AppTypography.sectionTitleFor(context.palette),
                      ),
                    ),
                    AppChoiceChip(
                      key: const ValueKey('flashcard-scope-due'),
                      label: '到期 ($dueCount)',
                      selected: _onlyDue,
                      onTap: () => _restart(onlyDue: true),
                    ),
                    const SizedBox(width: 6),
                    AppChoiceChip(
                      key: const ValueKey('flashcard-scope-all'),
                      label: '全部 (${_uniqueWords.length})',
                      selected: !_onlyDue,
                      onTap: () => _restart(onlyDue: false),
                    ),
                    const SizedBox(width: 6),
                    AppIconButton(
                      tooltip: '打乱顺序',
                      onPressed: cards.length > 1
                          ? () => _shuffle(cards)
                          : null,
                      icon: Icons.shuffle,
                      size: AppControlSizes.iconButtonCompact,
                      iconSize: 17,
                      iconColor: context.palette.inkSoft,
                    ),
                    AppIconButton(
                      tooltip: '关闭',
                      onPressed: () => Navigator.of(context).pop(_reviewStates),
                      icon: Icons.close,
                      size: AppControlSizes.iconButtonCompact,
                      iconSize: 18,
                      iconColor: context.palette.inkSoft,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (cards.isEmpty)
                  Expanded(child: _buildEmptyDue(dueCount))
                else if (_roundCompleted)
                  Expanded(
                    child: _buildRoundCompleted(
                      cards.length,
                      masteredInDeck,
                      dueCount,
                    ),
                  )
                else
                  Expanded(
                    child: _buildCardBody(cards, masteredInDeck),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyDue(int dueCount) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const MascotCatSticker(size: 88),
          const SizedBox(height: 12),
          Text(
            '当前到期生词已全部复习完！',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: context.palette.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '生词会按 SM-2 记忆曲线自动安排下次复习时间。',
            style: TextStyle(fontSize: 12.5, color: context.palette.muted),
          ),
          const SizedBox(height: 16),
          AppButton(
            label: '复习全部生词 (${_uniqueWords.length})',
            icon: Icons.replay,
            variant: AppButtonVariant.primary,
            onPressed: () => _restart(onlyDue: false),
          ),
        ],
      ),
    );
  }

  Widget _buildRoundCompleted(int total, int mastered, int remainingDue) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const MascotCatSticker(size: 92),
          const SizedBox(height: 12),
          Text(
            '本轮闪卡复习完成',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: context.palette.ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '共复习 $total 个生词 · 本轮掌握 $mastered 个 · 重练 $_reviewAgainCount 次',
            style: TextStyle(fontSize: 13.5, color: context.palette.inkSoft),
          ),
          const SizedBox(height: 6),
          Text(
            remainingDue > 0
                ? '当前还有 $remainingDue 个到期生词可继续巩固。'
                : '全部生词已按记忆曲线排期完成。',
            style: TextStyle(fontSize: 12.5, color: context.palette.muted),
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              AppButton(
                label: '再来一轮',
                icon: Icons.replay,
                variant: AppButtonVariant.primary,
                onPressed: () => _restart(),
              ),
              AppButton(
                label: '完成返回',
                variant: AppButtonVariant.secondary,
                onPressed: () => Navigator.of(context).pop(_reviewStates),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCardBody(List<SavedWordEntry> cards, int masteredInDeck) {
    final safeIdx = _cardIndex.clamp(0, cards.length - 1);
    final entry = cards[safeIdx];
    final word = entry.word;
    final state = _reviewStates[word.id];
    final nextHint = state != null && state.intervalDays > 0
        ? '当前间隔 ${state.intervalDays} 天 · 已复习 ${state.reviewCount} 次'
        : '新词 · 尚未完成首轮复习';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              '${safeIdx + 1} / ${cards.length}',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: context.palette.inkSoft,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '已掌握 $masteredInDeck',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: context.palette.greenDeep,
              ),
            ),
            if (_reviewAgainCount > 0) ...[
              const SizedBox(width: 10),
              Text(
                '重练 $_reviewAgainCount',
                style: TextStyle(fontSize: 12, color: context.palette.muted),
              ),
            ],
            const Spacer(),
            Text(
              nextHint,
              style: TextStyle(fontSize: 11.5, color: context.palette.muted),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: (safeIdx + 1) / cards.length,
            minHeight: 4,
            backgroundColor: context.palette.panelTint,
            color: context.palette.green,
          ),
        ),
        const SizedBox(height: 14),
        Expanded(
          child: Material(
            color: context.palette.panelTint,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              key: const ValueKey('flashcard-surface'),
              canRequestFocus: false,
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                setState(() => _revealed = !_revealed);
                _refocusDialog();
              },
              child: Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _masteredIds.contains(word.id)
                        ? context.palette.green
                        : context.palette.border,
                  ),
                ),
                child: Center(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          word.lemma,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                            color: context.palette.ink,
                          ),
                        ),
                        if (word.pronunciation?.isNotEmpty == true) ...[
                          const SizedBox(height: 4),
                          Text(
                            word.pronunciation!,
                            style: TextStyle(
                              fontSize: 13.5,
                              color: context.palette.greenDeep,
                              fontFamily: 'Consolas',
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        AppButton(
                          label: '朗读 (R)',
                          icon: Icons.volume_up_outlined,
                          variant: AppButtonVariant.secondary,
                          size: AppButtonSize.compact,
                          onPressed: () {
                            unawaited(widget.pronunciation.speak(word.lemma));
                            _refocusDialog();
                          },
                        ),
                        const SizedBox(height: 18),
                        if (!_revealed)
                          Text(
                            '点击卡片或按空格键查看释义与语境',
                            style: TextStyle(
                              fontSize: 13,
                              color: context.palette.muted,
                            ),
                          )
                        else ...[
                          Text(
                            word.definition,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 15.5,
                              height: 1.5,
                              color: context.palette.ink,
                            ),
                          ),
                          if (word.contextMeaning?.trim().isNotEmpty == true) ...[
                            const SizedBox(height: 8),
                            Text(
                              '语境义：${formatContextMeaningPlainText(word.contextMeaning!)}',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: context.palette.greenDeep,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          if (word.sentence.trim().isNotEmpty) ...[
                            const SizedBox(height: 14),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: context.palette.panel,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: context.palette.cardBorder),
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    word.sentence,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 13,
                                      height: 1.5,
                                      color: context.palette.inkSoft,
                                    ),
                                  ),
                                  if (word.sentenceTranslation
                                          ?.trim()
                                          .isNotEmpty ==
                                      true) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      word.sentenceTranslation!,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: context.palette.muted,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                          if (word.note?.trim().isNotEmpty == true) ...[
                            const SizedBox(height: 8),
                            Text(
                              '笔记：${word.note}',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: context.palette.muted,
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
        Row(
          children: [
            AppIconButton(
              tooltip: '上一张 (←)',
              onPressed: safeIdx > 0 ? () => _step(-1, cards.length) : null,
              icon: Icons.chevron_left,
              size: AppControlSizes.iconButton,
              iconColor: context.palette.inkSoft,
            ),
            const Spacer(),
            if (!_revealed)
              AppButton(
                key: const ValueKey('flashcard-reveal'),
                label: '显示答案 (Space)',
                variant: AppButtonVariant.primary,
                onPressed: _submittingReview
                    ? null
                    : () {
                        setState(() => _revealed = true);
                        _refocusDialog();
                      },
              )
            else ...[
              AppButton(
                key: const ValueKey('flashcard-again'),
                label: '记不清 · 重练 (1)',
                variant: AppButtonVariant.secondary,
                onPressed: _submittingReview
                    ? null
                    : () => unawaited(_reviewAgain(entry, cards)),
              ),
              const SizedBox(width: 10),
              AppButton(
                key: const ValueKey('flashcard-mastered'),
                label: '已掌握 (2)',
                variant: AppButtonVariant.primary,
                onPressed: _submittingReview
                    ? null
                    : () => unawaited(_markMastered(entry, cards.length)),
              ),
            ],
            const Spacer(),
            AppIconButton(
              tooltip: '下一张 (→)',
              onPressed: safeIdx < cards.length - 1
                  ? () => _step(1, cards.length)
                  : null,
              icon: Icons.chevron_right,
              size: AppControlSizes.iconButton,
              iconColor: context.palette.inkSoft,
            ),
          ],
        ),
      ],
    );
  }
}
