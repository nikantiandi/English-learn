import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/daily_quotes.dart';
import '../services/check_in_store.dart';
import '../services/daily_quote_service.dart';
import '../state/app_state.dart';
import '../widgets/hero_banner.dart';
import '../widgets/stats_card.dart';
import '../widgets/top_strip.dart';

class OverviewView extends StatelessWidget {
  const OverviewView({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const TopStrip(
          icon: Icons.space_dashboard_outlined,
          label: '学习总览 · 本机',
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final topPadding = constraints.maxWidth >= 784
                  ? 44.0
                  : constraints.maxWidth >= 704
                  ? 32.0
                  : 16.0;
              final verticalPadding = topPadding + 28.0;
              final minHeight = (constraints.maxHeight - verticalPadding)
                  .clamp(0.0, constraints.maxHeight)
                  .toDouble();
              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(32, topPadding, 32, 28),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: 820,
                      minHeight: minHeight,
                    ),
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _DailyQuoteCard(),
                        SizedBox(height: 20),
                        StatsCard(),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _DailyQuoteCard extends StatefulWidget {
  const _DailyQuoteCard();

  @override
  State<_DailyQuoteCard> createState() => _DailyQuoteCardState();
}

class _DailyQuoteCardState extends State<_DailyQuoteCard>
    with WidgetsBindingObserver {
  late DateTime _day;
  late DailyQuote _quote;
  Timer? _midnightTimer;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _day = _dateOnly(now);
    _quote = DailyQuoteService.forDate(now);
    WidgetsBinding.instance.addObserver(this);
    _scheduleMidnightRefresh();
  }

  DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  void _refreshForToday() {
    final now = DateTime.now();
    final today = _dateOnly(now);
    if (today == _day) return;
    setState(() {
      _day = today;
      _quote = DailyQuoteService.forDate(now);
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

  @override
  Widget build(BuildContext context) {
    final episodeCount = context.select<AppState, int>(
      (app) => app.episodes.length,
    );
    final checkInRecords = context.select<
      AppState,
      Map<DateTime, Set<CheckInSource>>
    >((app) => app.checkInRecords);
    final checkedDays = checkInRecords.keys.toSet();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    return HeroBanner(
      quote: _quote,
      episodeCount: episodeCount,
      streak: checkInStreak(checkedDays, now),
      checkedToday: checkedDays.contains(today),
      todaySources: checkInRecords[today] ?? const <CheckInSource>{},
      onCheckIn: () => context.read<AppState>().checkInToday(),
    );
  }
}
