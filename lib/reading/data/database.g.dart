// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $ReadingArticlesTable extends ReadingArticles
    with TableInfo<$ReadingArticlesTable, ReadingArticle> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReadingArticlesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _contentMeta = const VerificationMeta(
    'content',
  );
  @override
  late final GeneratedColumn<String> content = GeneratedColumn<String>(
    'content',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceTypeMeta = const VerificationMeta(
    'sourceType',
  );
  @override
  late final GeneratedColumn<String> sourceType = GeneratedColumn<String>(
    'source_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceNameMeta = const VerificationMeta(
    'sourceName',
  );
  @override
  late final GeneratedColumn<String> sourceName = GeneratedColumn<String>(
    'source_name',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _authorMeta = const VerificationMeta('author');
  @override
  late final GeneratedColumn<String> author = GeneratedColumn<String>(
    'author',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _publishedAtMeta = const VerificationMeta(
    'publishedAt',
  );
  @override
  late final GeneratedColumn<String> publishedAt = GeneratedColumn<String>(
    'published_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _summaryMeta = const VerificationMeta(
    'summary',
  );
  @override
  late final GeneratedColumn<String> summary = GeneratedColumn<String>(
    'summary',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _siteNameMeta = const VerificationMeta(
    'siteName',
  );
  @override
  late final GeneratedColumn<String> siteName = GeneratedColumn<String>(
    'site_name',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _wordCountMeta = const VerificationMeta(
    'wordCount',
  );
  @override
  late final GeneratedColumn<int> wordCount = GeneratedColumn<int>(
    'word_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _difficultyMeta = const VerificationMeta(
    'difficulty',
  );
  @override
  late final GeneratedColumn<String> difficulty = GeneratedColumn<String>(
    'difficulty',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _folderMeta = const VerificationMeta('folder');
  @override
  late final GeneratedColumn<String> folder = GeneratedColumn<String>(
    'folder',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _tagsMeta = const VerificationMeta('tags');
  @override
  late final GeneratedColumn<String> tags = GeneratedColumn<String>(
    'tags',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<String> createdAt = GeneratedColumn<String>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<String> updatedAt = GeneratedColumn<String>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<String> deletedAt = GeneratedColumn<String>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    title,
    content,
    sourceType,
    sourceName,
    author,
    publishedAt,
    summary,
    siteName,
    wordCount,
    difficulty,
    folder,
    tags,
    createdAt,
    updatedAt,
    deletedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'reading_articles';
  @override
  VerificationContext validateIntegrity(
    Insertable<ReadingArticle> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('content')) {
      context.handle(
        _contentMeta,
        content.isAcceptableOrUnknown(data['content']!, _contentMeta),
      );
    } else if (isInserting) {
      context.missing(_contentMeta);
    }
    if (data.containsKey('source_type')) {
      context.handle(
        _sourceTypeMeta,
        sourceType.isAcceptableOrUnknown(data['source_type']!, _sourceTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceTypeMeta);
    }
    if (data.containsKey('source_name')) {
      context.handle(
        _sourceNameMeta,
        sourceName.isAcceptableOrUnknown(data['source_name']!, _sourceNameMeta),
      );
    }
    if (data.containsKey('author')) {
      context.handle(
        _authorMeta,
        author.isAcceptableOrUnknown(data['author']!, _authorMeta),
      );
    }
    if (data.containsKey('published_at')) {
      context.handle(
        _publishedAtMeta,
        publishedAt.isAcceptableOrUnknown(
          data['published_at']!,
          _publishedAtMeta,
        ),
      );
    }
    if (data.containsKey('summary')) {
      context.handle(
        _summaryMeta,
        summary.isAcceptableOrUnknown(data['summary']!, _summaryMeta),
      );
    }
    if (data.containsKey('site_name')) {
      context.handle(
        _siteNameMeta,
        siteName.isAcceptableOrUnknown(data['site_name']!, _siteNameMeta),
      );
    }
    if (data.containsKey('word_count')) {
      context.handle(
        _wordCountMeta,
        wordCount.isAcceptableOrUnknown(data['word_count']!, _wordCountMeta),
      );
    }
    if (data.containsKey('difficulty')) {
      context.handle(
        _difficultyMeta,
        difficulty.isAcceptableOrUnknown(data['difficulty']!, _difficultyMeta),
      );
    }
    if (data.containsKey('folder')) {
      context.handle(
        _folderMeta,
        folder.isAcceptableOrUnknown(data['folder']!, _folderMeta),
      );
    }
    if (data.containsKey('tags')) {
      context.handle(
        _tagsMeta,
        tags.isAcceptableOrUnknown(data['tags']!, _tagsMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ReadingArticle map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReadingArticle(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      content: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content'],
      )!,
      sourceType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_type'],
      )!,
      sourceName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_name'],
      ),
      author: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}author'],
      ),
      publishedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}published_at'],
      ),
      summary: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}summary'],
      ),
      siteName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}site_name'],
      ),
      wordCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}word_count'],
      )!,
      difficulty: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}difficulty'],
      ),
      folder: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}folder'],
      ),
      tags: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tags'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}deleted_at'],
      ),
    );
  }

  @override
  $ReadingArticlesTable createAlias(String alias) {
    return $ReadingArticlesTable(attachedDatabase, alias);
  }
}

class ReadingArticle extends DataClass implements Insertable<ReadingArticle> {
  final String id;
  final String title;
  final String content;
  final String sourceType;
  final String? sourceName;
  final String? author;
  final String? publishedAt;
  final String? summary;
  final String? siteName;
  final int wordCount;
  final String? difficulty;
  final String? folder;
  final String? tags;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  const ReadingArticle({
    required this.id,
    required this.title,
    required this.content,
    required this.sourceType,
    this.sourceName,
    this.author,
    this.publishedAt,
    this.summary,
    this.siteName,
    required this.wordCount,
    this.difficulty,
    this.folder,
    this.tags,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['title'] = Variable<String>(title);
    map['content'] = Variable<String>(content);
    map['source_type'] = Variable<String>(sourceType);
    if (!nullToAbsent || sourceName != null) {
      map['source_name'] = Variable<String>(sourceName);
    }
    if (!nullToAbsent || author != null) {
      map['author'] = Variable<String>(author);
    }
    if (!nullToAbsent || publishedAt != null) {
      map['published_at'] = Variable<String>(publishedAt);
    }
    if (!nullToAbsent || summary != null) {
      map['summary'] = Variable<String>(summary);
    }
    if (!nullToAbsent || siteName != null) {
      map['site_name'] = Variable<String>(siteName);
    }
    map['word_count'] = Variable<int>(wordCount);
    if (!nullToAbsent || difficulty != null) {
      map['difficulty'] = Variable<String>(difficulty);
    }
    if (!nullToAbsent || folder != null) {
      map['folder'] = Variable<String>(folder);
    }
    if (!nullToAbsent || tags != null) {
      map['tags'] = Variable<String>(tags);
    }
    map['created_at'] = Variable<String>(createdAt);
    map['updated_at'] = Variable<String>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<String>(deletedAt);
    }
    return map;
  }

  ReadingArticlesCompanion toCompanion(bool nullToAbsent) {
    return ReadingArticlesCompanion(
      id: Value(id),
      title: Value(title),
      content: Value(content),
      sourceType: Value(sourceType),
      sourceName: sourceName == null && nullToAbsent
          ? const Value.absent()
          : Value(sourceName),
      author: author == null && nullToAbsent
          ? const Value.absent()
          : Value(author),
      publishedAt: publishedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(publishedAt),
      summary: summary == null && nullToAbsent
          ? const Value.absent()
          : Value(summary),
      siteName: siteName == null && nullToAbsent
          ? const Value.absent()
          : Value(siteName),
      wordCount: Value(wordCount),
      difficulty: difficulty == null && nullToAbsent
          ? const Value.absent()
          : Value(difficulty),
      folder: folder == null && nullToAbsent
          ? const Value.absent()
          : Value(folder),
      tags: tags == null && nullToAbsent ? const Value.absent() : Value(tags),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
    );
  }

