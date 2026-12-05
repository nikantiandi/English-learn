import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme.dart';
import '../application/vocabulary_controller.dart';
import '../domain/models.dart';
import '../domain/read_models.dart';
import 'deck_switcher.dart';

class TodayView extends StatelessWidget {
  const TodayView({super.key, required this.onOpenWordbook});

  final VoidCallback onOpenWordbook;

  Future<void> _confirmRestart(
    BuildContext context,
    VocabularyController controller,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('重新开始学习？'),
          content: const Text('上次未完成的词会留在待续池，不计入新的新词。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('重新开始'),
            ),
          ],
        );
      },
    );
    if (confirmed == true) {
      await controller.startLearning(forceNew: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<VocabularyController>();
    if (!controller.hasDecks) {
      return const EmptyWordbookState();
    }
    final today = controller.today;
    final introduced = today?.introducedToday ?? 0;
    final completedToday = today?.completedToday ?? 0;
    final goal = today?.dailyNewGoal ?? controller.settings.dailyNewGoal;
    final active = controller.hasActiveLearningSession;
    final pending = controller.pendingLearningCount;
    final complete = introduced >= goal && pending == 0 && !active;
    final label = active || pending > 0
        ? '继续学习'
        : complete
        ? '今日新词已完成'
        : '开始学习';
    final status = active
        ? '上次会话可以继续。'
        : pending > 0
        ? '还有 $pending 个待续词，今日已学完 $completedToday 个。'
        : '今日已学完 $completedToday 个，顺序：${controller.settings.wordOrder.label}。';

    final due = controller.dueReviewCount;
    final reviewedToday = today?.reviewedToday ?? 0;
    final reviewLimit = controller.settings.dailyReviewLimit;
    final reviewActive = controller.hasActiveReviewSession;
    final limitReached = controller.reviewLimitReached;
    final reviewStatus = reviewActive
        ? '上次复习可以继续。'
        : due == 0
        ? '今天没有到期的词，学完新词后由 FSRS-6 自动排期。'
        : limitReached
        ? '今日已复习 $reviewedToday/$reviewLimit 词（尚余 $due 词逾期），可加练或明日继续。'
        : reviewLimit > 0
        ? '到期 $due 个词（今日已复 $reviewedToday/$reviewLimit）。先复习，再学新词。'
        : '到期 $due 个词（按 FSRS 遗忘风险排序）。先复习，再学新词。';

    final forecast = today?.forecast7d ?? const <DailyDueForecast>[];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(32, 12, 32, 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '今日任务',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w500,
                  color: AppColors.ink,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '由 FSRS-6 根据记忆稳定性与目标保留率（${(controller.settings.desiredRetention * 100).round()}%）'
                '动态安排复习，记录仅保存在本机。',
                style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.7,
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Text(
                    '当前词书',
                    style: TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                  const SizedBox(width: 8),
                  const DeckSwitcherButton(compact: true),
                  const SizedBox(width: 10),
                  if (controller.selectedDeck != null)
                    Text(
                      '已学 ${controller.selectedDeck!.learned} / '
                      '${controller.selectedDeck!.total}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.muted,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              _ReviewTaskCard(
                due: due,
                active: reviewActive,
                busy: controller.reviewBusy,
                limitReached: limitReached,
                status: reviewStatus,
                onStart: () => controller.startReview(),
                onExtra: limitReached
                    ? () => controller.startReview(extraBatch: true)
                    : null,
                onRestart: reviewActive
                    ? () => controller.startReview(forceNew: true)
                    : null,
              ),
              if (controller.reviewNotice != null) ...[
                const SizedBox(height: 10),
                _InlineMessage(
                  message: controller.reviewNotice!,
                  danger: false,
                ),
              ],
              if (controller.reviewError != null) ...[
                const SizedBox(height: 10),
                _InlineMessage(message: controller.reviewError!, danger: true),
              ],
              const SizedBox(height: 12),
              _LearningTaskCard(
                introduced: introduced,
                goal: goal,
                status: status,
                active: active,
                busy: controller.learningBusy,
                complete: complete,
                label: label,
                onStart: () => controller.startLearning(),
                onExtra: complete && controller.canStartExtraLearning
                    ? () => controller.startLearning(extraBatch: true)
                    : null,
                onRestart: active
                    ? () => _confirmRestart(context, controller)
                    : null,
              ),
              if (controller.learningNotice != null) ...[
                const SizedBox(height: 10),
                _InlineMessage(
                  message: controller.learningNotice!,
                  danger: false,
                ),
              ],
              if (controller.learningError != null) ...[
                const SizedBox(height: 10),
                _InlineMessage(
                  message: controller.learningError!,
                  danger: true,
                ),
              ],
              const SizedBox(height: 18),
              LayoutBuilder(
                builder: (context, constraints) {
                  final cards = [
                    _MetricCard(
                      icon: Icons.auto_awesome_outlined,
                      label: '今日新词',
                      value: '$introduced / $goal',
                      caption: '今日学完 $completedToday 词',
                      accent: AppColors.greenDeep,
                    ),
                    _MetricCard(
                      icon: Icons.autorenew_outlined,
                      label: '待复习',
                      value: '$due',
                      caption: '今日已复习 $reviewedToday 词',
                      accent: due > 0 ? AppColors.accent : AppColors.greenDeep,
                    ),
                    _MetricCard(
                      icon: Icons.school_outlined,
                      label: '在学词',
                      value: '${today?.learnedCount ?? 0}',
                      caption: 'FSRS 复习追踪中',
                      accent: AppColors.greenDeep,
                    ),
                    _MetricCard(
                      icon: Icons.workspace_premium_outlined,
                      label: '已掌握',
                      value: '${today?.masteredCount ?? 0}',
                      caption: '间隔满 90 天${(today?.knownCount ?? 0) > 0 ? ' · 标熟 ${today!.knownCount}' : ''}',
                      accent: AppColors.greenDeep,
                    ),
                  ];
                  if (constraints.maxWidth < 400) {
                    return Column(
                      children: [
                        for (var i = 0; i < cards.length; i++) ...[
                          cards[i],
                          if (i != cards.length - 1) const SizedBox(height: 10),
                        ],
                      ],
                    );
                  }
                  if (constraints.maxWidth < 720) {
                    return Column(
                      children: [
                        Row(
                          children: [
                            Expanded(child: cards[0]),
                            const SizedBox(width: 10),
                            Expanded(child: cards[1]),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(child: cards[2]),
                            const SizedBox(width: 10),
                            Expanded(child: cards[3]),
                          ],
                        ),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      for (var i = 0; i < cards.length; i++) ...[
                        Expanded(child: cards[i]),
                        if (i != cards.length - 1) const SizedBox(width: 12),
                      ],
                    ],
                  );
                },
              ),
              if (forecast.isNotEmpty) ...[
                const SizedBox(height: 12),
                _Forecast7dCard(forecast: forecast),
              ],
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.cardBorder),
                ),
                child: Wrap(
                  spacing: 18,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.local_fire_department_outlined,
                          size: 17,
                          color: AppColors.greenDeep,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '连续 ${today?.streakDays ?? 0} 天',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.inkSoft,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.insights_outlined,
                          size: 17,
                          color: AppColors.greenDeep,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          today != null && today.hasAccuracy7d
                              ? '近 7 天正确率 ${_percent(today.accuracy7d)}'
                              : '近 7 天正确率 —',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.inkSoft,
                          ),
                        ),
                      ],
                    ),
                    if ((today?.knownCount ?? 0) > 0)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.bolt_outlined,
                            size: 17,
                            color: AppColors.greenDeep,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '已标熟 ${today!.knownCount} 词',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.inkSoft,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
                decoration: BoxDecoration(
                  color: AppColors.panelTint,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.cardBorder),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.menu_book_outlined,
                      size: 22,
                      color: AppColors.greenDeep,
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '先看看词书',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.ink,
                            ),
                          ),
                          SizedBox(height: 3),
                          Text(
                            '浏览当前词书，支持标熟斩词、暂停或按状态筛选。',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton(
                      onPressed: onOpenWordbook,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.accent,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 34),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        textStyle: const TextStyle(fontSize: 12),
                      ),
                      child: const Text('打开词库'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Forecast7dCard extends StatelessWidget {
  const _Forecast7dCard({required this.forecast});

  final List<DailyDueForecast> forecast;

  @override
  Widget build(BuildContext context) {
    final maxCount = forecast.fold<int>(
      0,
      (peak, item) => math.max(peak, item.count),
    );
    final total7d = forecast.fold<int>(0, (sum, item) => sum + item.count);

    return Container(
      key: const ValueKey('vocabulary-forecast-7d'),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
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
              const Icon(
                Icons.bar_chart_outlined,
                size: 16,
                color: AppColors.greenDeep,
              ),
              const SizedBox(width: 7),
              const Text(
                '未来 7 天复习负荷预测',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.inkSoft,
                ),
              ),
              const Spacer(),
              Text(
                total7d == 0 ? '暂无待复习排期' : '未来 7 天合计 $total7d 词',
                style: const TextStyle(fontSize: 10.5, color: AppColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 76,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < forecast.length; i++) ...[
                  Expanded(
                    child: _ForecastBar(
                      entry: forecast[i],
                      index: i,
                      maxCount: maxCount,
                    ),
                  ),
                  if (i != forecast.length - 1) const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ForecastBar extends StatelessWidget {
  const _ForecastBar({
    required this.entry,
    required this.index,
    required this.maxCount,
  });

  final DailyDueForecast entry;
  final int index;
  final int maxCount;

  @override
  Widget build(BuildContext context) {
    final ratio = maxCount == 0 ? 0.0 : entry.count / maxCount;
    final barHeight = entry.count == 0 ? 4.0 : math.max(8.0, ratio * 38.0);
    final dayLabel = switch (index) {
      0 => '今天',
      1 => '明天',
      _ => '${entry.date.month}/${entry.date.day}',
    };
    final barColor = entry.count == 0
        ? AppColors.hover
        : entry.isToday
        ? AppColors.accent
        : AppColors.green;

    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text(
          '${entry.count}',
          style: TextStyle(
            fontSize: 10,
            fontWeight: entry.count > 0 ? FontWeight.w600 : FontWeight.w400,
            color: entry.count > 0 ? AppColors.inkSoft : AppColors.muted,
          ),
        ),
        const SizedBox(height: 4),
        Container(
          height: barHeight,
          decoration: BoxDecoration(
            color: barColor,
            borderRadius: BorderRadius.circular(5),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          dayLabel,
          style: TextStyle(
            fontSize: 10,
            color: entry.isToday ? AppColors.ink : AppColors.muted,
            fontWeight: entry.isToday ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ],
    );
  }
}

class _ReviewTaskCard extends StatelessWidget {
  const _ReviewTaskCard({
    required this.due,
    required this.active,
    required this.busy,
    required this.limitReached,
    required this.status,
    required this.onStart,
    this.onExtra,
    this.onRestart,
  });

  final int due;
  final bool active;
  final bool busy;
  final bool limitReached;
  final String status;
  final Future<void> Function() onStart;
  final Future<void> Function()? onExtra;
  final VoidCallback? onRestart;

  @override
  Widget build(BuildContext context) {
    final enabled = (due > 0 && !limitReached) || active;
    final label = active
        ? '继续复习'
        : limitReached
        ? '今日上限已达'
        : '开始复习';

    return Container(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: enabled ? AppColors.accent : AppColors.cardBorder,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final summary = Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: enabled ? AppColors.dangerSoft : AppColors.hover,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.autorenew_outlined,
                  color: enabled ? AppColors.accent : AppColors.muted,
                  size: 21,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          '今日复习',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppColors.ink,
                          ),
                        ),
                        if (due > 0) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.accent,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              '$due',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      status,
                      style: const TextStyle(
                        fontSize: 11.5,
                        height: 1.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
          final actions = Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (onExtra != null) ...[
                    OutlinedButton(
                      key: const ValueKey('vocabulary-extra-review'),
                      onPressed: busy ? null : () => onExtra!(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.inkSoft,
                        side: const BorderSide(color: AppColors.border),
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(9),
                        ),
                        textStyle: const TextStyle(fontSize: 12),
                      ),
                      child: const Text('加练一组'),
                    ),
                    const SizedBox(width: 8),
                  ],
                  FilledButton(
                    key: const ValueKey('vocabulary-start-review'),
                    onPressed: busy || !enabled ? null : () => onStart(),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: AppColors.hover,
                      disabledForegroundColor: AppColors.muted,
                      minimumSize: const Size(130, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                      ),
                      textStyle: const TextStyle(fontSize: 12.5),
                    ),
                    child: busy
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 1.8),
                          )
                        : Text(label),
                  ),
                ],
              ),
              if (onRestart != null) ...[
                const SizedBox(height: 4),
                TextButton(
                  key: const ValueKey('vocabulary-restart-review'),
                  onPressed: busy ? null : onRestart,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.muted,
                    minimumSize: const Size(0, 26),
                    textStyle: const TextStyle(fontSize: 10.5),
                  ),
                  child: const Text('放弃并重新开始'),
                ),
              ],
            ],
          );
          if (constraints.maxWidth < 560) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                summary,
                const SizedBox(height: 14),
                Align(alignment: Alignment.centerRight, child: actions),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: summary),
              const SizedBox(width: 18),
              actions,
            ],
          );
        },
      ),
    );
  }
}

