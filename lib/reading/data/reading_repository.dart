import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;
import 'package:uuid/uuid.dart';

import '../../services/offline_dictionary_service.dart';
import '../../services/word_lookup_service.dart';
import '../../source_identity.dart';
import '../data/database.dart' as db;
import 'reading_backup.dart';
import '../domain/article_difficulty.dart';
import '../domain/article_source.dart';
import '../domain/models.dart';
import '../domain/text_utils.dart';

part 'reading_articles_mixin.dart';
part 'reading_annotations_mixin.dart';
part 'reading_vocabulary_mixin.dart';
part 'reading_cache_and_feeds_mixin.dart';
part 'reading_backup_and_sync_mixin.dart';

/// 持久化在线查词缓存的有效期；超过后视为过期并惰性删除。
const Duration wordLookupCacheTtl = Duration(days: 30);

abstract class _ReadingRepositoryBase {
  _ReadingRepositoryBase(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final db.ReadingDatabase _db;
  final DateTime Function() _clock;
  static const _uuid = Uuid();

  String newId() => _uuid.v4();

  String _dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  List<String> _decodeTags(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    final trimmed = raw.trim();
    if (trimmed.startsWith('[')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is List) {
          return decoded
              .map((value) => value.toString().trim())
              .where((value) => value.isNotEmpty)
              .toList(growable: false);
        }
      } on FormatException {
        // 回退到分隔符解析，兼容旧版移动端同步的纯文本标签。
      }
    }
    return trimmed
        .split(RegExp(r'[,，;；\n]+'))
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList(growable: false);
  }

  ReadingCustomFeed _mapCustomFeed(dynamic row) => ReadingCustomFeed(
    id: row.id as String,
    title: row.title as String,
    feedUrl: row.feedUrl as String,
    siteUrl: row.siteUrl as String?,
    category: ArticleCategory.values.firstWhere(
      (category) => category.name == row.category,
      orElse: () => ArticleCategory.society,
    ),
    createdAt: DateTime.parse(row.createdAt as String),
    updatedAt: DateTime.parse(row.updatedAt as String),
  );

  ReadingDailyStats _mapDailyStats(dynamic row) => ReadingDailyStats(
    date: DateTime.parse(row.date as String),
    activeSeconds: row.activeSeconds as int,
    wordsRead: row.wordsRead as int,
    articlesCompleted: row.articlesCompleted as int,
    updatedAt: DateTime.parse(row.updatedAt as String),
  );

  ReadingArticle _mapArticle(dynamic row) => ReadingArticle(
    id: row.id as String,
    title: row.title as String,
    content: row.content as String,
    sourceType: ReadingSourceType.fromCode(row.sourceType as String),
    sourceName: row.sourceName as String?,
    author: row.author as String?,
    publishedAt: row.publishedAt == null
        ? null
        : DateTime.parse(row.publishedAt as String),
    summary: row.summary as String?,
    siteName: row.siteName as String?,
    wordCount: (row.wordCount as num?)?.toInt() ?? 0,
    difficulty: ArticleDifficultyLabel.fromCode(row.difficulty as String?),
    folder: row.folder as String?,
    tags: _decodeTags(row.tags as String?),
    createdAt: DateTime.parse(row.createdAt as String),
    updatedAt: DateTime.parse(row.updatedAt as String),
    deletedAt: row.deletedAt == null
        ? null
        : DateTime.parse(row.deletedAt as String),
  );

  ReadingArticle _mapArticleSummary(dynamic row) => ReadingArticle(
    id: row.read<String>('id')!,
    title: row.read<String>('title')!,
    content: '',
    sourceType: ReadingSourceType.fromCode(row.read<String>('sourceType')),
    sourceName: row.read<String?>('sourceName'),
    author: row.read<String?>('author'),
    publishedAt: row.read<String?>('publishedAt') == null
        ? null
        : DateTime.parse(row.read<String>('publishedAt')!),
    summary: row.read<String?>('summary'),
    siteName: row.read<String?>('siteName'),
    wordCount: row.read<int?>('wordCount') ?? 0,
    difficulty: ArticleDifficultyLabel.fromCode(
      row.read<String?>('difficulty'),
    ),
    folder: row.read<String?>('folder'),
    tags: _decodeTags(row.read<String?>('tags')),
    createdAt: DateTime.parse(row.read<String>('createdAt')!),
    updatedAt: DateTime.parse(row.read<String>('updatedAt')!),
    deletedAt: row.read<String?>('deletedAt') == null
        ? null
        : DateTime.parse(row.read<String>('deletedAt')!),
  );

  ReadingProgress? _progressFromSummaryRow(QueryRow row) {
    final paragraphIndex = row.readNullable<int>('progressParagraphIndex');
    if (paragraphIndex == null) return null;
    final completedAt = row.readNullable<String>('progressCompletedAt');
    return ReadingProgress(
      articleId: row.read<String>('id'),
      paragraphIndex: paragraphIndex,
      percent: row.read<double>('progressPercent'),
      updatedAt: DateTime.parse(row.read<String>('progressUpdatedAt')),
      completedAt: completedAt == null ? null : DateTime.parse(completedAt),
    );
  }

  ReadingProgress _mapProgress(dynamic row) => ReadingProgress(
    articleId: row.articleId as String,
    paragraphIndex: row.paragraphIndex as int,
    percent: (row.percent as num).toDouble(),
    updatedAt: DateTime.parse(row.updatedAt as String),
    completedAt: row.completedAt == null
        ? null
        : DateTime.parse(row.completedAt as String),
  );

  ReadingAnnotation _mapAnnotation(dynamic row) => ReadingAnnotation(
    id: row.id as String,
    articleId: row.articleId as String,
    paragraphIndex: row.paragraphIndex as int,
    kind: ReadingAnnotationKind.fromCode(row.kind as String),
    selectedText: row.selectedText as String?,
    note: row.note as String?,
    meaning: row.meaning as String?,
    startOffset: row.startOffset as int?,
    endOffset: row.endOffset as int?,
    createdAt: DateTime.parse(row.createdAt as String),
    updatedAt: DateTime.parse(row.updatedAt as String),
  );

  SavedWordContext _mapSavedWord(dynamic row) => SavedWordContext(
    id: row.id as String,
    articleId: row.articleId as String?,
    sourceType: SavedWordSourceType.fromCode(row.sourceType as String?),
    sourceId: row.sourceId as String?,
    sourceTitle: row.sourceTitle as String?,
    wordId: row.wordId as String?,
    lemma: row.lemma as String,
    definition: row.definition as String,
    pronunciation: row.pronunciation as String?,
    contextMeaning: row.contextMeaning as String?,
    note: row.note as String?,
    sentence: row.sentence as String,
    sentenceTranslation: row.sentenceTranslation as String?,
    paragraphIndex: row.paragraphIndex as int,
    createdAt: DateTime.parse(row.createdAt as String),
  );
}

class ReadingRepository extends _ReadingRepositoryBase
    with
        _ReadingArticlesMixin,
        _ReadingCacheAndFeedsMixin,
        _ReadingAnnotationsMixin,
        _ReadingVocabularyMixin,
        _ReadingBackupAndSyncMixin {
  ReadingRepository(super.db, {super.clock});
}
