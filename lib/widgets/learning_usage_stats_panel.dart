import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../practice/application/practice_controller.dart';
import '../practice/domain/models.dart';
import '../reading/application/reading_controller.dart';
import '../reading/domain/models.dart';
import '../services/check_in_store.dart';
import '../services/listening_progress_service.dart';
import '../theme.dart';
import '../utils.dart';
import 'ui_primitives.dart';

enum _StatsTimeRange {
  days7(7, '近 7 天'),
  days14(14, '近 14 天'),
  days30(30, '近 30 天');

  const _StatsTimeRange(this.days, this.label);
  final int days;
  final String label;
}

enum _StatsModule {
  all('全部', Icons.apps_rounded),
  listening('听力精听', Icons.headphones_outlined),
  reading('文本阅读', Icons.menu_book_outlined),
  practice('题目练习', Icons.quiz_outlined);

  const _StatsModule(this.label, this.icon);
  final String label;
  final IconData icon;
}

enum _MetricFormat { minutes, count, words, percent }

class _DailyPoint {
  const _DailyPoint({
    required this.date,
    required this.primary,
    this.secondary = 0,
    this.tertiary = 0,
  });

  final DateTime date;
  final double primary;
  final double secondary;
  final double tertiary;

  double get total => primary + secondary + tertiary;
}

class _MetricSpec {
  const _MetricSpec({
    required this.id,
    required this.label,
    required this.valueText,
    required this.unit,
    this.subtitle,
    required this.points,
    required this.format,
    required this.primaryColor,
    required this.primaryLegend,
    this.secondaryColor,
    this.secondaryLegend,
    this.tertiaryColor,
    this.tertiaryLegend,
  });

  final String id;
  final String label;
  final String valueText;
  final String unit;
  final String? subtitle;
  final List<_DailyPoint> points;
  final _MetricFormat format;
  final Color primaryColor;
  final String primaryLegend;
  final Color? secondaryColor;
  final String? secondaryLegend;
  final Color? tertiaryColor;
  final String? tertiaryLegend;

  bool get isStacked => secondaryColor != null && secondaryLegend != null;
  bool get hasTertiary => tertiaryColor != null && tertiaryLegend != null;
}

/// 参考 CC Switch 用量统计布局的学习统计面板。
///
/// 顶部提供时间范围与模块筛选，主体为一体化「可切换 KPI 指标卡 + 每日柱状图 + 底部汇总」，
/// 全部指标均基于本机真实学习记录计算。
class LearningUsageStatsPanel extends StatefulWidget {
  const LearningUsageStatsPanel({
    super.key,
    required this.episodes,
    required this.listening,
    required this.checkInRecords,
    this.reading,
    this.practice,
    required this.onOpenListening,
    this.onOpenNotebook,
    this.onOpenPractice,
  });

  final List<Episode> episodes;
  final ListeningProgressData listening;
  final Map<DateTime, Set<CheckInSource>> checkInRecords;
  final ReadingController? reading;
  final PracticeController? practice;
  final VoidCallback onOpenListening;
  final VoidCallback? onOpenNotebook;
  final VoidCallback? onOpenPractice;

  @override
  State<LearningUsageStatsPanel> createState() =>
      _LearningUsageStatsPanelState();
}

class _LearningUsageStatsPanelState extends State<LearningUsageStatsPanel> {
  _StatsTimeRange _range = _StatsTimeRange.days7;
  _StatsModule _module = _StatsModule.all;
  String? _selectedMetricId;
  bool _chartExpanded = true;
  int? _hoveredIndex;