  factory ReadingArticle.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReadingArticle(
      id: serializer.fromJson<String>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      content: serializer.fromJson<String>(json['content']),
      sourceType: serializer.fromJson<String>(json['sourceType']),
      sourceName: serializer.fromJson<String?>(json['sourceName']),
      author: serializer.fromJson<String?>(json['author']),
      publishedAt: serializer.fromJson<String?>(json['publishedAt']),
      summary: serializer.fromJson<String?>(json['summary']),
      siteName: serializer.fromJson<String?>(json['siteName']),
      wordCount: serializer.fromJson<int>(json['wordCount']),
      difficulty: serializer.fromJson<String?>(json['difficulty']),
      folder: serializer.fromJson<String?>(json['folder']),
      tags: serializer.fromJson<String?>(json['tags']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
      deletedAt: serializer.fromJson<String?>(json['deletedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'title': serializer.toJson<String>(title),
      'content': serializer.toJson<String>(content),
      'sourceType': serializer.toJson<String>(sourceType),
      'sourceName': serializer.toJson<String?>(sourceName),
      'author': serializer.toJson<String?>(author),
      'publishedAt': serializer.toJson<String?>(publishedAt),
      'summary': serializer.toJson<String?>(summary),
      'siteName': serializer.toJson<String?>(siteName),
      'wordCount': serializer.toJson<int>(wordCount),
      'difficulty': serializer.toJson<String?>(difficulty),
      'folder': serializer.toJson<String?>(folder),
      'tags': serializer.toJson<String?>(tags),
      'createdAt': serializer.toJson<String>(createdAt),
      'updatedAt': serializer.toJson<String>(updatedAt),
      'deletedAt': serializer.toJson<String?>(deletedAt),
    };
  }

  ReadingArticle copyWith({
    String? id,
    String? title,
    String? content,
    String? sourceType,
    Value<String?> sourceName = const Value.absent(),
    Value<String?> author = const Value.absent(),
    Value<String?> publishedAt = const Value.absent(),
    Value<String?> summary = const Value.absent(),
    Value<String?> siteName = const Value.absent(),
    int? wordCount,
    Value<String?> difficulty = const Value.absent(),
    Value<String?> folder = const Value.absent(),
    Value<String?> tags = const Value.absent(),
    String? createdAt,
    String? updatedAt,
    Value<String?> deletedAt = const Value.absent(),
  }) => ReadingArticle(
    id: id ?? this.id,
    title: title ?? this.title,
    content: content ?? this.content,
    sourceType: sourceType ?? this.sourceType,
    sourceName: sourceName.present ? sourceName.value : this.sourceName,
    author: author.present ? author.value : this.author,
    publishedAt: publishedAt.present ? publishedAt.value : this.publishedAt,
    summary: summary.present ? summary.value : this.summary,
    siteName: siteName.present ? siteName.value : this.siteName,
    wordCount: wordCount ?? this.wordCount,
    difficulty: difficulty.present ? difficulty.value : this.difficulty,
    folder: folder.present ? folder.value : this.folder,
    tags: tags.present ? tags.value : this.tags,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
  );
  ReadingArticle copyWithCompanion(ReadingArticlesCompanion data) {
    return ReadingArticle(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      content: data.content.present ? data.content.value : this.content,
      sourceType: data.sourceType.present
          ? data.sourceType.value
          : this.sourceType,
      sourceName: data.sourceName.present
          ? data.sourceName.value
          : this.sourceName,
      author: data.author.present ? data.author.value : this.author,
      publishedAt: data.publishedAt.present
          ? data.publishedAt.value
          : this.publishedAt,
      summary: data.summary.present ? data.summary.value : this.summary,
      siteName: data.siteName.present ? data.siteName.value : this.siteName,
      wordCount: data.wordCount.present ? data.wordCount.value : this.wordCount,
      difficulty: data.difficulty.present
          ? data.difficulty.value
          : this.difficulty,
      folder: data.folder.present ? data.folder.value : this.folder,
      tags: data.tags.present ? data.tags.value : this.tags,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReadingArticle(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('content: $content, ')
          ..write('sourceType: $sourceType, ')
          ..write('sourceName: $sourceName, ')
          ..write('author: $author, ')
          ..write('publishedAt: $publishedAt, ')
          ..write('summary: $summary, ')
          ..write('siteName: $siteName, ')
          ..write('wordCount: $wordCount, ')
          ..write('difficulty: $difficulty, ')
          ..write('folder: $folder, ')
          ..write('tags: $tags, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    title,
    content,
    sourceType,
    sourceName,
    author,
    publishedAt,
    summary,
    siteName,
    wordCount,
    difficulty,
    folder,
    tags,
    createdAt,
    updatedAt,
    deletedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReadingArticle &&
          other.id == this.id &&
          other.title == this.title &&
          other.content == this.content &&
          other.sourceType == this.sourceType &&
          other.sourceName == this.sourceName &&
          other.author == this.author &&
          other.publishedAt == this.publishedAt &&
          other.summary == this.summary &&
          other.siteName == this.siteName &&
          other.wordCount == this.wordCount &&
          other.difficulty == this.difficulty &&
          other.folder == this.folder &&
          other.tags == this.tags &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt);
}

class ReadingArticlesCompanion extends UpdateCompanion<ReadingArticle> {
  final Value<String> id;
  final Value<String> title;
  final Value<String> content;
  final Value<String> sourceType;
  final Value<String?> sourceName;
  final Value<String?> author;
  final Value<String?> publishedAt;
  final Value<String?> summary;
  final Value<String?> siteName;
  final Value<int> wordCount;
  final Value<String?> difficulty;
  final Value<String?> folder;
  final Value<String?> tags;
  final Value<String> createdAt;
  final Value<String> updatedAt;
  final Value<String?> deletedAt;
  final Value<int> rowid;
  const ReadingArticlesCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.content = const Value.absent(),
    this.sourceType = const Value.absent(),
    this.sourceName = const Value.absent(),
    this.author = const Value.absent(),
    this.publishedAt = const Value.absent(),
    this.summary = const Value.absent(),
    this.siteName = const Value.absent(),
    this.wordCount = const Value.absent(),
    this.difficulty = const Value.absent(),
    this.folder = const Value.absent(),
    this.tags = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ReadingArticlesCompanion.insert({
    required String id,
    required String title,
    required String content,
    required String sourceType,
    this.sourceName = const Value.absent(),
    this.author = const Value.absent(),
    this.publishedAt = const Value.absent(),
    this.summary = const Value.absent(),
    this.siteName = const Value.absent(),
    this.wordCount = const Value.absent(),
    this.difficulty = const Value.absent(),
    this.folder = const Value.absent(),
    this.tags = const Value.absent(),
    required String createdAt,
    required String updatedAt,
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       title = Value(title),
       content = Value(content),
       sourceType = Value(sourceType),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<ReadingArticle> custom({
    Expression<String>? id,
    Expression<String>? title,
    Expression<String>? content,
    Expression<String>? sourceType,
    Expression<String>? sourceName,
    Expression<String>? author,
    Expression<String>? publishedAt,
    Expression<String>? summary,
    Expression<String>? siteName,
    Expression<int>? wordCount,
    Expression<String>? difficulty,
    Expression<String>? folder,
    Expression<String>? tags,
    Expression<String>? createdAt,
    Expression<String>? updatedAt,
    Expression<String>? deletedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (content != null) 'content': content,
      if (sourceType != null) 'source_type': sourceType,
      if (sourceName != null) 'source_name': sourceName,
      if (author != null) 'author': author,
      if (publishedAt != null) 'published_at': publishedAt,
      if (summary != null) 'summary': summary,
      if (siteName != null) 'site_name': siteName,
      if (wordCount != null) 'word_count': wordCount,
      if (difficulty != null) 'difficulty': difficulty,
      if (folder != null) 'folder': folder,
      if (tags != null) 'tags': tags,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ReadingArticlesCompanion copyWith({
    Value<String>? id,
    Value<String>? title,
    Value<String>? content,
    Value<String>? sourceType,
    Value<String?>? sourceName,
    Value<String?>? author,
    Value<String?>? publishedAt,
    Value<String?>? summary,
    Value<String?>? siteName,
    Value<int>? wordCount,
    Value<String?>? difficulty,
    Value<String?>? folder,
    Value<String?>? tags,
    Value<String>? createdAt,
    Value<String>? updatedAt,
    Value<String?>? deletedAt,
    Value<int>? rowid,
  }) {
    return ReadingArticlesCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      content: content ?? this.content,
      sourceType: sourceType ?? this.sourceType,
      sourceName: sourceName ?? this.sourceName,
      author: author ?? this.author,
      publishedAt: publishedAt ?? this.publishedAt,
      summary: summary ?? this.summary,
      siteName: siteName ?? this.siteName,
      wordCount: wordCount ?? this.wordCount,
      difficulty: difficulty ?? this.difficulty,
      folder: folder ?? this.folder,
      tags: tags ?? this.tags,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (content.present) {
      map['content'] = Variable<String>(content.value);
    }
    if (sourceType.present) {
      map['source_type'] = Variable<String>(sourceType.value);
    }
    if (sourceName.present) {
      map['source_name'] = Variable<String>(sourceName.value);
    }
    if (author.present) {
      map['author'] = Variable<String>(author.value);
    }
    if (publishedAt.present) {
      map['published_at'] = Variable<String>(publishedAt.value);
    }
    if (summary.present) {
      map['summary'] = Variable<String>(summary.value);
    }
    if (siteName.present) {
      map['site_name'] = Variable<String>(siteName.value);
    }
    if (wordCount.present) {
      map['word_count'] = Variable<int>(wordCount.value);
    }
    if (difficulty.present) {
      map['difficulty'] = Variable<String>(difficulty.value);
    }
    if (folder.present) {
      map['folder'] = Variable<String>(folder.value);
    }
    if (tags.present) {
      map['tags'] = Variable<String>(tags.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<String>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<String>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<String>(deletedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReadingArticlesCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('content: $content, ')
          ..write('sourceType: $sourceType, ')
          ..write('sourceName: $sourceName, ')
          ..write('author: $author, ')
          ..write('publishedAt: $publishedAt, ')
          ..write('summary: $summary, ')
          ..write('siteName: $siteName, ')
          ..write('wordCount: $wordCount, ')
          ..write('difficulty: $difficulty, ')
          ..write('folder: $folder, ')
          ..write('tags: $tags, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ReadingProgressRowsTable extends ReadingProgressRows
    with TableInfo<$ReadingProgressRowsTable, ReadingProgressRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReadingProgressRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _articleIdMeta = const VerificationMeta(
    'articleId',
  );
  @override
  late final GeneratedColumn<String> articleId = GeneratedColumn<String>(
    'article_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES reading_articles (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _paragraphIndexMeta = const VerificationMeta(
    'paragraphIndex',
  );
  @override
  late final GeneratedColumn<int> paragraphIndex = GeneratedColumn<int>(
    'paragraph_index',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _percentMeta = const VerificationMeta(
    'percent',
  );
  @override
  late final GeneratedColumn<double> percent = GeneratedColumn<double>(
    'percent',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<String> updatedAt = GeneratedColumn<String>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _completedAtMeta = const VerificationMeta(
    'completedAt',
  );
  @override
  late final GeneratedColumn<String> completedAt = GeneratedColumn<String>(
    'completed_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    articleId,
    paragraphIndex,
    percent,
    updatedAt,
    completedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'reading_progress';
  @override
  VerificationContext validateIntegrity(
    Insertable<ReadingProgressRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('article_id')) {
      context.handle(
        _articleIdMeta,
        articleId.isAcceptableOrUnknown(data['article_id']!, _articleIdMeta),
      );
    } else if (isInserting) {
      context.missing(_articleIdMeta);
    }
    if (data.containsKey('paragraph_index')) {
      context.handle(
        _paragraphIndexMeta,
        paragraphIndex.isAcceptableOrUnknown(
          data['paragraph_index']!,
          _paragraphIndexMeta,
        ),
      );
    }
    if (data.containsKey('percent')) {
      context.handle(
        _percentMeta,
        percent.isAcceptableOrUnknown(data['percent']!, _percentMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('completed_at')) {
      context.handle(
        _completedAtMeta,
        completedAt.isAcceptableOrUnknown(
          data['completed_at']!,
          _completedAtMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {articleId};
  @override
  ReadingProgressRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReadingProgressRow(
      articleId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}article_id'],
      )!,
      paragraphIndex: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}paragraph_index'],
      )!,
      percent: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}percent'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at'],
      )!,
      completedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}completed_at'],
      ),
    );
  }

  @override
  $ReadingProgressRowsTable createAlias(String alias) {
    return $ReadingProgressRowsTable(attachedDatabase, alias);
  }
}

class ReadingProgressRow extends DataClass
    implements Insertable<ReadingProgressRow> {
  final String articleId;
  final int paragraphIndex;
  final double percent;
  final String updatedAt;
  final String? completedAt;
  const ReadingProgressRow({
    required this.articleId,
    required this.paragraphIndex,
    required this.percent,
    required this.updatedAt,
    this.completedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['article_id'] = Variable<String>(articleId);
    map['paragraph_index'] = Variable<int>(paragraphIndex);
    map['percent'] = Variable<double>(percent);
    map['updated_at'] = Variable<String>(updatedAt);
    if (!nullToAbsent || completedAt != null) {
      map['completed_at'] = Variable<String>(completedAt);
    }
    return map;
  }

  ReadingProgressRowsCompanion toCompanion(bool nullToAbsent) {
    return ReadingProgressRowsCompanion(
      articleId: Value(articleId),
      paragraphIndex: Value(paragraphIndex),
      percent: Value(percent),
      updatedAt: Value(updatedAt),
      completedAt: completedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(completedAt),
    );
  }

  factory ReadingProgressRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReadingProgressRow(
      articleId: serializer.fromJson<String>(json['articleId']),
      paragraphIndex: serializer.fromJson<int>(json['paragraphIndex']),
      percent: serializer.fromJson<double>(json['percent']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
      completedAt: serializer.fromJson<String?>(json['completedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'articleId': serializer.toJson<String>(articleId),
      'paragraphIndex': serializer.toJson<int>(paragraphIndex),
      'percent': serializer.toJson<double>(percent),
      'updatedAt': serializer.toJson<String>(updatedAt),
      'completedAt': serializer.toJson<String?>(completedAt),
    };
  }

  ReadingProgressRow copyWith({
    String? articleId,
    int? paragraphIndex,
    double? percent,
    String? updatedAt,
    Value<String?> completedAt = const Value.absent(),
  }) => ReadingProgressRow(
    articleId: articleId ?? this.articleId,
    paragraphIndex: paragraphIndex ?? this.paragraphIndex,
    percent: percent ?? this.percent,
    updatedAt: updatedAt ?? this.updatedAt,
    completedAt: completedAt.present ? completedAt.value : this.completedAt,
  );
  ReadingProgressRow copyWithCompanion(ReadingProgressRowsCompanion data) {
    return ReadingProgressRow(
      articleId: data.articleId.present ? data.articleId.value : this.articleId,
      paragraphIndex: data.paragraphIndex.present
          ? data.paragraphIndex.value
          : this.paragraphIndex,
      percent: data.percent.present ? data.percent.value : this.percent,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      completedAt: data.completedAt.present
          ? data.completedAt.value
          : this.completedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReadingProgressRow(')
          ..write('articleId: $articleId, ')
          ..write('paragraphIndex: $paragraphIndex, ')
          ..write('percent: $percent, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('completedAt: $completedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(articleId, paragraphIndex, percent, updatedAt, completedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReadingProgressRow &&
          other.articleId == this.articleId &&
          other.paragraphIndex == this.paragraphIndex &&
          other.percent == this.percent &&
          other.updatedAt == this.updatedAt &&
          other.completedAt == this.completedAt);
}

class ReadingProgressRowsCompanion extends UpdateCompanion<ReadingProgressRow> {
  final Value<String> articleId;
  final Value<int> paragraphIndex;
  final Value<double> percent;
  final Value<String> updatedAt;
  final Value<String?> completedAt;
  final Value<int> rowid;
  const ReadingProgressRowsCompanion({
    this.articleId = const Value.absent(),
    this.paragraphIndex = const Value.absent(),
    this.percent = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.completedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ReadingProgressRowsCompanion.insert({
    required String articleId,
    this.paragraphIndex = const Value.absent(),
    this.percent = const Value.absent(),
    required String updatedAt,
    this.completedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : articleId = Value(articleId),
       updatedAt = Value(updatedAt);
  static Insertable<ReadingProgressRow> custom({
    Expression<String>? articleId,
    Expression<int>? paragraphIndex,
    Expression<double>? percent,
    Expression<String>? updatedAt,
    Expression<String>? completedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (articleId != null) 'article_id': articleId,
      if (paragraphIndex != null) 'paragraph_index': paragraphIndex,
      if (percent != null) 'percent': percent,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (completedAt != null) 'completed_at': completedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ReadingProgressRowsCompanion copyWith({
    Value<String>? articleId,
    Value<int>? paragraphIndex,
    Value<double>? percent,
    Value<String>? updatedAt,
    Value<String?>? completedAt,
    Value<int>? rowid,
  }) {
    return ReadingProgressRowsCompanion(
      articleId: articleId ?? this.articleId,
      paragraphIndex: paragraphIndex ?? this.paragraphIndex,
      percent: percent ?? this.percent,
      updatedAt: updatedAt ?? this.updatedAt,
      completedAt: completedAt ?? this.completedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (articleId.present) {
      map['article_id'] = Variable<String>(articleId.value);
    }
    if (paragraphIndex.present) {
      map['paragraph_index'] = Variable<int>(paragraphIndex.value);
    }
    if (percent.present) {
      map['percent'] = Variable<double>(percent.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<String>(updatedAt.value);
    }
    if (completedAt.present) {
      map['completed_at'] = Variable<String>(completedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReadingProgressRowsCompanion(')
          ..write('articleId: $articleId, ')
          ..write('paragraphIndex: $paragraphIndex, ')
          ..write('percent: $percent, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('completedAt: $completedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ReadingAnnotationsTable extends ReadingAnnotations
    with TableInfo<$ReadingAnnotationsTable, ReadingAnnotation> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReadingAnnotationsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _articleIdMeta = const VerificationMeta(
    'articleId',
  );
  @override
  late final GeneratedColumn<String> articleId = GeneratedColumn<String>(
    'article_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES reading_articles (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _paragraphIndexMeta = const VerificationMeta(
    'paragraphIndex',
  );
  @override
  late final GeneratedColumn<int> paragraphIndex = GeneratedColumn<int>(
    'paragraph_index',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _selectedTextMeta = const VerificationMeta(
    'selectedText',
  );
  @override
  late final GeneratedColumn<String> selectedText = GeneratedColumn<String>(
    'selected_text',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _meaningMeta = const VerificationMeta(
    'meaning',
  );
  @override
  late final GeneratedColumn<String> meaning = GeneratedColumn<String>(
    'meaning',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _colorMeta = const VerificationMeta('color');
  @override
  late final GeneratedColumn<String> color = GeneratedColumn<String>(
    'color',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _startOffsetMeta = const VerificationMeta(
    'startOffset',
  );
  @override
  late final GeneratedColumn<int> startOffset = GeneratedColumn<int>(
    'start_offset',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _endOffsetMeta = const VerificationMeta(
    'endOffset',
  );
  @override
  late final GeneratedColumn<int> endOffset = GeneratedColumn<int>(
    'end_offset',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<String> createdAt = GeneratedColumn<String>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<String> updatedAt = GeneratedColumn<String>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    articleId,
    paragraphIndex,
    kind,
    selectedText,
    note,
    meaning,
    color,
    startOffset,
    endOffset,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'reading_annotations';
  @override
  VerificationContext validateIntegrity(
    Insertable<ReadingAnnotation> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('article_id')) {
      context.handle(
        _articleIdMeta,
        articleId.isAcceptableOrUnknown(data['article_id']!, _articleIdMeta),
      );
    } else if (isInserting) {
      context.missing(_articleIdMeta);
    }
    if (data.containsKey('paragraph_index')) {
      context.handle(
        _paragraphIndexMeta,
        paragraphIndex.isAcceptableOrUnknown(
          data['paragraph_index']!,
          _paragraphIndexMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_paragraphIndexMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('selected_text')) {
      context.handle(
        _selectedTextMeta,
        selectedText.isAcceptableOrUnknown(
          data['selected_text']!,
          _selectedTextMeta,
        ),
      );
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    if (data.containsKey('meaning')) {
      context.handle(
        _meaningMeta,
        meaning.isAcceptableOrUnknown(data['meaning']!, _meaningMeta),
      );
    }
    if (data.containsKey('color')) {
      context.handle(
        _colorMeta,
        color.isAcceptableOrUnknown(data['color']!, _colorMeta),
      );
    }
    if (data.containsKey('start_offset')) {
      context.handle(
        _startOffsetMeta,
        startOffset.isAcceptableOrUnknown(
          data['start_offset']!,
          _startOffsetMeta,
        ),
      );
    }
    if (data.containsKey('end_offset')) {
      context.handle(
        _endOffsetMeta,
        endOffset.isAcceptableOrUnknown(data['end_offset']!, _endOffsetMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ReadingAnnotation map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReadingAnnotation(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      articleId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}article_id'],
      )!,
      paragraphIndex: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}paragraph_index'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      selectedText: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}selected_text'],
      ),
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      ),
      meaning: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}meaning'],
      ),
      color: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}color'],
      ),
      startOffset: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}start_offset'],
      ),
      endOffset: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}end_offset'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $ReadingAnnotationsTable createAlias(String alias) {
    return $ReadingAnnotationsTable(attachedDatabase, alias);
  }
}

class ReadingAnnotation extends DataClass
    implements Insertable<ReadingAnnotation> {
  final String id;
  final String articleId;
  final int paragraphIndex;
  final String kind;
  final String? selectedText;
  final String? note;
  final String? meaning;
  final String? color;
  final int? startOffset;
  final int? endOffset;
  final String createdAt;
  final String updatedAt;
  const ReadingAnnotation({
    required this.id,
    required this.articleId,
    required this.paragraphIndex,
    required this.kind,
    this.selectedText,
    this.note,
    this.meaning,
    this.color,
    this.startOffset,
    this.endOffset,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['article_id'] = Variable<String>(articleId);
    map['paragraph_index'] = Variable<int>(paragraphIndex);
    map['kind'] = Variable<String>(kind);
    if (!nullToAbsent || selectedText != null) {
      map['selected_text'] = Variable<String>(selectedText);
    }
    if (!nullToAbsent || note != null) {
      map['note'] = Variable<String>(note);
    }
    if (!nullToAbsent || meaning != null) {
      map['meaning'] = Variable<String>(meaning);
    }
    if (!nullToAbsent || color != null) {
      map['color'] = Variable<String>(color);
    }
    if (!nullToAbsent || startOffset != null) {
      map['start_offset'] = Variable<int>(startOffset);
    }
    if (!nullToAbsent || endOffset != null) {
      map['end_offset'] = Variable<int>(endOffset);
    }
    map['created_at'] = Variable<String>(createdAt);
    map['updated_at'] = Variable<String>(updatedAt);
    return map;
  }

  ReadingAnnotationsCompanion toCompanion(bool nullToAbsent) {
    return ReadingAnnotationsCompanion(
      id: Value(id),
      articleId: Value(articleId),
      paragraphIndex: Value(paragraphIndex),
      kind: Value(kind),
      selectedText: selectedText == null && nullToAbsent
          ? const Value.absent()
          : Value(selectedText),
      note: note == null && nullToAbsent ? const Value.absent() : Value(note),
      meaning: meaning == null && nullToAbsent
          ? const Value.absent()
          : Value(meaning),
      color: color == null && nullToAbsent
          ? const Value.absent()
          : Value(color),
      startOffset: startOffset == null && nullToAbsent
          ? const Value.absent()
          : Value(startOffset),
      endOffset: endOffset == null && nullToAbsent
          ? const Value.absent()
          : Value(endOffset),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory ReadingAnnotation.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReadingAnnotation(
      id: serializer.fromJson<String>(json['id']),
      articleId: serializer.fromJson<String>(json['articleId']),
      paragraphIndex: serializer.fromJson<int>(json['paragraphIndex']),
      kind: serializer.fromJson<String>(json['kind']),
      selectedText: serializer.fromJson<String?>(json['selectedText']),
      note: serializer.fromJson<String?>(json['note']),
      meaning: serializer.fromJson<String?>(json['meaning']),
      color: serializer.fromJson<String?>(json['color']),
      startOffset: serializer.fromJson<int?>(json['startOffset']),
      endOffset: serializer.fromJson<int?>(json['endOffset']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'articleId': serializer.toJson<String>(articleId),
      'paragraphIndex': serializer.toJson<int>(paragraphIndex),
      'kind': serializer.toJson<String>(kind),
      'selectedText': serializer.toJson<String?>(selectedText),
      'note': serializer.toJson<String?>(note),
      'meaning': serializer.toJson<String?>(meaning),
      'color': serializer.toJson<String?>(color),
      'startOffset': serializer.toJson<int?>(startOffset),
      'endOffset': serializer.toJson<int?>(endOffset),
      'createdAt': serializer.toJson<String>(createdAt),
      'updatedAt': serializer.toJson<String>(updatedAt),
    };
  }

  ReadingAnnotation copyWith({
    String? id,
    String? articleId,
    int? paragraphIndex,
    String? kind,
    Value<String?> selectedText = const Value.absent(),
    Value<String?> note = const Value.absent(),
    Value<String?> meaning = const Value.absent(),
    Value<String?> color = const Value.absent(),
    Value<int?> startOffset = const Value.absent(),
    Value<int?> endOffset = const Value.absent(),
    String? createdAt,
    String? updatedAt,
  }) => ReadingAnnotation(
    id: id ?? this.id,
    articleId: articleId ?? this.articleId,
    paragraphIndex: paragraphIndex ?? this.paragraphIndex,
    kind: kind ?? this.kind,
    selectedText: selectedText.present ? selectedText.value : this.selectedText,
    note: note.present ? note.value : this.note,
    meaning: meaning.present ? meaning.value : this.meaning,
    color: color.present ? color.value : this.color,
    startOffset: startOffset.present ? startOffset.value : this.startOffset,
    endOffset: endOffset.present ? endOffset.value : this.endOffset,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  ReadingAnnotation copyWithCompanion(ReadingAnnotationsCompanion data) {
    return ReadingAnnotation(
      id: data.id.present ? data.id.value : this.id,
      articleId: data.articleId.present ? data.articleId.value : this.articleId,
      paragraphIndex: data.paragraphIndex.present
          ? data.paragraphIndex.value
          : this.paragraphIndex,
      kind: data.kind.present ? data.kind.value : this.kind,
      selectedText: data.selectedText.present
          ? data.selectedText.value
          : this.selectedText,
      note: data.note.present ? data.note.value : this.note,
      meaning: data.meaning.present ? data.meaning.value : this.meaning,
      color: data.color.present ? data.color.value : this.color,
      startOffset: data.startOffset.present
          ? data.startOffset.value
          : this.startOffset,
      endOffset: data.endOffset.present ? data.endOffset.value : this.endOffset,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReadingAnnotation(')
          ..write('id: $id, ')
          ..write('articleId: $articleId, ')
          ..write('paragraphIndex: $paragraphIndex, ')
          ..write('kind: $kind, ')
          ..write('selectedText: $selectedText, ')
          ..write('note: $note, ')
          ..write('meaning: $meaning, ')
          ..write('color: $color, ')
          ..write('startOffset: $startOffset, ')
          ..write('endOffset: $endOffset, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    articleId,
    paragraphIndex,
    kind,
    selectedText,
    note,
    meaning,
    color,
    startOffset,
    endOffset,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReadingAnnotation &&
          other.id == this.id &&
          other.articleId == this.articleId &&
          other.paragraphIndex == this.paragraphIndex &&
          other.kind == this.kind &&
          other.selectedText == this.selectedText &&
          other.note == this.note &&
          other.meaning == this.meaning &&
          other.color == this.color &&
          other.startOffset == this.startOffset &&
          other.endOffset == this.endOffset &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class ReadingAnnotationsCompanion extends UpdateCompanion<ReadingAnnotation> {
  final Value<String> id;
  final Value<String> articleId;
  final Value<int> paragraphIndex;
  final Value<String> kind;
  final Value<String?> selectedText;
  final Value<String?> note;
  final Value<String?> meaning;
  final Value<String?> color;
  final Value<int?> startOffset;
  final Value<int?> endOffset;
  final Value<String> createdAt;
  final Value<String> updatedAt;
  final Value<int> rowid;
  const ReadingAnnotationsCompanion({
    this.id = const Value.absent(),
    this.articleId = const Value.absent(),
    this.paragraphIndex = const Value.absent(),
    this.kind = const Value.absent(),
    this.selectedText = const Value.absent(),
    this.note = const Value.absent(),
    this.meaning = const Value.absent(),
    this.color = const Value.absent(),
    this.startOffset = const Value.absent(),
    this.endOffset = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ReadingAnnotationsCompanion.insert({
    required String id,
    required String articleId,
    required int paragraphIndex,
    required String kind,
    this.selectedText = const Value.absent(),
    this.note = const Value.absent(),
    this.meaning = const Value.absent(),
    this.color = const Value.absent(),
    this.startOffset = const Value.absent(),
    this.endOffset = const Value.absent(),
    required String createdAt,
    required String updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       articleId = Value(articleId),
       paragraphIndex = Value(paragraphIndex),
       kind = Value(kind),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<ReadingAnnotation> custom({
    Expression<String>? id,
    Expression<String>? articleId,
    Expression<int>? paragraphIndex,
    Expression<String>? kind,
    Expression<String>? selectedText,
    Expression<String>? note,
    Expression<String>? meaning,
    Expression<String>? color,
    Expression<int>? startOffset,
    Expression<int>? endOffset,
    Expression<String>? createdAt,
    Expression<String>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (articleId != null) 'article_id': articleId,
      if (paragraphIndex != null) 'paragraph_index': paragraphIndex,
      if (kind != null) 'kind': kind,
      if (selectedText != null) 'selected_text': selectedText,
      if (note != null) 'note': note,
      if (meaning != null) 'meaning': meaning,
      if (color != null) 'color': color,
      if (startOffset != null) 'start_offset': startOffset,
      if (endOffset != null) 'end_offset': endOffset,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ReadingAnnotationsCompanion copyWith({
    Value<String>? id,
    Value<String>? articleId,
    Value<int>? paragraphIndex,
    Value<String>? kind,
    Value<String?>? selectedText,
    Value<String?>? note,
    Value<String?>? meaning,
    Value<String?>? color,
    Value<int?>? startOffset,
    Value<int?>? endOffset,
    Value<String>? createdAt,
    Value<String>? updatedAt,
    Value<int>? rowid,
  }) {
    return ReadingAnnotationsCompanion(
      id: id ?? this.id,
      articleId: articleId ?? this.articleId,
      paragraphIndex: paragraphIndex ?? this.paragraphIndex,
      kind: kind ?? this.kind,
      selectedText: selectedText ?? this.selectedText,
      note: note ?? this.note,
      meaning: meaning ?? this.meaning,
      color: color ?? this.color,
      startOffset: startOffset ?? this.startOffset,
      endOffset: endOffset ?? this.endOffset,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (articleId.present) {
      map['article_id'] = Variable<String>(articleId.value);
    }
    if (paragraphIndex.present) {
      map['paragraph_index'] = Variable<int>(paragraphIndex.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (selectedText.present) {
      map['selected_text'] = Variable<String>(selectedText.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (meaning.present) {
      map['meaning'] = Variable<String>(meaning.value);
    }
    if (color.present) {
      map['color'] = Variable<String>(color.value);
    }
    if (startOffset.present) {
      map['start_offset'] = Variable<int>(startOffset.value);
    }
    if (endOffset.present) {
      map['end_offset'] = Variable<int>(endOffset.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<String>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<String>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReadingAnnotationsCompanion(')
          ..write('id: $id, ')
          ..write('articleId: $articleId, ')
          ..write('paragraphIndex: $paragraphIndex, ')
          ..write('kind: $kind, ')
          ..write('selectedText: $selectedText, ')
          ..write('note: $note, ')
          ..write('meaning: $meaning, ')
          ..write('color: $color, ')
          ..write('startOffset: $startOffset, ')
          ..write('endOffset: $endOffset, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ReadingSavedWordsTable extends ReadingSavedWords
    with TableInfo<$ReadingSavedWordsTable, ReadingSavedWord> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReadingSavedWordsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _articleIdMeta = const VerificationMeta(
    'articleId',
  );
  @override
  late final GeneratedColumn<String> articleId = GeneratedColumn<String>(
    'article_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES reading_articles (id) ON DELETE SET NULL',
    ),
  );
  static const VerificationMeta _sourceTypeMeta = const VerificationMeta(
    'sourceType',
  );
  @override
  late final GeneratedColumn<String> sourceType = GeneratedColumn<String>(
    'source_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('reading'),
  );
  static const VerificationMeta _sourceIdMeta = const VerificationMeta(
    'sourceId',
  );
  @override
  late final GeneratedColumn<String> sourceId = GeneratedColumn<String>(
    'source_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sourceTitleMeta = const VerificationMeta(
    'sourceTitle',
  );
  @override
  late final GeneratedColumn<String> sourceTitle = GeneratedColumn<String>(
    'source_title',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _wordIdMeta = const VerificationMeta('wordId');
  @override
  late final GeneratedColumn<String> wordId = GeneratedColumn<String>(
    'word_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lemmaMeta = const VerificationMeta('lemma');
  @override
  late final GeneratedColumn<String> lemma = GeneratedColumn<String>(
    'lemma',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _definitionMeta = const VerificationMeta(
    'definition',
  );
  @override
  late final GeneratedColumn<String> definition = GeneratedColumn<String>(
    'definition',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pronunciationMeta = const VerificationMeta(
    'pronunciation',
  );
  @override
  late final GeneratedColumn<String> pronunciation = GeneratedColumn<String>(
    'pronunciation',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _contextMeaningMeta = const VerificationMeta(
    'contextMeaning',
  );
  @override
  late final GeneratedColumn<String> contextMeaning = GeneratedColumn<String>(
    'context_meaning',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sentenceMeta = const VerificationMeta(
    'sentence',
  );
  @override
  late final GeneratedColumn<String> sentence = GeneratedColumn<String>(
    'sentence',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sentenceTranslationMeta =
      const VerificationMeta('sentenceTranslation');
  @override
  late final GeneratedColumn<String> sentenceTranslation =
      GeneratedColumn<String>(
        'sentence_translation',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _paragraphIndexMeta = const VerificationMeta(
    'paragraphIndex',
  );
  @override
  late final GeneratedColumn<int> paragraphIndex = GeneratedColumn<int>(
    'paragraph_index',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<String> createdAt = GeneratedColumn<String>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<String> updatedAt = GeneratedColumn<String>(
    'updated_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    articleId,
    sourceType,
    sourceId,
    sourceTitle,
    wordId,
    lemma,
    definition,
    pronunciation,
    contextMeaning,
    note,
    sentence,
    sentenceTranslation,
    paragraphIndex,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'reading_saved_words';
  @override
  VerificationContext validateIntegrity(
    Insertable<ReadingSavedWord> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('article_id')) {
      context.handle(
        _articleIdMeta,
        articleId.isAcceptableOrUnknown(data['article_id']!, _articleIdMeta),
      );
    }
    if (data.containsKey('source_type')) {
      context.handle(
        _sourceTypeMeta,
        sourceType.isAcceptableOrUnknown(data['source_type']!, _sourceTypeMeta),
      );
    }
    if (data.containsKey('source_id')) {
      context.handle(
        _sourceIdMeta,
        sourceId.isAcceptableOrUnknown(data['source_id']!, _sourceIdMeta),
      );
    }
    if (data.containsKey('source_title')) {
      context.handle(
        _sourceTitleMeta,
        sourceTitle.isAcceptableOrUnknown(
          data['source_title']!,
          _sourceTitleMeta,
        ),
      );
    }
    if (data.containsKey('word_id')) {
      context.handle(
        _wordIdMeta,
        wordId.isAcceptableOrUnknown(data['word_id']!, _wordIdMeta),
      );
    }
    if (data.containsKey('lemma')) {
      context.handle(
        _lemmaMeta,
        lemma.isAcceptableOrUnknown(data['lemma']!, _lemmaMeta),
      );
    } else if (isInserting) {
      context.missing(_lemmaMeta);
    }
    if (data.containsKey('definition')) {
      context.handle(
        _definitionMeta,
        definition.isAcceptableOrUnknown(data['definition']!, _definitionMeta),
      );
    } else if (isInserting) {
      context.missing(_definitionMeta);
    }
    if (data.containsKey('pronunciation')) {
      context.handle(
        _pronunciationMeta,
        pronunciation.isAcceptableOrUnknown(
          data['pronunciation']!,
          _pronunciationMeta,
        ),
      );
    }
    if (data.containsKey('context_meaning')) {
      context.handle(
        _contextMeaningMeta,
        contextMeaning.isAcceptableOrUnknown(
          data['context_meaning']!,
          _contextMeaningMeta,
        ),
      );
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    if (data.containsKey('sentence')) {
      context.handle(
        _sentenceMeta,
        sentence.isAcceptableOrUnknown(data['sentence']!, _sentenceMeta),
      );
    } else if (isInserting) {
      context.missing(_sentenceMeta);
    }
    if (data.containsKey('sentence_translation')) {
      context.handle(
        _sentenceTranslationMeta,
        sentenceTranslation.isAcceptableOrUnknown(
          data['sentence_translation']!,
          _sentenceTranslationMeta,
        ),
      );
    }
    if (data.containsKey('paragraph_index')) {
      context.handle(
        _paragraphIndexMeta,
        paragraphIndex.isAcceptableOrUnknown(
          data['paragraph_index']!,
          _paragraphIndexMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_paragraphIndexMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ReadingSavedWord map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReadingSavedWord(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      articleId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}article_id'],
      ),
      sourceType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_type'],
      )!,
      sourceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_id'],
      ),
      sourceTitle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_title'],
      ),
      wordId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}word_id'],
      ),
      lemma: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}lemma'],
      )!,
      definition: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}definition'],
      )!,
      pronunciation: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pronunciation'],
      ),
      contextMeaning: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}context_meaning'],
      ),
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      ),
      sentence: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sentence'],
      )!,
      sentenceTranslation: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sentence_translation'],
      ),
      paragraphIndex: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}paragraph_index'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at'],
      ),
    );
  }

  @override
  $ReadingSavedWordsTable createAlias(String alias) {
    return $ReadingSavedWordsTable(attachedDatabase, alias);
  }
}

class ReadingSavedWord extends DataClass
    implements Insertable<ReadingSavedWord> {
  final String id;
  final String? articleId;
  final String sourceType;
  final String? sourceId;
  final String? sourceTitle;
  final String? wordId;
  final String lemma;
  final String definition;
  final String? pronunciation;
  final String? contextMeaning;
  final String? note;
  final String sentence;
  final String? sentenceTranslation;
  final int paragraphIndex;
  final String createdAt;
  final String? updatedAt;
  const ReadingSavedWord({
    required this.id,
    this.articleId,
    required this.sourceType,
    this.sourceId,
    this.sourceTitle,
    this.wordId,
    required this.lemma,
    required this.definition,
    this.pronunciation,
    this.contextMeaning,
    this.note,
    required this.sentence,
    this.sentenceTranslation,
    required this.paragraphIndex,
    required this.createdAt,
    this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    if (!nullToAbsent || articleId != null) {
      map['article_id'] = Variable<String>(articleId);
    }
    map['source_type'] = Variable<String>(sourceType);
    if (!nullToAbsent || sourceId != null) {
      map['source_id'] = Variable<String>(sourceId);
    }
    if (!nullToAbsent || sourceTitle != null) {
      map['source_title'] = Variable<String>(sourceTitle);
    }
    if (!nullToAbsent || wordId != null) {
      map['word_id'] = Variable<String>(wordId);
    }
    map['lemma'] = Variable<String>(lemma);
    map['definition'] = Variable<String>(definition);
    if (!nullToAbsent || pronunciation != null) {
      map['pronunciation'] = Variable<String>(pronunciation);
    }
    if (!nullToAbsent || contextMeaning != null) {
      map['context_meaning'] = Variable<String>(contextMeaning);
    }
    if (!nullToAbsent || note != null) {
      map['note'] = Variable<String>(note);
    }
    map['sentence'] = Variable<String>(sentence);
    if (!nullToAbsent || sentenceTranslation != null) {
      map['sentence_translation'] = Variable<String>(sentenceTranslation);
    }
    map['paragraph_index'] = Variable<int>(paragraphIndex);
    map['created_at'] = Variable<String>(createdAt);
    if (!nullToAbsent || updatedAt != null) {
      map['updated_at'] = Variable<String>(updatedAt);
    }
    return map;
  }

  ReadingSavedWordsCompanion toCompanion(bool nullToAbsent) {
    return ReadingSavedWordsCompanion(
      id: Value(id),
      articleId: articleId == null && nullToAbsent
          ? const Value.absent()
          : Value(articleId),
      sourceType: Value(sourceType),
      sourceId: sourceId == null && nullToAbsent
          ? const Value.absent()
          : Value(sourceId),
      sourceTitle: sourceTitle == null && nullToAbsent
          ? const Value.absent()
          : Value(sourceTitle),
      wordId: wordId == null && nullToAbsent
          ? const Value.absent()
          : Value(wordId),
      lemma: Value(lemma),
      definition: Value(definition),
      pronunciation: pronunciation == null && nullToAbsent
          ? const Value.absent()
          : Value(pronunciation),
      contextMeaning: contextMeaning == null && nullToAbsent
          ? const Value.absent()
          : Value(contextMeaning),
      note: note == null && nullToAbsent ? const Value.absent() : Value(note),
      sentence: Value(sentence),
      sentenceTranslation: sentenceTranslation == null && nullToAbsent
          ? const Value.absent()
          : Value(sentenceTranslation),
      paragraphIndex: Value(paragraphIndex),
      createdAt: Value(createdAt),
      updatedAt: updatedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(updatedAt),
    );
  }

  factory ReadingSavedWord.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReadingSavedWord(
      id: serializer.fromJson<String>(json['id']),
      articleId: serializer.fromJson<String?>(json['articleId']),
      sourceType: serializer.fromJson<String>(json['sourceType']),
      sourceId: serializer.fromJson<String?>(json['sourceId']),
      sourceTitle: serializer.fromJson<String?>(json['sourceTitle']),
      wordId: serializer.fromJson<String?>(json['wordId']),
      lemma: serializer.fromJson<String>(json['lemma']),
      definition: serializer.fromJson<String>(json['definition']),
      pronunciation: serializer.fromJson<String?>(json['pronunciation']),
      contextMeaning: serializer.fromJson<String?>(json['contextMeaning']),
      note: serializer.fromJson<String?>(json['note']),
      sentence: serializer.fromJson<String>(json['sentence']),
      sentenceTranslation: serializer.fromJson<String?>(
        json['sentenceTranslation'],
      ),
      paragraphIndex: serializer.fromJson<int>(json['paragraphIndex']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
      updatedAt: serializer.fromJson<String?>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'articleId': serializer.toJson<String?>(articleId),
      'sourceType': serializer.toJson<String>(sourceType),
      'sourceId': serializer.toJson<String?>(sourceId),
      'sourceTitle': serializer.toJson<String?>(sourceTitle),
      'wordId': serializer.toJson<String?>(wordId),
      'lemma': serializer.toJson<String>(lemma),
      'definition': serializer.toJson<String>(definition),
      'pronunciation': serializer.toJson<String?>(pronunciation),
      'contextMeaning': serializer.toJson<String?>(contextMeaning),
      'note': serializer.toJson<String?>(note),
      'sentence': serializer.toJson<String>(sentence),
      'sentenceTranslation': serializer.toJson<String?>(sentenceTranslation),
      'paragraphIndex': serializer.toJson<int>(paragraphIndex),
      'createdAt': serializer.toJson<String>(createdAt),
      'updatedAt': serializer.toJson<String?>(updatedAt),
    };
  }

  ReadingSavedWord copyWith({
    String? id,
    Value<String?> articleId = const Value.absent(),
    String? sourceType,
    Value<String?> sourceId = const Value.absent(),
    Value<String?> sourceTitle = const Value.absent(),
    Value<String?> wordId = const Value.absent(),
    String? lemma,
    String? definition,
    Value<String?> pronunciation = const Value.absent(),
    Value<String?> contextMeaning = const Value.absent(),
    Value<String?> note = const Value.absent(),
    String? sentence,
    Value<String?> sentenceTranslation = const Value.absent(),
    int? paragraphIndex,
    String? createdAt,
    Value<String?> updatedAt = const Value.absent(),
  }) => ReadingSavedWord(
    id: id ?? this.id,
    articleId: articleId.present ? articleId.value : this.articleId,
    sourceType: sourceType ?? this.sourceType,
    sourceId: sourceId.present ? sourceId.value : this.sourceId,
    sourceTitle: sourceTitle.present ? sourceTitle.value : this.sourceTitle,
    wordId: wordId.present ? wordId.value : this.wordId,
    lemma: lemma ?? this.lemma,
    definition: definition ?? this.definition,
    pronunciation: pronunciation.present
        ? pronunciation.value
        : this.pronunciation,
    contextMeaning: contextMeaning.present
        ? contextMeaning.value
        : this.contextMeaning,
    note: note.present ? note.value : this.note,
    sentence: sentence ?? this.sentence,
    sentenceTranslation: sentenceTranslation.present
        ? sentenceTranslation.value
        : this.sentenceTranslation,
    paragraphIndex: paragraphIndex ?? this.paragraphIndex,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt.present ? updatedAt.value : this.updatedAt,
  );
  ReadingSavedWord copyWithCompanion(ReadingSavedWordsCompanion data) {
    return ReadingSavedWord(
      id: data.id.present ? data.id.value : this.id,
      articleId: data.articleId.present ? data.articleId.value : this.articleId,
      sourceType: data.sourceType.present
          ? data.sourceType.value
          : this.sourceType,
      sourceId: data.sourceId.present ? data.sourceId.value : this.sourceId,
      sourceTitle: data.sourceTitle.present
          ? data.sourceTitle.value
          : this.sourceTitle,
      wordId: data.wordId.present ? data.wordId.value : this.wordId,
      lemma: data.lemma.present ? data.lemma.value : this.lemma,
      definition: data.definition.present
          ? data.definition.value
          : this.definition,
      pronunciation: data.pronunciation.present
          ? data.pronunciation.value
          : this.pronunciation,
      contextMeaning: data.contextMeaning.present
          ? data.contextMeaning.value
          : this.contextMeaning,
      note: data.note.present ? data.note.value : this.note,
      sentence: data.sentence.present ? data.sentence.value : this.sentence,
      sentenceTranslation: data.sentenceTranslation.present
          ? data.sentenceTranslation.value
          : this.sentenceTranslation,
      paragraphIndex: data.paragraphIndex.present
          ? data.paragraphIndex.value
          : this.paragraphIndex,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReadingSavedWord(')
          ..write('id: $id, ')
          ..write('articleId: $articleId, ')
          ..write('sourceType: $sourceType, ')
          ..write('sourceId: $sourceId, ')
          ..write('sourceTitle: $sourceTitle, ')
          ..write('wordId: $wordId, ')
          ..write('lemma: $lemma, ')
          ..write('definition: $definition, ')
          ..write('pronunciation: $pronunciation, ')
          ..write('contextMeaning: $contextMeaning, ')
          ..write('note: $note, ')
          ..write('sentence: $sentence, ')
          ..write('sentenceTranslation: $sentenceTranslation, ')
          ..write('paragraphIndex: $paragraphIndex, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    articleId,
    sourceType,
    sourceId,
    sourceTitle,
    wordId,
    lemma,
    definition,
    pronunciation,
    contextMeaning,
    note,
    sentence,
    sentenceTranslation,
    paragraphIndex,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReadingSavedWord &&
          other.id == this.id &&
          other.articleId == this.articleId &&
          other.sourceType == this.sourceType &&
          other.sourceId == this.sourceId &&
          other.sourceTitle == this.sourceTitle &&
          other.wordId == this.wordId &&
          other.lemma == this.lemma &&
          other.definition == this.definition &&
          other.pronunciation == this.pronunciation &&
          other.contextMeaning == this.contextMeaning &&
          other.note == this.note &&
          other.sentence == this.sentence &&
          other.sentenceTranslation == this.sentenceTranslation &&
          other.paragraphIndex == this.paragraphIndex &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class ReadingSavedWordsCompanion extends UpdateCompanion<ReadingSavedWord> {
  final Value<String> id;
  final Value<String?> articleId;
  final Value<String> sourceType;
  final Value<String?> sourceId;
  final Value<String?> sourceTitle;
  final Value<String?> wordId;
  final Value<String> lemma;
  final Value<String> definition;
  final Value<String?> pronunciation;
  final Value<String?> contextMeaning;
  final Value<String?> note;
  final Value<String> sentence;
  final Value<String?> sentenceTranslation;
  final Value<int> paragraphIndex;
  final Value<String> createdAt;
  final Value<String?> updatedAt;
  final Value<int> rowid;
  const ReadingSavedWordsCompanion({
    this.id = const Value.absent(),
    this.articleId = const Value.absent(),
    this.sourceType = const Value.absent(),
    this.sourceId = const Value.absent(),
    this.sourceTitle = const Value.absent(),
    this.wordId = const Value.absent(),
    this.lemma = const Value.absent(),
    this.definition = const Value.absent(),
    this.pronunciation = const Value.absent(),
    this.contextMeaning = const Value.absent(),
    this.note = const Value.absent(),
    this.sentence = const Value.absent(),
    this.sentenceTranslation = const Value.absent(),
    this.paragraphIndex = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ReadingSavedWordsCompanion.insert({
    required String id,
    this.articleId = const Value.absent(),
    this.sourceType = const Value.absent(),
    this.sourceId = const Value.absent(),
    this.sourceTitle = const Value.absent(),
    this.wordId = const Value.absent(),
    required String lemma,
    required String definition,
    this.pronunciation = const Value.absent(),
    this.contextMeaning = const Value.absent(),
    this.note = const Value.absent(),
    required String sentence,
    this.sentenceTranslation = const Value.absent(),
    required int paragraphIndex,
    required String createdAt,
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       lemma = Value(lemma),
       definition = Value(definition),
       sentence = Value(sentence),
       paragraphIndex = Value(paragraphIndex),
       createdAt = Value(createdAt);
  static Insertable<ReadingSavedWord> custom({
    Expression<String>? id,
    Expression<String>? articleId,
    Expression<String>? sourceType,
    Expression<String>? sourceId,
    Expression<String>? sourceTitle,
    Expression<String>? wordId,
    Expression<String>? lemma,
    Expression<String>? definition,
    Expression<String>? pronunciation,
    Expression<String>? contextMeaning,
    Expression<String>? note,
    Expression<String>? sentence,
    Expression<String>? sentenceTranslation,
    Expression<int>? paragraphIndex,
    Expression<String>? createdAt,
    Expression<String>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (articleId != null) 'article_id': articleId,
      if (sourceType != null) 'source_type': sourceType,
      if (sourceId != null) 'source_id': sourceId,
      if (sourceTitle != null) 'source_title': sourceTitle,
      if (wordId != null) 'word_id': wordId,
      if (lemma != null) 'lemma': lemma,
      if (definition != null) 'definition': definition,
      if (pronunciation != null) 'pronunciation': pronunciation,
      if (contextMeaning != null) 'context_meaning': contextMeaning,
      if (note != null) 'note': note,
      if (sentence != null) 'sentence': sentence,
      if (sentenceTranslation != null)
        'sentence_translation': sentenceTranslation,
      if (paragraphIndex != null) 'paragraph_index': paragraphIndex,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ReadingSavedWordsCompanion copyWith({
    Value<String>? id,
    Value<String?>? articleId,
    Value<String>? sourceType,
    Value<String?>? sourceId,
    Value<String?>? sourceTitle,
    Value<String?>? wordId,
    Value<String>? lemma,
    Value<String>? definition,
    Value<String?>? pronunciation,
    Value<String?>? contextMeaning,
    Value<String?>? note,
    Value<String>? sentence,
    Value<String?>? sentenceTranslation,
    Value<int>? paragraphIndex,
    Value<String>? createdAt,
    Value<String?>? updatedAt,
    Value<int>? rowid,
  }) {
    return ReadingSavedWordsCompanion(
      id: id ?? this.id,
      articleId: articleId ?? this.articleId,
      sourceType: sourceType ?? this.sourceType,
      sourceId: sourceId ?? this.sourceId,
      sourceTitle: sourceTitle ?? this.sourceTitle,
      wordId: wordId ?? this.wordId,
      lemma: lemma ?? this.lemma,
      definition: definition ?? this.definition,
      pronunciation: pronunciation ?? this.pronunciation,
      contextMeaning: contextMeaning ?? this.contextMeaning,
      note: note ?? this.note,
      sentence: sentence ?? this.sentence,
      sentenceTranslation: sentenceTranslation ?? this.sentenceTranslation,
      paragraphIndex: paragraphIndex ?? this.paragraphIndex,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (articleId.present) {
      map['article_id'] = Variable<String>(articleId.value);
    }
    if (sourceType.present) {
      map['source_type'] = Variable<String>(sourceType.value);
    }
    if (sourceId.present) {
      map['source_id'] = Variable<String>(sourceId.value);
    }
    if (sourceTitle.present) {
      map['source_title'] = Variable<String>(sourceTitle.value);
    }
    if (wordId.present) {
      map['word_id'] = Variable<String>(wordId.value);
    }
    if (lemma.present) {
      map['lemma'] = Variable<String>(lemma.value);
    }
    if (definition.present) {
      map['definition'] = Variable<String>(definition.value);
    }
    if (pronunciation.present) {
      map['pronunciation'] = Variable<String>(pronunciation.value);
    }
    if (contextMeaning.present) {
      map['context_meaning'] = Variable<String>(contextMeaning.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (sentence.present) {
      map['sentence'] = Variable<String>(sentence.value);
    }
    if (sentenceTranslation.present) {
      map['sentence_translation'] = Variable<String>(sentenceTranslation.value);
    }
    if (paragraphIndex.present) {
      map['paragraph_index'] = Variable<int>(paragraphIndex.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<String>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<String>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReadingSavedWordsCompanion(')
          ..write('id: $id, ')
          ..write('articleId: $articleId, ')
          ..write('sourceType: $sourceType, ')
          ..write('sourceId: $sourceId, ')
          ..write('sourceTitle: $sourceTitle, ')
          ..write('wordId: $wordId, ')
          ..write('lemma: $lemma, ')
          ..write('definition: $definition, ')
          ..write('pronunciation: $pronunciation, ')
          ..write('contextMeaning: $contextMeaning, ')
          ..write('note: $note, ')
          ..write('sentence: $sentence, ')
          ..write('sentenceTranslation: $sentenceTranslation, ')
          ..write('paragraphIndex: $paragraphIndex, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ReadingDailyStatsRowsTable extends ReadingDailyStatsRows
    with TableInfo<$ReadingDailyStatsRowsTable, ReadingDailyStatsRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReadingDailyStatsRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _dateMeta = const VerificationMeta('date');
  @override
  late final GeneratedColumn<String> date = GeneratedColumn<String>(
    'date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _activeSecondsMeta = const VerificationMeta(
    'activeSeconds',
  );
  @override
  late final GeneratedColumn<int> activeSeconds = GeneratedColumn<int>(
    'active_seconds',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _wordsReadMeta = const VerificationMeta(
    'wordsRead',
  );
  @override
  late final GeneratedColumn<int> wordsRead = GeneratedColumn<int>(
    'words_read',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _articlesCompletedMeta = const VerificationMeta(
    'articlesCompleted',
  );
  @override
  late final GeneratedColumn<int> articlesCompleted = GeneratedColumn<int>(
    'articles_completed',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<String> updatedAt = GeneratedColumn<String>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    date,
    activeSeconds,
    wordsRead,
    articlesCompleted,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'reading_daily_stats';
  @override
  VerificationContext validateIntegrity(
    Insertable<ReadingDailyStatsRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('date')) {
      context.handle(
        _dateMeta,
        date.isAcceptableOrUnknown(data['date']!, _dateMeta),
      );
    } else if (isInserting) {
      context.missing(_dateMeta);
    }
    if (data.containsKey('active_seconds')) {
      context.handle(
        _activeSecondsMeta,
        activeSeconds.isAcceptableOrUnknown(
          data['active_seconds']!,
          _activeSecondsMeta,
        ),
      );
    }
    if (data.containsKey('words_read')) {
      context.handle(
        _wordsReadMeta,
        wordsRead.isAcceptableOrUnknown(data['words_read']!, _wordsReadMeta),
      );
    }
    if (data.containsKey('articles_completed')) {
      context.handle(
        _articlesCompletedMeta,
        articlesCompleted.isAcceptableOrUnknown(
          data['articles_completed']!,
          _articlesCompletedMeta,
        ),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {date};
  @override
  ReadingDailyStatsRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReadingDailyStatsRow(
      date: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}date'],
      )!,
      activeSeconds: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}active_seconds'],
      )!,
      wordsRead: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}words_read'],
      )!,
      articlesCompleted: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}articles_completed'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $ReadingDailyStatsRowsTable createAlias(String alias) {
    return $ReadingDailyStatsRowsTable(attachedDatabase, alias);
  }
}

class ReadingDailyStatsRow extends DataClass
    implements Insertable<ReadingDailyStatsRow> {
  final String date;
  final int activeSeconds;
  final int wordsRead;
  final int articlesCompleted;
  final String updatedAt;
  const ReadingDailyStatsRow({
    required this.date,
    required this.activeSeconds,
    required this.wordsRead,
    required this.articlesCompleted,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['date'] = Variable<String>(date);
    map['active_seconds'] = Variable<int>(activeSeconds);
    map['words_read'] = Variable<int>(wordsRead);
    map['articles_completed'] = Variable<int>(articlesCompleted);
    map['updated_at'] = Variable<String>(updatedAt);
    return map;
  }

  ReadingDailyStatsRowsCompanion toCompanion(bool nullToAbsent) {
    return ReadingDailyStatsRowsCompanion(
      date: Value(date),
      activeSeconds: Value(activeSeconds),
      wordsRead: Value(wordsRead),
      articlesCompleted: Value(articlesCompleted),
      updatedAt: Value(updatedAt),
    );
  }

  factory ReadingDailyStatsRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReadingDailyStatsRow(
      date: serializer.fromJson<String>(json['date']),
      activeSeconds: serializer.fromJson<int>(json['activeSeconds']),
      wordsRead: serializer.fromJson<int>(json['wordsRead']),
      articlesCompleted: serializer.fromJson<int>(json['articlesCompleted']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'date': serializer.toJson<String>(date),
      'activeSeconds': serializer.toJson<int>(activeSeconds),
      'wordsRead': serializer.toJson<int>(wordsRead),
      'articlesCompleted': serializer.toJson<int>(articlesCompleted),
      'updatedAt': serializer.toJson<String>(updatedAt),
    };
  }

  ReadingDailyStatsRow copyWith({
    String? date,
    int? activeSeconds,
    int? wordsRead,
    int? articlesCompleted,
    String? updatedAt,
  }) => ReadingDailyStatsRow(
    date: date ?? this.date,
    activeSeconds: activeSeconds ?? this.activeSeconds,
    wordsRead: wordsRead ?? this.wordsRead,
    articlesCompleted: articlesCompleted ?? this.articlesCompleted,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  ReadingDailyStatsRow copyWithCompanion(ReadingDailyStatsRowsCompanion data) {
    return ReadingDailyStatsRow(
      date: data.date.present ? data.date.value : this.date,
      activeSeconds: data.activeSeconds.present
          ? data.activeSeconds.value
          : this.activeSeconds,
      wordsRead: data.wordsRead.present ? data.wordsRead.value : this.wordsRead,
      articlesCompleted: data.articlesCompleted.present
          ? data.articlesCompleted.value
          : this.articlesCompleted,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReadingDailyStatsRow(')
          ..write('date: $date, ')
          ..write('activeSeconds: $activeSeconds, ')
          ..write('wordsRead: $wordsRead, ')
          ..write('articlesCompleted: $articlesCompleted, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(date, activeSeconds, wordsRead, articlesCompleted, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReadingDailyStatsRow &&
          other.date == this.date &&
          other.activeSeconds == this.activeSeconds &&
          other.wordsRead == this.wordsRead &&
          other.articlesCompleted == this.articlesCompleted &&
          other.updatedAt == this.updatedAt);
}

class ReadingDailyStatsRowsCompanion
    extends UpdateCompanion<ReadingDailyStatsRow> {
  final Value<String> date;
  final Value<int> activeSeconds;
  final Value<int> wordsRead;
  final Value<int> articlesCompleted;
  final Value<String> updatedAt;
  final Value<int> rowid;
  const ReadingDailyStatsRowsCompanion({
    this.date = const Value.absent(),
    this.activeSeconds = const Value.absent(),
    this.wordsRead = const Value.absent(),
    this.articlesCompleted = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ReadingDailyStatsRowsCompanion.insert({
    required String date,
    this.activeSeconds = const Value.absent(),
    this.wordsRead = const Value.absent(),
    this.articlesCompleted = const Value.absent(),
    required String updatedAt,
    this.rowid = const Value.absent(),
  }) : date = Value(date),
       updatedAt = Value(updatedAt);
  static Insertable<ReadingDailyStatsRow> custom({
    Expression<String>? date,
    Expression<int>? activeSeconds,
    Expression<int>? wordsRead,
    Expression<int>? articlesCompleted,
    Expression<String>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (date != null) 'date': date,
      if (activeSeconds != null) 'active_seconds': activeSeconds,
      if (wordsRead != null) 'words_read': wordsRead,
      if (articlesCompleted != null) 'articles_completed': articlesCompleted,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ReadingDailyStatsRowsCompanion copyWith({
    Value<String>? date,
    Value<int>? activeSeconds,
    Value<int>? wordsRead,
    Value<int>? articlesCompleted,
    Value<String>? updatedAt,
    Value<int>? rowid,
  }) {
    return ReadingDailyStatsRowsCompanion(
      date: date ?? this.date,
      activeSeconds: activeSeconds ?? this.activeSeconds,
      wordsRead: wordsRead ?? this.wordsRead,
      articlesCompleted: articlesCompleted ?? this.articlesCompleted,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (date.present) {
      map['date'] = Variable<String>(date.value);
    }
    if (activeSeconds.present) {
      map['active_seconds'] = Variable<int>(activeSeconds.value);
    }
    if (wordsRead.present) {
      map['words_read'] = Variable<int>(wordsRead.value);
    }
    if (articlesCompleted.present) {
      map['articles_completed'] = Variable<int>(articlesCompleted.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<String>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReadingDailyStatsRowsCompanion(')
          ..write('date: $date, ')
          ..write('activeSeconds: $activeSeconds, ')
          ..write('wordsRead: $wordsRead, ')
          ..write('articlesCompleted: $articlesCompleted, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ReadingAiCacheRowsTable extends ReadingAiCacheRows
    with TableInfo<$ReadingAiCacheRowsTable, ReadingAiCacheRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReadingAiCacheRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _contentMeta = const VerificationMeta(
    'content',
  );
  @override
  late final GeneratedColumn<String> content = GeneratedColumn<String>(
    'content',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<String> createdAt = GeneratedColumn<String>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, kind, content, createdAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'reading_ai_cache';
  @override
  VerificationContext validateIntegrity(
    Insertable<ReadingAiCacheRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('content')) {
      context.handle(
        _contentMeta,
        content.isAcceptableOrUnknown(data['content']!, _contentMeta),
      );
    } else if (isInserting) {
      context.missing(_contentMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  ReadingAiCacheRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReadingAiCacheRow(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      content: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $ReadingAiCacheRowsTable createAlias(String alias) {
    return $ReadingAiCacheRowsTable(attachedDatabase, alias);
  }
}

class ReadingAiCacheRow extends DataClass
    implements Insertable<ReadingAiCacheRow> {
  final String key;
  final String kind;
  final String content;
  final String createdAt;
  const ReadingAiCacheRow({
    required this.key,
    required this.kind,
    required this.content,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['kind'] = Variable<String>(kind);
    map['content'] = Variable<String>(content);
    map['created_at'] = Variable<String>(createdAt);
    return map;
  }

  ReadingAiCacheRowsCompanion toCompanion(bool nullToAbsent) {
    return ReadingAiCacheRowsCompanion(
      key: Value(key),
      kind: Value(kind),
      content: Value(content),
      createdAt: Value(createdAt),
    );
  }

  factory ReadingAiCacheRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReadingAiCacheRow(
      key: serializer.fromJson<String>(json['key']),
      kind: serializer.fromJson<String>(json['kind']),
      content: serializer.fromJson<String>(json['content']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'kind': serializer.toJson<String>(kind),
      'content': serializer.toJson<String>(content),
      'createdAt': serializer.toJson<String>(createdAt),
    };
  }

  ReadingAiCacheRow copyWith({
    String? key,
    String? kind,
    String? content,
    String? createdAt,
  }) => ReadingAiCacheRow(
    key: key ?? this.key,
    kind: kind ?? this.kind,
    content: content ?? this.content,
    createdAt: createdAt ?? this.createdAt,
  );
  ReadingAiCacheRow copyWithCompanion(ReadingAiCacheRowsCompanion data) {
    return ReadingAiCacheRow(
      key: data.key.present ? data.key.value : this.key,
      kind: data.kind.present ? data.kind.value : this.kind,
      content: data.content.present ? data.content.value : this.content,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReadingAiCacheRow(')
          ..write('key: $key, ')
          ..write('kind: $kind, ')
          ..write('content: $content, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, kind, content, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReadingAiCacheRow &&
          other.key == this.key &&
          other.kind == this.kind &&
          other.content == this.content &&
          other.createdAt == this.createdAt);
}

class ReadingAiCacheRowsCompanion extends UpdateCompanion<ReadingAiCacheRow> {
  final Value<String> key;
  final Value<String> kind;
  final Value<String> content;
  final Value<String> createdAt;
  final Value<int> rowid;
  const ReadingAiCacheRowsCompanion({
    this.key = const Value.absent(),
    this.kind = const Value.absent(),
    this.content = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ReadingAiCacheRowsCompanion.insert({
    required String key,
    required String kind,
    required String content,
    required String createdAt,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       kind = Value(kind),
       content = Value(content),
       createdAt = Value(createdAt);
  static Insertable<ReadingAiCacheRow> custom({
    Expression<String>? key,
    Expression<String>? kind,
    Expression<String>? content,
    Expression<String>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (kind != null) 'kind': kind,
      if (content != null) 'content': content,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ReadingAiCacheRowsCompanion copyWith({
    Value<String>? key,
    Value<String>? kind,
    Value<String>? content,
    Value<String>? createdAt,
    Value<int>? rowid,
  }) {
    return ReadingAiCacheRowsCompanion(
      key: key ?? this.key,
      kind: kind ?? this.kind,
      content: content ?? this.content,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (content.present) {
      map['content'] = Variable<String>(content.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<String>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReadingAiCacheRowsCompanion(')
          ..write('key: $key, ')
          ..write('kind: $kind, ')
          ..write('content: $content, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ReadingSettingsRowsTable extends ReadingSettingsRows
    with TableInfo<$ReadingSettingsRowsTable, ReadingSettingsRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReadingSettingsRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<String> updatedAt = GeneratedColumn<String>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value, updatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'reading_settings';
  @override
  VerificationContext validateIntegrity(
    Insertable<ReadingSettingsRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  ReadingSettingsRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReadingSettingsRow(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $ReadingSettingsRowsTable createAlias(String alias) {
    return $ReadingSettingsRowsTable(attachedDatabase, alias);
  }
}

class ReadingSettingsRow extends DataClass
    implements Insertable<ReadingSettingsRow> {
  final String key;
  final String value;
  final String updatedAt;
  const ReadingSettingsRow({
    required this.key,
    required this.value,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    map['updated_at'] = Variable<String>(updatedAt);
    return map;
  }

  ReadingSettingsRowsCompanion toCompanion(bool nullToAbsent) {
    return ReadingSettingsRowsCompanion(
      key: Value(key),
      value: Value(value),
      updatedAt: Value(updatedAt),
    );
  }

  factory ReadingSettingsRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReadingSettingsRow(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
      'updatedAt': serializer.toJson<String>(updatedAt),
    };
  }

  ReadingSettingsRow copyWith({
    String? key,
    String? value,
    String? updatedAt,
  }) => ReadingSettingsRow(
    key: key ?? this.key,
    value: value ?? this.value,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  ReadingSettingsRow copyWithCompanion(ReadingSettingsRowsCompanion data) {
    return ReadingSettingsRow(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReadingSettingsRow(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReadingSettingsRow &&
          other.key == this.key &&
          other.value == this.value &&
          other.updatedAt == this.updatedAt);
}

class ReadingSettingsRowsCompanion extends UpdateCompanion<ReadingSettingsRow> {
  final Value<String> key;
  final Value<String> value;
  final Value<String> updatedAt;
  final Value<int> rowid;
  const ReadingSettingsRowsCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ReadingSettingsRowsCompanion.insert({
    required String key,
    required String value,
    required String updatedAt,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value),
       updatedAt = Value(updatedAt);
  static Insertable<ReadingSettingsRow> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<String>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ReadingSettingsRowsCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<String>? updatedAt,
    Value<int>? rowid,
  }) {
    return ReadingSettingsRowsCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<String>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReadingSettingsRowsCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ReadingCustomFeedsTable extends ReadingCustomFeeds
    with TableInfo<$ReadingCustomFeedsTable, ReadingCustomFeed> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReadingCustomFeedsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _feedUrlMeta = const VerificationMeta(
    'feedUrl',
  );
  @override
  late final GeneratedColumn<String> feedUrl = GeneratedColumn<String>(
    'feed_url',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _siteUrlMeta = const VerificationMeta(
    'siteUrl',
  );
  @override
  late final GeneratedColumn<String> siteUrl = GeneratedColumn<String>(
    'site_url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _categoryMeta = const VerificationMeta(
    'category',
  );
  @override
  late final GeneratedColumn<String> category = GeneratedColumn<String>(
    'category',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('society'),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<String> createdAt = GeneratedColumn<String>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<String> updatedAt = GeneratedColumn<String>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    title,
    feedUrl,
    siteUrl,
    category,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'reading_custom_feeds';
  @override
  VerificationContext validateIntegrity(
    Insertable<ReadingCustomFeed> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('feed_url')) {
      context.handle(
        _feedUrlMeta,
        feedUrl.isAcceptableOrUnknown(data['feed_url']!, _feedUrlMeta),
      );
    } else if (isInserting) {
      context.missing(_feedUrlMeta);
    }
    if (data.containsKey('site_url')) {
      context.handle(
        _siteUrlMeta,
        siteUrl.isAcceptableOrUnknown(data['site_url']!, _siteUrlMeta),
      );
    }
    if (data.containsKey('category')) {
      context.handle(
        _categoryMeta,
        category.isAcceptableOrUnknown(data['category']!, _categoryMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {feedUrl},
  ];
  @override
  ReadingCustomFeed map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReadingCustomFeed(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      feedUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}feed_url'],
      )!,
      siteUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}site_url'],
      ),
      category: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $ReadingCustomFeedsTable createAlias(String alias) {
    return $ReadingCustomFeedsTable(attachedDatabase, alias);
  }
}

class ReadingCustomFeed extends DataClass
    implements Insertable<ReadingCustomFeed> {
  final String id;
  final String title;
  final String feedUrl;
  final String? siteUrl;
  final String category;
  final String createdAt;
  final String updatedAt;
  const ReadingCustomFeed({
    required this.id,
    required this.title,
    required this.feedUrl,
    this.siteUrl,
    required this.category,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['title'] = Variable<String>(title);
    map['feed_url'] = Variable<String>(feedUrl);
    if (!nullToAbsent || siteUrl != null) {
      map['site_url'] = Variable<String>(siteUrl);
    }
    map['category'] = Variable<String>(category);
    map['created_at'] = Variable<String>(createdAt);
    map['updated_at'] = Variable<String>(updatedAt);
    return map;
  }

  ReadingCustomFeedsCompanion toCompanion(bool nullToAbsent) {
    return ReadingCustomFeedsCompanion(
      id: Value(id),
      title: Value(title),
      feedUrl: Value(feedUrl),
      siteUrl: siteUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(siteUrl),
      category: Value(category),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory ReadingCustomFeed.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReadingCustomFeed(
      id: serializer.fromJson<String>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      feedUrl: serializer.fromJson<String>(json['feedUrl']),
      siteUrl: serializer.fromJson<String?>(json['siteUrl']),
      category: serializer.fromJson<String>(json['category']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'title': serializer.toJson<String>(title),
      'feedUrl': serializer.toJson<String>(feedUrl),
      'siteUrl': serializer.toJson<String?>(siteUrl),
      'category': serializer.toJson<String>(category),
      'createdAt': serializer.toJson<String>(createdAt),
      'updatedAt': serializer.toJson<String>(updatedAt),
    };
  }

  ReadingCustomFeed copyWith({
    String? id,
    String? title,
    String? feedUrl,
    Value<String?> siteUrl = const Value.absent(),
    String? category,
    String? createdAt,
    String? updatedAt,
  }) => ReadingCustomFeed(
    id: id ?? this.id,
    title: title ?? this.title,
    feedUrl: feedUrl ?? this.feedUrl,
    siteUrl: siteUrl.present ? siteUrl.value : this.siteUrl,
    category: category ?? this.category,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  ReadingCustomFeed copyWithCompanion(ReadingCustomFeedsCompanion data) {
    return ReadingCustomFeed(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      feedUrl: data.feedUrl.present ? data.feedUrl.value : this.feedUrl,
      siteUrl: data.siteUrl.present ? data.siteUrl.value : this.siteUrl,
      category: data.category.present ? data.category.value : this.category,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReadingCustomFeed(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('feedUrl: $feedUrl, ')
          ..write('siteUrl: $siteUrl, ')
          ..write('category: $category, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, title, feedUrl, siteUrl, category, createdAt, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReadingCustomFeed &&
          other.id == this.id &&
          other.title == this.title &&
          other.feedUrl == this.feedUrl &&
          other.siteUrl == this.siteUrl &&
          other.category == this.category &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class ReadingCustomFeedsCompanion extends UpdateCompanion<ReadingCustomFeed> {
  final Value<String> id;
  final Value<String> title;
  final Value<String> feedUrl;
  final Value<String?> siteUrl;
  final Value<String> category;
  final Value<String> createdAt;
  final Value<String> updatedAt;
  final Value<int> rowid;
  const ReadingCustomFeedsCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.feedUrl = const Value.absent(),
    this.siteUrl = const Value.absent(),
    this.category = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ReadingCustomFeedsCompanion.insert({
    required String id,
    required String title,
    required String feedUrl,
    this.siteUrl = const Value.absent(),
    this.category = const Value.absent(),
    required String createdAt,
    required String updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       title = Value(title),
       feedUrl = Value(feedUrl),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<ReadingCustomFeed> custom({
    Expression<String>? id,
    Expression<String>? title,
    Expression<String>? feedUrl,
    Expression<String>? siteUrl,
    Expression<String>? category,
    Expression<String>? createdAt,
    Expression<String>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (feedUrl != null) 'feed_url': feedUrl,
      if (siteUrl != null) 'site_url': siteUrl,
      if (category != null) 'category': category,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ReadingCustomFeedsCompanion copyWith({
    Value<String>? id,
    Value<String>? title,
    Value<String>? feedUrl,
    Value<String?>? siteUrl,
    Value<String>? category,
    Value<String>? createdAt,
    Value<String>? updatedAt,
    Value<int>? rowid,
  }) {
    return ReadingCustomFeedsCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      feedUrl: feedUrl ?? this.feedUrl,
      siteUrl: siteUrl ?? this.siteUrl,
      category: category ?? this.category,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (feedUrl.present) {
      map['feed_url'] = Variable<String>(feedUrl.value);
    }
    if (siteUrl.present) {
      map['site_url'] = Variable<String>(siteUrl.value);
    }
    if (category.present) {
      map['category'] = Variable<String>(category.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<String>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<String>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReadingCustomFeedsCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('feedUrl: $feedUrl, ')
          ..write('siteUrl: $siteUrl, ')
          ..write('category: $category, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $WordLookupCacheRowsTable extends WordLookupCacheRows
    with TableInfo<$WordLookupCacheRowsTable, WordLookupCacheRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $WordLookupCacheRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lemmaMeta = const VerificationMeta('lemma');
  @override
  late final GeneratedColumn<String> lemma = GeneratedColumn<String>(
    'lemma',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _definitionMeta = const VerificationMeta(
    'definition',
  );
  @override
  late final GeneratedColumn<String> definition = GeneratedColumn<String>(
    'definition',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pronunciationMeta = const VerificationMeta(
    'pronunciation',
  );
  @override
  late final GeneratedColumn<String> pronunciation = GeneratedColumn<String>(
    'pronunciation',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _pronunciationUkMeta = const VerificationMeta(
    'pronunciationUk',
  );
  @override
  late final GeneratedColumn<String> pronunciationUk = GeneratedColumn<String>(
    'pronunciation_uk',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _pronunciationUsMeta = const VerificationMeta(
    'pronunciationUs',
  );
  @override
  late final GeneratedColumn<String> pronunciationUs = GeneratedColumn<String>(
    'pronunciation_us',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _partOfSpeechMeta = const VerificationMeta(
    'partOfSpeech',
  );
  @override
  late final GeneratedColumn<String> partOfSpeech = GeneratedColumn<String>(
    'part_of_speech',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('other'),
  );
  static const VerificationMeta _exampleMeta = const VerificationMeta(
    'example',
  );
  @override
  late final GeneratedColumn<String> example = GeneratedColumn<String>(
    'example',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _exampleTranslationMeta =
      const VerificationMeta('exampleTranslation');
  @override
  late final GeneratedColumn<String> exampleTranslation =
      GeneratedColumn<String>(
        'example_translation',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _englishDefinitionMeta = const VerificationMeta(
    'englishDefinition',
  );
  @override
  late final GeneratedColumn<String> englishDefinition =
      GeneratedColumn<String>(
        'english_definition',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _examTagsMeta = const VerificationMeta(
    'examTags',
  );
  @override
  late final GeneratedColumn<String> examTags = GeneratedColumn<String>(
    'exam_tags',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _collinsStarsMeta = const VerificationMeta(
    'collinsStars',
  );
  @override
  late final GeneratedColumn<int> collinsStars = GeneratedColumn<int>(
    'collins_stars',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _isOxford3000Meta = const VerificationMeta(
    'isOxford3000',
  );
  @override
  late final GeneratedColumn<bool> isOxford3000 = GeneratedColumn<bool>(
    'is_oxford3000',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_oxford3000" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _wordFormsMeta = const VerificationMeta(
    'wordForms',
  );
  @override
  late final GeneratedColumn<String> wordForms = GeneratedColumn<String>(
    'word_forms',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _examplesMeta = const VerificationMeta(
    'examples',
  );
  @override
  late final GeneratedColumn<String> examples = GeneratedColumn<String>(
    'examples',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<String> updatedAt = GeneratedColumn<String>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    key,
    lemma,
    definition,
    pronunciation,
    pronunciationUk,
    pronunciationUs,
    partOfSpeech,
    example,
    exampleTranslation,
    englishDefinition,
    examTags,
    collinsStars,
    isOxford3000,
    wordForms,
    examples,
    source,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'word_lookup_cache';
  @override
  VerificationContext validateIntegrity(
    Insertable<WordLookupCacheRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('lemma')) {
      context.handle(
        _lemmaMeta,
        lemma.isAcceptableOrUnknown(data['lemma']!, _lemmaMeta),
      );
    } else if (isInserting) {
      context.missing(_lemmaMeta);
    }
    if (data.containsKey('definition')) {
      context.handle(
        _definitionMeta,
        definition.isAcceptableOrUnknown(data['definition']!, _definitionMeta),
      );
    } else if (isInserting) {
      context.missing(_definitionMeta);
    }
    if (data.containsKey('pronunciation')) {
      context.handle(
        _pronunciationMeta,
        pronunciation.isAcceptableOrUnknown(
          data['pronunciation']!,
          _pronunciationMeta,
        ),
      );
    }
    if (data.containsKey('pronunciation_uk')) {
      context.handle(
        _pronunciationUkMeta,
        pronunciationUk.isAcceptableOrUnknown(
          data['pronunciation_uk']!,
          _pronunciationUkMeta,
        ),
      );
    }
    if (data.containsKey('pronunciation_us')) {
      context.handle(
        _pronunciationUsMeta,
        pronunciationUs.isAcceptableOrUnknown(
          data['pronunciation_us']!,
          _pronunciationUsMeta,
        ),
      );
    }
    if (data.containsKey('part_of_speech')) {
      context.handle(
        _partOfSpeechMeta,
        partOfSpeech.isAcceptableOrUnknown(
          data['part_of_speech']!,
          _partOfSpeechMeta,
        ),
      );
    }
    if (data.containsKey('example')) {
      context.handle(
        _exampleMeta,
        example.isAcceptableOrUnknown(data['example']!, _exampleMeta),
      );
    }
    if (data.containsKey('example_translation')) {
      context.handle(
        _exampleTranslationMeta,
        exampleTranslation.isAcceptableOrUnknown(
          data['example_translation']!,
          _exampleTranslationMeta,
        ),
      );
    }
    if (data.containsKey('english_definition')) {
      context.handle(
        _englishDefinitionMeta,
        englishDefinition.isAcceptableOrUnknown(
          data['english_definition']!,
          _englishDefinitionMeta,
        ),
      );
    }
    if (data.containsKey('exam_tags')) {
      context.handle(
        _examTagsMeta,
        examTags.isAcceptableOrUnknown(data['exam_tags']!, _examTagsMeta),
      );
    }
    if (data.containsKey('collins_stars')) {
      context.handle(
        _collinsStarsMeta,
        collinsStars.isAcceptableOrUnknown(
          data['collins_stars']!,
          _collinsStarsMeta,
        ),
      );
    }
    if (data.containsKey('is_oxford3000')) {
      context.handle(
        _isOxford3000Meta,
        isOxford3000.isAcceptableOrUnknown(
          data['is_oxford3000']!,
          _isOxford3000Meta,
        ),
      );
    }
    if (data.containsKey('word_forms')) {
      context.handle(
        _wordFormsMeta,
        wordForms.isAcceptableOrUnknown(data['word_forms']!, _wordFormsMeta),
      );
    }
    if (data.containsKey('examples')) {
      context.handle(
        _examplesMeta,
        examples.isAcceptableOrUnknown(data['examples']!, _examplesMeta),
      );
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  WordLookupCacheRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return WordLookupCacheRow(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      lemma: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}lemma'],
      )!,
      definition: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}definition'],
      )!,
      pronunciation: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pronunciation'],
      ),
      pronunciationUk: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pronunciation_uk'],
      ),
      pronunciationUs: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pronunciation_us'],
      ),
      partOfSpeech: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}part_of_speech'],
      )!,
      example: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}example'],
      ),
      exampleTranslation: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}example_translation'],
      ),
      englishDefinition: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}english_definition'],
      ),
      examTags: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}exam_tags'],
      ),
      collinsStars: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}collins_stars'],
      )!,
      isOxford3000: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_oxford3000'],
      )!,
      wordForms: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}word_forms'],
      ),
      examples: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}examples'],
      ),
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $WordLookupCacheRowsTable createAlias(String alias) {
    return $WordLookupCacheRowsTable(attachedDatabase, alias);
  }
}

class WordLookupCacheRow extends DataClass
    implements Insertable<WordLookupCacheRow> {
  final String key;
  final String lemma;
  final String definition;
  final String? pronunciation;
  final String? pronunciationUk;
  final String? pronunciationUs;
  final String partOfSpeech;
  final String? example;
  final String? exampleTranslation;
  final String? englishDefinition;
  final String? examTags;
  final int collinsStars;
  final bool isOxford3000;
  final String? wordForms;
  final String? examples;
  final String source;
  final String updatedAt;
  const WordLookupCacheRow({
    required this.key,
    required this.lemma,
    required this.definition,
    this.pronunciation,
    this.pronunciationUk,
    this.pronunciationUs,
    required this.partOfSpeech,
    this.example,
    this.exampleTranslation,
    this.englishDefinition,
    this.examTags,
    required this.collinsStars,
    required this.isOxford3000,
    this.wordForms,
    this.examples,
    required this.source,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['lemma'] = Variable<String>(lemma);
    map['definition'] = Variable<String>(definition);
    if (!nullToAbsent || pronunciation != null) {
      map['pronunciation'] = Variable<String>(pronunciation);
    }
    if (!nullToAbsent || pronunciationUk != null) {
      map['pronunciation_uk'] = Variable<String>(pronunciationUk);
    }
    if (!nullToAbsent || pronunciationUs != null) {
      map['pronunciation_us'] = Variable<String>(pronunciationUs);
    }
    map['part_of_speech'] = Variable<String>(partOfSpeech);
    if (!nullToAbsent || example != null) {
      map['example'] = Variable<String>(example);
    }
    if (!nullToAbsent || exampleTranslation != null) {
      map['example_translation'] = Variable<String>(exampleTranslation);
    }
    if (!nullToAbsent || englishDefinition != null) {
      map['english_definition'] = Variable<String>(englishDefinition);
    }
    if (!nullToAbsent || examTags != null) {
      map['exam_tags'] = Variable<String>(examTags);
    }
    map['collins_stars'] = Variable<int>(collinsStars);
    map['is_oxford3000'] = Variable<bool>(isOxford3000);
    if (!nullToAbsent || wordForms != null) {
      map['word_forms'] = Variable<String>(wordForms);
    }
    if (!nullToAbsent || examples != null) {
      map['examples'] = Variable<String>(examples);
    }
    map['source'] = Variable<String>(source);
    map['updated_at'] = Variable<String>(updatedAt);
    return map;
  }

  WordLookupCacheRowsCompanion toCompanion(bool nullToAbsent) {
    return WordLookupCacheRowsCompanion(
      key: Value(key),
      lemma: Value(lemma),
      definition: Value(definition),
      pronunciation: pronunciation == null && nullToAbsent
          ? const Value.absent()
          : Value(pronunciation),
      pronunciationUk: pronunciationUk == null && nullToAbsent
          ? const Value.absent()
          : Value(pronunciationUk),
      pronunciationUs: pronunciationUs == null && nullToAbsent
          ? const Value.absent()
          : Value(pronunciationUs),
      partOfSpeech: Value(partOfSpeech),
      example: example == null && nullToAbsent
          ? const Value.absent()
          : Value(example),
      exampleTranslation: exampleTranslation == null && nullToAbsent
          ? const Value.absent()
          : Value(exampleTranslation),
      englishDefinition: englishDefinition == null && nullToAbsent
          ? const Value.absent()
          : Value(englishDefinition),
      examTags: examTags == null && nullToAbsent
          ? const Value.absent()
          : Value(examTags),
      collinsStars: Value(collinsStars),
      isOxford3000: Value(isOxford3000),
      wordForms: wordForms == null && nullToAbsent
          ? const Value.absent()
          : Value(wordForms),
      examples: examples == null && nullToAbsent
          ? const Value.absent()
          : Value(examples),
      source: Value(source),
      updatedAt: Value(updatedAt),
    );
  }

  factory WordLookupCacheRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return WordLookupCacheRow(
      key: serializer.fromJson<String>(json['key']),
      lemma: serializer.fromJson<String>(json['lemma']),
      definition: serializer.fromJson<String>(json['definition']),
      pronunciation: serializer.fromJson<String?>(json['pronunciation']),
      pronunciationUk: serializer.fromJson<String?>(json['pronunciationUk']),
      pronunciationUs: serializer.fromJson<String?>(json['pronunciationUs']),
      partOfSpeech: serializer.fromJson<String>(json['partOfSpeech']),
      example: serializer.fromJson<String?>(json['example']),
      exampleTranslation: serializer.fromJson<String?>(
        json['exampleTranslation'],
      ),
      englishDefinition: serializer.fromJson<String?>(
        json['englishDefinition'],
      ),
      examTags: serializer.fromJson<String?>(json['examTags']),
      collinsStars: serializer.fromJson<int>(json['collinsStars']),
      isOxford3000: serializer.fromJson<bool>(json['isOxford3000']),
      wordForms: serializer.fromJson<String?>(json['wordForms']),
      examples: serializer.fromJson<String?>(json['examples']),
      source: serializer.fromJson<String>(json['source']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'lemma': serializer.toJson<String>(lemma),
      'definition': serializer.toJson<String>(definition),
      'pronunciation': serializer.toJson<String?>(pronunciation),
      'pronunciationUk': serializer.toJson<String?>(pronunciationUk),
      'pronunciationUs': serializer.toJson<String?>(pronunciationUs),
      'partOfSpeech': serializer.toJson<String>(partOfSpeech),
      'example': serializer.toJson<String?>(example),
      'exampleTranslation': serializer.toJson<String?>(exampleTranslation),
      'englishDefinition': serializer.toJson<String?>(englishDefinition),
      'examTags': serializer.toJson<String?>(examTags),
      'collinsStars': serializer.toJson<int>(collinsStars),
      'isOxford3000': serializer.toJson<bool>(isOxford3000),
      'wordForms': serializer.toJson<String?>(wordForms),
      'examples': serializer.toJson<String?>(examples),
      'source': serializer.toJson<String>(source),
      'updatedAt': serializer.toJson<String>(updatedAt),
    };
  }

  WordLookupCacheRow copyWith({
    String? key,
    String? lemma,
    String? definition,
    Value<String?> pronunciation = const Value.absent(),
    Value<String?> pronunciationUk = const Value.absent(),
    Value<String?> pronunciationUs = const Value.absent(),
    String? partOfSpeech,
    Value<String?> example = const Value.absent(),
    Value<String?> exampleTranslation = const Value.absent(),
    Value<String?> englishDefinition = const Value.absent(),
    Value<String?> examTags = const Value.absent(),
    int? collinsStars,
    bool? isOxford3000,
    Value<String?> wordForms = const Value.absent(),
    Value<String?> examples = const Value.absent(),
    String? source,
    String? updatedAt,
  }) => WordLookupCacheRow(
    key: key ?? this.key,
    lemma: lemma ?? this.lemma,
    definition: definition ?? this.definition,
    pronunciation: pronunciation.present
        ? pronunciation.value
        : this.pronunciation,
    pronunciationUk: pronunciationUk.present
        ? pronunciationUk.value
        : this.pronunciationUk,
    pronunciationUs: pronunciationUs.present
        ? pronunciationUs.value
        : this.pronunciationUs,
    partOfSpeech: partOfSpeech ?? this.partOfSpeech,
    example: example.present ? example.value : this.example,
    exampleTranslation: exampleTranslation.present
        ? exampleTranslation.value
        : this.exampleTranslation,
    englishDefinition: englishDefinition.present
        ? englishDefinition.value
        : this.englishDefinition,
    examTags: examTags.present ? examTags.value : this.examTags,
    collinsStars: collinsStars ?? this.collinsStars,
    isOxford3000: isOxford3000 ?? this.isOxford3000,
    wordForms: wordForms.present ? wordForms.value : this.wordForms,
    examples: examples.present ? examples.value : this.examples,
    source: source ?? this.source,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  WordLookupCacheRow copyWithCompanion(WordLookupCacheRowsCompanion data) {
    return WordLookupCacheRow(
      key: data.key.present ? data.key.value : this.key,
      lemma: data.lemma.present ? data.lemma.value : this.lemma,
      definition: data.definition.present
          ? data.definition.value
          : this.definition,
      pronunciation: data.pronunciation.present
          ? data.pronunciation.value
          : this.pronunciation,
      pronunciationUk: data.pronunciationUk.present
          ? data.pronunciationUk.value
          : this.pronunciationUk,
      pronunciationUs: data.pronunciationUs.present
          ? data.pronunciationUs.value
          : this.pronunciationUs,
      partOfSpeech: data.partOfSpeech.present
          ? data.partOfSpeech.value
          : this.partOfSpeech,
      example: data.example.present ? data.example.value : this.example,
      exampleTranslation: data.exampleTranslation.present
          ? data.exampleTranslation.value
          : this.exampleTranslation,
      englishDefinition: data.englishDefinition.present
          ? data.englishDefinition.value
          : this.englishDefinition,
      examTags: data.examTags.present ? data.examTags.value : this.examTags,
      collinsStars: data.collinsStars.present
          ? data.collinsStars.value
          : this.collinsStars,
      isOxford3000: data.isOxford3000.present
          ? data.isOxford3000.value
          : this.isOxford3000,
      wordForms: data.wordForms.present ? data.wordForms.value : this.wordForms,
      examples: data.examples.present ? data.examples.value : this.examples,
      source: data.source.present ? data.source.value : this.source,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('WordLookupCacheRow(')
          ..write('key: $key, ')
          ..write('lemma: $lemma, ')
          ..write('definition: $definition, ')
          ..write('pronunciation: $pronunciation, ')
          ..write('pronunciationUk: $pronunciationUk, ')
          ..write('pronunciationUs: $pronunciationUs, ')
          ..write('partOfSpeech: $partOfSpeech, ')
          ..write('example: $example, ')
          ..write('exampleTranslation: $exampleTranslation, ')
          ..write('englishDefinition: $englishDefinition, ')
          ..write('examTags: $examTags, ')
          ..write('collinsStars: $collinsStars, ')
          ..write('isOxford3000: $isOxford3000, ')
          ..write('wordForms: $wordForms, ')
          ..write('examples: $examples, ')
          ..write('source: $source, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    key,
    lemma,
    definition,
    pronunciation,
    pronunciationUk,
    pronunciationUs,
    partOfSpeech,
    example,
    exampleTranslation,
    englishDefinition,
    examTags,
    collinsStars,
    isOxford3000,
    wordForms,
    examples,
    source,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is WordLookupCacheRow &&
          other.key == this.key &&
          other.lemma == this.lemma &&
          other.definition == this.definition &&
          other.pronunciation == this.pronunciation &&
          other.pronunciationUk == this.pronunciationUk &&
          other.pronunciationUs == this.pronunciationUs &&
          other.partOfSpeech == this.partOfSpeech &&
          other.example == this.example &&
          other.exampleTranslation == this.exampleTranslation &&
          other.englishDefinition == this.englishDefinition &&
          other.examTags == this.examTags &&
          other.collinsStars == this.collinsStars &&
          other.isOxford3000 == this.isOxford3000 &&
          other.wordForms == this.wordForms &&
          other.examples == this.examples &&
          other.source == this.source &&
          other.updatedAt == this.updatedAt);
}

class WordLookupCacheRowsCompanion extends UpdateCompanion<WordLookupCacheRow> {
  final Value<String> key;
  final Value<String> lemma;
  final Value<String> definition;
  final Value<String?> pronunciation;
  final Value<String?> pronunciationUk;
  final Value<String?> pronunciationUs;
  final Value<String> partOfSpeech;
  final Value<String?> example;
  final Value<String?> exampleTranslation;
  final Value<String?> englishDefinition;
  final Value<String?> examTags;
  final Value<int> collinsStars;
  final Value<bool> isOxford3000;
  final Value<String?> wordForms;
  final Value<String?> examples;
  final Value<String> source;
  final Value<String> updatedAt;
  final Value<int> rowid;
  const WordLookupCacheRowsCompanion({
    this.key = const Value.absent(),
    this.lemma = const Value.absent(),
    this.definition = const Value.absent(),
    this.pronunciation = const Value.absent(),
    this.pronunciationUk = const Value.absent(),
    this.pronunciationUs = const Value.absent(),
    this.partOfSpeech = const Value.absent(),
    this.example = const Value.absent(),
    this.exampleTranslation = const Value.absent(),
    this.englishDefinition = const Value.absent(),
    this.examTags = const Value.absent(),
    this.collinsStars = const Value.absent(),
    this.isOxford3000 = const Value.absent(),
    this.wordForms = const Value.absent(),
    this.examples = const Value.absent(),
    this.source = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  WordLookupCacheRowsCompanion.insert({
    required String key,
    required String lemma,
    required String definition,
    this.pronunciation = const Value.absent(),
    this.pronunciationUk = const Value.absent(),
    this.pronunciationUs = const Value.absent(),
    this.partOfSpeech = const Value.absent(),
    this.example = const Value.absent(),
    this.exampleTranslation = const Value.absent(),
    this.englishDefinition = const Value.absent(),
    this.examTags = const Value.absent(),
    this.collinsStars = const Value.absent(),
    this.isOxford3000 = const Value.absent(),
    this.wordForms = const Value.absent(),
    this.examples = const Value.absent(),
    required String source,
    required String updatedAt,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       lemma = Value(lemma),
       definition = Value(definition),
       source = Value(source),
       updatedAt = Value(updatedAt);
  static Insertable<WordLookupCacheRow> custom({
    Expression<String>? key,
    Expression<String>? lemma,
    Expression<String>? definition,
    Expression<String>? pronunciation,
    Expression<String>? pronunciationUk,
    Expression<String>? pronunciationUs,
    Expression<String>? partOfSpeech,
    Expression<String>? example,
    Expression<String>? exampleTranslation,
    Expression<String>? englishDefinition,
    Expression<String>? examTags,
    Expression<int>? collinsStars,
    Expression<bool>? isOxford3000,
    Expression<String>? wordForms,
    Expression<String>? examples,
    Expression<String>? source,
    Expression<String>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (lemma != null) 'lemma': lemma,
      if (definition != null) 'definition': definition,
      if (pronunciation != null) 'pronunciation': pronunciation,
      if (pronunciationUk != null) 'pronunciation_uk': pronunciationUk,
      if (pronunciationUs != null) 'pronunciation_us': pronunciationUs,
      if (partOfSpeech != null) 'part_of_speech': partOfSpeech,
      if (example != null) 'example': example,
      if (exampleTranslation != null) 'example_translation': exampleTranslation,
      if (englishDefinition != null) 'english_definition': englishDefinition,
      if (examTags != null) 'exam_tags': examTags,
      if (collinsStars != null) 'collins_stars': collinsStars,
      if (isOxford3000 != null) 'is_oxford3000': isOxford3000,
      if (wordForms != null) 'word_forms': wordForms,
      if (examples != null) 'examples': examples,
      if (source != null) 'source': source,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  WordLookupCacheRowsCompanion copyWith({
    Value<String>? key,
    Value<String>? lemma,
    Value<String>? definition,
    Value<String?>? pronunciation,
    Value<String?>? pronunciationUk,
    Value<String?>? pronunciationUs,
    Value<String>? partOfSpeech,
    Value<String?>? example,
    Value<String?>? exampleTranslation,
    Value<String?>? englishDefinition,
    Value<String?>? examTags,
    Value<int>? collinsStars,
    Value<bool>? isOxford3000,
    Value<String?>? wordForms,
    Value<String?>? examples,
    Value<String>? source,
    Value<String>? updatedAt,
    Value<int>? rowid,
  }) {
    return WordLookupCacheRowsCompanion(
      key: key ?? this.key,
      lemma: lemma ?? this.lemma,
      definition: definition ?? this.definition,
      pronunciation: pronunciation ?? this.pronunciation,
      pronunciationUk: pronunciationUk ?? this.pronunciationUk,
      pronunciationUs: pronunciationUs ?? this.pronunciationUs,
      partOfSpeech: partOfSpeech ?? this.partOfSpeech,
      example: example ?? this.example,
      exampleTranslation: exampleTranslation ?? this.exampleTranslation,
      englishDefinition: englishDefinition ?? this.englishDefinition,
      examTags: examTags ?? this.examTags,
      collinsStars: collinsStars ?? this.collinsStars,
      isOxford3000: isOxford3000 ?? this.isOxford3000,
      wordForms: wordForms ?? this.wordForms,
      examples: examples ?? this.examples,
      source: source ?? this.source,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (lemma.present) {
      map['lemma'] = Variable<String>(lemma.value);
    }
    if (definition.present) {
      map['definition'] = Variable<String>(definition.value);
    }
    if (pronunciation.present) {
      map['pronunciation'] = Variable<String>(pronunciation.value);
    }
    if (pronunciationUk.present) {
      map['pronunciation_uk'] = Variable<String>(pronunciationUk.value);
    }
    if (pronunciationUs.present) {
      map['pronunciation_us'] = Variable<String>(pronunciationUs.value);
    }
    if (partOfSpeech.present) {
      map['part_of_speech'] = Variable<String>(partOfSpeech.value);
    }
    if (example.present) {
      map['example'] = Variable<String>(example.value);
    }
    if (exampleTranslation.present) {
      map['example_translation'] = Variable<String>(exampleTranslation.value);
    }
    if (englishDefinition.present) {
      map['english_definition'] = Variable<String>(englishDefinition.value);
    }
    if (examTags.present) {
      map['exam_tags'] = Variable<String>(examTags.value);
    }
    if (collinsStars.present) {
      map['collins_stars'] = Variable<int>(collinsStars.value);
    }
    if (isOxford3000.present) {
      map['is_oxford3000'] = Variable<bool>(isOxford3000.value);
    }
    if (wordForms.present) {
      map['word_forms'] = Variable<String>(wordForms.value);
    }
    if (examples.present) {
      map['examples'] = Variable<String>(examples.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<String>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('WordLookupCacheRowsCompanion(')
          ..write('key: $key, ')
          ..write('lemma: $lemma, ')
          ..write('definition: $definition, ')
          ..write('pronunciation: $pronunciation, ')
          ..write('pronunciationUk: $pronunciationUk, ')
          ..write('pronunciationUs: $pronunciationUs, ')
          ..write('partOfSpeech: $partOfSpeech, ')
          ..write('example: $example, ')
          ..write('exampleTranslation: $exampleTranslation, ')
          ..write('englishDefinition: $englishDefinition, ')
          ..write('examTags: $examTags, ')
          ..write('collinsStars: $collinsStars, ')
          ..write('isOxford3000: $isOxford3000, ')
          ..write('wordForms: $wordForms, ')
          ..write('examples: $examples, ')
          ..write('source: $source, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$ReadingDatabase extends GeneratedDatabase {
  _$ReadingDatabase(QueryExecutor e) : super(e);
  $ReadingDatabaseManager get managers => $ReadingDatabaseManager(this);
  late final $ReadingArticlesTable readingArticles = $ReadingArticlesTable(
    this,
  );
  late final $ReadingProgressRowsTable readingProgressRows =
      $ReadingProgressRowsTable(this);
  late final $ReadingAnnotationsTable readingAnnotations =
      $ReadingAnnotationsTable(this);
  late final $ReadingSavedWordsTable readingSavedWords =
      $ReadingSavedWordsTable(this);
  late final $ReadingDailyStatsRowsTable readingDailyStatsRows =
      $ReadingDailyStatsRowsTable(this);
  late final $ReadingAiCacheRowsTable readingAiCacheRows =
      $ReadingAiCacheRowsTable(this);
  late final $ReadingSettingsRowsTable readingSettingsRows =
      $ReadingSettingsRowsTable(this);
  late final $ReadingCustomFeedsTable readingCustomFeeds =
      $ReadingCustomFeedsTable(this);
  late final $WordLookupCacheRowsTable wordLookupCacheRows =
      $WordLookupCacheRowsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    readingArticles,
    readingProgressRows,
    readingAnnotations,
    readingSavedWords,
    readingDailyStatsRows,
    readingAiCacheRows,
    readingSettingsRows,
    readingCustomFeeds,
    wordLookupCacheRows,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'reading_articles',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('reading_progress', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'reading_articles',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('reading_annotations', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'reading_articles',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('reading_saved_words', kind: UpdateKind.delete)],
    ),
  ]);
}

typedef $$ReadingArticlesTableCreateCompanionBuilder =
    ReadingArticlesCompanion Function({
      required String id,
      required String title,
      required String content,
      required String sourceType,
      Value<String?> sourceName,
      Value<String?> author,
      Value<String?> publishedAt,
      Value<String?> summary,
      Value<String?> siteName,
      Value<int> wordCount,
      Value<String?> difficulty,
      Value<String?> folder,
      Value<String?> tags,
      required String createdAt,
      required String updatedAt,
      Value<String?> deletedAt,
      Value<int> rowid,
    });
typedef $$ReadingArticlesTableUpdateCompanionBuilder =
    ReadingArticlesCompanion Function({
      Value<String> id,
      Value<String> title,
      Value<String> content,
      Value<String> sourceType,
      Value<String?> sourceName,
      Value<String?> author,
      Value<String?> publishedAt,
      Value<String?> summary,
      Value<String?> siteName,
      Value<int> wordCount,
      Value<String?> difficulty,
      Value<String?> folder,
      Value<String?> tags,
      Value<String> createdAt,
      Value<String> updatedAt,
      Value<String?> deletedAt,
      Value<int> rowid,
    });

final class $$ReadingArticlesTableReferences
    extends
        BaseReferences<
          _$ReadingDatabase,
          $ReadingArticlesTable,
          ReadingArticle
        > {
  $$ReadingArticlesTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static MultiTypedResultKey<
    $ReadingProgressRowsTable,
    List<ReadingProgressRow>
  >
  _readingProgressRowsRefsTable(_$ReadingDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.readingProgressRows,
        aliasName: 'reading_articles__id__reading_progress__article_id',
      );

  $$ReadingProgressRowsTableProcessedTableManager get readingProgressRowsRefs {
    final manager = $$ReadingProgressRowsTableTableManager(
      $_db,
      $_db.readingProgressRows,
    ).filter((f) => f.articleId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _readingProgressRowsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$ReadingAnnotationsTable, List<ReadingAnnotation>>
  _readingAnnotationsRefsTable(_$ReadingDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.readingAnnotations,
        aliasName: 'reading_articles__id__reading_annotations__article_id',
      );

  $$ReadingAnnotationsTableProcessedTableManager get readingAnnotationsRefs {
    final manager = $$ReadingAnnotationsTableTableManager(
      $_db,
      $_db.readingAnnotations,
    ).filter((f) => f.articleId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _readingAnnotationsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$ReadingSavedWordsTable, List<ReadingSavedWord>>
  _readingSavedWordsRefsTable(_$ReadingDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.readingSavedWords,
        aliasName: 'reading_articles__id__reading_saved_words__article_id',
      );

  $$ReadingSavedWordsTableProcessedTableManager get readingSavedWordsRefs {
    final manager = $$ReadingSavedWordsTableTableManager(
      $_db,
      $_db.readingSavedWords,
    ).filter((f) => f.articleId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _readingSavedWordsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$ReadingArticlesTableFilterComposer
    extends Composer<_$ReadingDatabase, $ReadingArticlesTable> {
  $$ReadingArticlesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceType => $composableBuilder(
    column: $table.sourceType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceName => $composableBuilder(
    column: $table.sourceName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get author => $composableBuilder(
    column: $table.author,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get publishedAt => $composableBuilder(
    column: $table.publishedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get summary => $composableBuilder(
    column: $table.summary,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get siteName => $composableBuilder(
    column: $table.siteName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get wordCount => $composableBuilder(
    column: $table.wordCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get difficulty => $composableBuilder(
    column: $table.difficulty,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get folder => $composableBuilder(
    column: $table.folder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get tags => $composableBuilder(
    column: $table.tags,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> readingProgressRowsRefs(
    Expression<bool> Function($$ReadingProgressRowsTableFilterComposer f) f,
  ) {
    final $$ReadingProgressRowsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.readingProgressRows,
      getReferencedColumn: (t) => t.articleId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReadingProgressRowsTableFilterComposer(
            $db: $db,
            $table: $db.readingProgressRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> readingAnnotationsRefs(
    Expression<bool> Function($$ReadingAnnotationsTableFilterComposer f) f,
  ) {
    final $$ReadingAnnotationsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.readingAnnotations,
      getReferencedColumn: (t) => t.articleId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReadingAnnotationsTableFilterComposer(
            $db: $db,
            $table: $db.readingAnnotations,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> readingSavedWordsRefs(
    Expression<bool> Function($$ReadingSavedWordsTableFilterComposer f) f,
  ) {
    final $$ReadingSavedWordsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.readingSavedWords,
      getReferencedColumn: (t) => t.articleId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReadingSavedWordsTableFilterComposer(
            $db: $db,
            $table: $db.readingSavedWords,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ReadingArticlesTableOrderingComposer
    extends Composer<_$ReadingDatabase, $ReadingArticlesTable> {
  $$ReadingArticlesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceType => $composableBuilder(
    column: $table.sourceType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceName => $composableBuilder(
    column: $table.sourceName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get author => $composableBuilder(
    column: $table.author,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get publishedAt => $composableBuilder(
    column: $table.publishedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get summary => $composableBuilder(
    column: $table.summary,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get siteName => $composableBuilder(
    column: $table.siteName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get wordCount => $composableBuilder(
    column: $table.wordCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get difficulty => $composableBuilder(
    column: $table.difficulty,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get folder => $composableBuilder(
    column: $table.folder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tags => $composableBuilder(
    column: $table.tags,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ReadingArticlesTableAnnotationComposer
    extends Composer<_$ReadingDatabase, $ReadingArticlesTable> {
  $$ReadingArticlesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get content =>
      $composableBuilder(column: $table.content, builder: (column) => column);

  GeneratedColumn<String> get sourceType => $composableBuilder(
    column: $table.sourceType,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sourceName => $composableBuilder(
    column: $table.sourceName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get author =>
      $composableBuilder(column: $table.author, builder: (column) => column);

  GeneratedColumn<String> get publishedAt => $composableBuilder(
    column: $table.publishedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get summary =>
      $composableBuilder(column: $table.summary, builder: (column) => column);

  GeneratedColumn<String> get siteName =>
      $composableBuilder(column: $table.siteName, builder: (column) => column);

  GeneratedColumn<int> get wordCount =>
      $composableBuilder(column: $table.wordCount, builder: (column) => column);

  GeneratedColumn<String> get difficulty => $composableBuilder(
    column: $table.difficulty,
    builder: (column) => column,
  );

  GeneratedColumn<String> get folder =>
      $composableBuilder(column: $table.folder, builder: (column) => column);

  GeneratedColumn<String> get tags =>
      $composableBuilder(column: $table.tags, builder: (column) => column);

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  Expression<T> readingProgressRowsRefs<T extends Object>(
    Expression<T> Function($$ReadingProgressRowsTableAnnotationComposer a) f,
  ) {
    final $$ReadingProgressRowsTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.readingProgressRows,
          getReferencedColumn: (t) => t.articleId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$ReadingProgressRowsTableAnnotationComposer(
                $db: $db,
                $table: $db.readingProgressRows,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }

  Expression<T> readingAnnotationsRefs<T extends Object>(
    Expression<T> Function($$ReadingAnnotationsTableAnnotationComposer a) f,
  ) {
    final $$ReadingAnnotationsTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.readingAnnotations,
          getReferencedColumn: (t) => t.articleId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$ReadingAnnotationsTableAnnotationComposer(
                $db: $db,
                $table: $db.readingAnnotations,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }

  Expression<T> readingSavedWordsRefs<T extends Object>(
    Expression<T> Function($$ReadingSavedWordsTableAnnotationComposer a) f,
  ) {
    final $$ReadingSavedWordsTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.readingSavedWords,
          getReferencedColumn: (t) => t.articleId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$ReadingSavedWordsTableAnnotationComposer(
                $db: $db,
                $table: $db.readingSavedWords,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$ReadingArticlesTableTableManager
    extends
        RootTableManager<
          _$ReadingDatabase,
          $ReadingArticlesTable,
          ReadingArticle,
          $$ReadingArticlesTableFilterComposer,
          $$ReadingArticlesTableOrderingComposer,
          $$ReadingArticlesTableAnnotationComposer,
          $$ReadingArticlesTableCreateCompanionBuilder,
          $$ReadingArticlesTableUpdateCompanionBuilder,
          (ReadingArticle, $$ReadingArticlesTableReferences),
          ReadingArticle,
          PrefetchHooks Function({
            bool readingProgressRowsRefs,
            bool readingAnnotationsRefs,
            bool readingSavedWordsRefs,
          })
        > {
  $$ReadingArticlesTableTableManager(
    _$ReadingDatabase db,
    $ReadingArticlesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReadingArticlesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ReadingArticlesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ReadingArticlesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> content = const Value.absent(),
                Value<String> sourceType = const Value.absent(),
                Value<String?> sourceName = const Value.absent(),
                Value<String?> author = const Value.absent(),
                Value<String?> publishedAt = const Value.absent(),
                Value<String?> summary = const Value.absent(),
                Value<String?> siteName = const Value.absent(),
                Value<int> wordCount = const Value.absent(),
                Value<String?> difficulty = const Value.absent(),
                Value<String?> folder = const Value.absent(),
                Value<String?> tags = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<String?> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReadingArticlesCompanion(
                id: id,
                title: title,
                content: content,
                sourceType: sourceType,
                sourceName: sourceName,
                author: author,
                publishedAt: publishedAt,
                summary: summary,
                siteName: siteName,
                wordCount: wordCount,
                difficulty: difficulty,
                folder: folder,
                tags: tags,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String title,
                required String content,
                required String sourceType,
                Value<String?> sourceName = const Value.absent(),
                Value<String?> author = const Value.absent(),
                Value<String?> publishedAt = const Value.absent(),
                Value<String?> summary = const Value.absent(),
                Value<String?> siteName = const Value.absent(),
                Value<int> wordCount = const Value.absent(),
                Value<String?> difficulty = const Value.absent(),
                Value<String?> folder = const Value.absent(),
                Value<String?> tags = const Value.absent(),
                required String createdAt,
                required String updatedAt,
                Value<String?> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReadingArticlesCompanion.insert(
                id: id,
                title: title,
                content: content,
                sourceType: sourceType,
                sourceName: sourceName,
                author: author,
                publishedAt: publishedAt,
                summary: summary,
                siteName: siteName,
                wordCount: wordCount,
                difficulty: difficulty,
                folder: folder,
                tags: tags,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ReadingArticlesTable, ReadingArticle>(table),
                  $$ReadingArticlesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                readingProgressRowsRefs = false,
                readingAnnotationsRefs = false,
                readingSavedWordsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (readingProgressRowsRefs) db.readingProgressRows,
                    if (readingAnnotationsRefs) db.readingAnnotations,
                    if (readingSavedWordsRefs) db.readingSavedWords,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (readingProgressRowsRefs)
                        await $_getPrefetchedDataByColumns<
                          ReadingArticle,
                          $ReadingArticlesTable,
                          ReadingProgressRow,
                          $ReadingProgressRowsTable
                        >(
                          currentTable: table,
                          referencedTable: $$ReadingArticlesTableReferences
                              ._readingProgressRowsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ReadingArticlesTableReferences(
                                db,
                                table,
                                p0,
                              ).readingProgressRowsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'article_id',
                          typedResults: items,
                        ),
                      if (readingAnnotationsRefs)
                        await $_getPrefetchedDataByColumns<
                          ReadingArticle,
                          $ReadingArticlesTable,
                          ReadingAnnotation,
                          $ReadingAnnotationsTable
                        >(
                          currentTable: table,
                          referencedTable: $$ReadingArticlesTableReferences
                              ._readingAnnotationsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ReadingArticlesTableReferences(
                                db,
                                table,
                                p0,
                              ).readingAnnotationsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'article_id',
                          typedResults: items,
                        ),
                      if (readingSavedWordsRefs)
                        await $_getPrefetchedDataByColumns<
                          ReadingArticle,
                          $ReadingArticlesTable,
                          ReadingSavedWord,
                          $ReadingSavedWordsTable
                        >(
                          currentTable: table,
                          referencedTable: $$ReadingArticlesTableReferences
                              ._readingSavedWordsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ReadingArticlesTableReferences(
                                db,
                                table,
                                p0,
                              ).readingSavedWordsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'article_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$ReadingArticlesTableProcessedTableManager =
    ProcessedTableManager<
      _$ReadingDatabase,
      $ReadingArticlesTable,
      ReadingArticle,
      $$ReadingArticlesTableFilterComposer,
      $$ReadingArticlesTableOrderingComposer,
      $$ReadingArticlesTableAnnotationComposer,
      $$ReadingArticlesTableCreateCompanionBuilder,
      $$ReadingArticlesTableUpdateCompanionBuilder,
      (ReadingArticle, $$ReadingArticlesTableReferences),
      ReadingArticle,
      PrefetchHooks Function({
        bool readingProgressRowsRefs,
        bool readingAnnotationsRefs,
        bool readingSavedWordsRefs,
      })
    >;
typedef $$ReadingProgressRowsTableCreateCompanionBuilder =
    ReadingProgressRowsCompanion Function({
      required String articleId,
      Value<int> paragraphIndex,
      Value<double> percent,
      required String updatedAt,
      Value<String?> completedAt,
      Value<int> rowid,
    });
typedef $$ReadingProgressRowsTableUpdateCompanionBuilder =
    ReadingProgressRowsCompanion Function({
      Value<String> articleId,
      Value<int> paragraphIndex,
      Value<double> percent,
      Value<String> updatedAt,
      Value<String?> completedAt,
      Value<int> rowid,
    });

final class $$ReadingProgressRowsTableReferences
    extends
        BaseReferences<
          _$ReadingDatabase,
          $ReadingProgressRowsTable,
          ReadingProgressRow
        > {
  $$ReadingProgressRowsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $ReadingArticlesTable _articleIdTable(_$ReadingDatabase db) => db
      .readingArticles
      .createAlias('reading_progress__article_id__reading_articles__id');

  $$ReadingArticlesTableProcessedTableManager get articleId {
    final $_column = $_itemColumn<String>('article_id')!;

    final manager = $$ReadingArticlesTableTableManager(
      $_db,
      $_db.readingArticles,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_articleIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$ReadingProgressRowsTableFilterComposer
    extends Composer<_$ReadingDatabase, $ReadingProgressRowsTable> {
  $$ReadingProgressRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get paragraphIndex => $composableBuilder(
    column: $table.paragraphIndex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get percent => $composableBuilder(
    column: $table.percent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => ColumnFilters(column),
  );

  $$ReadingArticlesTableFilterComposer get articleId {
    final $$ReadingArticlesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.articleId,
      referencedTable: $db.readingArticles,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReadingArticlesTableFilterComposer(
            $db: $db,
            $table: $db.readingArticles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ReadingProgressRowsTableOrderingComposer
    extends Composer<_$ReadingDatabase, $ReadingProgressRowsTable> {
  $$ReadingProgressRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get paragraphIndex => $composableBuilder(
    column: $table.paragraphIndex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get percent => $composableBuilder(
    column: $table.percent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$ReadingArticlesTableOrderingComposer get articleId {
    final $$ReadingArticlesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.articleId,
      referencedTable: $db.readingArticles,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReadingArticlesTableOrderingComposer(
            $db: $db,
            $table: $db.readingArticles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ReadingProgressRowsTableAnnotationComposer
    extends Composer<_$ReadingDatabase, $ReadingProgressRowsTable> {
  $$ReadingProgressRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get paragraphIndex => $composableBuilder(
    column: $table.paragraphIndex,
    builder: (column) => column,
  );

  GeneratedColumn<double> get percent =>
      $composableBuilder(column: $table.percent, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => column,
  );

  $$ReadingArticlesTableAnnotationComposer get articleId {
    final $$ReadingArticlesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.articleId,
      referencedTable: $db.readingArticles,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReadingArticlesTableAnnotationComposer(
            $db: $db,
            $table: $db.readingArticles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ReadingProgressRowsTableTableManager
    extends
        RootTableManager<
          _$ReadingDatabase,
          $ReadingProgressRowsTable,
          ReadingProgressRow,
          $$ReadingProgressRowsTableFilterComposer,
          $$ReadingProgressRowsTableOrderingComposer,
          $$ReadingProgressRowsTableAnnotationComposer,
          $$ReadingProgressRowsTableCreateCompanionBuilder,
          $$ReadingProgressRowsTableUpdateCompanionBuilder,
          (ReadingProgressRow, $$ReadingProgressRowsTableReferences),
          ReadingProgressRow,
          PrefetchHooks Function({bool articleId})
        > {
  $$ReadingProgressRowsTableTableManager(
    _$ReadingDatabase db,
    $ReadingProgressRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReadingProgressRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ReadingProgressRowsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$ReadingProgressRowsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> articleId = const Value.absent(),
                Value<int> paragraphIndex = const Value.absent(),
                Value<double> percent = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<String?> completedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReadingProgressRowsCompanion(
                articleId: articleId,
                paragraphIndex: paragraphIndex,
                percent: percent,
                updatedAt: updatedAt,
                completedAt: completedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String articleId,
                Value<int> paragraphIndex = const Value.absent(),
                Value<double> percent = const Value.absent(),
                required String updatedAt,
                Value<String?> completedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReadingProgressRowsCompanion.insert(
                articleId: articleId,
                paragraphIndex: paragraphIndex,
                percent: percent,
                updatedAt: updatedAt,
                completedAt: completedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ReadingProgressRowsTable, ReadingProgressRow>(
                    table,
                  ),
                  $$ReadingProgressRowsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({articleId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (articleId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.articleId,
                        referencedTable: $$ReadingProgressRowsTableReferences
                            ._articleIdTable(db),
                        referencedColumn: $$ReadingProgressRowsTableReferences
                            ._articleIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$ReadingProgressRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$ReadingDatabase,
      $ReadingProgressRowsTable,
      ReadingProgressRow,
      $$ReadingProgressRowsTableFilterComposer,
      $$ReadingProgressRowsTableOrderingComposer,
      $$ReadingProgressRowsTableAnnotationComposer,
      $$ReadingProgressRowsTableCreateCompanionBuilder,
      $$ReadingProgressRowsTableUpdateCompanionBuilder,
      (ReadingProgressRow, $$ReadingProgressRowsTableReferences),
      ReadingProgressRow,
      PrefetchHooks Function({bool articleId})
    >;
typedef $$ReadingAnnotationsTableCreateCompanionBuilder =
    ReadingAnnotationsCompanion Function({
      required String id,
      required String articleId,
      required int paragraphIndex,
      required String kind,
      Value<String?> selectedText,
      Value<String?> note,
      Value<String?> meaning,
      Value<String?> color,
      Value<int?> startOffset,
      Value<int?> endOffset,
      required String createdAt,
      required String updatedAt,
      Value<int> rowid,
    });
typedef $$ReadingAnnotationsTableUpdateCompanionBuilder =
    ReadingAnnotationsCompanion Function({
      Value<String> id,
      Value<String> articleId,
      Value<int> paragraphIndex,
      Value<String> kind,
      Value<String?> selectedText,
      Value<String?> note,
      Value<String?> meaning,
      Value<String?> color,
      Value<int?> startOffset,
      Value<int?> endOffset,
      Value<String> createdAt,
      Value<String> updatedAt,
      Value<int> rowid,
    });

final class $$ReadingAnnotationsTableReferences
    extends
        BaseReferences<
          _$ReadingDatabase,
          $ReadingAnnotationsTable,
          ReadingAnnotation
        > {
  $$ReadingAnnotationsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $ReadingArticlesTable _articleIdTable(_$ReadingDatabase db) => db
      .readingArticles
      .createAlias('reading_annotations__article_id__reading_articles__id');

  $$ReadingArticlesTableProcessedTableManager get articleId {
    final $_column = $_itemColumn<String>('article_id')!;

    final manager = $$ReadingArticlesTableTableManager(
      $_db,
      $_db.readingArticles,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_articleIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$ReadingAnnotationsTableFilterComposer
    extends Composer<_$ReadingDatabase, $ReadingAnnotationsTable> {
  $$ReadingAnnotationsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get paragraphIndex => $composableBuilder(
    column: $table.paragraphIndex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get selectedText => $composableBuilder(
    column: $table.selectedText,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get meaning => $composableBuilder(
    column: $table.meaning,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get color => $composableBuilder(
    column: $table.color,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get startOffset => $composableBuilder(
    column: $table.startOffset,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get endOffset => $composableBuilder(
    column: $table.endOffset,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  $$ReadingArticlesTableFilterComposer get articleId {
    final $$ReadingArticlesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.articleId,
      referencedTable: $db.readingArticles,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReadingArticlesTableFilterComposer(
            $db: $db,
            $table: $db.readingArticles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ReadingAnnotationsTableOrderingComposer
    extends Composer<_$ReadingDatabase, $ReadingAnnotationsTable> {
  $$ReadingAnnotationsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get paragraphIndex => $composableBuilder(
    column: $table.paragraphIndex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get selectedText => $composableBuilder(
    column: $table.selectedText,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get meaning => $composableBuilder(
    column: $table.meaning,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get color => $composableBuilder(
    column: $table.color,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get startOffset => $composableBuilder(
    column: $table.startOffset,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get endOffset => $composableBuilder(
    column: $table.endOffset,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$ReadingArticlesTableOrderingComposer get articleId {
    final $$ReadingArticlesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.articleId,
      referencedTable: $db.readingArticles,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReadingArticlesTableOrderingComposer(
            $db: $db,
            $table: $db.readingArticles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ReadingAnnotationsTableAnnotationComposer
    extends Composer<_$ReadingDatabase, $ReadingAnnotationsTable> {
  $$ReadingAnnotationsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get paragraphIndex => $composableBuilder(
    column: $table.paragraphIndex,
    builder: (column) => column,
  );

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get selectedText => $composableBuilder(
    column: $table.selectedText,
    builder: (column) => column,
  );

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<String> get meaning =>
      $composableBuilder(column: $table.meaning, builder: (column) => column);

  GeneratedColumn<String> get color =>
      $composableBuilder(column: $table.color, builder: (column) => column);

  GeneratedColumn<int> get startOffset => $composableBuilder(
    column: $table.startOffset,
    builder: (column) => column,
  );

  GeneratedColumn<int> get endOffset =>
      $composableBuilder(column: $table.endOffset, builder: (column) => column);

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  $$ReadingArticlesTableAnnotationComposer get articleId {
    final $$ReadingArticlesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.articleId,
      referencedTable: $db.readingArticles,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReadingArticlesTableAnnotationComposer(
            $db: $db,
            $table: $db.readingArticles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ReadingAnnotationsTableTableManager
    extends
        RootTableManager<
          _$ReadingDatabase,
          $ReadingAnnotationsTable,
          ReadingAnnotation,
          $$ReadingAnnotationsTableFilterComposer,
          $$ReadingAnnotationsTableOrderingComposer,
          $$ReadingAnnotationsTableAnnotationComposer,
          $$ReadingAnnotationsTableCreateCompanionBuilder,
          $$ReadingAnnotationsTableUpdateCompanionBuilder,
          (ReadingAnnotation, $$ReadingAnnotationsTableReferences),
          ReadingAnnotation,
          PrefetchHooks Function({bool articleId})
        > {
  $$ReadingAnnotationsTableTableManager(
    _$ReadingDatabase db,
    $ReadingAnnotationsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReadingAnnotationsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ReadingAnnotationsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ReadingAnnotationsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> articleId = const Value.absent(),
                Value<int> paragraphIndex = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String?> selectedText = const Value.absent(),
                Value<String?> note = const Value.absent(),
                Value<String?> meaning = const Value.absent(),
                Value<String?> color = const Value.absent(),
                Value<int?> startOffset = const Value.absent(),
                Value<int?> endOffset = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReadingAnnotationsCompanion(
                id: id,
                articleId: articleId,
                paragraphIndex: paragraphIndex,
                kind: kind,
                selectedText: selectedText,
                note: note,
                meaning: meaning,
                color: color,
                startOffset: startOffset,
                endOffset: endOffset,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String articleId,
                required int paragraphIndex,
                required String kind,
                Value<String?> selectedText = const Value.absent(),
                Value<String?> note = const Value.absent(),
                Value<String?> meaning = const Value.absent(),
                Value<String?> color = const Value.absent(),
                Value<int?> startOffset = const Value.absent(),
                Value<int?> endOffset = const Value.absent(),
                required String createdAt,
                required String updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => ReadingAnnotationsCompanion.insert(
                id: id,
                articleId: articleId,
                paragraphIndex: paragraphIndex,
                kind: kind,
                selectedText: selectedText,
                note: note,
                meaning: meaning,
                color: color,
                startOffset: startOffset,
                endOffset: endOffset,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ReadingAnnotationsTable, ReadingAnnotation>(
                    table,
                  ),
                  $$ReadingAnnotationsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({articleId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (articleId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.articleId,
                        referencedTable: $$ReadingAnnotationsTableReferences
                            ._articleIdTable(db),
                        referencedColumn: $$ReadingAnnotationsTableReferences
                            ._articleIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$ReadingAnnotationsTableProcessedTableManager =
    ProcessedTableManager<
      _$ReadingDatabase,
      $ReadingAnnotationsTable,
      ReadingAnnotation,
      $$ReadingAnnotationsTableFilterComposer,
      $$ReadingAnnotationsTableOrderingComposer,
      $$ReadingAnnotationsTableAnnotationComposer,
      $$ReadingAnnotationsTableCreateCompanionBuilder,
      $$ReadingAnnotationsTableUpdateCompanionBuilder,
      (ReadingAnnotation, $$ReadingAnnotationsTableReferences),
      ReadingAnnotation,
      PrefetchHooks Function({bool articleId})
    >;
typedef $$ReadingSavedWordsTableCreateCompanionBuilder =
    ReadingSavedWordsCompanion Function({
      required String id,
      Value<String?> articleId,
      Value<String> sourceType,
      Value<String?> sourceId,
      Value<String?> sourceTitle,
      Value<String?> wordId,
      required String lemma,
      required String definition,
      Value<String?> pronunciation,
      Value<String?> contextMeaning,
      Value<String?> note,
      required String sentence,
      Value<String?> sentenceTranslation,
      required int paragraphIndex,
      required String createdAt,
      Value<int> rowid,
    });
typedef $$ReadingSavedWordsTableUpdateCompanionBuilder =
    ReadingSavedWordsCompanion Function({
      Value<String> id,
      Value<String?> articleId,
      Value<String> sourceType,
      Value<String?> sourceId,
      Value<String?> sourceTitle,
      Value<String?> wordId,
      Value<String> lemma,
      Value<String> definition,
      Value<String?> pronunciation,
      Value<String?> contextMeaning,
      Value<String?> note,
      Value<String> sentence,
      Value<String?> sentenceTranslation,
      Value<int> paragraphIndex,
      Value<String> createdAt,
      Value<int> rowid,
    });

final class $$ReadingSavedWordsTableReferences
    extends
        BaseReferences<
          _$ReadingDatabase,
          $ReadingSavedWordsTable,
          ReadingSavedWord
        > {
  $$ReadingSavedWordsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $ReadingArticlesTable _articleIdTable(_$ReadingDatabase db) => db
      .readingArticles
      .createAlias('reading_saved_words__article_id__reading_articles__id');

  $$ReadingArticlesTableProcessedTableManager? get articleId {
    final $_column = $_itemColumn<String>('article_id');
    if ($_column == null) return null;
    final manager = $$ReadingArticlesTableTableManager(
      $_db,
      $_db.readingArticles,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_articleIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$ReadingSavedWordsTableFilterComposer
    extends Composer<_$ReadingDatabase, $ReadingSavedWordsTable> {
  $$ReadingSavedWordsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceType => $composableBuilder(
    column: $table.sourceType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceTitle => $composableBuilder(
    column: $table.sourceTitle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get wordId => $composableBuilder(
    column: $table.wordId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lemma => $composableBuilder(
    column: $table.lemma,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get definition => $composableBuilder(
    column: $table.definition,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get pronunciation => $composableBuilder(
    column: $table.pronunciation,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get contextMeaning => $composableBuilder(
    column: $table.contextMeaning,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sentence => $composableBuilder(
    column: $table.sentence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sentenceTranslation => $composableBuilder(
    column: $table.sentenceTranslation,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get paragraphIndex => $composableBuilder(
    column: $table.paragraphIndex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  $$ReadingArticlesTableFilterComposer get articleId {
    final $$ReadingArticlesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.articleId,
      referencedTable: $db.readingArticles,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReadingArticlesTableFilterComposer(
            $db: $db,
            $table: $db.readingArticles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ReadingSavedWordsTableOrderingComposer
    extends Composer<_$ReadingDatabase, $ReadingSavedWordsTable> {
  $$ReadingSavedWordsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceType => $composableBuilder(
    column: $table.sourceType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceTitle => $composableBuilder(
    column: $table.sourceTitle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get wordId => $composableBuilder(
    column: $table.wordId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lemma => $composableBuilder(
    column: $table.lemma,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get definition => $composableBuilder(
    column: $table.definition,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get pronunciation => $composableBuilder(
    column: $table.pronunciation,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get contextMeaning => $composableBuilder(
    column: $table.contextMeaning,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sentence => $composableBuilder(
    column: $table.sentence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sentenceTranslation => $composableBuilder(
    column: $table.sentenceTranslation,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get paragraphIndex => $composableBuilder(
    column: $table.paragraphIndex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$ReadingArticlesTableOrderingComposer get articleId {
    final $$ReadingArticlesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.articleId,
      referencedTable: $db.readingArticles,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReadingArticlesTableOrderingComposer(
            $db: $db,
            $table: $db.readingArticles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ReadingSavedWordsTableAnnotationComposer
    extends Composer<_$ReadingDatabase, $ReadingSavedWordsTable> {
  $$ReadingSavedWordsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get sourceType => $composableBuilder(
    column: $table.sourceType,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sourceId =>
      $composableBuilder(column: $table.sourceId, builder: (column) => column);

  GeneratedColumn<String> get sourceTitle => $composableBuilder(
    column: $table.sourceTitle,
    builder: (column) => column,
  );

  GeneratedColumn<String> get wordId =>
      $composableBuilder(column: $table.wordId, builder: (column) => column);

  GeneratedColumn<String> get lemma =>
      $composableBuilder(column: $table.lemma, builder: (column) => column);

  GeneratedColumn<String> get definition => $composableBuilder(
    column: $table.definition,
    builder: (column) => column,
  );

  GeneratedColumn<String> get pronunciation => $composableBuilder(
    column: $table.pronunciation,
    builder: (column) => column,
  );

  GeneratedColumn<String> get contextMeaning => $composableBuilder(
    column: $table.contextMeaning,
    builder: (column) => column,
  );

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<String> get sentence =>
      $composableBuilder(column: $table.sentence, builder: (column) => column);

  GeneratedColumn<String> get sentenceTranslation => $composableBuilder(
    column: $table.sentenceTranslation,
    builder: (column) => column,
  );

  GeneratedColumn<int> get paragraphIndex => $composableBuilder(
    column: $table.paragraphIndex,
    builder: (column) => column,
  );

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  $$ReadingArticlesTableAnnotationComposer get articleId {
    final $$ReadingArticlesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.articleId,
      referencedTable: $db.readingArticles,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReadingArticlesTableAnnotationComposer(
            $db: $db,
            $table: $db.readingArticles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ReadingSavedWordsTableTableManager
    extends
        RootTableManager<
          _$ReadingDatabase,
          $ReadingSavedWordsTable,
          ReadingSavedWord,
          $$ReadingSavedWordsTableFilterComposer,
          $$ReadingSavedWordsTableOrderingComposer,
          $$ReadingSavedWordsTableAnnotationComposer,
          $$ReadingSavedWordsTableCreateCompanionBuilder,
          $$ReadingSavedWordsTableUpdateCompanionBuilder,
          (ReadingSavedWord, $$ReadingSavedWordsTableReferences),
          ReadingSavedWord,
          PrefetchHooks Function({bool articleId})
        > {
  $$ReadingSavedWordsTableTableManager(
    _$ReadingDatabase db,
    $ReadingSavedWordsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReadingSavedWordsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ReadingSavedWordsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ReadingSavedWordsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String?> articleId = const Value.absent(),
                Value<String> sourceType = const Value.absent(),
                Value<String?> sourceId = const Value.absent(),
                Value<String?> sourceTitle = const Value.absent(),
                Value<String?> wordId = const Value.absent(),
                Value<String> lemma = const Value.absent(),
                Value<String> definition = const Value.absent(),
                Value<String?> pronunciation = const Value.absent(),
                Value<String?> contextMeaning = const Value.absent(),
                Value<String?> note = const Value.absent(),
                Value<String> sentence = const Value.absent(),
                Value<String?> sentenceTranslation = const Value.absent(),
                Value<int> paragraphIndex = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReadingSavedWordsCompanion(
                id: id,
                articleId: articleId,
                sourceType: sourceType,
                sourceId: sourceId,
                sourceTitle: sourceTitle,
                wordId: wordId,
                lemma: lemma,
                definition: definition,
                pronunciation: pronunciation,
                contextMeaning: contextMeaning,
                note: note,
                sentence: sentence,
                sentenceTranslation: sentenceTranslation,
                paragraphIndex: paragraphIndex,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String?> articleId = const Value.absent(),
                Value<String> sourceType = const Value.absent(),
                Value<String?> sourceId = const Value.absent(),
                Value<String?> sourceTitle = const Value.absent(),
                Value<String?> wordId = const Value.absent(),
                required String lemma,
                required String definition,
                Value<String?> pronunciation = const Value.absent(),
                Value<String?> contextMeaning = const Value.absent(),
                Value<String?> note = const Value.absent(),
                required String sentence,
                Value<String?> sentenceTranslation = const Value.absent(),
                required int paragraphIndex,
                required String createdAt,
                Value<int> rowid = const Value.absent(),
              }) => ReadingSavedWordsCompanion.insert(
                id: id,
                articleId: articleId,
                sourceType: sourceType,
                sourceId: sourceId,
                sourceTitle: sourceTitle,
                wordId: wordId,
                lemma: lemma,
                definition: definition,
                pronunciation: pronunciation,
                contextMeaning: contextMeaning,
                note: note,
                sentence: sentence,
                sentenceTranslation: sentenceTranslation,
                paragraphIndex: paragraphIndex,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ReadingSavedWordsTable, ReadingSavedWord>(table),
                  $$ReadingSavedWordsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({articleId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (articleId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.articleId,
                        referencedTable: $$ReadingSavedWordsTableReferences
                            ._articleIdTable(db),
                        referencedColumn: $$ReadingSavedWordsTableReferences
                            ._articleIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$ReadingSavedWordsTableProcessedTableManager =
    ProcessedTableManager<
      _$ReadingDatabase,
      $ReadingSavedWordsTable,
      ReadingSavedWord,
      $$ReadingSavedWordsTableFilterComposer,
      $$ReadingSavedWordsTableOrderingComposer,
      $$ReadingSavedWordsTableAnnotationComposer,
      $$ReadingSavedWordsTableCreateCompanionBuilder,
      $$ReadingSavedWordsTableUpdateCompanionBuilder,
      (ReadingSavedWord, $$ReadingSavedWordsTableReferences),
      ReadingSavedWord,
      PrefetchHooks Function({bool articleId})
    >;
typedef $$ReadingDailyStatsRowsTableCreateCompanionBuilder =
    ReadingDailyStatsRowsCompanion Function({
      required String date,
      Value<int> activeSeconds,
      Value<int> wordsRead,
      Value<int> articlesCompleted,
      required String updatedAt,
      Value<int> rowid,
    });
typedef $$ReadingDailyStatsRowsTableUpdateCompanionBuilder =
    ReadingDailyStatsRowsCompanion Function({
      Value<String> date,
      Value<int> activeSeconds,
      Value<int> wordsRead,
      Value<int> articlesCompleted,
      Value<String> updatedAt,
      Value<int> rowid,
    });

class $$ReadingDailyStatsRowsTableFilterComposer
    extends Composer<_$ReadingDatabase, $ReadingDailyStatsRowsTable> {
  $$ReadingDailyStatsRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get date => $composableBuilder(
    column: $table.date,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get activeSeconds => $composableBuilder(
    column: $table.activeSeconds,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get wordsRead => $composableBuilder(
    column: $table.wordsRead,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get articlesCompleted => $composableBuilder(
    column: $table.articlesCompleted,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ReadingDailyStatsRowsTableOrderingComposer
    extends Composer<_$ReadingDatabase, $ReadingDailyStatsRowsTable> {
  $$ReadingDailyStatsRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get date => $composableBuilder(
    column: $table.date,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get activeSeconds => $composableBuilder(
    column: $table.activeSeconds,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get wordsRead => $composableBuilder(
    column: $table.wordsRead,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get articlesCompleted => $composableBuilder(
    column: $table.articlesCompleted,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ReadingDailyStatsRowsTableAnnotationComposer
    extends Composer<_$ReadingDatabase, $ReadingDailyStatsRowsTable> {
  $$ReadingDailyStatsRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get date =>
      $composableBuilder(column: $table.date, builder: (column) => column);

  GeneratedColumn<int> get activeSeconds => $composableBuilder(
    column: $table.activeSeconds,
    builder: (column) => column,
  );

  GeneratedColumn<int> get wordsRead =>
      $composableBuilder(column: $table.wordsRead, builder: (column) => column);

  GeneratedColumn<int> get articlesCompleted => $composableBuilder(
    column: $table.articlesCompleted,
    builder: (column) => column,
  );

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$ReadingDailyStatsRowsTableTableManager
    extends
        RootTableManager<
          _$ReadingDatabase,
          $ReadingDailyStatsRowsTable,
          ReadingDailyStatsRow,
          $$ReadingDailyStatsRowsTableFilterComposer,
          $$ReadingDailyStatsRowsTableOrderingComposer,
          $$ReadingDailyStatsRowsTableAnnotationComposer,
          $$ReadingDailyStatsRowsTableCreateCompanionBuilder,
          $$ReadingDailyStatsRowsTableUpdateCompanionBuilder,
          (
            ReadingDailyStatsRow,
            BaseReferences<
              _$ReadingDatabase,
              $ReadingDailyStatsRowsTable,
              ReadingDailyStatsRow
            >,
          ),
          ReadingDailyStatsRow,
          PrefetchHooks Function()
        > {
  $$ReadingDailyStatsRowsTableTableManager(
    _$ReadingDatabase db,
    $ReadingDailyStatsRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReadingDailyStatsRowsTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$ReadingDailyStatsRowsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$ReadingDailyStatsRowsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> date = const Value.absent(),
                Value<int> activeSeconds = const Value.absent(),
                Value<int> wordsRead = const Value.absent(),
                Value<int> articlesCompleted = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReadingDailyStatsRowsCompanion(
                date: date,
                activeSeconds: activeSeconds,
                wordsRead: wordsRead,
                articlesCompleted: articlesCompleted,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String date,
                Value<int> activeSeconds = const Value.absent(),
                Value<int> wordsRead = const Value.absent(),
                Value<int> articlesCompleted = const Value.absent(),
                required String updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => ReadingDailyStatsRowsCompanion.insert(
                date: date,
                activeSeconds: activeSeconds,
                wordsRead: wordsRead,
                articlesCompleted: articlesCompleted,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $ReadingDailyStatsRowsTable,
                    ReadingDailyStatsRow
                  >(table),
                  BaseReferences<
                    _$ReadingDatabase,
                    $ReadingDailyStatsRowsTable,
                    ReadingDailyStatsRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ReadingDailyStatsRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$ReadingDatabase,
      $ReadingDailyStatsRowsTable,
      ReadingDailyStatsRow,
      $$ReadingDailyStatsRowsTableFilterComposer,
      $$ReadingDailyStatsRowsTableOrderingComposer,
      $$ReadingDailyStatsRowsTableAnnotationComposer,
      $$ReadingDailyStatsRowsTableCreateCompanionBuilder,
      $$ReadingDailyStatsRowsTableUpdateCompanionBuilder,
      (
        ReadingDailyStatsRow,
        BaseReferences<
          _$ReadingDatabase,
          $ReadingDailyStatsRowsTable,
          ReadingDailyStatsRow
        >,
      ),
      ReadingDailyStatsRow,
      PrefetchHooks Function()
    >;
typedef $$ReadingAiCacheRowsTableCreateCompanionBuilder =
    ReadingAiCacheRowsCompanion Function({
      required String key,
      required String kind,
      required String content,
      required String createdAt,
      Value<int> rowid,
    });
typedef $$ReadingAiCacheRowsTableUpdateCompanionBuilder =
    ReadingAiCacheRowsCompanion Function({
      Value<String> key,
      Value<String> kind,
      Value<String> content,
      Value<String> createdAt,
      Value<int> rowid,
    });

class $$ReadingAiCacheRowsTableFilterComposer
    extends Composer<_$ReadingDatabase, $ReadingAiCacheRowsTable> {
  $$ReadingAiCacheRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ReadingAiCacheRowsTableOrderingComposer
    extends Composer<_$ReadingDatabase, $ReadingAiCacheRowsTable> {
  $$ReadingAiCacheRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ReadingAiCacheRowsTableAnnotationComposer
    extends Composer<_$ReadingDatabase, $ReadingAiCacheRowsTable> {
  $$ReadingAiCacheRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get content =>
      $composableBuilder(column: $table.content, builder: (column) => column);

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$ReadingAiCacheRowsTableTableManager
    extends
        RootTableManager<
          _$ReadingDatabase,
          $ReadingAiCacheRowsTable,
          ReadingAiCacheRow,
          $$ReadingAiCacheRowsTableFilterComposer,
          $$ReadingAiCacheRowsTableOrderingComposer,
          $$ReadingAiCacheRowsTableAnnotationComposer,
          $$ReadingAiCacheRowsTableCreateCompanionBuilder,
          $$ReadingAiCacheRowsTableUpdateCompanionBuilder,
          (
            ReadingAiCacheRow,
            BaseReferences<
              _$ReadingDatabase,
              $ReadingAiCacheRowsTable,
              ReadingAiCacheRow
            >,
          ),
          ReadingAiCacheRow,
          PrefetchHooks Function()
        > {
  $$ReadingAiCacheRowsTableTableManager(
    _$ReadingDatabase db,
    $ReadingAiCacheRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReadingAiCacheRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ReadingAiCacheRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ReadingAiCacheRowsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> key = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> content = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReadingAiCacheRowsCompanion(
                key: key,
                kind: kind,
                content: content,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String key,
                required String kind,
                required String content,
                required String createdAt,
                Value<int> rowid = const Value.absent(),
              }) => ReadingAiCacheRowsCompanion.insert(
                key: key,
                kind: kind,
                content: content,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ReadingAiCacheRowsTable, ReadingAiCacheRow>(
                    table,
                  ),
                  BaseReferences<
                    _$ReadingDatabase,
                    $ReadingAiCacheRowsTable,
                    ReadingAiCacheRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ReadingAiCacheRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$ReadingDatabase,
      $ReadingAiCacheRowsTable,
      ReadingAiCacheRow,
      $$ReadingAiCacheRowsTableFilterComposer,
      $$ReadingAiCacheRowsTableOrderingComposer,
      $$ReadingAiCacheRowsTableAnnotationComposer,
      $$ReadingAiCacheRowsTableCreateCompanionBuilder,
      $$ReadingAiCacheRowsTableUpdateCompanionBuilder,
      (
        ReadingAiCacheRow,
        BaseReferences<
          _$ReadingDatabase,
          $ReadingAiCacheRowsTable,
          ReadingAiCacheRow
        >,
      ),
      ReadingAiCacheRow,
      PrefetchHooks Function()
    >;
typedef $$ReadingSettingsRowsTableCreateCompanionBuilder =
    ReadingSettingsRowsCompanion Function({
      required String key,
      required String value,
      required String updatedAt,
      Value<int> rowid,
    });
typedef $$ReadingSettingsRowsTableUpdateCompanionBuilder =
    ReadingSettingsRowsCompanion Function({
      Value<String> key,
      Value<String> value,
      Value<String> updatedAt,
      Value<int> rowid,
    });

class $$ReadingSettingsRowsTableFilterComposer
    extends Composer<_$ReadingDatabase, $ReadingSettingsRowsTable> {
  $$ReadingSettingsRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ReadingSettingsRowsTableOrderingComposer
    extends Composer<_$ReadingDatabase, $ReadingSettingsRowsTable> {
  $$ReadingSettingsRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ReadingSettingsRowsTableAnnotationComposer
    extends Composer<_$ReadingDatabase, $ReadingSettingsRowsTable> {
  $$ReadingSettingsRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$ReadingSettingsRowsTableTableManager
    extends
        RootTableManager<
          _$ReadingDatabase,
          $ReadingSettingsRowsTable,
          ReadingSettingsRow,
          $$ReadingSettingsRowsTableFilterComposer,
          $$ReadingSettingsRowsTableOrderingComposer,
          $$ReadingSettingsRowsTableAnnotationComposer,
          $$ReadingSettingsRowsTableCreateCompanionBuilder,
          $$ReadingSettingsRowsTableUpdateCompanionBuilder,
          (
            ReadingSettingsRow,
            BaseReferences<
              _$ReadingDatabase,
              $ReadingSettingsRowsTable,
              ReadingSettingsRow
            >,
          ),
          ReadingSettingsRow,
          PrefetchHooks Function()
        > {
  $$ReadingSettingsRowsTableTableManager(
    _$ReadingDatabase db,
    $ReadingSettingsRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReadingSettingsRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ReadingSettingsRowsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$ReadingSettingsRowsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> key = const Value.absent(),
                Value<String> value = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReadingSettingsRowsCompanion(
                key: key,
                value: value,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String key,
                required String value,
                required String updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => ReadingSettingsRowsCompanion.insert(
                key: key,
                value: value,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ReadingSettingsRowsTable, ReadingSettingsRow>(
                    table,
                  ),
                  BaseReferences<
                    _$ReadingDatabase,
                    $ReadingSettingsRowsTable,
                    ReadingSettingsRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ReadingSettingsRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$ReadingDatabase,
      $ReadingSettingsRowsTable,
      ReadingSettingsRow,
      $$ReadingSettingsRowsTableFilterComposer,
      $$ReadingSettingsRowsTableOrderingComposer,
      $$ReadingSettingsRowsTableAnnotationComposer,
      $$ReadingSettingsRowsTableCreateCompanionBuilder,
      $$ReadingSettingsRowsTableUpdateCompanionBuilder,
      (
        ReadingSettingsRow,
        BaseReferences<
          _$ReadingDatabase,
          $ReadingSettingsRowsTable,
          ReadingSettingsRow
        >,
      ),
      ReadingSettingsRow,
      PrefetchHooks Function()
    >;
typedef $$ReadingCustomFeedsTableCreateCompanionBuilder =
    ReadingCustomFeedsCompanion Function({
      required String id,
      required String title,
      required String feedUrl,
      Value<String?> siteUrl,
      Value<String> category,
      required String createdAt,
      required String updatedAt,
      Value<int> rowid,
    });
typedef $$ReadingCustomFeedsTableUpdateCompanionBuilder =
    ReadingCustomFeedsCompanion Function({
      Value<String> id,
      Value<String> title,
      Value<String> feedUrl,
      Value<String?> siteUrl,
      Value<String> category,
      Value<String> createdAt,
      Value<String> updatedAt,
      Value<int> rowid,
    });

class $$ReadingCustomFeedsTableFilterComposer
    extends Composer<_$ReadingDatabase, $ReadingCustomFeedsTable> {
  $$ReadingCustomFeedsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get feedUrl => $composableBuilder(
    column: $table.feedUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get siteUrl => $composableBuilder(
    column: $table.siteUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ReadingCustomFeedsTableOrderingComposer
    extends Composer<_$ReadingDatabase, $ReadingCustomFeedsTable> {
  $$ReadingCustomFeedsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get feedUrl => $composableBuilder(
    column: $table.feedUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get siteUrl => $composableBuilder(
    column: $table.siteUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ReadingCustomFeedsTableAnnotationComposer
    extends Composer<_$ReadingDatabase, $ReadingCustomFeedsTable> {
  $$ReadingCustomFeedsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get feedUrl =>
      $composableBuilder(column: $table.feedUrl, builder: (column) => column);

  GeneratedColumn<String> get siteUrl =>
      $composableBuilder(column: $table.siteUrl, builder: (column) => column);

  GeneratedColumn<String> get category =>
      $composableBuilder(column: $table.category, builder: (column) => column);

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$ReadingCustomFeedsTableTableManager
    extends
        RootTableManager<
          _$ReadingDatabase,
          $ReadingCustomFeedsTable,
          ReadingCustomFeed,
          $$ReadingCustomFeedsTableFilterComposer,
          $$ReadingCustomFeedsTableOrderingComposer,
          $$ReadingCustomFeedsTableAnnotationComposer,
          $$ReadingCustomFeedsTableCreateCompanionBuilder,
          $$ReadingCustomFeedsTableUpdateCompanionBuilder,
          (
            ReadingCustomFeed,
            BaseReferences<
              _$ReadingDatabase,
              $ReadingCustomFeedsTable,
              ReadingCustomFeed
            >,
          ),
          ReadingCustomFeed,
          PrefetchHooks Function()
        > {
  $$ReadingCustomFeedsTableTableManager(
    _$ReadingDatabase db,
    $ReadingCustomFeedsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReadingCustomFeedsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ReadingCustomFeedsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ReadingCustomFeedsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> feedUrl = const Value.absent(),
                Value<String?> siteUrl = const Value.absent(),
                Value<String> category = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReadingCustomFeedsCompanion(
                id: id,
                title: title,
                feedUrl: feedUrl,
                siteUrl: siteUrl,
                category: category,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String title,
                required String feedUrl,
                Value<String?> siteUrl = const Value.absent(),
                Value<String> category = const Value.absent(),
                required String createdAt,
                required String updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => ReadingCustomFeedsCompanion.insert(
                id: id,
                title: title,
                feedUrl: feedUrl,
                siteUrl: siteUrl,
                category: category,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ReadingCustomFeedsTable, ReadingCustomFeed>(
                    table,
                  ),
                  BaseReferences<
                    _$ReadingDatabase,
                    $ReadingCustomFeedsTable,
                    ReadingCustomFeed
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ReadingCustomFeedsTableProcessedTableManager =
    ProcessedTableManager<
      _$ReadingDatabase,
      $ReadingCustomFeedsTable,
      ReadingCustomFeed,
      $$ReadingCustomFeedsTableFilterComposer,
      $$ReadingCustomFeedsTableOrderingComposer,
      $$ReadingCustomFeedsTableAnnotationComposer,
      $$ReadingCustomFeedsTableCreateCompanionBuilder,
      $$ReadingCustomFeedsTableUpdateCompanionBuilder,
      (
        ReadingCustomFeed,
        BaseReferences<
          _$ReadingDatabase,
          $ReadingCustomFeedsTable,
          ReadingCustomFeed
        >,
      ),
      ReadingCustomFeed,
      PrefetchHooks Function()
    >;
typedef $$WordLookupCacheRowsTableCreateCompanionBuilder =
    WordLookupCacheRowsCompanion Function({
      required String key,
      required String lemma,
      required String definition,
      Value<String?> pronunciation,
      Value<String?> pronunciationUk,
      Value<String?> pronunciationUs,
      Value<String> partOfSpeech,
      Value<String?> example,
      Value<String?> exampleTranslation,
      Value<String?> englishDefinition,
      Value<String?> examTags,
      Value<int> collinsStars,
      Value<bool> isOxford3000,
      Value<String?> wordForms,
      Value<String?> examples,
      required String source,
      required String updatedAt,
      Value<int> rowid,
    });
typedef $$WordLookupCacheRowsTableUpdateCompanionBuilder =
    WordLookupCacheRowsCompanion Function({
      Value<String> key,
      Value<String> lemma,
      Value<String> definition,
      Value<String?> pronunciation,
      Value<String?> pronunciationUk,
      Value<String?> pronunciationUs,
      Value<String> partOfSpeech,
      Value<String?> example,
      Value<String?> exampleTranslation,
      Value<String?> englishDefinition,
      Value<String?> examTags,
      Value<int> collinsStars,
      Value<bool> isOxford3000,
      Value<String?> wordForms,
      Value<String?> examples,
      Value<String> source,
      Value<String> updatedAt,
      Value<int> rowid,
    });

class $$WordLookupCacheRowsTableFilterComposer
    extends Composer<_$ReadingDatabase, $WordLookupCacheRowsTable> {
  $$WordLookupCacheRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lemma => $composableBuilder(
    column: $table.lemma,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get definition => $composableBuilder(
    column: $table.definition,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get pronunciation => $composableBuilder(
    column: $table.pronunciation,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get pronunciationUk => $composableBuilder(
    column: $table.pronunciationUk,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get pronunciationUs => $composableBuilder(
    column: $table.pronunciationUs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get partOfSpeech => $composableBuilder(
    column: $table.partOfSpeech,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get example => $composableBuilder(
    column: $table.example,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get exampleTranslation => $composableBuilder(
    column: $table.exampleTranslation,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get englishDefinition => $composableBuilder(
    column: $table.englishDefinition,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get examTags => $composableBuilder(
    column: $table.examTags,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get collinsStars => $composableBuilder(
    column: $table.collinsStars,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isOxford3000 => $composableBuilder(
    column: $table.isOxford3000,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get wordForms => $composableBuilder(
    column: $table.wordForms,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get examples => $composableBuilder(
    column: $table.examples,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$WordLookupCacheRowsTableOrderingComposer
    extends Composer<_$ReadingDatabase, $WordLookupCacheRowsTable> {
  $$WordLookupCacheRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lemma => $composableBuilder(
    column: $table.lemma,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get definition => $composableBuilder(
    column: $table.definition,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get pronunciation => $composableBuilder(
    column: $table.pronunciation,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get pronunciationUk => $composableBuilder(
    column: $table.pronunciationUk,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get pronunciationUs => $composableBuilder(
    column: $table.pronunciationUs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get partOfSpeech => $composableBuilder(
    column: $table.partOfSpeech,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get example => $composableBuilder(
    column: $table.example,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get exampleTranslation => $composableBuilder(
    column: $table.exampleTranslation,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get englishDefinition => $composableBuilder(
    column: $table.englishDefinition,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get examTags => $composableBuilder(
    column: $table.examTags,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get collinsStars => $composableBuilder(
    column: $table.collinsStars,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isOxford3000 => $composableBuilder(
    column: $table.isOxford3000,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get wordForms => $composableBuilder(
    column: $table.wordForms,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get examples => $composableBuilder(
    column: $table.examples,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$WordLookupCacheRowsTableAnnotationComposer
    extends Composer<_$ReadingDatabase, $WordLookupCacheRowsTable> {
  $$WordLookupCacheRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get lemma =>
      $composableBuilder(column: $table.lemma, builder: (column) => column);

  GeneratedColumn<String> get definition => $composableBuilder(
    column: $table.definition,
    builder: (column) => column,
  );

  GeneratedColumn<String> get pronunciation => $composableBuilder(
    column: $table.pronunciation,
    builder: (column) => column,
  );

  GeneratedColumn<String> get pronunciationUk => $composableBuilder(
    column: $table.pronunciationUk,
    builder: (column) => column,
  );

  GeneratedColumn<String> get pronunciationUs => $composableBuilder(
    column: $table.pronunciationUs,
    builder: (column) => column,
  );

  GeneratedColumn<String> get partOfSpeech => $composableBuilder(
    column: $table.partOfSpeech,
    builder: (column) => column,
  );

  GeneratedColumn<String> get example =>
      $composableBuilder(column: $table.example, builder: (column) => column);

  GeneratedColumn<String> get exampleTranslation => $composableBuilder(
    column: $table.exampleTranslation,
    builder: (column) => column,
  );

  GeneratedColumn<String> get englishDefinition => $composableBuilder(
    column: $table.englishDefinition,
    builder: (column) => column,
  );

  GeneratedColumn<String> get examTags =>
      $composableBuilder(column: $table.examTags, builder: (column) => column);

  GeneratedColumn<int> get collinsStars => $composableBuilder(
    column: $table.collinsStars,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isOxford3000 => $composableBuilder(
    column: $table.isOxford3000,
    builder: (column) => column,
  );

  GeneratedColumn<String> get wordForms =>
      $composableBuilder(column: $table.wordForms, builder: (column) => column);

  GeneratedColumn<String> get examples =>
      $composableBuilder(column: $table.examples, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$WordLookupCacheRowsTableTableManager
    extends
        RootTableManager<
          _$ReadingDatabase,
          $WordLookupCacheRowsTable,
          WordLookupCacheRow,
          $$WordLookupCacheRowsTableFilterComposer,
          $$WordLookupCacheRowsTableOrderingComposer,
          $$WordLookupCacheRowsTableAnnotationComposer,
          $$WordLookupCacheRowsTableCreateCompanionBuilder,
          $$WordLookupCacheRowsTableUpdateCompanionBuilder,
          (
            WordLookupCacheRow,
            BaseReferences<
              _$ReadingDatabase,
              $WordLookupCacheRowsTable,
              WordLookupCacheRow
            >,
          ),
          WordLookupCacheRow,
          PrefetchHooks Function()
        > {
  $$WordLookupCacheRowsTableTableManager(
    _$ReadingDatabase db,
    $WordLookupCacheRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$WordLookupCacheRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$WordLookupCacheRowsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$WordLookupCacheRowsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> key = const Value.absent(),
                Value<String> lemma = const Value.absent(),
                Value<String> definition = const Value.absent(),
                Value<String?> pronunciation = const Value.absent(),
                Value<String?> pronunciationUk = const Value.absent(),
                Value<String?> pronunciationUs = const Value.absent(),
                Value<String> partOfSpeech = const Value.absent(),
                Value<String?> example = const Value.absent(),
                Value<String?> exampleTranslation = const Value.absent(),
                Value<String?> englishDefinition = const Value.absent(),
                Value<String?> examTags = const Value.absent(),
                Value<int> collinsStars = const Value.absent(),
                Value<bool> isOxford3000 = const Value.absent(),
                Value<String?> wordForms = const Value.absent(),
                Value<String?> examples = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => WordLookupCacheRowsCompanion(
                key: key,
                lemma: lemma,
                definition: definition,
                pronunciation: pronunciation,
                pronunciationUk: pronunciationUk,
                pronunciationUs: pronunciationUs,
                partOfSpeech: partOfSpeech,
                example: example,
                exampleTranslation: exampleTranslation,
                englishDefinition: englishDefinition,
                examTags: examTags,
                collinsStars: collinsStars,
                isOxford3000: isOxford3000,
                wordForms: wordForms,
                examples: examples,
                source: source,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String key,
                required String lemma,
                required String definition,
                Value<String?> pronunciation = const Value.absent(),
                Value<String?> pronunciationUk = const Value.absent(),
                Value<String?> pronunciationUs = const Value.absent(),
                Value<String> partOfSpeech = const Value.absent(),
                Value<String?> example = const Value.absent(),
                Value<String?> exampleTranslation = const Value.absent(),
                Value<String?> englishDefinition = const Value.absent(),
                Value<String?> examTags = const Value.absent(),
                Value<int> collinsStars = const Value.absent(),
                Value<bool> isOxford3000 = const Value.absent(),
                Value<String?> wordForms = const Value.absent(),
                Value<String?> examples = const Value.absent(),
                required String source,
                required String updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => WordLookupCacheRowsCompanion.insert(
                key: key,
                lemma: lemma,
                definition: definition,
                pronunciation: pronunciation,
                pronunciationUk: pronunciationUk,
                pronunciationUs: pronunciationUs,
                partOfSpeech: partOfSpeech,
                example: example,
                exampleTranslation: exampleTranslation,
                englishDefinition: englishDefinition,
                examTags: examTags,
                collinsStars: collinsStars,
                isOxford3000: isOxford3000,
                wordForms: wordForms,
                examples: examples,
                source: source,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$WordLookupCacheRowsTable, WordLookupCacheRow>(
                    table,
                  ),
                  BaseReferences<
                    _$ReadingDatabase,
                    $WordLookupCacheRowsTable,
                    WordLookupCacheRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$WordLookupCacheRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$ReadingDatabase,
      $WordLookupCacheRowsTable,
      WordLookupCacheRow,
      $$WordLookupCacheRowsTableFilterComposer,
      $$WordLookupCacheRowsTableOrderingComposer,
      $$WordLookupCacheRowsTableAnnotationComposer,
      $$WordLookupCacheRowsTableCreateCompanionBuilder,
      $$WordLookupCacheRowsTableUpdateCompanionBuilder,
      (
        WordLookupCacheRow,
        BaseReferences<
          _$ReadingDatabase,
          $WordLookupCacheRowsTable,
          WordLookupCacheRow
        >,
      ),
      WordLookupCacheRow,
      PrefetchHooks Function()
    >;

class $ReadingDatabaseManager {
  final _$ReadingDatabase _db;
  $ReadingDatabaseManager(this._db);
  $$ReadingArticlesTableTableManager get readingArticles =>
      $$ReadingArticlesTableTableManager(_db, _db.readingArticles);
  $$ReadingProgressRowsTableTableManager get readingProgressRows =>
      $$ReadingProgressRowsTableTableManager(_db, _db.readingProgressRows);
  $$ReadingAnnotationsTableTableManager get readingAnnotations =>
      $$ReadingAnnotationsTableTableManager(_db, _db.readingAnnotations);
  $$ReadingSavedWordsTableTableManager get readingSavedWords =>
      $$ReadingSavedWordsTableTableManager(_db, _db.readingSavedWords);
  $$ReadingDailyStatsRowsTableTableManager get readingDailyStatsRows =>
      $$ReadingDailyStatsRowsTableTableManager(_db, _db.readingDailyStatsRows);
  $$ReadingAiCacheRowsTableTableManager get readingAiCacheRows =>
      $$ReadingAiCacheRowsTableTableManager(_db, _db.readingAiCacheRows);
  $$ReadingSettingsRowsTableTableManager get readingSettingsRows =>
      $$ReadingSettingsRowsTableTableManager(_db, _db.readingSettingsRows);
  $$ReadingCustomFeedsTableTableManager get readingCustomFeeds =>
      $$ReadingCustomFeedsTableTableManager(_db, _db.readingCustomFeeds);
  $$WordLookupCacheRowsTableTableManager get wordLookupCacheRows =>
      $$WordLookupCacheRowsTableTableManager(_db, _db.wordLookupCacheRows);
}
