import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme.dart';
import '../application/vocabulary_controller.dart';
import '../domain/learning/learning_models.dart';
import '../domain/learning/review_models.dart';
import '../domain/models.dart';
import 'definition_lines_view.dart';

class ReviewView extends StatefulWidget {
  const ReviewView({super.key});

  @override
  State<ReviewView> createState() => _ReviewViewState();
}

class _ReviewViewState extends State<ReviewView> {
  final TextEditingController _spelling = TextEditingController();
  String? _lastItemId;

  @override
  void dispose() {
    _spelling.dispose();
    super.dispose();
  }

  void _submitSpelling(VocabularyController controller) {
    if (controller.reviewBusy ||
        controller.currentReviewItem?.submitted == true) {
      return;
    }
    final value = _spelling.text.trim();
    if (value.isEmpty) return;
    controller.answerReviewSpelling(value);
  }

  KeyEventResult _onKey(
    VocabularyController controller,
    ReviewQueueItem item,
    LearningWordSnapshot word,
    KeyEvent event,
  ) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      controller.closeReview();
      return KeyEventResult.handled;
    }
    if (controller.reviewBusy) return KeyEventResult.ignored;

    if (item.submitted) {
      if (key == LogicalKeyboardKey.enter ||
          key == LogicalKeyboardKey.numpadEnter) {
        controller.advanceReview();
        return KeyEventResult.handled;
      }
      if ((key == LogicalKeyboardKey.keyZ ||
              key == LogicalKeyboardKey.backspace) &&
          controller.canUndoLastReview) {
        controller.undoLastReview();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyS || key == LogicalKeyboardKey.keyR) {
        controller.speakWord(word.lemma);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    // 拼写题输入期间不劫持数字键和字母键。
    if (item.kind == QuestionType.spelling) {
      return KeyEventResult.ignored;
    }

    if (item.kind == QuestionType.meaningChoice) {
      const digits = [
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.digit3,
        LogicalKeyboardKey.digit4,
      ];
      for (var i = 0; i < item.options.length && i < digits.length; i++) {
        if (key == digits[i]) {
          controller.answerReviewChoice(i);
          return KeyEventResult.handled;
        }
      }
      if (key == LogicalKeyboardKey.keyS || key == LogicalKeyboardKey.keyR) {
        controller.speakWord(word.lemma);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    if (key == LogicalKeyboardKey.space &&
        (item.kind == QuestionType.wordToMeaning ||
            item.kind == QuestionType.lemmaRecall)) {
      controller.revealReviewAnswer();
      return KeyEventResult.handled;
    }

    if ((key == LogicalKeyboardKey.keyS || key == LogicalKeyboardKey.keyR) &&
        (!item.kind.isMeaningToWord || controller.reviewAnswerRevealed)) {
      controller.speakWord(word.lemma);
      return KeyEventResult.handled;
    }

    // 三档自评：1 认识 / 2 模糊 / 3 忘记了。
    if (key == LogicalKeyboardKey.digit1) {
      controller.answerReview(Rating.good);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.digit2) {
      controller.answerReview(Rating.hard);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.digit3) {
      controller.answerReview(Rating.again);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<VocabularyController>();
    final session = controller.reviewSession;
    final item = controller.currentReviewItem;
    final word = controller.currentReviewWord;
    if (session == null || item == null || word == null) {
      return const Center(
        child: Text(
          '正在整理复习队列…',
          style: TextStyle(fontSize: 12.5, color: AppColors.muted),
        ),
      );
    }

    if (_lastItemId != item.id) {
      _lastItemId = item.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _spelling.clear();
      });
    }

    final feedback = controller.reviewFeedback;
    final hasNext = session.queue.length > 1;

    return Focus(
      autofocus: true,
      onKeyEvent: (_, event) => _onKey(controller, item, word, event),
      child: Column(
        children: [
          _ReviewHeader(controller: controller, session: session, item: item),
          if (controller.reviewBusy)
            const LinearProgressIndicator(
              minHeight: 2,
              color: AppColors.green,
              backgroundColor: AppColors.hover,
            ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 18, 24, 32),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (controller.reviewError != null) ...[
                        _Banner(
                          message: controller.reviewError!,
                          danger: true,
                        ),
                        const SizedBox(height: 12),
                      ],
                      Container(
                        padding: const EdgeInsets.fromLTRB(28, 26, 28, 26),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: AppColors.cardBorder),
                        ),
                        child: _buildQuestion(controller, item, word),
                      ),
                      if (feedback != null && item.submitted) ...[
                        const SizedBox(height: 12),
                        _ReviewFeedbackPanel(
                          feedback: feedback,
                          busy: controller.reviewBusy,
                          hasNext: hasNext,
                          canUndo:
                              feedback.canUndo && controller.canUndoLastReview,
                          onUndo: controller.undoLastReview,
                          onContinue: controller.advanceReview,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuestion(
    VocabularyController controller,
    ReviewQueueItem item,
    LearningWordSnapshot word,
  ) {
    return switch (item.kind) {
      QuestionType.meaningChoice => _buildChoice(controller, item, word),
      QuestionType.lemmaRecall => _buildLemmaRecall(controller, item, word),
      QuestionType.spelling => _buildSpelling(controller, item, word),
      _ => _buildWordToMeaning(controller, item, word),
    };
  }

  /// 看词想义：支持先核对答案再自评，也支持直接点三档评分。
  Widget _buildWordToMeaning(
    VocabularyController controller,
    ReviewQueueItem item,
    LearningWordSnapshot word,
  ) {
    final revealed = item.submitted || controller.reviewAnswerRevealed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StepRow(
          label: '看词想义',
          badge: item.isFiller ? '巩固穿插' : '复习',
          onMarkKnown: item.submitted || item.isFiller || controller.reviewBusy
              ? null
              : controller.markCurrentReviewWordKnown,
        ),
        const SizedBox(height: 26),
        _WordHead(
          word: word,
          onSpeak: () => controller.speakWord(word.lemma),
        ),
        const SizedBox(height: 20),
        if (revealed) ...[
          _DefinitionBlock(word: word),
          if (!item.submitted) const SizedBox(height: 18),
        ] else ...[
          Row(
            children: [
              const Expanded(
                child: Text(
                  '先回想词义，再评分；拿不准可先核对释义。',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.6,
                    color: AppColors.muted,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                key: const ValueKey('review-reveal'),
                onPressed: controller.reviewBusy
                    ? null
                    : controller.revealReviewAnswer,
                icon: const Icon(Icons.visibility_outlined, size: 15),
                label: const Text('核对答案'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.inkSoft,
                  side: const BorderSide(color: AppColors.border),
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  textStyle: const TextStyle(fontSize: 11.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
        ],
        if (!item.submitted) _GradeButtons(controller: controller),
      ],
    );
  }

  /// 看义想词：只给中文，考主动回忆（支持先看单词核对）。
  Widget _buildLemmaRecall(
    VocabularyController controller,
    ReviewQueueItem item,
    LearningWordSnapshot word,
  ) {
    final revealed = item.submitted || controller.reviewAnswerRevealed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StepRow(
          label: '看义想词',
          badge: '进阶回忆',
          onMarkKnown: item.submitted || item.isFiller || controller.reviewBusy
              ? null
              : controller.markCurrentReviewWordKnown,
        ),
        const SizedBox(height: 24),
        DefinitionLinesView(
          definition: word.definition,
          inlineTags: true,
          lineSpacing: 6,
          bodyStyle: const TextStyle(
            fontSize: 26,
            height: 1.4,
            fontWeight: FontWeight.w500,
            color: AppColors.ink,
          ),
          tagStyle: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.muted,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Text(
                '${word.partOfSpeech} · 想得起是哪个英文单词吗',
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ),
            if (!revealed)
              OutlinedButton.icon(
                key: const ValueKey('review-reveal'),
                onPressed: controller.reviewBusy
                    ? null
                    : controller.revealReviewAnswer,
                icon: const Icon(Icons.visibility_outlined, size: 15),
                label: const Text('查看单词'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.inkSoft,
                  side: const BorderSide(color: AppColors.border),
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  textStyle: const TextStyle(fontSize: 11.5),
                ),
              ),
          ],
        ),
        const SizedBox(height: 20),
        if (revealed) ...[
          _WordHead(
            word: word,
            onSpeak: () => controller.speakWord(word.lemma),
          ),
          const SizedBox(height: 12),
          _DefinitionBlock(word: word),
          if (!item.submitted) const SizedBox(height: 18),
        ],
        if (!item.submitted) _GradeButtons(controller: controller),
      ],
    );
  }

  Widget _buildChoice(
    VocabularyController controller,
    ReviewQueueItem item,
    LearningWordSnapshot word,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StepRow(
          label: '释义选择',
          badge: '复习',
          onMarkKnown: item.submitted || item.isFiller || controller.reviewBusy
              ? null
              : controller.markCurrentReviewWordKnown,
        ),
        const SizedBox(height: 22),
        _WordHead(
          word: word,
          onSpeak: () => controller.speakWord(word.lemma),
        ),
        const SizedBox(height: 8),
        const Text(
          '选择正确的中文释义',
          style: TextStyle(fontSize: 12.5, color: AppColors.muted),
        ),
        const SizedBox(height: 18),
        for (var i = 0; i < item.options.length; i++) ...[
          _ChoiceOption(
            index: i,
            text: item.options[i],
            lemma: i < item.optionLemmas.length ? item.optionLemmas[i] : null,
            revealLemma: item.answeredWrong,
            submitted: item.submitted,
            selected: item.selectedOptionIndex == i,
            correct: item.correctOptionIndex == i,
            onTap: controller.reviewBusy || item.submitted
                ? null
                : () => controller.answerReviewChoice(i),
          ),
          if (i != item.options.length - 1) const SizedBox(height: 9),
        ],
        if (item.submitted) ...[
          const SizedBox(height: 18),
          _DefinitionBlock(word: word),
        ],
      ],
    );
  }

  Widget _buildSpelling(
    VocabularyController controller,
    ReviewQueueItem item,
    LearningWordSnapshot word,
  ) {
    final isCorrect = item.submitted && item.grade == Rating.good;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StepRow(
          label: '看义拼写',
          badge: '巩固拼写',
          onMarkKnown: item.submitted || item.isFiller || controller.reviewBusy
              ? null
              : controller.markCurrentReviewWordKnown,
        ),
        const SizedBox(height: 22),
        DefinitionLinesView(
          definition: word.definition,
          inlineTags: true,
          lineSpacing: 6,
          bodyStyle: const TextStyle(
            fontSize: 26,
            height: 1.35,
            fontWeight: FontWeight.w500,
            color: AppColors.ink,
          ),
          tagStyle: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.muted,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${word.partOfSpeech} · 根据中文释义拼出英文单词',
          style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
        ),
        const SizedBox(height: 20),
        TextField(
          key: const ValueKey('review-spelling-field'),
          controller: _spelling,
          enabled: !item.submitted && !controller.reviewBusy,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submitSpelling(controller),
          style: const TextStyle(fontSize: 16, color: AppColors.ink),
          decoration: InputDecoration(
            hintText: '输入英文单词',
            hintStyle: const TextStyle(color: AppColors.muted, fontSize: 13),
            filled: true,
            fillColor: AppColors.panelTint,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppColors.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppColors.border),
            ),
          ),
        ),
        const SizedBox(height: 18),
        if (!item.submitted)
          Row(
            children: [
              OutlinedButton(
                key: const ValueKey('review-spelling-giveup'),
                onPressed: controller.reviewBusy
                    ? null
                    : controller.giveUpReviewSpelling,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.inkSoft,
                  side: const BorderSide(color: AppColors.border),
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9),
                  ),
                  textStyle: const TextStyle(fontSize: 12.5),
                ),
                child: const Text('想不起，看答案'),
              ),
              const Spacer(),
              FilledButton(
                key: const ValueKey('review-spelling-submit'),
                onPressed: controller.reviewBusy
                    ? null
                    : () => _submitSpelling(controller),
                style: _filledStyle(),
                child: const Text('提交'),
              ),
            ],
          )
        else ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  item.typedAnswer == null
                      ? '正确拼写：${word.lemma}'
                      : isCorrect
                      ? '拼写正确：${word.lemma}'
                      : '你的拼写：${item.typedAnswer} · 正确拼写：${word.lemma}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: isCorrect ? AppColors.greenDeep : AppColors.danger,
                  ),
                ),
              ),
              _SpeakIconButton(
                key: const ValueKey('review-speak'),
                onTap: () => controller.speakWord(word.lemma),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _DefinitionBlock(word: word),
        ],
      ],
    );
  }

  ButtonStyle _filledStyle() {
    return FilledButton.styleFrom(
      backgroundColor: AppColors.accent,
      foregroundColor: Colors.white,
      minimumSize: const Size(0, 38),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      textStyle: const TextStyle(fontSize: 12.5),
    );
  }
}

