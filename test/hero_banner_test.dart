import 'package:english_learn_shared/daily_quotes.dart';
import 'package:bilisub_studio/services/check_in_store.dart';
import 'package:bilisub_studio/widgets/hero_banner.dart';
import 'package:bilisub_studio/widgets/mascot_art.dart';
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

  group('吉祥物台词与环境色温', () {
    test('mascotLinesFor 按点击分区、学习状态和连点彩蛋返回台词', () {
      final emptyLines = mascotLinesFor(
        zone: MascotTapZone.girl,
        phase: DayPhase.morning,
        episodeCount: 0,
        streak: 0,
        checkedToday: false,
        todaySources: const <CheckInSource>{},
      );
      expect(emptyLines, anyElement(contains('书架还是空的')));

      final streakLines = mascotLinesFor(
        zone: MascotTapZone.girl,
        phase: DayPhase.evening,
        episodeCount: 5,
        streak: 9,
        checkedToday: true,
        todaySources: const {CheckInSource.listening, CheckInSource.reading},
      );
      expect(streakLines, anyElement(contains('连续 9 天')));
      expect(streakLines, anyElement(contains('精听完成')));
      expect(streakLines, anyElement(contains('读完文章')));

      final girlEasterEgg = mascotLinesFor(
        zone: MascotTapZone.girl,
        phase: DayPhase.morning,
        episodeCount: 1,
        streak: 1,
        checkedToday: true,
        todaySources: const <CheckInSource>{},
        rapidTapCount: 4,
      );
      expect(girlEasterEgg, anyElement(contains('戳')));

      final catLines = mascotLinesFor(
        zone: MascotTapZone.cat,
        phase: DayPhase.night,
        episodeCount: 1,
        streak: 1,
        checkedToday: true,
        todaySources: const <CheckInSource>{},
      );
      expect(catLines, anyElement(contains('喵')));
      expect(catLines, anyElement(contains('夜深')));

      final catEasterEgg = mascotLinesFor(
        zone: MascotTapZone.cat,
        phase: DayPhase.morning,
        episodeCount: 1,
        streak: 1,
        checkedToday: true,
        todaySources: const <CheckInSource>{},
        rapidTapCount: 4,
      );
      expect(catEasterEgg, anyElement(contains('摸头')));
    });

    test('mascotColorFilterFor 清晨浅色保持原画，夜间与深色模式施加环境融合滤镜', () {
      expect(mascotColorFilterFor(DayPhase.morning, dark: false), isNull);
      expect(mascotColorFilterFor(DayPhase.evening, dark: false), isNotNull);
      expect(mascotColorFilterFor(DayPhase.night, dark: false), isNotNull);
      expect(mascotColorFilterFor(DayPhase.morning, dark: true), isNotNull);
      expect(mascotColorFilterFor(DayPhase.night, dark: true), isNotNull);
    });
  });

  testWidgets('吉祥物头顶不越出 HeroBanner 自身边界，且落脚在金句卡片上边缘', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: 820,
              child: HeroBanner(
                quote: const DailyQuote(
                  english: 'Hope is the thing with feathers.',
                  chinese: '希望是长着羽毛的东西。',
                  author: 'Emily Dickinson',
                  source: 'Poem 254',
                ),
                episodeCount: 2,
                streak: 4,
                checkedToday: true,
                onCheckIn: () {},
                nowOverride: DateTime(2026, 11, 20, 8, 30),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 950));

    final bannerRect = tester.getRect(find.byType(HeroBanner));
    final mascotRect = tester.getRect(
      find.byKey(const ValueKey('hero-mascot-tap')),
    );
    final quoteEnglishRect = tester.getRect(
      find.byKey(const ValueKey('daily-quote-english')),
    );

    // 顶部留有安全余量（>= 8px 供弹跳），不会被外层滚动容器裁切。
    expect(mascotRect.top, greaterThanOrEqualTo(bannerRect.top + 7.5));
    // 吉祥物脚底落在金句面板上边缘附近（位于英文金句文本上方 10~24px 处）。
    expect(quoteEnglishRect.top - mascotRect.bottom, inInclusiveRange(10, 24));

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('点击女孩、小猫分区及换一句均触发对应互动气泡', (tester) async {
    var shuffled = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 820,
              child: HeroBanner(
                quote: const DailyQuote(
                  english: 'Practice makes progress.',
                  chinese: '练习带来进步。',
                  author: 'Test',
                  source: 'Unit',
                ),
                episodeCount: 1,
                streak: 4,
                checkedToday: true,
                onCheckIn: () {},
                onShuffleQuote: () => shuffled += 1,
                nowOverride: DateTime(2026, 11, 20, 9, 0),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 950));

    final mascotFinder = find.byKey(const ValueKey('hero-mascot-tap'));
    final rect = tester.getRect(mascotFinder);

    // 点击左下角小白猫区域。
    await tester.tapAt(
      Offset(rect.left + rect.width * 0.2, rect.top + rect.height * 0.85),
    );
    await tester.pump(const Duration(milliseconds: 260));
    final catPool = mascotLinesFor(
      zone: MascotTapZone.cat,
      phase: DayPhase.morning,
      episodeCount: 1,
      streak: 4,
      checkedToday: true,
      todaySources: const <CheckInSource>{},
    );
    expect(
      catPool.any((line) => find.text(line).evaluate().isNotEmpty),
      isTrue,
    );

    // 点击换一句触发回调与吉祥物联动台词。
    await tester.tap(find.byKey(const ValueKey('daily-quote-shuffle')));
    await tester.pump(const Duration(milliseconds: 260));
    expect(shuffled, 1);
    expect(
      find.text('翻到新的一页啦。').evaluate().isNotEmpty ||
          find.text('看看这句合不合心意。').evaluate().isNotEmpty,
      isTrue,
    );

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('窄屏降级为右上角吉祥物头像徽章并可点击互动', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 520,
              child: HeroBanner(
                quote: const DailyQuote(
                  english: 'Keep going.',
                  chinese: '继续前行。',
                  author: 'Test',
                  source: 'Unit',
                ),
                episodeCount: 1,
                streak: 1,
                checkedToday: false,
                onCheckIn: () {},
                nowOverride: DateTime(2026, 11, 20, 9, 0),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 950));

    expect(find.byKey(const ValueKey('hero-mascot-tap')), findsNothing);
    final compact = find.byKey(const ValueKey('hero-mascot-compact'));
    expect(compact, findsOneWidget);
    expect(find.byType(Image), findsOneWidget);

    await tester.tap(compact);
    await tester.pump(const Duration(milliseconds: 260));
    final girlPool = mascotLinesFor(
      zone: MascotTapZone.girl,
      phase: DayPhase.morning,
      episodeCount: 1,
      streak: 1,
      checkedToday: false,
      todaySources: const <CheckInSource>{},
    );
    expect(
      girlPool.any((line) => find.text(line).evaluate().isNotEmpty),
      isTrue,
    );

    await tester.pumpWidget(const SizedBox());
  });

  group('吉祥物多姿态切换与小白猫贴纸', () {
    test('mascotPoseFor 按时段、打卡与庆祝状态返回对应姿态', () {
      expect(
        mascotPoseFor(phase: DayPhase.morning, checkedToday: false),
        MascotPose.normal,
      );
      expect(
        mascotPoseFor(phase: DayPhase.morning, checkedToday: true),
        MascotPose.cheer,
      );
      expect(
        mascotPoseFor(phase: DayPhase.night, checkedToday: false),
        MascotPose.night,
      );
      expect(
        mascotPoseFor(phase: DayPhase.night, checkedToday: true),
        MascotPose.night,
      );
      expect(
        mascotPoseFor(
          phase: DayPhase.night,
          checkedToday: true,
          celebrating: true,
        ),
        MascotPose.cheer,
      );
    });

    testWidgets('深夜显示夜间立绘，白天点击打卡切换到庆祝立绘', (tester) async {
      Finder assetImageFinder(String asset) => find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName == asset,
      );

      // 深夜态
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 820,
                child: HeroBanner(
                  quote: const DailyQuote(
                    english: 'Good night.',
                    chinese: '晚安。',
                    author: 'Test',
                    source: 'Unit',
                  ),
                  episodeCount: 1,
                  streak: 2,
                  checkedToday: false,
                  onCheckIn: () {},
                  nowOverride: DateTime(2026, 11, 20, 23, 30),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 950));
      expect(assetImageFinder(MascotAssets.night), findsOneWidget);

      // 白天未打卡 -> 默认立绘，点击打卡后立即切至庆祝立绘
      var checked = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => Center(
                child: SizedBox(
                  width: 820,
                  child: HeroBanner(
                    quote: const DailyQuote(
                      english: 'Good morning.',
                      chinese: '早安。',
                      author: 'Test',
                      source: 'Unit',
                    ),
                    episodeCount: 1,
                    streak: 2,
                    checkedToday: checked,
                    onCheckIn: () => setState(() => checked = true),
                    nowOverride: DateTime(2026, 11, 20, 9, 0),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 950));
      expect(assetImageFinder(MascotAssets.normal), findsOneWidget);

      await tester.tap(find.text('点我打卡'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(assetImageFinder(MascotAssets.cheer), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('MascotCatSticker 在有光晕和无光晕模式下都能正常渲染', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                MascotCatSticker(size: 72),
                MascotCatSticker(size: 32, showHalo: false),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(MascotCatSticker), findsNWidgets(2));
      expect(find.byType(Image), findsNWidgets(2));
    });
  });
}
