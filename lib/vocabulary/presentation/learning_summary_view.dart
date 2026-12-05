import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme.dart';
import '../application/vocabulary_controller.dart';
import '../domain/curriculum.dart';
import '../domain/learning/learning_models.dart';
import '../domain/local_date.dart';

class LearningSummaryView extends StatelessWidget {
  const LearningSummaryView({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<VocabularyController>();
    final summary = controller.learningSummary;
    if (summary == null) {
      return const Center(
        child: Text(
          '学习小结已关闭',
          style: TextStyle(fontSize: 12.5, color: AppColors.muted),
        ),
      );
    }
    final today = LocalDate.today(controller.clock);
    final completed = summary.completedCount;
    final known = summary.knownCount;
    final canExtra = controller.canStartExtraLearning;

    return Column(
      children: [
        const _SummaryHeader(),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 32),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.cardBorder),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: AppColors.greenSoft,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.task_alt_outlined,
                              color: AppColors.greenDeep,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '本次 ${summary.correctCount}/${summary.scoredCount} 正确',
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.ink,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '本次处理 ${summary.entries.length} 个词，'
                                  '$completed 个完成基础学习'
                                  '${known > 0 ? ' · $known 个已标熟' : ''}。',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (controller.today != null)
                            Text(
                              '今日已引入 '
                              '${controller.today!.introducedToday}/'
                              '${controller.today!.dailyNewGoal}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.inkSoft,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (controller.learningNotice != null) ...[
                      const SizedBox(height: 10),
                      _Message(
                        text: controller.learningNotice!,
                        danger: false,
                      ),
                    ],
                    if (controller.learningError != null) ...[
                      const SizedBox(height: 10),
                      _Message(
                        text: controller.learningError!,
                        danger: true,
                      ),
                    ],
                    const SizedBox(height: 14),
                    for (final entry in summary.entries) ...[
                      _SummaryRow(entry: entry, today: today),
                      const SizedBox(height: 10),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        OutlinedButton(
                          key: const ValueKey('summary-return'),
                          onPressed: controller.closeLearningSummary,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.inkSoft,
                            side: const BorderSide(color: AppColors.border),
                            minimumSize: const Size(0, 38),
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(9),
                            ),
                            textStyle: const TextStyle(fontSize: 12.5),
                          ),
                          child: const Text('返回今日'),
                        ),
                        const SizedBox(width: 10),
                        FilledButton(
                          key: const ValueKey('summary-again'),
                          onPressed: controller.learningBusy
                              ? null
                              : () => controller.startLearning(
                                  extraBatch: canExtra,
                                ),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.accent,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 38),
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(9),
                            ),
                            textStyle: const TextStyle(fontSize: 12.5),
                          ),
                          child: Text(canExtra ? '加学新词' : '继续学习'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SummaryHeader extends StatelessWidget {
  const _SummaryHeader();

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
                  Icons.task_alt_outlined,
                  size: 14,
                  color: AppColors.inkSoft,
                ),
                SizedBox(width: 7),
                Text(
                  '学习小结 · 我的词书',
                  style: TextStyle(fontSize: 12, color: AppColors.inkSoft),
                ),
              ],
            ),
          ),
          const Spacer(),
          const Text(
            '学习小结',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.inkSoft,
            ),
          ),
          const SizedBox(width: 22),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.entry, required this.today});

  final LearningSummaryEntry entry;
  final LocalDate today;

  @override
  Widget build(BuildContext context) {
    final complete = entry.baseLearningComplete;
    final status = entry.markedKnown
        ? '已标熟（不加入复习）'
        : complete
        ? '基础学习已完成'
        : '还需 ${entry.remainingCorrect} 次正确';
    final due = entry.markedKnown ? '已斩词' : dueLabel(entry.dueAt, today);

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  entry.lemma,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: complete || entry.markedKnown
                      ? AppColors.greenSoft
                      : AppColors.highlight,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: complete || entry.markedKnown
                        ? AppColors.greenDeep
                        : AppColors.inkSoft,
                  ),
                ),
              ),
            ],
          ),
          if (entry.definition.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              entry.definition,
              style: const TextStyle(
                fontSize: 12,
                height: 1.5,
                color: AppColors.muted,
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (!entry.markedKnown)
            Wrap(
              spacing: 18,
              runSpacing: 6,
              children: [
                Text(
                  '本词 ${entry.correctCount}/${entry.scoredCount} 正确',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.inkSoft,
                  ),
                ),
                Text(
                  '连续 ${entry.consecutiveCorrect}/$kRequiredConsecutiveCorrect',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.inkSoft,
                  ),
                ),
                if (entry.failCount > 0)
                  Text(
                    '本次答错 ${entry.failCount} 次',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.muted,
                    ),
                  ),
                if (entry.intervalDays != null)
                  Text(
                    '稳定性 ${entry.intervalDays} 天',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.muted,
                    ),
                  ),
                Text(
                  '下一次到期：$due',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, required this.danger});

  final String text;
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
              text,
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