class _GradeButtons extends StatelessWidget {
  const _GradeButtons({required this.controller});

  final VocabularyController controller;

  @override
  Widget build(BuildContext context) {
    final previews = {
      Rating.good: controller.previewInterval(Rating.good),
      Rating.hard: controller.previewInterval(Rating.hard),
      Rating.again: controller.previewInterval(Rating.again),
    };
    return Column(
      children: [
        for (final rating in [Rating.good, Rating.hard, Rating.again]) ...[
          _GradeButton(
            rating: rating,
            nextDays: previews[rating],
            onTap: controller.reviewBusy
                ? null
                : () => controller.answerReview(rating),
          ),
          if (rating != Rating.again) const SizedBox(height: 9),
        ],
      ],
    );
  }
}

class _GradeButton extends StatelessWidget {
  const _GradeButton({
    required this.rating,
    required this.nextDays,
    required this.onTap,
  });

  final Rating rating;
  final int? nextDays;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (color, background, icon) = switch (rating) {
      Rating.good => (
        AppColors.greenDeep,
        AppColors.greenSoft,
        Icons.check_circle_outline,
      ),
      Rating.hard => (
        const Color(0xFF9A6B1F),
        const Color(0xFFFBF3E0),
        Icons.help_outline,
      ),
      Rating.again => (
        AppColors.danger,
        AppColors.dangerSoft,
        Icons.cancel_outlined,
      ),
    };
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        key: ValueKey('review-grade-${rating.name}'),
        borderRadius: BorderRadius.circular(11),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: color.withValues(alpha: 0.28)),
          ),
          child: Row(
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 10),
              Text(
                rating.reviewLabel,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  rating.reviewHint,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.muted,
                  ),
                ),
              ),
              if (nextDays != null)
                Text(
                  nextDays == 1 ? '明天' : '$nextDays 天后',
                  style: TextStyle(fontSize: 11, color: color),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReviewHeader extends StatelessWidget {
  const _ReviewHeader({
    required this.controller,
    required this.session,
    required this.item,
  });

  final VocabularyController controller;
  final ReviewSessionPlan session;
  final ReviewQueueItem item;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: Row(
        children: [
          const SizedBox(width: 22),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: const Color(0xFFF9F9EF),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.autorenew_outlined,
                  size: 14,
                  color: AppColors.inkSoft,
                ),
                SizedBox(width: 7),
                Text(
                  '复习 · 到期词',
                  style: TextStyle(fontSize: 12, color: AppColors.inkSoft),
                ),
              ],
            ),
          ),
          const Spacer(),
          Text(
            '已通过 ${session.finishedCount}/${session.targetCount}'
            '${item.isFiller ? ' · 巩固穿插' : ''}',
            style: const TextStyle(fontSize: 12, color: AppColors.inkSoft),
          ),
          const SizedBox(width: 12),
          TextButton(
            key: const ValueKey('review-exit'),
            onPressed: controller.reviewBusy
                ? null
                : controller.closeReview,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.muted,
              minimumSize: const Size(0, 32),
              textStyle: const TextStyle(fontSize: 12),
            ),
            child: const Text('保存退出'),
          ),
          const SizedBox(width: 16),
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.label,
    required this.badge,
    this.onMarkKnown,
  });

  final String label;
  final String badge;
  final VoidCallback? onMarkKnown;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
            color: AppColors.muted,
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: AppColors.greenSoft,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            badge,
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
              color: AppColors.greenDeep,
            ),
          ),
        ),
        const Spacer(),
        if (onMarkKnown != null)
          TextButton.icon(
            key: const ValueKey('review-mark-known'),
            onPressed: onMarkKnown,
            icon: const Icon(Icons.bolt_outlined, size: 14),
            label: const Text('标熟'),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.muted,
              minimumSize: const Size(0, 26),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              textStyle: const TextStyle(fontSize: 11),
            ),
          ),
      ],
    );
  }
}

