import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme.dart';
import '../application/vocabulary_controller.dart';
import '../domain/curriculum.dart';
import '../domain/learning/learning_models.dart';
import 'definition_lines_view.dart';

class LearningView extends StatefulWidget {
  const LearningView({super.key});

  @override
  State<LearningView> createState() => _LearningViewState();
}

class _LearningViewState extends State<LearningView> {
  final TextEditingController _spelling = TextEditingController();
  String? _lastItemId;

  @override
  void dispose() {
    _spelling.dispose();
    super.dispose();
  }

  void _submitSpelling(VocabularyController controller) {
    if (controller.learningBusy ||
        controller.currentLearningItem?.submitted == true) {
      return;
    }
    final value = _spelling.text.trim();
    if (value.isEmpty) return;
    controller.answerSpelling(value);
  }

  KeyEventResult _onKey(
    VocabularyController controller,
    LearningQueueItem item,
    LearningWordSnapshot word,
    KeyEvent event,
  ) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      controller.closeLearning();
      return KeyEventResult.handled;
    }
    if (controller.learningBusy) return KeyEventResult.ignored;

    if (item.submitted) {
      if (key == LogicalKeyboardKey.enter ||
          key == LogicalKeyboardKey.numpadEnter) {
        controller.advanceLearning();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyS || key == LogicalKeyboardKey.keyR) {
        controller.speakWord(word.lemma);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    // 拼写题输入期间不劫持数字键与字母键。
    if (item.kind == LearningStepKind.spelling) {
      return KeyEventResult.ignored;
    }

    if (item.kind == LearningStepKind.meaningChoice) {
      const digits = [
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.digit3,
        LogicalKeyboardKey.digit4,
      ];
      for (var i = 0; i < item.options.length && i < digits.length; i++) {
        if (key == digits[i]) {
          controller.answerMeaningChoice(i);
          return KeyEventResult.handled;
        }
      }
      if (key == LogicalKeyboardKey.digit5) {
        controller.answerMeaningUnknown();
        return KeyEventResult.handled;
      }
    }

    // 统一所有自评关卡快捷键：1 = 认识/想起，2 = 记错了/没想起/不认识。
    if (item.kind == LearningStepKind.wordCard) {
      if (key == LogicalKeyboardKey.digit1) {
        controller.answerLearningCard(true);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.digit2) {
        controller.answerLearningCard(false);
        return KeyEventResult.handled;
      }
    }
    if (item.kind == LearningStepKind.lemmaRecall) {
      if (key == LogicalKeyboardKey.digit1) {
        controller.answerLemmaRecall(true);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.digit2) {
        controller.answerLemmaRecall(false);
        return KeyEventResult.handled;
      }
    }
    if (item.kind == LearningStepKind.delayedRecall) {
      if (key == LogicalKeyboardKey.digit1) {
        controller.answerDelayedRecall(true);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.digit2) {
        controller.answerDelayedRecall(false);
        return KeyEventResult.handled;
      }
    }
    if (item.kind == LearningStepKind.finalTest) {
      if (key == LogicalKeyboardKey.digit1) {
        controller.answerFinalTest(true);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.digit2) {
        controller.answerFinalTest(false);
        return KeyEventResult.handled;
      }
    }

    if (key == LogicalKeyboardKey.space &&
        (item.kind == LearningStepKind.wordCard ||
            item.kind == LearningStepKind.lemmaRecall ||
            item.kind == LearningStepKind.delayedRecall)) {
      controller.revealLearningHint();
      return KeyEventResult.handled;
    }

    if ((key == LogicalKeyboardKey.keyS || key == LogicalKeyboardKey.keyR) &&
        (item.kind != LearningStepKind.lemmaRecall || item.hintUsed)) {
      controller.speakWord(word.lemma);
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<VocabularyController>();
    final session = controller.learningSession;
    final item = controller.currentLearningItem;
    final word = controller.currentLearningWord;
    if (session == null || item == null || word == null) {
      return const Center(
        child: Text(
          '正在整理学习队列…',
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

    final feedback = controller.learningFeedback;
    final hasNext =
        session.queue.length > 1 || session.pendingWordIds.isNotEmpty;

    return Focus(
      autofocus: true,
      onKeyEvent: (_, event) => _onKey(controller, item, word, event),
      child: Column(
        children: [
          _SessionHeader(
            controller: controller,
            session: session,
            item: item,
          ),
          if (controller.learningBusy)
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
                      if (controller.learningError != null) ...[
                        _ErrorBanner(message: controller.learningError!),
                        const SizedBox(height: 12),
                      ],
                      Container(
                        padding: const EdgeInsets.fromLTRB(28, 26, 28, 26),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: AppColors.cardBorder),
                        ),
                        child: _buildQuestion(
                          controller,
                          item,
                          word,
                        ),
                      ),
                      if (feedback != null && item.submitted) ...[
                        const SizedBox(height: 12),
                        _FeedbackPanel(
                          feedback: feedback,
                          busy: controller.learningBusy,
                          hasNext: hasNext,
                          onContinue: controller.advanceLearning,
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
    LearningQueueItem item,
    LearningWordSnapshot word,
  ) {
    return switch (item.kind) {
      LearningStepKind.wordCard => _buildCard(controller, item, word),
      LearningStepKind.meaningChoice => _buildChoice(controller, item, word),
      LearningStepKind.lemmaRecall => _buildLemmaRecall(controller, item, word),
      LearningStepKind.delayedRecall => _buildRecall(
        controller,
        item,
        word,
      ),
      LearningStepKind.spelling => _buildSpelling(controller, item, word),
      LearningStepKind.finalTest => _buildFinal(controller, item, word),
    };
  }

  Widget _buildCard(
    VocabularyController controller,
    LearningQueueItem item,
    LearningWordSnapshot word,
  ) {
    final reveal = item.hintUsed || item.submitted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StepRow(
          label: '词卡',
          badge: item.isFiller
              ? '巩固穿插'
              : (word.isNew ? '新词' : '待续'),
          badgeColor: item.isFiller
              ? AppColors.inkSoft
              : (word.isNew ? AppColors.greenDeep : AppColors.inkSoft),
          onMarkKnown: item.submitted || item.isFiller || controller.learningBusy
              ? null
              : controller.markCurrentLearningWordKnown,
        ),
        const SizedBox(height: 26),
        _WordHead(
          word: word,
          showDefinition: false,
          onSpeak: () => controller.speakWord(word.lemma),
        ),
        const SizedBox(height: 20),
        if (reveal) ...[
          _DefinitionBlock(word: word),
          if (!item.isFiller && item.hintUsed && !item.submitted) ...[
            const SizedBox(height: 10),
            const _HintNote(text: '已查看释义，本次答对不计入连续正确。'),
          ],
        ] else
          Text(
            item.isFiller
                ? '快速巩固一下前面学过的词（不改动进度）。'
                : '先回想词义，再判断自己是否真的认识它。',
            style: const TextStyle(
              fontSize: 12.5,
              height: 1.6,
              color: AppColors.muted,
            ),
          ),
        const SizedBox(height: 22),
        if (!item.submitted)
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (!item.hintUsed)
                OutlinedButton(
                  key: const ValueKey('learning-reveal'),
                  onPressed: controller.learningBusy
                      ? null
                      : controller.revealLearningHint,
                  style: _outlinedStyle(),
                  child: const Text('查看释义'),
                ),
              OutlinedButton(
                key: const ValueKey('learning-card-wrong'),
                onPressed: controller.learningBusy
                    ? null
                    : () => controller.answerLearningCard(false),
                style: _outlinedStyle(),
                child: const Text('记错了'),
              ),
              FilledButton(
                key: const ValueKey('learning-card-known'),
                onPressed: controller.learningBusy
                    ? null
                    : () => controller.answerLearningCard(true),
                style: _filledStyle(),
                child: const Text('认识'),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildChoice(
    VocabularyController controller,
    LearningQueueItem item,
    LearningWordSnapshot word,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StepRow(
          label: '释义选择',
          badge: word.isNew ? '新词 · 第1关' : '第1关',
          badgeColor: AppColors.greenDeep,
          onMarkKnown: item.submitted || controller.learningBusy
              ? null
              : controller.markCurrentLearningWordKnown,
        ),
        const SizedBox(height: 22),
        _WordHead(
          word: word,
          showDefinition: false,
          onSpeak: () => controller.speakWord(word.lemma),
        ),
        const SizedBox(height: 8),
        const Text(
          '选择正确的中文释义（或直接点「不认识」先看答案）',
          style: TextStyle(
            fontSize: 12.5,
            color: AppColors.muted,
          ),
        ),
        if (item.hintUsed) ...[
          const SizedBox(height: 12),
          const _HintNote(text: '已使用词卡提示：答对不计入连续正确。'),
        ],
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
            onTap: controller.learningBusy || item.submitted
                ? null
                : () => controller.answerMeaningChoice(i),
          ),
          if (i != item.options.length - 1) const SizedBox(height: 9),
        ],
        if (!item.submitted) ...[
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('learning-choice-unknown'),
              onPressed: controller.learningBusy
                  ? null
                  : controller.answerMeaningUnknown,
              icon: const Icon(Icons.visibility_outlined, size: 15),
              label: const Text('不认识，先看释义 [5]'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.muted,
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                textStyle: const TextStyle(fontSize: 12),
              ),
            ),
          ),
        ],
        if (item.submitted) ...[
          const SizedBox(height: 18),
          _DefinitionBlock(word: word),
        ],
      ],
    );
  }

  /// 第 2 关（无例句词书）：看中文释义回忆英文词形（反向提取）。
  Widget _buildLemmaRecall(
    VocabularyController controller,
    LearningQueueItem item,
    LearningWordSnapshot word,
  ) {
    final reveal = item.hintUsed || item.submitted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StepRow(
          label: '看义想词',
          badge: '第2关 · 反向提取',
          badgeColor: AppColors.greenDeep,
          onMarkKnown: item.submitted || controller.learningBusy
              ? null
              : controller.markCurrentLearningWordKnown,
        ),
        const SizedBox(height: 22),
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
        Text(
          '${word.partOfSpeech} · 根据释义在脑海中拼出英文单词',
          style: const TextStyle(fontSize: 12, color: AppColors.muted),
        ),
        if (reveal) ...[
          const SizedBox(height: 18),
          _WordHead(
            word: word,
            showDefinition: false,
            onSpeak: () => controller.speakWord(word.lemma),
          ),
          const SizedBox(height: 12),
          _DefinitionBlock(word: word),
          if (item.hintUsed && !item.submitted) ...[
            const SizedBox(height: 10),
            const _HintNote(text: '已查看单词，本次答对不计入连续正确。'),
          ],
        ],
        const SizedBox(height: 22),
        if (!item.submitted)
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (!item.hintUsed)
                OutlinedButton(
                  key: const ValueKey('learning-reveal'),
                  onPressed: controller.learningBusy
                      ? null
                      : controller.revealLearningHint,
                  style: _outlinedStyle(),
                  child: const Text('查看单词'),
                ),
              OutlinedButton(
                key: const ValueKey('learning-lemma-forgot'),
                onPressed: controller.learningBusy
                    ? null
                    : () => controller.answerLemmaRecall(false),
                style: _outlinedStyle(),
                child: const Text('没想起'),
              ),
              FilledButton(
                key: const ValueKey('learning-lemma-remember'),
                onPressed: controller.learningBusy
                    ? null
                    : () => controller.answerLemmaRecall(true),
                style: _filledStyle(),
                child: const Text('想起'),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildRecall(
    VocabularyController controller,
    LearningQueueItem item,
    LearningWordSnapshot word,
  ) {
    final reveal = item.hintUsed || item.submitted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StepRow(
          label: '延迟回忆',
          badge: '第2关 · 语境',
          badgeColor: AppColors.greenDeep,
          onMarkKnown: item.submitted || controller.learningBusy
              ? null
              : controller.markCurrentLearningWordKnown,
        ),
        const SizedBox(height: 22),
        _WordHead(
          word: word,
          showDefinition: false,
          onSpeak: () => controller.speakWord(word.lemma),
        ),
        const SizedBox(height: 18),
        if (word.example != null)
          _ExampleLine(text: word.example!)
        else
          const Text(
            '回想它的词义。',
            style: TextStyle(fontSize: 12.5, color: AppColors.muted),
          ),
        if (!reveal) ...[
          const SizedBox(height: 8),
          const Text(
            '例句翻译已隐藏，先凭记忆判断。',
            style: TextStyle(fontSize: 11, color: AppColors.muted),
          ),
        ],
        if (reveal) ...[
          const SizedBox(height: 16),
          _DefinitionBlock(
            word: word,
            showExample: false,
            showTranslation: true,
          ),
          if (item.hintUsed && !item.submitted) ...[
            const SizedBox(height: 10),
            const _HintNote(text: '已查看释义，本次答对不计入连续正确。'),
          ],
        ],
        const SizedBox(height: 22),
        if (!item.submitted)
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (!item.hintUsed)
                OutlinedButton(
                  key: const ValueKey('learning-reveal'),
                  onPressed: controller.learningBusy
                      ? null
                      : controller.revealLearningHint,
                  style: _outlinedStyle(),
                  child: const Text('查看释义'),
                ),
              OutlinedButton(
                key: const ValueKey('learning-recall-forgot'),
                onPressed: controller.learningBusy
                    ? null
                    : () => controller.answerDelayedRecall(false),
                style: _outlinedStyle(),
                child: const Text('没想起'),
              ),
              FilledButton(
                key: const ValueKey('learning-recall-remember'),
                onPressed: controller.learningBusy
                    ? null
                    : () => controller.answerDelayedRecall(true),
                style: _filledStyle(),
                child: const Text('想起'),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildSpelling(
    VocabularyController controller,
    LearningQueueItem item,
    LearningWordSnapshot word,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StepRow(
          label: '看义拼写',
          badge: '第2关 · 拼写',
          badgeColor: AppColors.greenDeep,
          onMarkKnown: item.submitted || controller.learningBusy
              ? null
              : controller.markCurrentLearningWordKnown,
        ),
        const SizedBox(height: 22),
        DefinitionLinesView(
          definition: word.definition,
          inlineTags: true,
          lineSpacing: 6,
          bodyStyle: const TextStyle(
            fontSize: 27,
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
        const Text(
          '根据中文释义，拼出英文单词。',
          style: TextStyle(fontSize: 12.5, color: AppColors.muted),
        ),
        if (item.hintUsed) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.greenSoft,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '答案：${word.lemma}',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.greenDeep,
                    ),
                  ),
                ),
                _SpeakIconButton(
                  onTap: () => controller.speakWord(word.lemma),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const _HintNote(text: '已查看答案，本次答对不计入连续正确。'),
        ],
        const SizedBox(height: 20),
        TextField(
          key: const ValueKey('learning-spelling-field'),
          controller: _spelling,
          enabled: !item.submitted && !controller.learningBusy,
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
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (!item.hintUsed)
                OutlinedButton(
                  key: const ValueKey('learning-reveal'),
                  onPressed: controller.learningBusy
                      ? null
                      : controller.revealLearningHint,
                  style: _outlinedStyle(),
                  child: const Text('查看答案'),
                ),
              FilledButton(
                key: const ValueKey('learning-spelling-submit'),
                onPressed: controller.learningBusy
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
                  '你的答案：${item.typedAnswer ?? ''} · 正确拼写：${word.lemma}',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ),
              _SpeakIconButton(
                onTap: () => controller.speakWord(word.lemma),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _DefinitionBlock(word: word, showDefinition: false),
        ],
      ],
    );
  }

  Widget _buildFinal(
    VocabularyController controller,
    LearningQueueItem item,
    LearningWordSnapshot word,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StepRow(
          label: '无提示终测',
          badge: '第3关 · 通关',
          badgeColor: AppColors.greenDeep,
          onMarkKnown: item.submitted || controller.learningBusy
              ? null
              : controller.markCurrentLearningWordKnown,
        ),
        const SizedBox(height: 28),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                word.lemma,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 38,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                  color: AppColors.ink,
                ),
              ),
            ),
            const SizedBox(width: 8),
            _SpeakIconButton(
              key: const ValueKey('learning-speak'),
              onTap: () => controller.speakWord(word.lemma),
            ),
          ],
        ),
        const SizedBox(height: 10),
        const Text(
          '无提示终测：只凭记忆判断（1 认识 / 2 不认识）',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12.5, color: AppColors.muted),
        ),
        const SizedBox(height: 26),
        if (!item.submitted)
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  key: const ValueKey('learning-final-unknown'),
                  onPressed: controller.learningBusy
                      ? null
                      : () => controller.answerFinalTest(false),
                  style: _outlinedStyle(),
                  child: const Text('不认识'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  key: const ValueKey('learning-final-known'),
                  onPressed: controller.learningBusy
                      ? null
                      : () => controller.answerFinalTest(true),
                  style: _filledStyle(),
                  child: const Text('认识'),
                ),
              ),
            ],
          )
        else
          _DefinitionBlock(word: word),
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

  ButtonStyle _outlinedStyle() {
    return OutlinedButton.styleFrom(
      foregroundColor: AppColors.inkSoft,
      side: const BorderSide(color: AppColors.border),
      minimumSize: const Size(0, 38),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      textStyle: const TextStyle(fontSize: 12.5),
    );
  }
}

