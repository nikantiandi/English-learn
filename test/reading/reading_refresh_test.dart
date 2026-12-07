import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart'
    hide ReadingArticle, ReadingAnnotation, ReadingCustomFeed;
import 'package:bilisub_studio/reading/data/reading_repository.dart';
import 'package:bilisub_studio/reading/domain/article_source.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

class _CountingReadingRepository extends ReadingRepository {
  _CountingReadingRepository(super.db);

  int articleLoads = 0;
  int savedWordLoads = 0;
  int annotationLoads = 0;
  int customFeedLoads = 0;

  void resetCounts() {
    articleLoads = 0;
    savedWordLoads = 0;
    annotationLoads = 0;
    customFeedLoads = 0;
  }

  @override
  Future<List<ArticleListItem>> listArticleSummaries() async {
    articleLoads++;
    return super.listArticleSummaries();
  }

  @override
  Future<List<({ArticleListItem? article, SavedWordContext word})>>
  listAllSavedWords({Map<String, ArticleListItem>? articlesById}) async {
    savedWordLoads++;
    return super.listAllSavedWords(articlesById: articlesById);
  }

  @override
  Future<List<SavedAnnotationEntry>> listAllAnnotations({
    Map<String, ArticleListItem>? articlesById,
  }) async {
    annotationLoads++;
    return super.listAllAnnotations(articlesById: articlesById);
  }

  @override
  Future<List<ReadingCustomFeed>> listCustomFeeds() async {
    customFeedLoads++;
    return super.listCustomFeeds();
  }
}

void main() {
  test(
    'article mutations do not reload saved words, annotations or feeds',
    () async {
      final db = ReadingDatabase(NativeDatabase.memory());
      final repository = _CountingReadingRepository(db);
      final controller = ReadingController(db: db, repository: repository);
      addTearDown(controller.dispose);
      await controller.init();
      repository.resetCounts();

      await controller.importText(content: 'A newly imported article.');

      expect(repository.articleLoads, 1);
      expect(repository.savedWordLoads, 0);
      expect(repository.annotationLoads, 0);
      expect(repository.customFeedLoads, 0);
    },
  );

  test('custom feed mutations only reload custom feeds', () async {
    final db = ReadingDatabase(NativeDatabase.memory());
    final repository = _CountingReadingRepository(db);
    final controller = ReadingController(db: db, repository: repository);
    addTearDown(controller.dispose);
    await controller.init();
    repository.resetCounts();

    await controller.saveCustomFeed(
      title: 'Example',
      feedUrl: 'https://example.com/feed.xml',
    );

    expect(repository.articleLoads, 0);
    expect(repository.savedWordLoads, 0);
    expect(repository.annotationLoads, 0);
    expect(repository.customFeedLoads, 1);
  });
}
