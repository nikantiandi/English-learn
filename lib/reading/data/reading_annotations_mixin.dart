part of 'reading_repository.dart';

mixin _ReadingAnnotationsMixin
    on _ReadingRepositoryBase, _ReadingArticlesMixin {
  Future<List<ReadingAnnotation>> listAnnotations(String articleId) async {
    final rows =
        await (_db.select(_db.readingAnnotations)
              ..where((table) => table.articleId.equals(articleId))
              ..orderBy([(table) => OrderingTerm.asc(table.paragraphIndex)]))
            .get();
    return rows.map(_mapAnnotation).toList(growable: false);
  }

  Future<List<SavedAnnotationEntry>> listAllAnnotations({
    Map<String, ArticleListItem>? articlesById,
  }) async {
    final byId =
        articlesById ??
        {
          for (final item in await listArticleSummaries())
            item.article.id: item,
        };
    final rows = await (_db.select(
      _db.readingAnnotations,
    )..orderBy([(table) => OrderingTerm.desc(table.createdAt)])).get();
    return [
      for (final row in rows)
        if (row.kind != ReadingAnnotationKind.bookmark.code)
          if (byId[row.articleId] case final article?)
            SavedAnnotationEntry(
              article: article,
              annotation: _mapAnnotation(row),
            ),
    ];
  }

  Future<void> upsertAnnotation(ReadingAnnotation annotation) async {
    await _db
        .into(_db.readingAnnotations)
        .insertOnConflictUpdate(
          db.ReadingAnnotationsCompanion.insert(
            id: annotation.id,
            articleId: annotation.articleId,
            paragraphIndex: annotation.paragraphIndex,
            kind: annotation.kind.code,
            selectedText: Value(annotation.selectedText),
            note: Value(annotation.note),
            meaning: Value(annotation.meaning),
            startOffset: Value(annotation.startOffset),
            endOffset: Value(annotation.endOffset),
            createdAt: annotation.createdAt.toUtc().toIso8601String(),
            updatedAt: annotation.updatedAt.toUtc().toIso8601String(),
          ),
        );
  }

  Future<void> deleteAnnotation(String id) async {
    await (_db.delete(
      _db.readingAnnotations,
    )..where((table) => table.id.equals(id))).go();
  }
}