class _SessionHeader extends StatelessWidget {
  const _SessionHeader({
    required this.controller,
    required this.session,
    required this.item,
  });

  final VocabularyController controller;
  final LearningSessionPlan session;
  final LearningQueueItem item;

  @override
  Widget build(BuildContext context) {
    final stageText = item.isFiller ? '巩固穿插' : '当前第 ${item.round} 关';
    final showWindowPill =
        (session.targetCount > session.windowSize ||
            session.pendingWordIds.isNotEmpty) &&
        session.inFlightCount > 0;
    final windowLabel = session.pendingWordIds.isNotEmpty
        ? '窗口 ${session.inFlightCount} 词 · 待入 ${session.pendingWordIds.length}'
        : '窗口 ${session.inFlightCount} 词';
    final canFinishEarly = session.finishedCount > 0;
    final canAppendMore = controller.canAppendMoreLearning;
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
                  Icons.style_outlined,
                  size: 14,
                  color: AppColors.inkSoft,
                ),
                SizedBox(width: 7),
                Text(
                  '学习 · 我的词书',
                  style: TextStyle(fontSize: 12, color: AppColors.inkSoft),
                ),
              ],
            ),
          ),
          if (showWindowPill) ...[
            const SizedBox(width: 8),
            Container(
              key: const ValueKey('learning-window-pill'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.greenSoft,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                windowLabel,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: AppColors.greenDeep,
                ),
              ),
            ),
          ],
          const Spacer(),
          Text(
            '已学完 ${session.finishedCount}/${session.targetCount} · $stageText',
            style: const TextStyle(fontSize: 12, color: AppColors.inkSoft),
          ),
          if (canAppendMore) ...[
            const SizedBox(width: 8),
            TextButton(
              key: const ValueKey('learning-append-more'),
              onPressed: controller.learningBusy
                  ? null
                  : controller.appendMoreLearningWords,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.greenDeep,
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              child: const Text('+加学'),
            ),
          ],
          if (canFinishEarly) ...[
            const SizedBox(width: 4),
            TextButton(
              key: const ValueKey('learning-finish-early'),
              onPressed: controller.learningBusy
                  ? null
                  : controller.finishLearningEarly,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.inkSoft,
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                textStyle: const TextStyle(fontSize: 12),
              ),
              child: const Text('结算小结'),
            ),
          ],
          const SizedBox(width: 4),
          TextButton(
            key: const ValueKey('learning-exit'),
            onPressed: controller.learningBusy
                ? null
                : controller.closeLearning,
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
    required this.badgeColor,
    this.onMarkKnown,
  });

  final String label;
  final String badge;
  final Color badgeColor;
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
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
              color: badgeColor,
            ),
          ),
        ),
        const Spacer(),
        if (onMarkKnown != null)
          TextButton.icon(
            key: const ValueKey('learning-mark-known'),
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
  const _WordHead({
    required this.word,
    this.showDefinition = true,
    this.onSpeak,
  });

  final LearningWordSnapshot word;
  final bool showDefinition;
  final VoidCallback? onSpeak;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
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
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.muted,
                ),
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
                style: const TextStyle(
                  fontSize: 10,
                  color: AppColors.inkSoft,
                ),
              ),
            ),
            if (onSpeak != null)
              _SpeakIconButton(
                key: const ValueKey('learning-speak'),
                onTap: onSpeak!,
              ),
          ],
        ),
        if (showDefinition) ...[
          const SizedBox(height: 8),
          DefinitionLinesView(
            definition: word.definition,
            bodyStyle: const TextStyle(
              fontSize: 15,
              height: 1.5,
              color: AppColors.inkSoft,
            ),
            tagStyle: const TextStyle(
              fontSize: 11,
              height: 1.95,
              fontWeight: FontWeight.w600,
              color: AppColors.muted,
            ),
          ),
        ],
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
    return Semantics(
      button: true,
      label: '选项 ${index + 1}：$text',
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          key: ValueKey('learning-option-$index'),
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
                        if (revealLemma &&
                            lemma != null &&
                            lemma!.isNotEmpty)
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
                  const Padding(
                    padding: EdgeInsets.only(left: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.check_circle_outline,
                          size: 15,
                          color: AppColors.greenDeep,
                        ),
                        SizedBox(width: 4),
                        Text(
                          '正确选项',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: AppColors.greenDeep,
                          ),
                        ),
                      ],
                    ),
                  )
                else if (submitted && selected)
                  const Padding(
                    padding: EdgeInsets.only(left: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.cancel_outlined,
                          size: 15,
                          color: AppColors.danger,
                        ),
                        SizedBox(width: 4),
                        Text(
                          '已选',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: AppColors.danger,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DefinitionBlock extends StatelessWidget {
  const _DefinitionBlock({
    required this.word,
    this.showDefinition = true,
    this.showExample = true,
    this.showTranslation = true,
  });

  final LearningWordSnapshot word;
  final bool showDefinition;
  final bool showExample;
  final bool showTranslation;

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
          if (showDefinition)
            DefinitionLinesView(
              definition: word.definition,
              bodyStyle: const TextStyle(
                fontSize: 14,
                height: 1.55,
                color: AppColors.ink,
              ),
            ),
          if (showExample && word.example != null) ...[
            if (showDefinition) const SizedBox(height: 8),
            _ExampleLine(text: word.example!),
            if (showTranslation && word.exampleTranslation != null) ...[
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
          ] else if (!showExample &&
              showTranslation &&
              word.exampleTranslation != null) ...[
            if (showDefinition) const SizedBox(height: 6),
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
      ),
    );
  }
}

class _ExampleLine extends StatelessWidget {
  const _ExampleLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 13.5,
        height: 1.55,
        fontStyle: FontStyle.italic,
        color: AppColors.inkSoft,
      ),
    );
  }
}

