import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../reading/application/reading_controller.dart';
import '../reading/domain/models.dart';
import '../services/check_in_store.dart';
import '../services/listening_progress_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'ui_primitives.dart';

class StatsCard extends StatefulWidget {
  const StatsCard({super.key});

  @override
  State<StatsCard> createState() => _StatsCardState();
}

typedef _StatsSnapshot = ({
  List<Episode> episodes,
  Map<DateTime, Set<CheckInSource>> checkInRecords,
  bool loading,
  String? error,
  int todayListenedSeconds,
  Map<String, int> dailyListeningSeconds,
});

class _StatsCardState extends State<StatsCard> with WidgetsBindingObserver {
  late DateTime _today;
  late DateTime _visibleMonth;
  DateTime? _selectedDay;
  Timer? _midnightTimer;
  List<Episode>? _cachedEpisodes;
  Map<int, int> _cachedGenerationCounts = const <int, int>{};

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _today = _dateOnly(now);
    _visibleMonth = DateTime(now.year, now.month);
    WidgetsBinding.instance.addObserver(this);
    _scheduleMidnightRefresh();
  }

  DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  void _refreshForToday() {
    final now = DateTime.now();
    final today = _dateOnly(now);
    if (today == _today) return;
    final wasShowingCurrentMonth =
        _visibleMonth.year == _today.year &&
        _visibleMonth.month == _today.month;
    setState(() {
      _today = today;
      if (wasShowingCurrentMonth) {
        _visibleMonth = DateTime(today.year, today.month);
      }
    });
  }

  void _scheduleMidnightRefresh() {
    _midnightTimer?.cancel();
    final now = DateTime.now();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    var delay = nextMidnight.difference(now);
    if (delay <= Duration.zero) {
      delay = const Duration(minutes: 1);
    }
    _midnightTimer = Timer(delay + const Duration(seconds: 1), () {
      if (!mounted) return;
      _refreshForToday();
      _scheduleMidnightRefresh();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _refreshForToday();
    _scheduleMidnightRefresh();
  }

  @override
  void dispose() {
    _midnightTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _changeMonth(int delta) {
    setState(() {
      _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month + delta);
      _selectedDay = null;
    });
  }

  void _toggleSelectedDay(DateTime day) {
    setState(() {
      if (_selectedDay == day) {
        _selectedDay = null;
      } else {
        _selectedDay = day;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final data = context.select<AppState, _StatsSnapshot>(
      (state) => (
        episodes: state.episodes,
        checkInRecords: state.checkInRecords,
        loading: state.checkInsLoading,
        error: state.checkInError,
        todayListenedSeconds: state.listeningProgress.todayListenedSeconds(
          _today,
        ),
        dailyListeningSeconds: state.listeningProgress.dailySeconds,
      ),
    );
    final readingTrend = context
        .select<ReadingController?, List<ReadingDailyStats>?>(
          (c) => c?.readingTrend,
        );
    final checkInRecords = data.checkInRecords;
    final checkedDays = checkInRecords.keys.toSet();
    final checkedToday = checkedDays.contains(_today);
    final todaySources = checkInRecords[_today] ?? const <CheckInSource>{};
    final isCurrentMonth =
        _visibleMonth.year == _today.year &&
        _visibleMonth.month == _today.month;
    final monthCheckIns = checkedDays
        .where(
          (date) =>
              date.year == _visibleMonth.year &&
              date.month == _visibleMonth.month,
        )
        .length;
    final streak = _currentStreak(checkedDays, _today);
    final generationCounts = _generationCountsCached(data.episodes);
    final cells = _monthCells(_visibleMonth);
    final weekCount = cells.length ~/ 7;

    Widget buildCalendarColumn() {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final titleGroup = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      '学习记录',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: context.palette.ink,
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _summaryLabel(
                      isCurrentMonth,
                      monthCheckIns,
                      streak,
                      checkedDays.isEmpty,
                    ),
                    maxLines: 1,
                    style: TextStyle(fontSize: 12, color: context.palette.muted),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              );
              final controls = <Widget>[
                if (!isCurrentMonth)
                  AppButton(
                    key: const ValueKey('calendar-back-today'),
                    label: '本月',
                    variant: AppButtonVariant.ghost,
                    size: AppButtonSize.compact,
                    foregroundColor: context.palette.greenDeep,
                    onPressed: () {
                      setState(() {
                        _visibleMonth = DateTime(_today.year, _today.month);
                        _selectedDay = null;
                      });
                    },
                  ),
                _MonthStepper(
                  month: _visibleMonth,
                  onPrevious: () => _changeMonth(-1),
                  onNext: () => _changeMonth(1),
                ),
                _CheckInButton(
                  loading: data.loading,
                  checked: checkedToday,
                  todaySources: todaySources,
                  onPressed: () => unawaited(app.checkInToday()),
                ),
              ];

              if (constraints.maxWidth >= 460) {
                return Row(
                  children: [
                    Expanded(child: titleGroup),
                    const SizedBox(width: 10),
                    for (var i = 0; i < controls.length; i++) ...[
                      if (i > 0)
                        SizedBox(width: !isCurrentMonth && i == 1 ? 4 : 8),
                      controls[i],
                    ],
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  titleGroup,
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: controls,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 11),
          const _WeekdayHeader(),
          const SizedBox(height: 3),
          for (var week = 0; week < weekCount; week++)
            Row(
              children: [
                for (var day = 0; day < 7; day++)
                  Expanded(
                    child: _CalendarDay(
                      date: cells[week * 7 + day],
                      today: _today,
                      selected:
                          _selectedDay != null &&
                          cells[week * 7 + day] == _selectedDay,
                      checkInRecords: checkInRecords,
                      generationCounts: generationCounts,
                      onSelect: _toggleSelectedDay,
                    ),
                  ),
              ],
            ),
          if (_selectedDay != null) ...[
            const SizedBox(height: 8),
            _SelectedDayDetailStrip(
              date: _selectedDay!,
              sources: checkInRecords[_selectedDay!],
              generationCount: generationCounts[_dayKey(_selectedDay!)] ?? 0,
              listenedSeconds:
                  data.dailyListeningSeconds[listeningDayKey(_selectedDay!)] ??
                  0,
              onClose: () => setState(() => _selectedDay = null),
            ),
          ],
          const SizedBox(height: 8),
          _AutoCheckInStatusStrip(
            checkedToday: checkedToday,
            todaySources: todaySources,
            todayListenedSeconds: data.todayListenedSeconds,
          ),
          const SizedBox(height: 7),
          Row(
            children: [
              Expanded(
                child: Text(
                  _footerSummary(
                    data.episodes.length,
                    data.todayListenedSeconds,
                  ),
                  maxLines: 1,
                  style: TextStyle(fontSize: 12, color: context.palette.muted),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              const _LegendMark(filled: true, label: '已打卡'),
              const SizedBox(width: 12),
              const _LegendDot(label: '有精听生成'),
            ],
          ),
          if (data.error != null) ...[
            const SizedBox(height: 6),
            Text(
              data.error!,
              style: TextStyle(fontSize: 12, color: context.palette.danger),
            ),
          ],
        ],
      );
    }

    return RepaintBoundary(
      child: Container(
        key: const ValueKey('learning-record-card'),
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
        decoration: BoxDecoration(
          color: context.palette.panel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: context.palette.cardBorder),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final twoColumn =
                constraints.maxWidth >= 820 && readingTrend != null;
            if (twoColumn) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 6, child: buildCalendarColumn()),
                  const SizedBox(width: 20),
                  Expanded(
                    flex: 5,
                    child: Container(
                      padding: const EdgeInsets.only(left: 20),
                      decoration: BoxDecoration(
                        border: Border(
                          left: BorderSide(color: context.palette.cardBorder),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _ListeningTrendSection(
                            dailySeconds: data.dailyListeningSeconds,
                            today: _today,
                          ),
                          _ReadingTrendSection(
                            allDays: readingTrend,
                            today: _today,
                            compactTop: true,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                buildCalendarColumn(),
                const SizedBox(height: 14),
                _ListeningTrendSection(
                  dailySeconds: data.dailyListeningSeconds,
                  today: _today,
                ),
                if (readingTrend != null)
                  _ReadingTrendSection(
                    allDays: readingTrend,
                    today: _today,
                    compactTop: true,
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Map<int, int> _generationCountsCached(List<Episode> episodes) {
    if (identical(_cachedEpisodes, episodes)) {
      return _cachedGenerationCounts;
    }
    _cachedEpisodes = episodes;
    _cachedGenerationCounts = _generationCounts(episodes);
    return _cachedGenerationCounts;
  }

  String _footerSummary(int episodeCount, int todaySeconds) {
    final base = episodeCount == 0 ? '还没有精听生成记录' : '共 $episodeCount 次精听生成';
    if (todaySeconds <= 0) return base;
    final minutes = todaySeconds ~/ 60;
    final listenedLabel = minutes > 0 ? '$minutes 分钟' : '$todaySeconds 秒';
    return '$base · 今日精听 $listenedLabel';
  }

  String _summaryLabel(
    bool currentMonth,
    int count,
    int streak,
    bool noCheckIns,
  ) {
    if (noCheckIns) return '还没有打卡记录';
    final prefix = currentMonth ? '本月' : '该月';
    return '$prefix打卡 $count 天 · 连续 $streak 天';
  }

  int _currentStreak(Set<DateTime> days, DateTime today) {
    var cursor = days.contains(today)
        ? today
        : DateTime(today.year, today.month, today.day - 1);
    var count = 0;
    while (days.contains(cursor)) {
      count++;
      cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
    }
    return count;
  }

  Map<int, int> _generationCounts(List<Episode> episodes) {
    final counts = <int, int>{};
    for (final episode in episodes) {
      final key = _dayKey(episode.updatedAt);
      counts[key] = (counts[key] ?? 0) + 1;
    }
    return counts;
  }

  int _dayKey(DateTime date) => date.year * 10000 + date.month * 100 + date.day;

  List<DateTime?> _monthCells(DateTime month) {
    final first = DateTime(month.year, month.month, 1);
    final leading = first.weekday - 1;
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final totalCells = ((leading + daysInMonth + 6) ~/ 7) * 7;
    final cells = <DateTime?>[
      for (var i = 0; i < leading; i++) null,
      for (var day = 1; day <= daysInMonth; day++)
        DateTime(month.year, month.month, day),
    ];
    while (cells.length < totalCells) {
      cells.add(null);
    }
    return cells;
  }
}

class _ListeningTrendSection extends StatefulWidget {
  const _ListeningTrendSection({
    required this.dailySeconds,
    required this.today,
  });

  final Map<String, int> dailySeconds;
  final DateTime today;

  @override
  State<_ListeningTrendSection> createState() => _ListeningTrendSectionState();
}

class _ListeningTrendSectionState extends State<_ListeningTrendSection> {
  int _range = 7;

  String _formatDate(DateTime date) =>
      '${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}';

  String _formatDuration(int seconds) {
    final minutes = seconds ~/ 60;
    return minutes > 0 ? '$minutes 分钟' : '$seconds 秒';
  }

  @override
  Widget build(BuildContext context) {
    final days = List<({DateTime date, int seconds})>.generate(_range, (index) {
      final target = DateTime(
        widget.today.year,
        widget.today.month,
        widget.today.day - (_range - 1 - index),
      );
      return (
        date: target,
        seconds: widget.dailySeconds[listeningDayKey(target)] ?? 0,
      );
    });
    final todaySeconds = days.last.seconds;
    final totalSeconds = days.fold<int>(0, (sum, day) => sum + day.seconds);
    final maxSeconds = days.fold<int>(
      0,
      (sum, day) => math.max(sum, day.seconds),
    );

    return Column(
      key: const ValueKey('listening-trend-card'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Semantics(
              header: true,
              child: Text(
                '精听趋势',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: context.palette.ink,
                ),
              ),
            ),
            const Spacer(),
            AppChoiceChip(
              key: const ValueKey('listening-trend-7'),
              label: '近 7 天',
              compact: true,
              selected: _range == 7,
              onTap: () => setState(() => _range = 7),
            ),
            const SizedBox(width: 6),
            AppChoiceChip(
              key: const ValueKey('listening-trend-30'),
              label: '近 30 天',
              compact: true,
              selected: _range == 30,
              onTap: () => setState(() => _range = 30),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 16,
          runSpacing: 4,
          children: [
            Text(
              '今日 ${_formatDuration(todaySeconds)}',
              style: TextStyle(
                fontSize: 12,
                color: context.palette.inkSoft,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            Text(
              '近 $_range 天 ${_formatDuration(totalSeconds)}',
              style: TextStyle(
                fontSize: 12,
                color: context.palette.inkSoft,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 54,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final day in days)
                Expanded(
                  child: Tooltip(
                    message:
                        '${_formatDate(day.date)} · 精听 ${_formatDuration(day.seconds)}',
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1),
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Container(
                          height: maxSeconds <= 0
                              ? 2
                              : math.max(2.0, day.seconds / maxSeconds * 50),
                          decoration: BoxDecoration(
                            color: context.palette.accent,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(2),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 3),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              _formatDate(days.first.date),
              style: TextStyle(fontSize: 11, color: context.palette.muted),
            ),
            Text(
              _formatDate(days.last.date),
              style: TextStyle(fontSize: 11, color: context.palette.muted),
            ),
          ],
        ),
      ],
    );
  }
}

enum _ReadingTrendMetric { minutes, words }

class _ReadingTrendSection extends StatefulWidget {
  const _ReadingTrendSection({
    required this.allDays,
    required this.today,
    this.compactTop = false,
  });

  final List<ReadingDailyStats> allDays;
  final DateTime today;
  final bool compactTop;

  @override
  State<_ReadingTrendSection> createState() => _ReadingTrendSectionState();
}

class _ReadingTrendSectionState extends State<_ReadingTrendSection> {
  int _range = 7;
  _ReadingTrendMetric _metric = _ReadingTrendMetric.minutes;

  String _formatDate(DateTime date) =>
      '${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}';

  String _formatDuration(int seconds) {
    final minutes = seconds ~/ 60;
    return minutes > 0 ? '$minutes 分钟' : '$seconds 秒';
  }

  @override
  Widget build(BuildContext context) {
    final allDays = widget.allDays;
    final days = List<ReadingDailyStats>.generate(_range, (index) {
      final target = DateTime(
        widget.today.year,
        widget.today.month,
        widget.today.day - (_range - 1 - index),
      );
      for (final day in allDays) {
        if (day.date.year == target.year &&
            day.date.month == target.month &&
            day.date.day == target.day) {
          return day;
        }
      }
      return ReadingDailyStats(date: target);
    });
    final today = days.last;
    final totalSeconds = days.fold<int>(
      0,
      (sum, day) => sum + day.activeSeconds,
    );
    final totalWords = days.fold<int>(0, (sum, day) => sum + day.wordsRead);
    final values = [
      for (final day in days)
        _metric == _ReadingTrendMetric.minutes
            ? day.activeSeconds.toDouble()
            : day.wordsRead.toDouble(),
    ];
    final maxValue = values.fold<double>(
      0,
      (sum, value) => math.max(sum, value),
    );
    final barColor = _metric == _ReadingTrendMetric.minutes
        ? context.palette.green
        : context.palette.starActive;

    return Container(
      key: const ValueKey('reading-trend-card'),
      margin: EdgeInsets.only(top: widget.compactTop ? 12 : 14),
      padding: EdgeInsets.only(top: widget.compactTop ? 12 : 13),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: context.palette.cardBorder)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Semantics(
                    header: true,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Text(
                        '阅读趋势',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: context.palette.ink,
                        ),
                      ),
                    ),
                  ),
                  AppChoiceChip(
                    key: const ValueKey('reading-trend-minutes'),
                    label: '时长',
                    compact: true,
                    selected: _metric == _ReadingTrendMetric.minutes,
                    onTap: () =>
                        setState(() => _metric = _ReadingTrendMetric.minutes),
                  ),
                  AppChoiceChip(
                    key: const ValueKey('reading-trend-words'),
                    label: '词数',
                    compact: true,
                    selected: _metric == _ReadingTrendMetric.words,
                    onTap: () =>
                        setState(() => _metric = _ReadingTrendMetric.words),
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AppChoiceChip(
                    key: const ValueKey('reading-trend-7'),
                    label: '近 7 天',
                    compact: true,
                    selected: _range == 7,
                    onTap: () => setState(() => _range = 7),
                  ),
                  AppChoiceChip(
                    key: const ValueKey('reading-trend-30'),
                    label: '近 30 天',
                    compact: true,
                    selected: _range == 30,
                    onTap: () => setState(() => _range = 30),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 18,
            runSpacing: 6,
            children: [
              Text(
                '今日 ${_formatDuration(today.activeSeconds)} · ${today.wordsRead} 词',
                key: const ValueKey('reading-trend-today'),
                style: TextStyle(
                  fontSize: 12,
                  color: context.palette.inkSoft,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                '近 $_range 天 ${_formatDuration(totalSeconds)} · $totalWords 词',
                key: const ValueKey('reading-trend-total'),
                style: TextStyle(
                  fontSize: 12,
                  color: context.palette.inkSoft,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            key: ValueKey('reading-trend-chart-${_metric.name}'),
            height: 58,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < days.length; i++)
                  Expanded(
                    child: Tooltip(
                      message:
                          '${_formatDate(days[i].date)} · ${_formatDuration(days[i].activeSeconds)} · ${days[i].wordsRead} 词',
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 1),
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: Container(
                            height: maxValue <= 0
                                ? 2
                                : math.max(2.0, values[i] / maxValue * 54),
                            decoration: BoxDecoration(
                              color: barColor,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(2),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 3),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _formatDate(days.first.date),
                style: TextStyle(fontSize: 11, color: context.palette.muted),
              ),
              Text(
                _formatDate(days.last.date),
                style: TextStyle(fontSize: 11, color: context.palette.muted),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CheckInButton extends StatelessWidget {
  const _CheckInButton({
    required this.loading,
    required this.checked,
    required this.todaySources,
    required this.onPressed,
  });

  final bool loading;
  final bool checked;
  final Set<CheckInSource> todaySources;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final label = loading
        ? '读取中'
        : checked
        ? '今日已打卡'
        : '今日打卡';
    final sourceSummary = formatCheckInSources(todaySources);
    final tooltip = loading
        ? '正在读取打卡记录'
        : checked
        ? (sourceSummary.isEmpty ? '今日已打卡' : '今日已打卡 · $sourceSummary')
        : '手动补打今天（精听满 10 分钟、完成文本阅读或提交 1 次练习会自动打卡）';
    return SizedBox(
      width: 118,
      child: AppButton(
        key: const ValueKey('daily-check-in-button'),
        label: label,
        icon: loading
            ? null
            : (checked
                  ? Icons.check_circle_rounded
                  : Icons.check_circle_outline),
        variant: AppButtonVariant.primary,
        size: AppButtonSize.compact,
        loading: loading,
        expand: true,
        tooltip: tooltip,
        foregroundColor: checked ? context.palette.ink : null,
        backgroundColor: checked ? context.palette.greenSoft : null,
        borderColor: checked ? context.palette.greenBorder : null,
        onPressed: loading || checked ? null : onPressed,
      ),
    );
  }
}

class _AutoCheckInStatusStrip extends StatelessWidget {
  const _AutoCheckInStatusStrip({
    required this.checkedToday,
    required this.todaySources,
    required this.todayListenedSeconds,
  });

  final bool checkedToday;
  final Set<CheckInSource> todaySources;
  final int todayListenedSeconds;

  @override
  Widget build(BuildContext context) {
    final sourceSummary = formatCheckInSources(todaySources);
    final targetMinutes = autoCheckInListeningSeconds ~/ 60;
    final String text;
    if (checkedToday) {
      text = sourceSummary.isEmpty
          ? '今日已打卡 · 继续学习也会同步记录来源'
          : '今日已打卡 · 来源：$sourceSummary';
    } else if (todayListenedSeconds > 0 &&
        todayListenedSeconds < autoCheckInListeningSeconds) {
      final listenedText = todayListenedSeconds >= 60
          ? '${todayListenedSeconds ~/ 60}/$targetMinutes 分钟'
          : '$todayListenedSeconds 秒/$targetMinutes 分钟';
      text = '自动打卡：精听 $listenedText · 或完成文本阅读 / 提交 1 次练习';
    } else {
      text = '自动打卡：精听满 $targetMinutes 分钟、完成文本阅读或提交 1 次练习自动点亮';
    }

    return Container(
      key: const ValueKey('auto-check-in-status'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: checkedToday ? context.palette.greenSoft : context.palette.panelTint,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: checkedToday ? context.palette.greenBorder : context.palette.cardBorder,
        ),
      ),
      child: Row(
        children: [
          Icon(
            checkedToday
                ? Icons.verified_outlined
                : Icons.auto_awesome_outlined,
            size: 13,
            color: checkedToday ? context.palette.greenDeep : context.palette.muted,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              style: TextStyle(
                fontSize: 12,
                color: checkedToday ? context.palette.greenDeep : context.palette.inkSoft,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _MonthStepper extends StatelessWidget {
  const _MonthStepper({
    required this.month,
    required this.onPrevious,
    required this.onNext,
  });

  final DateTime month;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _MonthArrow(
          key: const ValueKey('calendar-prev-month'),
          icon: Icons.chevron_left,
          tooltip: '上个月',
          onTap: onPrevious,
        ),
        SizedBox(
          width: 90,
          child: Text(
            '${month.year} 年 ${month.month} 月',
            key: const ValueKey('calendar-month-label'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: context.palette.inkSoft,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
        _MonthArrow(
          key: const ValueKey('calendar-next-month'),
          icon: Icons.chevron_right,
          tooltip: '下个月',
          onTap: onNext,
        ),
      ],
    );
  }
}

class _MonthArrow extends StatelessWidget {
  const _MonthArrow({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppIconButton(
      icon: icon,
      tooltip: tooltip,
      size: AppControlSizes.iconButtonCompact,
      iconSize: 16,
      iconColor: context.palette.inkSoft,
      onPressed: onTap,
    );
  }
}

class _WeekdayHeader extends StatelessWidget {
  const _WeekdayHeader();

  @override
  Widget build(BuildContext context) {
    const labels = ['一', '二', '三', '四', '五', '六', '日'];
    return Row(
      children: [
        for (final label in labels)
          Expanded(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: context.palette.muted),
            ),
          ),
      ],
    );
  }
}

class _CalendarDay extends StatelessWidget {
  const _CalendarDay({
    required this.date,
    required this.today,
    required this.selected,
    required this.checkInRecords,
    required this.generationCounts,
    required this.onSelect,
  });

  final DateTime? date;
  final DateTime today;
  final bool selected;
  final Map<DateTime, Set<CheckInSource>> checkInRecords;
  final Map<int, int> generationCounts;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final value = date;
    if (value == null) {
      return const SizedBox(height: 30);
    }

    final sources = checkInRecords[value];
    final checked = sources != null;
    final sourceSummary = sources == null ? '' : formatCheckInSources(sources);
    final isToday =
        value.year == today.year &&
        value.month == today.month &&
        value.day == today.day;
    final isFuture = value.isAfter(today);
    final generationCount =
        generationCounts[value.year * 10000 + value.month * 100 + value.day] ??
        0;
    final backgroundColor = checked
        ? context.palette.green
        : isToday
        ? context.palette.greenSoft
        : isFuture
        ? context.palette.panelTint.withValues(alpha: 0.45)
        : context.palette.panelTint;
    final foregroundColor = checked
        ? context.palette.onAccent
        : isFuture
        ? context.palette.muted.withValues(alpha: 0.55)
        : isToday
        ? context.palette.greenDeep
        : context.palette.inkSoft;

    final tooltip = <String>[
      '${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}',
      if (checked) sourceSummary.isEmpty ? '已打卡' : '已打卡（$sourceSummary）',
      if (generationCount > 0) '精听生成 $generationCount 次',
    ].join(' · ');

    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 350),
      child: GestureDetector(
        onTap: isFuture ? null : () => onSelect(value),
        child: MouseRegion(
          cursor: isFuture
              ? SystemMouseCursors.basic
              : SystemMouseCursors.click,
          child: Container(
            key: ValueKey(
              'calendar-day-${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}',
            ),
            height: 30,
            margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: BorderRadius.circular(7),
              border: selected
                  ? Border.all(color: context.palette.focusRing, width: 1.6)
                  : isToday
                  ? Border.all(
                      color: checked ? context.palette.onAccent : context.palette.greenDeep,
                      width: 1.2,
                    )
                  : null,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Text(
                  '${value.day}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: checked || isToday
                        ? FontWeight.w600
                        : FontWeight.w400,
                    color: foregroundColor,
                  ),
                ),
                if (generationCount > 0)
                  Positioned(
                    bottom: 4,
                    child: Container(
                      width: 4,
                      height: 4,
                      decoration: BoxDecoration(
                        color: checked ? context.palette.onAccent : context.palette.green,
                        shape: BoxShape.circle,
                      ),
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

class _SelectedDayDetailStrip extends StatelessWidget {
  const _SelectedDayDetailStrip({
    required this.date,
    required this.sources,
    required this.generationCount,
    required this.listenedSeconds,
    required this.onClose,
  });

  final DateTime date;
  final Set<CheckInSource>? sources;
  final int generationCount;
  final int listenedSeconds;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final dateLabel =
        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    final parts = <String>[dateLabel];
    if (sources != null) {
      final summary = formatCheckInSources(sources!);
      parts.add(summary.isEmpty ? '已打卡' : '已打卡（$summary）');
    } else {
      parts.add('未打卡');
    }
    if (listenedSeconds > 0) {
      final minutes = listenedSeconds ~/ 60;
      parts.add(minutes > 0 ? '精听 $minutes 分钟' : '精听 $listenedSeconds 秒');
    }
    if (generationCount > 0) {
      parts.add('生成 $generationCount 篇');
    }

    return Container(
      key: const ValueKey('calendar-selected-day-detail'),
      padding: const EdgeInsets.fromLTRB(10, 5, 6, 5),
      decoration: BoxDecoration(
        color: context.palette.panelTint,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: context.palette.border),
      ),
      child: Row(
        children: [
          Icon(Icons.event_note_outlined, size: 13.5, color: context.palette.inkSoft),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              parts.join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: context.palette.inkSoft),
            ),
          ),
          AppIconButton(
            icon: Icons.close,
            size: 24,
            iconSize: 13,
            tooltip: '关闭日期详情',
            color: context.palette.muted,
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}

class _LegendMark extends StatelessWidget {
  const _LegendMark({required this.filled, required this.label});

  final bool filled;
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
            color: filled ? context.palette.green : context.palette.panel,
            borderRadius: BorderRadius.circular(2),
            border: Border.all(
              color: filled ? context.palette.green : context.palette.cardBorder,
            ),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(fontSize: 11, color: context.palette.muted),
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 5,
          height: 5,
          decoration: BoxDecoration(
            color: context.palette.green,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(fontSize: 11, color: context.palette.muted),
        ),
      ],
    );
  }
}