class _LearningTaskCard extends StatelessWidget {
  const _LearningTaskCard({
    required this.introduced,
    required this.goal,
    required this.status,
    required this.active,
    required this.busy,
    required this.complete,
    required this.label,
    required this.onStart,
    this.onExtra,
    this.onRestart,
  });

  final int introduced;
  final int goal;
  final String status;
  final bool active;
  final bool busy;
  final bool complete;
  final String label;
  final Future<void> Function() onStart;
  final Future<void> Function()? onExtra;
  final VoidCallback? onRestart;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final summary = Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.greenSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.auto_awesome_outlined,
                  color: AppColors.greenDeep,
                  size: 21,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '今日学习',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '已引入 $introduced / $goal · $status',
                      style: const TextStyle(
                        fontSize: 11.5,
                        height: 1.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
          final actions = Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (onExtra != null) ...[
                    OutlinedButton(
                      key: const ValueKey('vocabulary-extra-learning'),
                      onPressed: busy ? null : () => onExtra!(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.greenDeep,
                        side: const BorderSide(color: Color(0xFFB7C68F)),
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(9),
                        ),
                        textStyle: const TextStyle(fontSize: 12),
                      ),
                      child: const Text('加学一组'),
                    ),
                    const SizedBox(width: 8),
                  ],
                  FilledButton(
                    key: const ValueKey('vocabulary-start-learning'),
                    onPressed: busy || complete ? null : () => onStart(),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: AppColors.hover,
                      disabledForegroundColor: AppColors.muted,
                      minimumSize: const Size(130, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                      ),
                      textStyle: const TextStyle(fontSize: 12.5),
                    ),
                    child: busy
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 1.8),
                          )
                        : Text(label),
                  ),
                ],
              ),
              if (onRestart != null) ...[
                const SizedBox(height: 4),
                TextButton(
                  key: const ValueKey('vocabulary-restart-learning'),
                  onPressed: busy ? null : onRestart,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.muted,
                    minimumSize: const Size(0, 26),
                    textStyle: const TextStyle(fontSize: 10.5),
                  ),
                  child: const Text('放弃并重新开始'),
                ),
              ],
            ],
          );
          if (constraints.maxWidth < 560) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                summary,
                const SizedBox(height: 14),
                Align(alignment: Alignment.centerRight, child: actions),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: summary),
              const SizedBox(width: 18),
              actions,
            ],
          );
        },
      ),
    );
  }
}

class _InlineMessage extends StatelessWidget {
  const _InlineMessage({required this.message, required this.danger});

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

String _percent(double value) {
  final percent = (value.clamp(0, 1) * 100).round();
  return '$percent%';
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.caption,
    required this.accent,
  });

  final IconData icon;
  final String label;
  final String value;
  final String caption;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 15, 18, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: accent),
              const SizedBox(width: 7),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            caption,
            style: const TextStyle(fontSize: 10.5, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}