class _SpeakIconButton extends StatelessWidget {
  const _SpeakIconButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: '朗读发音 (S)',
      onPressed: onTap,
      icon: const Icon(Icons.volume_up_outlined, size: 18),
      color: AppColors.greenDeep,
      visualDensity: VisualDensity.compact,
      style: IconButton.styleFrom(
        backgroundColor: AppColors.greenSoft,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }
}

class _WordHead extends StatelessWidget {
  const _WordHead({required this.word, this.onSpeak});

  final LearningWordSnapshot word;
  final VoidCallback? onSpeak;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 4,
      children: [
        Text(
          word.lemma,
          style: const TextStyle(
            fontSize: 34,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.4,
            color: AppColors.ink,
          ),
        ),
        if (word.pronunciation != null)
          Text(
            word.pronunciation!,
            style: const TextStyle(fontSize: 13, color: AppColors.muted),
          ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: AppColors.panelTint,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.cardBorder),
          ),
          child: Text(
            word.partOfSpeech,
            style: const TextStyle(fontSize: 10, color: AppColors.inkSoft),
          ),
        ),
        if (onSpeak != null)
          _SpeakIconButton(
            key: const ValueKey('review-speak'),
            onTap: onSpeak!,
          ),
      ],
    );
  }
}

class _ChoiceOption extends StatelessWidget {
  const _ChoiceOption({
    required this.index,
    required this.text,
    required this.submitted,
    required this.selected,
    required this.correct,
    required this.onTap,
    this.lemma,
    this.revealLemma = false,
  });