  DateTime _dateOnly(DateTime value) {
    final local = value.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  int _dayKey(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

  List<DateTime> _buildDays(DateTime today, int count) {
    return List<DateTime>.generate(
      count,
      (i) => DateTime(today.year, today.month, today.day - (count - 1 - i)),
    );
  }

  String _formatCompactCount(int value) {
    if (value >= 1000000) {
      return '${(value / 1000000).toStringAsFixed(1)}M';
    }
    if (value >= 10000) {
      return '${(value / 1000).toStringAsFixed(1)}k';
    }
    return _formatWithCommas(value);
  }

  String _formatWithCommas(int value) {
    final s = value.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final pos = s.length - i;
      if (i > 0 && pos % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return buf.toString();
  }

  String _formatMinutesValue(int seconds) {
    final minutes = seconds / 60.0;
    if (seconds == 0) return '0';
    if (minutes >= 10) return '${minutes.round()}';
    if (minutes >= 1) return '${seconds ~/ 60}';
    return '<1';
  }

  String _formatDurationLabel(int seconds) {
    if (seconds <= 0) return '0 分钟';
    if (seconds < 60) return '$seconds 秒';
    final minutes = seconds ~/ 60;
    if (minutes < 60) return '$minutes 分钟';
    final hours = minutes ~/ 60;
    final rem = minutes % 60;
    return rem == 0 ? '$hours 小时' : '$hours 小时 $rem 分钟';
  }

  List<_MetricSpec> _buildMetrics({
    required _StatsModule activeModule,
    required List<DateTime> days,
    required DateTime today,
  }) {
    final dayIndex = <int, int>{
      for (var i = 0; i < days.length; i++) _dayKey(days[i]): i,
    };
    final count = days.length;

    // 1. Listening series
    final listenSecByDay = List<double>.filled(count, 0);
    for (var i = 0; i < count; i++) {
      listenSecByDay[i] =
          (widget.listening.dailySeconds[listeningDayKey(days[i])] ?? 0)
              .toDouble();
    }
    final episodeUpdatedByDay = List<double>.filled(count, 0);
    DateTime? latestEpisodeAt;
    final seriesSet = <String>{};
    for (final ep in widget.episodes) {
      seriesSet.add(ep.series);
      if (latestEpisodeAt == null || ep.updatedAt.isAfter(latestEpisodeAt)) {
        latestEpisodeAt = ep.updatedAt;
      }
      final idx = dayIndex[_dayKey(_dateOnly(ep.updatedAt))];
      if (idx != null) episodeUpdatedByDay[idx] += 1;
    }
    final listenActiveByDay = List<double>.filled(count, 0);
    var listenActiveDays = 0;
    for (var i = 0; i < count; i++) {
      final hasCheckIn =
          widget.checkInRecords[days[i]]?.contains(CheckInSource.listening) ??
          false;
      if (listenSecByDay[i] > 0 || hasCheckIn) {
        listenActiveByDay[i] = 1;
        listenActiveDays += 1;
      }
    }
    final totalListenSec = listenSecByDay.fold<double>(0, (a, b) => a + b);
    final todayListenSec = widget.listening.todayListenedSeconds(today);
    final totalEpUpdated = episodeUpdatedByDay.fold<double>(0, (a, b) => a + b);

    // 2. Reading series
    final reading = widget.reading;
    final readSecByDay = List<double>.filled(count, 0);
    final readWordsByDay = List<double>.filled(count, 0);
    final readDoneByDay = List<double>.filled(count, 0);
    final notebookNewByDay = List<double>.filled(count, 0);
    if (reading != null) {
      for (final ReadingDailyStats stat in reading.readingTrend) {
        final idx = dayIndex[_dayKey(stat.date)];
        if (idx == null) continue;
        readSecByDay[idx] = stat.activeSeconds.toDouble();
        readWordsByDay[idx] = stat.wordsRead.toDouble();
        readDoneByDay[idx] = stat.articlesCompleted.toDouble();
      }
      for (final entry in reading.savedWords) {
        final idx = dayIndex[_dayKey(_dateOnly(entry.word.createdAt))];
        if (idx != null) notebookNewByDay[idx] += 1;
      }
      for (final entry in reading.savedAnnotations) {
        final idx = dayIndex[_dayKey(_dateOnly(entry.annotation.createdAt))];
        if (idx != null) notebookNewByDay[idx] += 1;
      }
    }
    final totalReadSec = readSecByDay.fold<double>(0, (a, b) => a + b);
    final totalReadWords = readWordsByDay.fold<int>(
      0,
      (a, b) => a + b.round(),
    );
    final totalReadDone = readDoneByDay.fold<int>(0, (a, b) => a + b.round());
    final totalNotebookNew = notebookNewByDay.fold<int>(
      0,
      (a, b) => a + b.round(),
    );
    final todayReadSec = readSecByDay.isEmpty ? 0 : readSecByDay.last.round();
    final readingArticleCount = reading?.articles.length ?? 0;
    final readingCompletedCount =
        reading?.articles
            .where((item) => item.progress?.completedAt != null)
            .length ??
        0;
    final savedWordCount = reading?.savedWords.length ?? 0;
    final annotationCount = reading?.savedAnnotations.length ?? 0;

    // 3. Practice series
    final practice = widget.practice;
    final practiceCountByDay = List<double>.filled(count, 0);
    final practiceSecByDay = List<double>.filled(count, 0);
    final practiceObjTotalByDay = List<int>.filled(count, 0);
    final practiceObjCorrectByDay = List<int>.filled(count, 0);
    var allSubmittedCount = 0;
    if (practice != null) {
      for (final attempt in practice.attemptHistory) {
        if (attempt.status != AttemptStatus.submitted) continue;
        allSubmittedCount += 1;
        final submittedAt = attempt.submittedAtUtc ?? attempt.updatedAtUtc;
        final idx = dayIndex[_dayKey(_dateOnly(submittedAt))];
        if (idx == null) continue;
        practiceCountByDay[idx] += 1;
        practiceSecByDay[idx] += attempt.elapsedSeconds.toDouble();
        practiceObjTotalByDay[idx] += attempt.totalObjectiveCount;
        practiceObjCorrectByDay[idx] += attempt.correctObjectiveCount;
      }
    }
    final practiceAccByDay = List<double>.generate(count, (i) {
      final total = practiceObjTotalByDay[i];
      if (total <= 0) return 0;
      return practiceObjCorrectByDay[i] * 100.0 / total;
    });
    final totalPracticeCount = practiceCountByDay.fold<int>(
      0,
      (a, b) => a + b.round(),
    );
    final totalPracticeSec = practiceSecByDay.fold<double>(0, (a, b) => a + b);
    final rangeObjTotal = practiceObjTotalByDay.fold<int>(0, (a, b) => a + b);
    final rangeObjCorrect = practiceObjCorrectByDay.fold<int>(
      0,
      (a, b) => a + b,
    );
    final activeWrongCount =
        practice?.wrongEntries
            .where((e) => e.status == WrongEntryStatus.active)
            .length ??
        0;
    final allObjTotal =
        practice?.sectionStats.fold<int>(
          0,
          (sum, s) => sum + s.totalAnswered,
        ) ??
        0;
    final allObjCorrect =
        practice?.sectionStats.fold<int>(0, (sum, s) => sum + s.correctCount) ??
        0;

    final listenColor = context.palette.greenDeep;
    final readColor = context.palette.green;
    final practiceColor = context.palette.starActive;

    switch (activeModule) {
      case _StatsModule.all:
        final totalStudySec =
            (totalListenSec + totalReadSec + totalPracticeSec).round();
        final list = <_MetricSpec>[
          _MetricSpec(
            id: 'all-study-time',
            label: '学习总时长',
            valueText: _formatMinutesValue(totalStudySec),
            unit: '分钟',
            subtitle:
                '精听 ${_formatMinutesValue(totalListenSec.round())}'
                ' · 阅读 ${_formatMinutesValue(totalReadSec.round())}'
                '${practice != null ? ' · 练习 ${_formatMinutesValue(totalPracticeSec.round())}' : ''}',
            points: List.generate(
              count,
              (i) => _DailyPoint(
                date: days[i],
                primary: listenSecByDay[i] / 60.0,
                secondary: readSecByDay[i] / 60.0,
                tertiary: practiceSecByDay[i] / 60.0,
              ),
            ),
            format: _MetricFormat.minutes,
            primaryColor: listenColor,
            primaryLegend: '听力精听',
            secondaryColor: readColor,
            secondaryLegend: '文本阅读',
            tertiaryColor: practice != null ? practiceColor : null,
            tertiaryLegend: practice != null ? '题目练习' : null,
          ),
          _MetricSpec(
            id: 'all-listening',
            label: '精听时长',
            valueText: _formatMinutesValue(totalListenSec.round()),
            unit: '分钟',
            subtitle: '今日 ${_formatDurationLabel(todayListenSec)}',
            points: List.generate(
              count,
              (i) => _DailyPoint(
                date: days[i],
                primary: listenSecByDay[i] / 60.0,
              ),
            ),
            format: _MetricFormat.minutes,
            primaryColor: listenColor,
            primaryLegend: '精听时长',
          ),
        ];
        if (reading != null) {
          list.add(
            _MetricSpec(
              id: 'all-reading-words',
              label: '阅读词数',
              valueText: _formatCompactCount(totalReadWords),
              unit: '词',
              subtitle: '时长 ${_formatDurationLabel(totalReadSec.round())}',
              points: List.generate(
                count,
                (i) => _DailyPoint(date: days[i], primary: readWordsByDay[i]),
              ),
              format: _MetricFormat.words,
              primaryColor: readColor,
              primaryLegend: '阅读词数',
            ),
          );
        }
        if (practice != null) {
          final accText = allObjTotal == 0
              ? '暂无客观题'
              : '正确率 ${(allObjCorrect * 100 / allObjTotal).round()}%';
          list.add(
            _MetricSpec(
              id: 'all-practice',
              label: '练习提交',
              valueText: '$totalPracticeCount',
              unit: '次',
              subtitle: accText,
              points: List.generate(
                count,
                (i) =>
                    _DailyPoint(date: days[i], primary: practiceCountByDay[i]),
              ),
              format: _MetricFormat.count,
              primaryColor: practiceColor,
              primaryLegend: '提交次数',
            ),
          );
        } else if (reading != null) {
          list.add(
            _MetricSpec(
              id: 'all-notebook',
              label: '积累新增',
              valueText: '$totalNotebookNew',
              unit: '条',
              subtitle: '共 $savedWordCount 词 · $annotationCount 笔记',
              points: List.generate(
                count,
                (i) => _DailyPoint(date: days[i], primary: notebookNewByDay[i]),
              ),
              format: _MetricFormat.count,
              primaryColor: practiceColor,
              primaryLegend: '积累新增',
            ),
          );
        }
        return list;

      case _StatsModule.listening:
        return [
          _MetricSpec(
            id: 'listen-duration',
            label: '精听时长',
            valueText: _formatMinutesValue(totalListenSec.round()),
            unit: '分钟',
            subtitle: '今日 ${_formatDurationLabel(todayListenSec)}',
            points: List.generate(
              count,
              (i) => _DailyPoint(
                date: days[i],
                primary: listenSecByDay[i] / 60.0,
              ),
            ),
            format: _MetricFormat.minutes,
            primaryColor: listenColor,
            primaryLegend: '精听时长',
          ),
          _MetricSpec(
            id: 'listen-materials',
            label: '材料更新',
            valueText: '${totalEpUpdated.round()}',
            unit: '篇',
            subtitle: '共 ${widget.episodes.length} 篇 · ${seriesSet.length} 系列',
            points: List.generate(
              count,
              (i) =>
                  _DailyPoint(date: days[i], primary: episodeUpdatedByDay[i]),
            ),
            format: _MetricFormat.count,
            primaryColor: readColor,
            primaryLegend: '更新篇数',
          ),
          _MetricSpec(
            id: 'listen-active',
            label: '活跃天数',
            valueText: '$listenActiveDays',
            unit: '天',
            subtitle:
                '已听完 ${widget.listening.completedEpisodeCount} 篇'
                ' · 难句 ${widget.listening.totalStarredCount} 句',
            points: List.generate(
              count,
              (i) => _DailyPoint(date: days[i], primary: listenActiveByDay[i]),
            ),
            format: _MetricFormat.count,
            primaryColor: practiceColor,
            primaryLegend: '活跃打卡',
          ),
        ];

      case _StatsModule.reading:
        final avgWords = count > 0 ? (totalReadWords / count).round() : 0;
        return [
          _MetricSpec(
            id: 'read-duration',
            label: '阅读时长',
            valueText: _formatMinutesValue(totalReadSec.round()),
            unit: '分钟',
            subtitle: '今日 ${_formatDurationLabel(todayReadSec)}',
            points: List.generate(
              count,
              (i) =>
                  _DailyPoint(date: days[i], primary: readSecByDay[i] / 60.0),
            ),
            format: _MetricFormat.minutes,
            primaryColor: readColor,
            primaryLegend: '阅读时长',
          ),
          _MetricSpec(
            id: 'read-words',
            label: '阅读词数',
            valueText: _formatCompactCount(totalReadWords),
            unit: '词',
            subtitle: '日均 ${_formatWithCommas(avgWords)} 词',
            points: List.generate(
              count,
              (i) => _DailyPoint(date: days[i], primary: readWordsByDay[i]),
            ),
            format: _MetricFormat.words,
            primaryColor: listenColor,
            primaryLegend: '阅读词数',
          ),
          _MetricSpec(
            id: 'read-completed',
            label: '读完篇数',
            valueText: '$totalReadDone',
            unit: '篇',
            subtitle: '累计 $readingCompletedCount / $readingArticleCount 篇',
            points: List.generate(
              count,
              (i) => _DailyPoint(date: days[i], primary: readDoneByDay[i]),
            ),
            format: _MetricFormat.count,
            primaryColor: practiceColor,
            primaryLegend: '读完篇数',
          ),
          _MetricSpec(
            id: 'read-notebook',
            label: '积累新增',
            valueText: '$totalNotebookNew',
            unit: '条',
            subtitle: '生词 $savedWordCount · 笔记 $annotationCount',
            points: List.generate(
              count,
              (i) => _DailyPoint(date: days[i], primary: notebookNewByDay[i]),
            ),
            format: _MetricFormat.count,
            primaryColor: context.palette.greenDeep,
            primaryLegend: '积累新增',
          ),
        ];

      case _StatsModule.practice:
        final rangeAccLabel = rangeObjTotal == 0
            ? '—'
            : '${(rangeObjCorrect * 100 / rangeObjTotal).round()}';
        final avgPracticeMin = count > 0
            ? ((totalPracticeSec / 60.0) / count).round()
            : 0;
        return [
          _MetricSpec(
            id: 'practice-count',
            label: '提交次数',
            valueText: '$totalPracticeCount',
            unit: '次',
            subtitle: '累计 $allSubmittedCount 次',
            points: List.generate(
              count,
              (i) => _DailyPoint(date: days[i], primary: practiceCountByDay[i]),
            ),
            format: _MetricFormat.count,
            primaryColor: practiceColor,
            primaryLegend: '提交次数',
          ),
          _MetricSpec(
            id: 'practice-accuracy',
            label: '客观题正确率',
            valueText: rangeAccLabel,
            unit: rangeObjTotal == 0 ? '' : '%',
            subtitle: rangeObjTotal == 0
                ? '待复习错题 $activeWrongCount 题'
                : '$rangeObjCorrect / $rangeObjTotal 题',
            points: List.generate(
              count,
              (i) => _DailyPoint(date: days[i], primary: practiceAccByDay[i]),
            ),
            format: _MetricFormat.percent,
            primaryColor: readColor,
            primaryLegend: '当日正确率',
          ),
          _MetricSpec(
            id: 'practice-duration',
            label: '练习时长',
            valueText: _formatMinutesValue(totalPracticeSec.round()),
            unit: '分钟',
            subtitle: '日均 $avgPracticeMin 分钟',
            points: List.generate(
              count,
              (i) => _DailyPoint(
                date: days[i],
                primary: practiceSecByDay[i] / 60.0,
              ),
            ),
            format: _MetricFormat.minutes,
            primaryColor: listenColor,
            primaryLegend: '练习时长',
          ),
        ];
    }
  }

  List<String> _buildFooterItems(_StatsModule activeModule) {
    final seriesCount = widget.episodes.map((e) => e.series).toSet().length;
    DateTime? latest;
    for (final ep in widget.episodes) {
      if (latest == null || ep.updatedAt.isAfter(latest)) {
        latest = ep.updatedAt;
      }
    }
    final listeningDone = widget.listening.completedEpisodeCount;
    final listeningStars = widget.listening.totalStarredCount;

    final reading = widget.reading;
    final readTotal = reading?.articles.length ?? 0;
    final readDone =
        reading?.articles
            .where((item) => item.progress?.completedAt != null)
            .length ??
        0;
    final wordCount = reading?.savedWords.length ?? 0;
    final noteCount = reading?.savedAnnotations.length ?? 0;

    final practice = widget.practice;
    final submitted =
        practice?.attemptHistory
            .where((a) => a.status == AttemptStatus.submitted)
            .length ??
        0;
    final wrongActive =
        practice?.wrongEntries
            .where((e) => e.status == WrongEntryStatus.active)
            .length ??
        0;
    final objTotal =
        practice?.sectionStats.fold<int>(0, (s, x) => s + x.totalAnswered) ?? 0;
    final objCorrect =
        practice?.sectionStats.fold<int>(0, (s, x) => s + x.correctCount) ?? 0;

    switch (activeModule) {
      case _StatsModule.all:
        return [
          '精听 ${widget.episodes.length} 篇（已听完 $listeningDone）',
          if (reading != null) '阅读 $readTotal 篇（已读完 $readDone）',
          if (reading != null) '积累本 $wordCount 词 · $noteCount 笔记',
          if (practice != null) '待复习错题 $wrongActive 题',
        ];
      case _StatsModule.listening:
        return [
          '精听材料 ${widget.episodes.length} 篇',
          '覆盖系列 $seriesCount 个',
          '已听完 $listeningDone 篇',
          '难句收藏 $listeningStars 句',
          '最近更新 ${latest == null ? '—' : formatDateLabel(latest)}',
        ];
      case _StatsModule.reading:
        return [
          '阅读文章 $readTotal 篇',
          '已读完 $readDone 篇',
          '积累本生词 $wordCount 词',
          '短语与笔记 $noteCount 条',
        ];
      case _StatsModule.practice:
        return [
          '已完成提交 $submitted 次',
          '待复习错题 $wrongActive 题',
          objTotal == 0 ? '尚未提交客观题' : '累计客观题 $objCorrect / $objTotal 题',
        ];
    }
  }

  void _selectModule(_StatsModule module) {
    if (_module == module) return;
    setState(() {
      _module = module;
      _selectedMetricId = null;
      _hoveredIndex = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final availableModules = <_StatsModule>[
      _StatsModule.all,
      _StatsModule.listening,
      if (widget.reading != null) _StatsModule.reading,
      if (widget.practice != null) _StatsModule.practice,
    ];
    final activeModule = availableModules.contains(_module)
        ? _module
        : _StatsModule.all;
    final today = _dateOnly(DateTime.now());
    final days = _buildDays(today, _range.days);
    final metrics = _buildMetrics(
      activeModule: activeModule,
      days: days,
      today: today,
    );
    final activeMetric = metrics.firstWhere(
      (m) => m.id == _selectedMetricId,
      orElse: () => metrics.first,
    );
    final footerItems = _buildFooterItems(activeModule);
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    final (String? actionLabel, VoidCallback? onAction) = switch (activeModule) {
      _StatsModule.all => (null, null),
      _StatsModule.listening => ('前往精听', widget.onOpenListening),
      _StatsModule.reading => (
        widget.onOpenNotebook != null ? '查看积累本' : null,
        widget.onOpenNotebook,
      ),
      _StatsModule.practice => (
        widget.onOpenPractice != null ? '前往练习' : null,
        widget.onOpenPractice,
      ),
    };

    return Column(
      key: const ValueKey('usage-stats-panel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 顶部标题栏
        Row(
          children: [
            Icon(
              Icons.bar_chart_rounded,
              size: 18,
              color: context.palette.greenDeep,
            ),
            const SizedBox(width: 7),
            Semantics(
              header: true,
              child: Text(
                '学习统计',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: context.palette.ink,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Tooltip(
              message: '点击上方指标切换趋势图，悬停柱状图查看每日明细。',
              child: Icon(
                Icons.help_outline_rounded,
                size: 14.5,
                color: context.palette.muted,
              ),
            ),
            const Spacer(),
            if (actionLabel != null && onAction != null)
              AppButton(
                key: const ValueKey('usage-stats-action-button'),
                label: actionLabel,
                trailingIcon: Icons.arrow_forward_rounded,
                variant: AppButtonVariant.ghost,
                size: AppButtonSize.compact,
                onPressed: onAction,
              ),
          ],
        ),
        const SizedBox(height: 10),
        // 筛选工具栏（参考 CC Switch：时间范围下拉 + 分隔线 + 模块分段切换）
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            PopupMenuButton<_StatsTimeRange>(
              key: const ValueKey('usage-stats-range-button'),
              tooltip: '切换统计时间范围',
              initialValue: _range,
              onSelected: (next) {
                if (next == _range) return;
                setState(() {
                  _range = next;
                  _hoveredIndex = null;
                });
              },
              itemBuilder: (context) => [
                for (final option in _StatsTimeRange.values)
                  PopupMenuItem<_StatsTimeRange>(
                    key: ValueKey('usage-stats-range-${option.days}'),
                    value: option,
                    child: Row(
                      children: [
                        SizedBox(
                          width: 18,
                          child: option == _range
                              ? Icon(
                                  Icons.check_rounded,
                                  size: 15,
                                  color: context.palette.greenDeep,
                                )
                              : null,
                        ),
                        Text(
                          option.label,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: option == _range
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: context.palette.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              child: IgnorePointer(
                child: AppDropdownTrigger(
                  icon: Icons.calendar_today_outlined,
                  label: _range.label,
                  compact: true,
                  backgroundColor: context.palette.panel,
                ),
              ),
            ),
            Container(
              width: 1,
              height: 18,
              color: context.palette.cardBorder,
            ),
            SlidingSegmentedControl<_StatsModule>(
              value: activeModule,
              compact: true,
              options: [
                for (final mod in availableModules)
                  SegmentedOption<_StatsModule>(
                    key: ValueKey('usage-stats-module-${mod.name}'),
                    value: mod,
                    icon: mod.icon,
                    label: mod.label,
                  ),
              ],
              onChanged: _selectModule,
            ),
          ],
        ),
        const SizedBox(height: 12),
        // 一体化统计主卡片：KPI 切换栏 + 可折叠柱状图 + 底部精简汇总
        Container(
          decoration: BoxDecoration(
            color: context.palette.panel,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: context.palette.cardBorder),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _KpiTabBar(
                metrics: metrics,
                selectedId: activeMetric.id,
                onSelect: (id) {
                  setState(() {
                    _selectedMetricId = id;
                    _hoveredIndex = null;
                    if (!_chartExpanded) _chartExpanded = true;
                  });
                },
              ),
              // 分隔线 + 居中折叠按钮
              SizedBox(
                height: 20,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: context.palette.cardBorder,
                    ),
                    Semantics(
                      button: true,
                      label: _chartExpanded ? '收起趋势图' : '展开趋势图',
                      child: Material(
                        color: context.palette.panel,
                        shape: CircleBorder(
                          side: BorderSide(color: context.palette.border),
                        ),
                        child: InkWell(
                          key: const ValueKey('usage-stats-chart-toggle'),
                          customBorder: const CircleBorder(),
                          hoverColor: context.palette.hover,
                          onTap: () => setState(() {
                            _chartExpanded = !_chartExpanded;
                            _hoveredIndex = null;
                          }),
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: AnimatedRotation(
                              turns: _chartExpanded ? 0.0 : 0.5,
                              duration: disableAnimations
                                  ? Duration.zero
                                  : const Duration(milliseconds: 180),
                              child: Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 16,
                                color: context.palette.muted,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // 可折叠趋势图区域
              AnimatedSize(
                duration: disableAnimations
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: _chartExpanded
                    ? Padding(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Text(
                                  '${activeMetric.label} · 按日',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: context.palette.inkSoft,
                                  ),
                                ),
                                const Spacer(),
                                if (activeMetric.isStacked) ...[
                                  _LegendItem(
                                    color: activeMetric.primaryColor,
                                    label: activeMetric.primaryLegend,
                                  ),
                                  const SizedBox(width: 12),
                                  _LegendItem(
                                    color: activeMetric.secondaryColor!,
                                    label: activeMetric.secondaryLegend!,
                                  ),
                                  if (activeMetric.hasTertiary) ...[
                                    const SizedBox(width: 12),
                                    _LegendItem(
                                      color: activeMetric.tertiaryColor!,
                                      label: activeMetric.tertiaryLegend!,
                                    ),
                                  ],
                                ],
                              ],
                            ),
                            const SizedBox(height: 12),
                            _DailyBarChart(
                              key: ValueKey(
                                'usage-stats-chart-${activeMetric.id}-${_range.days}',
                              ),
                              metric: activeMetric,
                              rangeLabel: _range.label,
                              hoveredIndex: _hoveredIndex,
                              onHoverChanged: (idx) {
                                if (_hoveredIndex != idx) {
                                  setState(() => _hoveredIndex = idx);
                                }
                              },
                            ),
                          ],
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              // 底部汇总信息栏（保留原模块卡片的关键计数）
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: context.palette.panelTint.withValues(alpha: 0.6),
                  border: Border(
                    top: BorderSide(color: context.palette.cardBorder),
                  ),
                ),
                child: Wrap(
                  spacing: 14,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (var i = 0; i < footerItems.length; i++) ...[
                      if (i > 0)
                        Container(
                          width: 3,
                          height: 3,
                          decoration: BoxDecoration(
                            color: context.palette.muted.withValues(alpha: 0.5),
                            shape: BoxShape.circle,
                          ),
                        ),
                      Text(
                        footerItems[i],
                        style: TextStyle(
                          fontSize: 12,
                          color: context.palette.muted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _KpiTabBar extends StatelessWidget {
  const _KpiTabBar({
    required this.metrics,
    required this.selectedId,
    required this.onSelect,
  });

  final List<_MetricSpec> metrics;
  final String selectedId;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 520;
        if (wide) {
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < metrics.length; i++) ...[
                  if (i > 0)
                    VerticalDivider(
                      width: 1,
                      thickness: 1,
                      color: context.palette.cardBorder.withValues(alpha: 0.7),
                    ),
                  Expanded(
                    child: _KpiTabItem(
                      metric: metrics[i],
                      selected: metrics[i].id == selectedId,
                      onTap: () => onSelect(metrics[i].id),
                    ),
                  ),
                ],
              ],
            ),
          );
        }

        // 窄屏自动排成 2 列网格
        final rows = <Widget>[];
        for (var start = 0; start < metrics.length; start += 2) {
          final end = (start + 2).clamp(0, metrics.length);
          if (rows.isNotEmpty) {
            rows.add(
              Divider(
                height: 1,
                thickness: 1,
                color: context.palette.cardBorder.withValues(alpha: 0.7),
              ),
            );
          }
          rows.add(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _KpiTabItem(
                      metric: metrics[start],
                      selected: metrics[start].id == selectedId,
                      onTap: () => onSelect(metrics[start].id),
                    ),
                  ),
                  VerticalDivider(
                    width: 1,
                    thickness: 1,
                    color: context.palette.cardBorder.withValues(alpha: 0.7),
                  ),
                  Expanded(
                    child: start + 1 < end
                        ? _KpiTabItem(
                            metric: metrics[start + 1],
                            selected: metrics[start + 1].id == selectedId,
                            onTap: () => onSelect(metrics[start + 1].id),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          );
        }
        return Column(children: rows);
      },
    );
  }
}

class _KpiTabItem extends StatefulWidget {
  const _KpiTabItem({
    required this.metric,
    required this.selected,
    required this.onTap,
  });

  final _MetricSpec metric;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_KpiTabItem> createState() => _KpiTabItemState();
}

class _KpiTabItemState extends State<_KpiTabItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final m = widget.metric;
    final selected = widget.selected;

    return Semantics(
      button: true,
      selected: selected,
      label: '${m.label} ${m.valueText}${m.unit}',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          key: ValueKey('usage-stats-kpi-${m.id}'),
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: disableAnimations
                ? Duration.zero
                : const Duration(milliseconds: 140),
            color: selected
                ? context.palette.panelTint.withValues(alpha: 0.45)
                : (_hovered
                      ? context.palette.hover.withValues(alpha: 0.3)
                      : Colors.transparent),
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              m.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: selected
                                    ? context.palette.inkSoft
                                    : context.palette.muted,
                              ),
                            ),
                          ),
                          if (selected) ...[
                            const SizedBox(width: 6),
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: m.primaryColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Flexible(
                            child: Text(
                              m.valueText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                                height: 1.15,
                                color: context.palette.ink,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                          if (m.unit.isNotEmpty) ...[
                            const SizedBox(width: 4),
                            Text(
                              m.unit,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: context.palette.muted,
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (m.subtitle != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          m.subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: context.palette.muted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: AnimatedContainer(
                    duration: disableAnimations
                        ? Duration.zero
                        : const Duration(milliseconds: 160),
                    height: 2.5,
                    color: selected ? context.palette.ink : Colors.transparent,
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

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2.5),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(fontSize: 11.5, color: context.palette.muted),
        ),
      ],
    );
  }
}

class _DailyBarChart extends StatelessWidget {
  const _DailyBarChart({
    super.key,
    required this.metric,
    required this.rangeLabel,
    required this.hoveredIndex,
    required this.onHoverChanged,
  });

  final _MetricSpec metric;
  final String rangeLabel;
  final int? hoveredIndex;
  final ValueChanged<int?> onHoverChanged;

  static const double _chartHeight = 168;
  static const double _leftAxisWidth = 42;
  static const double _bottomAxisHeight = 22;
  static const double _topPad = 8;

  double _computeNiceMax(double rawMax, _MetricFormat format) {
    if (format == _MetricFormat.percent) return 100;
    if (rawMax <= 0) {
      return switch (format) {
        _MetricFormat.minutes => 30,
        _MetricFormat.words => 500,
        _MetricFormat.count => 4,
        _MetricFormat.percent => 100,
      };
    }
    final target = rawMax * 1.15;
    if (target <= 2) return 2;
    if (target <= 4) return 4;
    if (target <= 10) return (target / 2).ceil() * 2.0;
    final exp = math.pow(10, (math.log(target) / math.ln10).floor()).toDouble();
    final frac = target / exp;
    final niceFrac = frac <= 1.2
        ? 1.2
        : (frac <= 2 ? 2.0 : (frac <= 3 ? 3.0 : (frac <= 5 ? 5.0 : 10.0)));
    return niceFrac * exp;
  }

  String _formatAxisTick(double value, _MetricFormat format) {
    if (value <= 0) return '0';
    return switch (format) {
      _MetricFormat.minutes => '${value.round()}m',
      _MetricFormat.percent => '${value.round()}%',
      _MetricFormat.count => value.round().toString(),
      _MetricFormat.words => value >= 1000
          ? '${(value / 1000).toStringAsFixed(value >= 10000 ? 0 : 1)}k'
          : value.round().toString(),
    };
  }

  String _formatTooltipValue(double value, _MetricSpec metric) {
    return switch (metric.format) {
      _MetricFormat.minutes =>
        value <= 0
            ? '0 分钟'
            : (value < 1 ? '${(value * 60).round()} 秒' : '${value.round()} 分钟'),
      _MetricFormat.words => '${value.round()} 词',
      _MetricFormat.count =>
        metric.unit.isEmpty
            ? '${value.round()}'
            : '${value.round()} ${metric.unit}',
      _MetricFormat.percent => '${value.round()}%',
    };
  }

  String _formatDateShort(DateTime d) =>
      '${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';

  String _formatDateFull(DateTime d) {
    const weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y/$m/$day ${weekdays[d.weekday - 1]}';
  }

  int _indexAtX(double localX, double plotWidth, int count) {
    final x = localX - _leftAxisWidth;
    if (x < 0 || x >= plotWidth || count <= 0) return -1;
    final step = plotWidth / count;
    return (x / step).floor().clamp(0, count - 1);
  }

  @override
  Widget build(BuildContext context) {
    final points = metric.points;
    final rawMax = points.fold<double>(0, (m, p) => math.max(m, p.total));
    final niceMax = _computeNiceMax(rawMax, metric.format);
    final isEmpty = rawMax <= 0;

    return SizedBox(
      height: _chartHeight,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final plotWidth = math.max(1.0, width - _leftAxisWidth);
          final plotHeight = _chartHeight - _topPad - _bottomAxisHeight;
          final count = points.length;
          final validHover =
              hoveredIndex != null &&
              hoveredIndex! >= 0 &&
              hoveredIndex! < count;
          final hoveredPoint = validHover ? points[hoveredIndex!] : null;

          // 计算 X 轴刻度索引，避免标签拥挤
          final tickStep = count <= 8 ? 1 : (count <= 15 ? 2 : 5);
          final xTickIndices = <int>{};
          for (var i = 0; i < count; i += tickStep) {
            xTickIndices.add(i);
          }
          xTickIndices.add(count - 1);

          // Tooltip 定位：避免超出左右边界
          double tooltipLeft = 0;
          if (validHover && count > 0) {
            final slotWidth = plotWidth / count;
            final barCenterX = _leftAxisWidth + (hoveredIndex! + 0.5) * slotWidth;
            const tooltipWidth = 176.0;
            if (barCenterX + 14 + tooltipWidth <= width) {
              tooltipLeft = barCenterX + 14;
            } else {
              tooltipLeft = math.max(
                _leftAxisWidth + 4,
                barCenterX - 14 - tooltipWidth,
              );
            }
          }

          return MouseRegion(
            onHover: (event) {
              final idx = _indexAtX(event.localPosition.dx, plotWidth, count);
              onHoverChanged(idx >= 0 ? idx : null);
            },
            onExit: (_) => onHoverChanged(null),
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTapDown: (details) {
                final idx = _indexAtX(
                  details.localPosition.dx,
                  plotWidth,
                  count,
                );
                if (idx >= 0) {
                  onHoverChanged(hoveredIndex == idx ? null : idx);
                }
              },
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _BarChartPainter(
                        points: points,
                        maxValue: niceMax,
                        primaryColor: metric.primaryColor,
                        secondaryColor: metric.secondaryColor,
                        tertiaryColor: metric.tertiaryColor,
                        gridColor: context.palette.cardBorder,
                        hoverBandColor: context.palette.hover.withValues(alpha: 0.65),
                        axisTextColor: context.palette.muted,
                        hoveredIndex: validHover ? hoveredIndex : null,
                        leftAxisWidth: _leftAxisWidth,
                        topPad: _topPad,
                        bottomAxisHeight: _bottomAxisHeight,
                        xTickIndices: xTickIndices,
                        formatYTick: (v) => _formatAxisTick(v, metric.format),
                        formatXTick: _formatDateShort,
                      ),
                    ),
                  ),
                  if (isEmpty)
                    Positioned(
                      left: _leftAxisWidth,
                      top: _topPad,
                      width: plotWidth,
                      height: plotHeight,
                      child: Center(
                        child: Text(
                          '$rangeLabel暂无该项记录',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: context.palette.muted,
                          ),
                        ),
                      ),
                    ),
                  if (hoveredPoint != null)
                    Positioned(
                      left: tooltipLeft,
                      top: _topPad + 6,
                      child: IgnorePointer(
                        child: _ChartTooltipCard(
                          key: const ValueKey('usage-stats-tooltip'),
                          dateLabel: _formatDateFull(hoveredPoint.date),
                          metric: metric,
                          point: hoveredPoint,
                          formatValue: (v) => _formatTooltipValue(v, metric),
                        ),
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
}

class _ChartTooltipCard extends StatelessWidget {
  const _ChartTooltipCard({
    super.key,
    required this.dateLabel,
    required this.metric,
    required this.point,
    required this.formatValue,
  });

  final String dateLabel;
  final _MetricSpec metric;
  final _DailyPoint point;
  final String Function(double) formatValue;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 176,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: context.palette.panel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: context.palette.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            dateLabel,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: context.palette.ink,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 5),
          _TooltipMetricRow(
            color: metric.primaryColor,
            label: metric.primaryLegend,
            value: formatValue(point.primary),
          ),
          if (metric.isStacked) ...[
            const SizedBox(height: 3),
            _TooltipMetricRow(
              color: metric.secondaryColor!,
              label: metric.secondaryLegend!,
              value: formatValue(point.secondary),
            ),
            if (metric.hasTertiary) ...[
              const SizedBox(height: 3),
              _TooltipMetricRow(
                color: metric.tertiaryColor!,
                label: metric.tertiaryLegend!,
                value: formatValue(point.tertiary),
              ),
            ],
            const SizedBox(height: 4),
            Divider(height: 1, thickness: 1, color: context.palette.cardBorder),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '合计',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: context.palette.muted,
                  ),
                ),
                Text(
                  formatValue(point.total),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: context.palette.ink,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TooltipMetricRow extends StatelessWidget {
  const _TooltipMetricRow({
    required this.color,
    required this.label,
    required this.value,
  });

  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            style: TextStyle(fontSize: 11.5, color: context.palette.muted),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: context.palette.ink,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _BarChartPainter extends CustomPainter {
  _BarChartPainter({
    required this.points,
    required this.maxValue,
    required this.primaryColor,
    required this.secondaryColor,
    this.tertiaryColor,
    required this.gridColor,
    required this.hoverBandColor,
    required this.axisTextColor,
    required this.hoveredIndex,
    required this.leftAxisWidth,
    required this.topPad,
    required this.bottomAxisHeight,
    required this.xTickIndices,
    required this.formatYTick,
    required this.formatXTick,
  });

  final List<_DailyPoint> points;
  final double maxValue;
  final Color primaryColor;
  final Color? secondaryColor;
  final Color? tertiaryColor;
  final Color gridColor;
  final Color hoverBandColor;
  final Color axisTextColor;
  final int? hoveredIndex;
  final double leftAxisWidth;
  final double topPad;
  final double bottomAxisHeight;
  final Set<int> xTickIndices;
  final String Function(double) formatYTick;
  final String Function(DateTime) formatXTick;

  @override
  void paint(Canvas canvas, Size size) {
    final plotLeft = leftAxisWidth;
    final plotRight = size.width;
    final plotWidth = math.max(1.0, plotRight - plotLeft);
    final plotBottom = size.height - bottomAxisHeight;
    final plotHeight = math.max(1.0, plotBottom - topPad);

    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.85)
      ..strokeWidth = 1;

    final labelStyle = TextStyle(
      fontSize: 10.5,
      color: axisTextColor,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    // 3 条水平网格线与 Y 轴刻度（0 / mid / max）
    for (var i = 0; i <= 2; i++) {
      final frac = i / 2.0;
      final y = plotBottom - frac * plotHeight;
      canvas.drawLine(Offset(plotLeft, y), Offset(plotRight, y), gridPaint);

      final tp = TextPainter(
        text: TextSpan(text: formatYTick(maxValue * frac), style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(plotLeft - tp.width - 8, y - tp.height / 2));
    }

    final count = points.length;
    if (count == 0) return;

    final slotWidth = plotWidth / count;
    final barWidth = math.min(28.0, math.max(4.0, slotWidth * 0.56));
    final radius = Radius.circular(barWidth >= 10 ? 3.5 : 2.0);

    // 悬停背景高亮带
    if (hoveredIndex != null && hoveredIndex! >= 0 && hoveredIndex! < count) {
      final bandRect = Rect.fromLTWH(
        plotLeft + hoveredIndex! * slotWidth,
        topPad,
        slotWidth,
        plotHeight,
      );
      canvas.drawRect(bandRect, Paint()..color = hoverBandColor);
    }

    // 柱体绘制
    final primaryPaint = Paint()..color = primaryColor;
    final secondaryPaint = secondaryColor != null
        ? (Paint()..color = secondaryColor!)
        : null;
    final tertiaryPaint = tertiaryColor != null
        ? (Paint()..color = tertiaryColor!)
        : null;

    for (var i = 0; i < count; i++) {
      final pt = points[i];
      final cx = plotLeft + (i + 0.5) * slotWidth;
      final left = cx - barWidth / 2;

      if (pt.total <= 0) {
        // 空值保持干净基线，不画假柱体
      } else {
        final segments = <(double, Paint)>[
          if (pt.primary > 0) (pt.primary, primaryPaint),
          if (secondaryPaint != null && pt.secondary > 0)
            (pt.secondary, secondaryPaint),
          if (tertiaryPaint != null && pt.tertiary > 0)
            (pt.tertiary, tertiaryPaint),
        ];
        final totalH = math.max(
          segments.length > 1 ? 4.0 : 2.5,
          (pt.total / maxValue).clamp(0.0, 1.0) * plotHeight,
        );
        var currentBottom = plotBottom;
        for (var s = 0; s < segments.length; s++) {
          final (value, paint) = segments[s];
          final isTop = s == segments.length - 1;
          final segH = isTop
              ? (currentBottom - (plotBottom - totalH))
              : (value / pt.total) * totalH;
          if (segH <= 0) continue;
          final top = currentBottom - segH;
          if (isTop) {
            canvas.drawRRect(
              RRect.fromRectAndCorners(
                Rect.fromLTWH(left, top, barWidth, segH),
                topLeft: radius,
                topRight: radius,
              ),
              paint,
            );
          } else {
            canvas.drawRect(Rect.fromLTWH(left, top, barWidth, segH), paint);
          }
          currentBottom = top;
        }
      }

      // X 轴日期刻度
      if (xTickIndices.contains(i)) {
        final tp = TextPainter(
          text: TextSpan(text: formatXTick(pt.date), style: labelStyle),
          textDirection: TextDirection.ltr,
        )..layout();
        final xPos = (cx - tp.width / 2)
            .clamp(plotLeft - 6, plotRight - tp.width)
            .toDouble();
        tp.paint(canvas, Offset(xPos, plotBottom + 6));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BarChartPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.maxValue != maxValue ||
        oldDelegate.primaryColor != primaryColor ||
        oldDelegate.secondaryColor != secondaryColor ||
        oldDelegate.tertiaryColor != tertiaryColor ||
        oldDelegate.gridColor != gridColor ||
        oldDelegate.hoverBandColor != hoverBandColor ||
        oldDelegate.axisTextColor != axisTextColor ||
        oldDelegate.hoveredIndex != hoveredIndex ||
        oldDelegate.xTickIndices != xTickIndices;
  }
}
