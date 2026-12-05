import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme.dart';
import '../application/vocabulary_controller.dart';
import 'learning_summary_view.dart';
import 'learning_view.dart';
import 'review_summary_view.dart';
import 'review_view.dart';
import 'today_view.dart';
import 'wordbook_view.dart';

class VocabularyView extends StatefulWidget {
  const VocabularyView({super.key});

  @override
  State<VocabularyView> createState() => _VocabularyViewState();
}

class _VocabularyViewState extends State<VocabularyView> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<VocabularyController>();
    // 会话视图优先于标签页：四个子流程各自全屏接管，
    // 返回时清空对应状态即可回到「今日 / 词库」。
    if (controller.reviewSummary != null) {
      return const ReviewSummaryView();
    }
    if (controller.reviewSession != null) {
      return const ReviewView();
    }
    if (controller.learningSummary != null) {
      return const LearningSummaryView();
    }
    if (controller.learningSession != null) {
      return const LearningView();
    }
    return Column(
      children: [
        _VocabularyHeader(
          tab: _tab,
          onTabChanged: (value) => setState(() => _tab = value),
        ),
        Expanded(
          child: controller.loading
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
              : controller.error != null
              ? _ErrorState(
                  message: controller.error!,
                  onRetry: controller.init,
                )
              : _tab == 0
              ? TodayView(
                  onOpenWordbook: () => setState(() => _tab = 1),
                )
              : const WordbookView(),
        ),
      ],
    );
  }
}

class _VocabularyHeader extends StatelessWidget {
  const _VocabularyHeader({required this.tab, required this.onTabChanged});

  final int tab;
  final ValueChanged<int> onTabChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: Stack(
        children: [
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFFF9F9EF),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.style_outlined,
                    size: 14,
                    color: AppColors.inkSoft,
                  ),
                  const SizedBox(width: 7),
                  const Text(
                    '单词背诵 · 我的词书',
                    style: TextStyle(fontSize: 12, color: AppColors.inkSoft),
                  ),
                  const SizedBox(width: 7),
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: AppColors.green,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            right: 22,
            top: 0,
            bottom: 0,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _TabButton(
                  label: '今日',
                  selected: tab == 0,
                  onTap: () => onTabChanged(0),
                ),
                const SizedBox(width: 4),
                _TabButton(
                  label: '词库',
                  selected: tab == 1,
                  onTap: () => onTabChanged(1),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: selected ? AppColors.ink : AppColors.muted,
        backgroundColor: selected ? AppColors.navActive : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        minimumSize: const Size(0, 32),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
      child: Text(label),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline,
                size: 34,
                color: AppColors.danger,
              ),
              const SizedBox(height: 12),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.7,
                  color: AppColors.inkSoft,
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () => onRetry(),
                child: const Text('重试'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}