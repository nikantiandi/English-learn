import 'package:bilisub_studio/data/daily_quotes.dart';
import 'package:bilisub_studio/widgets/hero_banner.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('dayPhaseOf', () {
    test('把一天切成五个时段', () {
      expect(dayPhaseOf(DateTime(2026, 1, 1, 4, 59)), DayPhase.night);
      expect(dayPhaseOf(DateTime(2026, 1, 1, 5)), DayPhase.morning);
      expect(dayPhaseOf(DateTime(2026, 1, 1, 10, 59)), DayPhase.morning);
      expect(dayPhaseOf(DateTime(2026, 1, 1, 11)), DayPhase.noon);
      expect(dayPhaseOf(DateTime(2026, 1, 1, 13, 59)), DayPhase.noon);
      expect(dayPhaseOf(DateTime(2026, 1, 1, 14)), DayPhase.afternoon);
      expect(dayPhaseOf(DateTime(2026, 1, 1, 17, 59)), DayPhase.afternoon);
      expect(dayPhaseOf(DateTime(2026, 1, 1, 18)), DayPhase.evening);
      expect(dayPhaseOf(DateTime(2026, 1, 1, 22, 59)), DayPhase.evening);
      expect(dayPhaseOf(DateTime(2026, 1, 1, 23)), DayPhase.night);
    });
  });

  test('每个时段都有自己的问候语', () {
    expect(greetingOf(DayPhase.morning, DateTime(2026, 11, 20)).title, '早上好');
    expect(greetingOf(DayPhase.noon, DateTime(2026, 11, 20)).title, '中午好');
    expect(greetingOf(DayPhase.afternoon, DateTime(2026, 11, 20)).title, '下午好');
    expect(greetingOf(DayPhase.evening, DateTime(2026, 11, 20)).title, '晚上好');
    expect(greetingOf(DayPhase.night, DateTime(2026, 11, 20)).title, '夜深了');
  });

  test('同一天的小句固定，跨天会轮换', () {
    final morning = greetingOf(
      DayPhase.morning,
      DateTime(2026, 11, 20, 9),
    ).hint;
    final sameDay = greetingOf(
      DayPhase.morning,
      DateTime(2026, 11, 20, 22),
    ).hint;
    expect(sameDay, morning);

    final hints = {
      for (var i = 0; i < 5; i++)
        greetingOf(DayPhase.morning, DateTime(2026, 11, 20 + i)).hint,
    };
    expect(hints.length, greaterThan(1));
  });

  test('连续打卡天数从今天或昨天往回数', () {
    final today = DateTime(2026, 11, 20);
    DateTime d(int daysAgo) => today.subtract(Duration(days: daysAgo));

    expect(checkInStreak(<DateTime>{}, today), 0);
    expect(checkInStreak(<DateTime>{d(0)}, today), 1);
    expect(checkInStreak(<DateTime>{d(1)}, today), 1);
    expect(checkInStreak(<DateTime>{d(2)}, today), 0);
    expect(checkInStreak(<DateTime>{d(0), d(1), d(2), d(4)}, today), 3);
    expect(checkInStreak(<DateTime>{d(1), d(2), d(3)}, today), 3);
  });

  testWidgets('横幅显示问候、状态并能打卡', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 760,
              child: HeroBanner(
                quote: const DailyQuote(
                  english:
                      'Nothing great was ever achieved without enthusiasm.',
                  chinese: '没有热情，就成不了大事。',
                  author: 'Ralph Waldo Emerson',
                  source: 'Circles (1841)',
                ),
                episodeCount: 3,
                streak: 2,
                checkedToday: false,
                onCheckIn: () => taps += 1,
                nowOverride: DateTime(2026, 11, 20, 20, 30),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 950));

    expect(find.byKey(const ValueKey('daily-quote-card')), findsOneWidget);
    expect(find.text('晚'), findsOneWidget);
    expect(find.text('上'), findsOneWidget);
    expect(find.text('好'), findsOneWidget);
    expect(find.text('今天还没打卡，听完一段再走？'), findsOneWidget);
    expect(find.text('3 篇精听'), findsOneWidget);
    expect(find.text('2 天连续'), findsOneWidget);

    await tester.tap(find.text('点我打卡'));
    expect(taps, 1);

    // 卸载以便停掉循环动画。
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('宽屏时吉祥物出现在卡片右上角', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 820,
              child: HeroBanner(
                quote: const DailyQuote(
                  english: 'Stay hungry, stay foolish.',
                  chinese: '求知若饥，虚心若愚。',
                  author: 'Steve Jobs',
                  source: 'Stanford (2005)',
                ),
                episodeCount: 1,
                streak: 1,
                checkedToday: true,
                onCheckIn: () {},
                nowOverride: DateTime(2026, 11, 20, 8, 10),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 950));

    expect(find.byType(Image), findsOneWidget);
    expect(find.text('早上好'), findsNothing); // 标题逐字拆开渲染
    expect(find.text('早'), findsOneWidget);
    expect(find.text('今天已打卡'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });
}
