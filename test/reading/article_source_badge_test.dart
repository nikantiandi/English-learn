import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart'
    hide ReadingCustomFeed;
import 'package:bilisub_studio/reading/domain/article_source.dart';
import 'package:bilisub_studio/reading/presentation/article_discover_view.dart';
import 'package:bilisub_studio/reading/presentation/widgets/article_source_badge.dart';
import 'package:bilisub_studio/reading/services/article_fetch_service.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

void main() {
  group('ArticleSourceBadgeStyle', () {
    test('所有内置精选外刊均配置了专属报头样式', () {
      for (final source in curatedArticleSources) {
        final style = curatedArticleSourceBadgeStyles[source.id];
        expect(style, isNotNull, reason: '缺少外刊报头样式: ${source.id}');
        expect(style!.monogram.trim(), isNotEmpty);
        expect(resolveArticleSourceBadgeStyle(source), same(style));
      }
      expect(
        curatedArticleSourceBadgeStyles.length,
        curatedArticleSources.length,
      );
    });

    test('deriveSourceMonogram 能稳定提取中英文刊名缩写', () {
      expect(deriveSourceMonogram('Hacker News'), 'HN');
      expect(deriveSourceMonogram('The Verge'), 'V');
      expect(deriveSourceMonogram('The New Yorker'), 'NY');
      expect(deriveSourceMonogram('《阮一峰的网络日志》'), '阮');
      expect(deriveSourceMonogram('   '), 'R');
    });

    test('自定义 RSS 源生成稳定配色与非空报头缩写', () {
      final feed = ReadingCustomFeed(
        id: 'feed-1',
        title: 'MIT Technology Review',
        feedUrl: 'https://www.technologyreview.com/feed/',
        createdAt: DateTime(2026, 12, 1),
        updatedAt: DateTime(2026, 12, 1),
      );
      final first = resolveArticleSourceBadgeStyle(feed.toArticleSource());
      final second = resolveArticleSourceBadgeStyle(feed.toArticleSource());

      expect(first.monogram, 'MT');
      expect(first.background, second.background);
      expect(first.foreground, second.foreground);
    });
  });

  group('ArticleSourceBadge widget', () {
    testWidgets('在亮色与暗色主题下无溢出渲染全部 22 家精选外刊报头', (tester) async {
      for (final themeStyle in const [
        AppThemeStyle.classic,
        AppThemeStyle.graphiteDark,
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildAppTheme(themeStyle),
            home: Scaffold(
              body: SingleChildScrollView(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final source in curatedArticleSources)
                      ArticleSourceBadge(
                        key: ValueKey('badge-${themeStyle.name}-${source.id}'),
                        source: source,
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          find.byType(ArticleSourceBadge),
          findsNWidgets(curatedArticleSources.length),
        );
        expect(find.text('FT'), findsOneWidget);
        expect(find.text('TIME'), findsOneWidget);
        expect(find.text('npr'), findsOneWidget);
        expect(find.text('WSJ'), findsOneWidget);
      }
    });

    testWidgets('发现页卡片、详情头部与自定义订阅列表均显示品牌报头徽标', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = ReadingDatabase(NativeDatabase.memory());
      final fetchService = ArticleFetchService(
        httpGet: (uri) async => const ArticleHttpResponse(
          statusCode: 200,
          contentType: 'application/rss+xml',
          body: '''<?xml version="1.0" encoding="UTF-8"?>
          <rss version="2.0"><channel><title>The Guardian</title>
          <item><title>Sample Story</title>
          <link>https://www.theguardian.com/world/sample</link>
          <description>Sample description.</description></item>
          </channel></rss>''',
        ),
      );
      final reading = ReadingController(db: db, articleFetchService: fetchService);
      addTearDown(db.close);
      addTearDown(reading.dispose);
      await reading.init();
      await reading.saveCustomFeed(
        title: 'Paul Graham Essays',
        feedUrl: 'https://paulgraham.com/rss.html',
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<ReadingController>.value(
          value: reading,
          child: MaterialApp(
            theme: buildAppTheme(),
            home: const Scaffold(body: ArticleDiscoverView()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 外刊卡片显示报头徽标，不再使用统一书本占位图标
      expect(
        find.byKey(const ValueKey('reading-source-badge-the-guardian')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('reading-source-badge-the-economist')),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.menu_book_outlined), findsNothing);

      // 自定义长期订阅同样展示报头缩写徽标
      final customFeedId = reading.customFeeds.first.id;
      final customBadge = find.byKey(
        ValueKey('reading-custom-feed-badge-$customFeedId'),
      );
      await tester.ensureVisible(customBadge);
      expect(customBadge, findsOneWidget);
      expect(
        find.descendant(of: customBadge, matching: find.text('PG')),
        findsOneWidget,
      );

      // 点击外刊进入详情页，头部显示对应报头徽标
      final guardianCard = find.byKey(
        const ValueKey('reading-source-the-guardian'),
      );
      await tester.ensureVisible(guardianCard);
      await tester.tap(guardianCard);
      await tester.pumpAndSettle();

      final detailBadge = find.byKey(
        const ValueKey('reading-source-detail-badge-the-guardian'),
      );
      expect(detailBadge, findsOneWidget);
      expect(
        find.descendant(of: detailBadge, matching: find.text('G')),
        findsOneWidget,
      );
    });
  });
}