class _HintNote extends StatelessWidget {
  const _HintNote({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(
          Icons.info_outline,
          size: 14,
          color: AppColors.muted,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 11,
              height: 1.5,
              color: AppColors.muted,
            ),
          ),
        ),
      ],
    );
  }
}

class _FeedbackPanel extends StatelessWidget {
  const _FeedbackPanel({
    required this.feedback,
    required this.busy,
    required this.hasNext,
    required this.onContinue,
  });

  final LearningFeedback feedback;
  final bool busy;
  final bool hasNext;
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
                '巩固穿插完成，不改动已有排期。',
                style: TextStyle(fontSize: 12, color: AppColors.inkSoft),
              ),
            ),
            FilledButton(
              key: const ValueKey('learning-continue'),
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
              child: Text(hasNext ? '继续' : '完成学习'),
            ),
          ],
        ),
      );
    }

    final correct = feedback.wasCorrect;
    final color = correct ? AppColors.greenDeep : AppColors.danger;
    final background = correct ? AppColors.greenSoft : AppColors.dangerSoft;
    final detail = correct
        ? feedback.hintUsed
              ? '使用提示，本次不计入连续正确。'
              : '连续正确 +1。'
        : '连续正确已清零，稍后重新巩固。';
    final gap = feedback.nextGapCards;
    final gapHint = (!feedback.baseLearningComplete && gap != null && gap > 0)
        ? (!correct
              ? '约 $gap 张卡后抢救重现'
              : feedback.hintUsed
              ? '约 $gap 张卡后再测本关'
              : '约 $gap 张卡后进入第 ${feedback.consecutiveCorrect + 1} 关')
        : null;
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
                correct
                    ? Icons.check_circle_outline
                    : Icons.cancel_outlined,
                size: 20,
                color: color,
              ),
              const SizedBox(width: 8),
              Text(
                correct ? '答对了' : '答错了',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
              const Spacer(),
              Text(
                '连续正确 ${feedback.consecutiveCorrect}/$kRequiredConsecutiveCorrect',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.inkSoft,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  feedback.baseLearningComplete
                      ? 'FSRS 已安排 ${feedback.nextDueLabel ?? '稍后'}首次复习'
                      : detail,
                  style: const TextStyle(
                    fontSize: 11.5,
                    height: 1.5,
                    color: AppColors.inkSoft,
                  ),
                ),
              ),
              if (gapHint != null) ...[
                const SizedBox(width: 8),
                Text(
                  gapHint,
                  key: const ValueKey('learning-next-gap'),
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              key: const ValueKey('learning-continue'),
              onPressed: busy ? null : () => onContinue(),
              style: FilledButton.styleFrom(
                backgroundColor: color,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 18),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9),
                ),
                textStyle: const TextStyle(fontSize: 12),
              ),
              child: Text(hasNext ? '继续' : '完成学习'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.dangerSoft,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AppColors.danger),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline,
            size: 16,
            color: AppColors.danger,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 11.5,
                height: 1.5,
                color: AppColors.danger,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