  final int index;
  final String text;
  final String? lemma;
  final bool revealLemma;
  final bool submitted;
  final bool selected;
  final bool correct;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final background = submitted && correct
        ? AppColors.greenSoft
        : submitted && selected
        ? AppColors.dangerSoft
        : Colors.white;
    final borderColor = submitted && correct
        ? AppColors.green
        : submitted && selected
        ? AppColors.danger
        : AppColors.cardBorder;
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        key: ValueKey('review-option-$index'),
        borderRadius: BorderRadius.circular(11),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.panelTint,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: AppColors.cardBorder),
                ),
                child: Text(
                  '${index + 1}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.inkSoft,
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: text,
                    children: [
                      if (revealLemma && lemma != null && lemma!.isNotEmpty)
                        TextSpan(
                          text: '   ${lemma!}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            fontStyle: FontStyle.italic,
                            color: AppColors.muted,
                          ),
                        ),
                    ],
                  ),
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.4,
                    color: AppColors.ink,
                  ),
                ),
              ),
              if (submitted && correct)
                const Icon(
                  Icons.check_circle_outline,
                  size: 15,
                  color: AppColors.greenDeep,
                )
              else if (submitted && selected)
                const Icon(
                  Icons.cancel_outlined,
                  size: 15,
                  color: AppColors.danger,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DefinitionBlock extends StatelessWidget {
  const _DefinitionBlock({required this.word});

  final LearningWordSnapshot word;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.panelTint,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DefinitionLinesView(
            definition: word.definition,
            bodyStyle: const TextStyle(
              fontSize: 14,
              height: 1.55,
              color: AppColors.ink,
            ),
          ),
          if (word.example != null) ...[
            const SizedBox(height: 8),
            Text(
              word.example!,
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.55,
                fontStyle: FontStyle.italic,
                color: AppColors.inkSoft,
              ),
            ),
            if (word.exampleTranslation != null) ...[
              const SizedBox(height: 4),
              Text(
                word.exampleTranslation!,
                style: const TextStyle(
                  fontSize: 11.5,
                  height: 1.5,
                  color: AppColors.muted,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _ReviewFeedbackPanel extends StatelessWidget {
  const _ReviewFeedbackPanel({
    required this.feedback,
    required this.busy,
    required this.hasNext,
    required this.canUndo,
    required this.onUndo,
    required this.onContinue,
  });

  final ReviewFeedback feedback;
  final bool busy;
  final bool hasNext;
  final bool canUndo;
  final Future<void> Function() onUndo;
  final Future<void> Function() onContinue;

  @override
  Widget build(BuildContext context) {
    if (feedback.isFiller) {
      return Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
          color: AppColors.highlight,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.cardBorder),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.refresh_outlined,
              size: 18,
              color: AppColors.greenDeep,
            ),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                '巩固回顾完成，不改动 FSRS 排期。',
                style: TextStyle(fontSize: 12, color: AppColors.inkSoft),
              ),
            ),
            FilledButton(
              key: const ValueKey('review-continue'),
              onPressed: busy ? null : () => onContinue(),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 18),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9),
                ),
                textStyle: const TextStyle(fontSize: 12),
              ),
              child: Text(hasNext ? '继续' : '完成复习'),
            ),
          ],
        ),
      );
    }

    final passed = feedback.passed;
    final color = passed ? AppColors.greenDeep : AppColors.inkSoft;
    final background = passed ? AppColors.greenSoft : AppColors.highlight;
    final detail = !passed
        ? '换更简单的题型，稍后再考一次（最终排期按首次表现结算）。'
        : feedback.downgradedByFirstAttempt
        ? '本轮曾${feedback.effectiveGrade.reviewLabel}，按首次记忆表现排期：'
              '${feedback.dueLabel ?? '已排期'}复习'
        : '${feedback.effectiveGrade.reviewLabel} · ${feedback.dueLabel ?? '已排期'}复习';

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                passed
                    ? Icons.check_circle_outline
                    : Icons.refresh_outlined,
                size: 20,
                color: color,
              ),
              const SizedBox(width: 8),
              Text(
                passed ? '本轮通过' : '再练一次',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
              const Spacer(),
              if (feedback.intervalDays != null)
                Text(
                  '稳定性 ${feedback.intervalDays} 天',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.inkSoft,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            detail,
            style: const TextStyle(
              fontSize: 11.5,
              height: 1.5,
              color: AppColors.inkSoft,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (canUndo) ...[
                TextButton.icon(
                  key: const ValueKey('review-undo'),
                  onPressed: busy ? null : () => onUndo(),
                  icon: const Icon(Icons.undo_outlined, size: 15),
                  label: const Text('记错了，撤回'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.inkSoft,
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    textStyle: const TextStyle(fontSize: 12),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              FilledButton(
                key: const ValueKey('review-continue'),
                onPressed: busy ? null : () => onContinue(),
                style: FilledButton.styleFrom(
                  backgroundColor: passed ? AppColors.accent : AppColors.inkSoft,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9),
                  ),
                  textStyle: const TextStyle(fontSize: 12),
                ),
                child: Text(hasNext ? '继续' : '完成复习'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.message, required this.danger});

  final String message;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: danger ? AppColors.dangerSoft : AppColors.highlight,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: danger ? AppColors.danger : AppColors.cardBorder,
        ),
      ),
      child: Row(
        children: [
          Icon(
            danger ? Icons.error_outline : Icons.info_outline,
            size: 16,
            color: danger ? AppColors.danger : AppColors.greenDeep,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.5,
                color: danger ? AppColors.danger : AppColors.inkSoft,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
