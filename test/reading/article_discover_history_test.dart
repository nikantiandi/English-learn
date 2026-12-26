import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart' hide ReadingArticle;
import 'package:bilisub_studio/reading/domain/article_source.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/presentation/article_discover_view.dart';
import 'package:bilisub_studio/reading/services/article_fetch_service.dart';
import 'package:bilisub_studio/services/local_source_history_store.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('发现文章卡片标记已导入、已删除的曾导入与未导入状态', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final aeon = curatedArticleSources.firstWhere(
      (source) => source.id == 'aeon',
    );
    final service = ArticleFetchService(
      httpGet: (uri) async => const ArticleHttpResponse(
        statusCode: 200,
        contentType: 'application/rss+xml',
        body: '''<?xml version="1.0"?>
<rss version="2.0"><channel>
<title>Aeon</title><link>https://aeon.co</link>
<item>
  <title>Gatorville</title>
  <link>https://aeon.co/videos/gatorville</link>
  <description>First article already imported.</description>
  <pubDate>Thu, 24 Dec 2026 11:01:00 GMT</pubDate>
</item>
<item>
  <title>What is a non-foolish risk?</title>
  <link>https://aeon.co/essays/non-foolish-risk</link>
  <description>Second article imported then deleted.</description>
  <pubDate>Thu, 24 Dec 2026 11:00:00 GMT</pubDate>
</item>
<item>
  <title>Penny, here</title>
  <link>https://aeon.co/videos/penny-here</link>
  <description>Fresh article not imported yet.</description>
  <pubDate>Wed, 23 Dec 2026 11:01:00 GMT</pubDate>
</item>
</channel></rss>''',
      ),
    );

    final readingDb = ReadingDatabase(NativeDatabase.memory());
    final now = DateTime(2026, 12, 26, 13, 0);
    final reading = ReadingController(
      db: readingDb,
      articleFetchService: service,
      clock: () => now,
    );
    addTearDown(readingDb.close);
    addTearDown(reading.dispose);
    await reading.init();

    final gatorville = await reading.importText(
      title: 'Gatorville',
      content: 'This is a story about Lily and Bodhi in Colorado.',
      sourceType: ReadingSourceType.web,
      sourceName: 'https://aeon.co/videos/gatorville/?utm_source=rss',
    );
    final deletedArticle = await reading.importText(
      title: 'What is a non-foolish risk?',
      content: 'Everybody weighs up risks whether trivial or life changing.',
      sourceType: ReadingSourceType.web,
      sourceName: 'https://aeon.co/essays/non-foolish-risk',
    );
    await reading.deleteArticle(deletedArticle.id);
    await reading.openArticleSource(aeon);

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

    final expectedDate = formatSourceHistoryDate(now, now: now);
    expect(find.textContaining('已导入 1 篇'), findsOneWidget);
    expect(find.text('打开阅读'), findsOneWidget);
    expect(find.text('已导入 · $expectedDate'), findsOneWidget);
    expect(find.text('曾导入 · $expectedDate'), findsOneWidget);
    expect(find.text('导入阅读'), findsNWidgets(2));

    // 删除仍在库中的文章后，状态自动从「打开阅读 / 已导入」降级为「导入阅读 / 曾导入」。
    await reading.openArticle(gatorville.id);
    expect(reading.activeArticle?.id, gatorville.id);
    await reading.deleteArticle(gatorville.id);
    await tester.pumpAndSettle();

    expect(find.text('打开阅读'), findsNothing);
    expect(find.text('已导入 · $expectedDate'), findsNothing);
    expect(find.text('曾导入 · $expectedDate'), findsNWidgets(2));
    expect(find.textContaining('曾导入 2 篇'), findsOneWidget);
  });
}
