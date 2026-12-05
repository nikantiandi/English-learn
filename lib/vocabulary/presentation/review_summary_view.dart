import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme.dart';
import '../application/vocabulary_controller.dart';
import '../domain/learning/review_models.dart';
import '../domain/models.dart';

class ReviewSummaryView extends StatelessWidget {
  const ReviewSummaryView({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<VocabularyController>();
    final summary = controller.reviewSummary;
    if (summary == null) {
      return const Center(
        child: Text(
          '复习小结已关闭',
          style: TextStyle(fontSize: 12.5, color: AppColors.muted),
        ),
      );
    }
    final limitReached = controller.reviewLimitReached;

    return Column(
      children: [
        SizedBox(
          height: 56,
          child: Row(
            children: [
              const SizedBox(width: 22),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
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
                      '复习小结 · 到期词',
                      style: TextStyle(fontSize: 12, color: AppColors.inkSoft),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Text(
                '今日还有 ${controller.dueReviewCount} 个到期词',
                style: const TextStyle(fontSize: 12, color: AppColors.inkSoft),
              ),
              const SizedBox(width: 22),
            ],
          ),
        ),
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
                                  '本次复习 ${summary.entries.length} 词',
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.ink,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '认识 ${summary.knowCount} · '
                                  '模糊 ${summary.dimCount} · '
                                  '忘记 ${summary.unknownCount}'
                                  '${summary.masteredCount > 0 ? ' · 新掌握 ${summary.masteredCount}' : ''}'
                                  '${summary.knownCount > 0 ? ' · 标熟 ${summary.knownCount}' : ''}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (controller.reviewNotice != null) ...[
                      const SizedBox(height: 10),
                      _Message(text: controller.reviewNotice!, danger: false),
                    ],
                    if (controller.reviewError != null) ...[
                      const SizedBox(height: 10),
                      _Message(text: controller.reviewError!, danger: true),
                    ],
                    const SizedBox(height: 14),
                    for (final entry in summary.entries) ...[
                      _SummaryRow(entry: entry),
                      const SizedBox(height: 10),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        OutlinedButton(
                          key: const ValueKey('review-summary-return'),
                          onPressed: controller.closeReviewSummary,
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
                          key: const ValueKey('review-summary-again'),
                          onPressed: controller.reviewBusy
                              ? null
                              : () => controller.startReview(
                                  extraBatch: limitReached,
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
                          child: Text(limitReached ? '加练一组' : '再来一组'),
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

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.entry});

  final ReviewSummaryEntry entry;

  @override
  Widget build(BuildContext context) {
    final grade = entry.grade;
    final color = entry.markedKnown
        ? AppColors.greenDeep
        : switch (grade) {
            Rating.good => AppColors.greenDeep,
            Rating.hard => const Color(0xFF9A6B1F),
            Rating.again => AppColors.danger,
          };
    final badgeText = entry.markedKnown ? '已标熟' : grade.reviewLabel;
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
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  badgeText,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: color,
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
          Wrap(
            spacing: 18,
            runSpacing: 6,
            children: [
              Text(
                '下次：${entry.dueLabel}',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.inkSoft,
                ),
              ),
              if (!entry.markedKnown)
                Text(
                  '稳定性 ${entry.intervalDays} 天',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.muted,
                  ),
                ),
              if (entry.exposures > 1)
                Text(
                  '本次共测 ${entry.exposures} 次',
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
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11.5,
          height: 1.5,
          color: danger ? AppColors.danger : AppColors.inkSoft,
        ),
      ),
    );
  }
}
