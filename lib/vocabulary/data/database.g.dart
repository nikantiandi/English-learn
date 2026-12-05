// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $WordsTable extends Words with TableInfo<$WordsTable, WordRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $WordsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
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
  static const VerificationMeta _normalizedLemmaMeta = const VerificationMeta(
    'normalizedLemma',
  );
  @override
  late final GeneratedColumn<String> normalizedLemma = GeneratedColumn<String>(
    'normalized_lemma',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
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
  static const VerificationMeta _partOfSpeechMeta = const VerificationMeta(
    'partOfSpeech',
  );
  @override
  late final GeneratedColumn<String> partOfSpeech = GeneratedColumn<String>(
    'part_of_speech',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _frequencyRankMeta = const VerificationMeta(
    'frequencyRank',
  );
  @override
  late final GeneratedColumn<int> frequencyRank = GeneratedColumn<int>(
    'frequency_rank',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sourceIdMeta = const VerificationMeta(
    'sourceId',
  );
  @override
  late final GeneratedColumn<String> sourceId = GeneratedColumn<String>(
    'source_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _contentLicenseMeta = const VerificationMeta(
    'contentLicense',
  );
  @override
  late final GeneratedColumn<String> contentLicense = GeneratedColumn<String>(
    'content_license',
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
  List<GeneratedColumn> get $columns => [
    id,
    lemma,
    normalizedLemma,
    pronunciation,
    partOfSpeech,
    frequencyRank,
    sourceId,
    contentLicense,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'words';
  @override
  VerificationContext validateIntegrity(
    Insertable<WordRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('lemma')) {
      context.handle(
        _lemmaMeta,
        lemma.isAcceptableOrUnknown(data['lemma']!, _lemmaMeta),
      );
    } else if (isInserting) {
      context.missing(_lemmaMeta);
    }
    if (data.containsKey('normalized_lemma')) {
      context.handle(
        _normalizedLemmaMeta,
        normalizedLemma.isAcceptableOrUnknown(
          data['normalized_lemma']!,
          _normalizedLemmaMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_normalizedLemmaMeta);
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
    if (data.containsKey('part_of_speech')) {
      context.handle(
        _partOfSpeechMeta,
        partOfSpeech.isAcceptableOrUnknown(
          data['part_of_speech']!,
          _partOfSpeechMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_partOfSpeechMeta);
    }
    if (data.containsKey('frequency_rank')) {
      context.handle(
        _frequencyRankMeta,
        frequencyRank.isAcceptableOrUnknown(
          data['frequency_rank']!,
          _frequencyRankMeta,
        ),
      );
    }
    if (data.containsKey('source_id')) {
      context.handle(
        _sourceIdMeta,
        sourceId.isAcceptableOrUnknown(data['source_id']!, _sourceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceIdMeta);
    }
    if (data.containsKey('content_license')) {
      context.handle(
        _contentLicenseMeta,
        contentLicense.isAcceptableOrUnknown(
          data['content_license']!,
          _contentLicenseMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_contentLicenseMeta);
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
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  WordRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return WordRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      lemma: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}lemma'],
      )!,
      normalizedLemma: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}normalized_lemma'],
      )!,
      pronunciation: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pronunciation'],
      ),
      partOfSpeech: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}part_of_speech'],
      )!,
      frequencyRank: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}frequency_rank'],
      ),
      sourceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_id'],
      )!,
      contentLicense: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content_license'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $WordsTable createAlias(String alias) {
    return $WordsTable(attachedDatabase, alias);
  }
}

class WordRow extends DataClass implements Insertable<WordRow> {
  final String id;
  final String lemma;
  final String normalizedLemma;
  final String? pronunciation;
  final String partOfSpeech;
  final int? frequencyRank;
  final String sourceId;
  final String contentLicense;
  final String createdAt;
  const WordRow({
    required this.id,
    required this.lemma,
    required this.normalizedLemma,
    this.pronunciation,
    required this.partOfSpeech,
    this.frequencyRank,
    required this.sourceId,
    required this.contentLicense,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['lemma'] = Variable<String>(lemma);
    map['normalized_lemma'] = Variable<String>(normalizedLemma);
    if (!nullToAbsent || pronunciation != null) {
      map['pronunciation'] = Variable<String>(pronunciation);
    }
    map['part_of_speech'] = Variable<String>(partOfSpeech);
    if (!nullToAbsent || frequencyRank != null) {
      map['frequency_rank'] = Variable<int>(frequencyRank);
    }
    map['source_id'] = Variable<String>(sourceId);
    map['content_license'] = Variable<String>(contentLicense);
    map['created_at'] = Variable<String>(createdAt);
    return map;
  }

  WordsCompanion toCompanion(bool nullToAbsent) {
    return WordsCompanion(
      id: Value(id),
      lemma: Value(lemma),
      normalizedLemma: Value(normalizedLemma),
      pronunciation: pronunciation == null && nullToAbsent
          ? const Value.absent()
          : Value(pronunciation),
      partOfSpeech: Value(partOfSpeech),
      frequencyRank: frequencyRank == null && nullToAbsent
          ? const Value.absent()
          : Value(frequencyRank),
      sourceId: Value(sourceId),
      contentLicense: Value(contentLicense),
      createdAt: Value(createdAt),
    );
  }

  factory WordRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return WordRow(
      id: serializer.fromJson<String>(json['id']),
      lemma: serializer.fromJson<String>(json['lemma']),
      normalizedLemma: serializer.fromJson<String>(json['normalizedLemma']),
      pronunciation: serializer.fromJson<String?>(json['pronunciation']),
      partOfSpeech: serializer.fromJson<String>(json['partOfSpeech']),
      frequencyRank: serializer.fromJson<int?>(json['frequencyRank']),
      sourceId: serializer.fromJson<String>(json['sourceId']),
      contentLicense: serializer.fromJson<String>(json['contentLicense']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'lemma': serializer.toJson<String>(lemma),
      'normalizedLemma': serializer.toJson<String>(normalizedLemma),
      'pronunciation': serializer.toJson<String?>(pronunciation),
      'partOfSpeech': serializer.toJson<String>(partOfSpeech),
      'frequencyRank': serializer.toJson<int?>(frequencyRank),
      'sourceId': serializer.toJson<String>(sourceId),
      'contentLicense': serializer.toJson<String>(contentLicense),
      'createdAt': serializer.toJson<String>(createdAt),
    };
  }

  WordRow copyWith({
    String? id,
    String? lemma,
    String? normalizedLemma,
    Value<String?> pronunciation = const Value.absent(),
    String? partOfSpeech,
    Value<int?> frequencyRank = const Value.absent(),
    String? sourceId,
    String? contentLicense,
    String? createdAt,
  }) => WordRow(
    id: id ?? this.id,
    lemma: lemma ?? this.lemma,
    normalizedLemma: normalizedLemma ?? this.normalizedLemma,
    pronunciation: pronunciation.present
        ? pronunciation.value
        : this.pronunciation,
    partOfSpeech: partOfSpeech ?? this.partOfSpeech,
    frequencyRank: frequencyRank.present
        ? frequencyRank.value
        : this.frequencyRank,
    sourceId: sourceId ?? this.sourceId,
    contentLicense: contentLicense ?? this.contentLicense,
    createdAt: createdAt ?? this.createdAt,
  );
  WordRow copyWithCompanion(WordsCompanion data) {
    return WordRow(
      id: data.id.present ? data.id.value : this.id,
      lemma: data.lemma.present ? data.lemma.value : this.lemma,
      normalizedLemma: data.normalizedLemma.present
          ? data.normalizedLemma.value
          : this.normalizedLemma,
      pronunciation: data.pronunciation.present
          ? data.pronunciation.value
          : this.pronunciation,
      partOfSpeech: data.partOfSpeech.present
          ? data.partOfSpeech.value
          : this.partOfSpeech,
      frequencyRank: data.frequencyRank.present
          ? data.frequencyRank.value
          : this.frequencyRank,
      sourceId: data.sourceId.present ? data.sourceId.value : this.sourceId,
      contentLicense: data.contentLicense.present
          ? data.contentLicense.value
          : this.contentLicense,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('WordRow(')
          ..write('id: $id, ')
          ..write('lemma: $lemma, ')
          ..write('normalizedLemma: $normalizedLemma, ')
          ..write('pronunciation: $pronunciation, ')
          ..write('partOfSpeech: $partOfSpeech, ')
          ..write('frequencyRank: $frequencyRank, ')
          ..write('sourceId: $sourceId, ')
          ..write('contentLicense: $contentLicense, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    lemma,
    normalizedLemma,
    pronunciation,
    partOfSpeech,
    frequencyRank,
    sourceId,
    contentLicense,
    createdAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is WordRow &&
          other.id == this.id &&
          other.lemma == this.lemma &&
          other.normalizedLemma == this.normalizedLemma &&
          other.pronunciation == this.pronunciation &&
          other.partOfSpeech == this.partOfSpeech &&
          other.frequencyRank == this.frequencyRank &&
          other.sourceId == this.sourceId &&
          other.contentLicense == this.contentLicense &&
          other.createdAt == this.createdAt);
}

class WordsCompanion extends UpdateCompanion<WordRow> {
  final Value<String> id;
  final Value<String> lemma;
  final Value<String> normalizedLemma;
  final Value<String?> pronunciation;
  final Value<String> partOfSpeech;
  final Value<int?> frequencyRank;
  final Value<String> sourceId;
  final Value<String> contentLicense;
  final Value<String> createdAt;
  final Value<int> rowid;
  const WordsCompanion({
    this.id = const Value.absent(),
    this.lemma = const Value.absent(),
    this.normalizedLemma = const Value.absent(),
    this.pronunciation = const Value.absent(),
    this.partOfSpeech = const Value.absent(),
    this.frequencyRank = const Value.absent(),
    this.sourceId = const Value.absent(),
    this.contentLicense = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  WordsCompanion.insert({
    required String id,
    required String lemma,
    required String normalizedLemma,
    this.pronunciation = const Value.absent(),
    required String partOfSpeech,
    this.frequencyRank = const Value.absent(),
    required String sourceId,
    required String contentLicense,
    required String createdAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       lemma = Value(lemma),
       normalizedLemma = Value(normalizedLemma),
       partOfSpeech = Value(partOfSpeech),
       sourceId = Value(sourceId),
       contentLicense = Value(contentLicense),
       createdAt = Value(createdAt);
  static Insertable<WordRow> custom({
    Expression<String>? id,
    Expression<String>? lemma,
    Expression<String>? normalizedLemma,
    Expression<String>? pronunciation,
    Expression<String>? partOfSpeech,
    Expression<int>? frequencyRank,
    Expression<String>? sourceId,
    Expression<String>? contentLicense,
    Expression<String>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (lemma != null) 'lemma': lemma,
      if (normalizedLemma != null) 'normalized_lemma': normalizedLemma,
      if (pronunciation != null) 'pronunciation': pronunciation,
      if (partOfSpeech != null) 'part_of_speech': partOfSpeech,
      if (frequencyRank != null) 'frequency_rank': frequencyRank,
      if (sourceId != null) 'source_id': sourceId,
      if (contentLicense != null) 'content_license': contentLicense,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  WordsCompanion copyWith({
    Value<String>? id,
    Value<String>? lemma,
    Value<String>? normalizedLemma,
    Value<String?>? pronunciation,
    Value<String>? partOfSpeech,
    Value<int?>? frequencyRank,
    Value<String>? sourceId,
    Value<String>? contentLicense,
    Value<String>? createdAt,
    Value<int>? rowid,
  }) {
    return WordsCompanion(
      id: id ?? this.id,
      lemma: lemma ?? this.lemma,
      normalizedLemma: normalizedLemma ?? this.normalizedLemma,
      pronunciation: pronunciation ?? this.pronunciation,
      partOfSpeech: partOfSpeech ?? this.partOfSpeech,
      frequencyRank: frequencyRank ?? this.frequencyRank,
      sourceId: sourceId ?? this.sourceId,
      contentLicense: contentLicense ?? this.contentLicense,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (lemma.present) {
      map['lemma'] = Variable<String>(lemma.value);
    }
    if (normalizedLemma.present) {
      map['normalized_lemma'] = Variable<String>(normalizedLemma.value);
    }
    if (pronunciation.present) {
      map['pronunciation'] = Variable<String>(pronunciation.value);
    }
    if (partOfSpeech.present) {
      map['part_of_speech'] = Variable<String>(partOfSpeech.value);
    }
    if (frequencyRank.present) {
      map['frequency_rank'] = Variable<int>(frequencyRank.value);
    }
    if (sourceId.present) {
      map['source_id'] = Variable<String>(sourceId.value);
    }
    if (contentLicense.present) {
      map['content_license'] = Variable<String>(contentLicense.value);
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
    return (StringBuffer('WordsCompanion(')
          ..write('id: $id, ')
          ..write('lemma: $lemma, ')
          ..write('normalizedLemma: $normalizedLemma, ')
          ..write('pronunciation: $pronunciation, ')
          ..write('partOfSpeech: $partOfSpeech, ')
          ..write('frequencyRank: $frequencyRank, ')
          ..write('sourceId: $sourceId, ')
          ..write('contentLicense: $contentLicense, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SensesTable extends Senses with TableInfo<$SensesTable, SenseRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SensesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _wordIdMeta = const VerificationMeta('wordId');
  @override
  late final GeneratedColumn<String> wordId = GeneratedColumn<String>(
    'word_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES words (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _languageMeta = const VerificationMeta(
    'language',
  );
  @override
  late final GeneratedColumn<String> language = GeneratedColumn<String>(
    'language',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('zh'),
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
  static const VerificationMeta _partOfSpeechMeta = const VerificationMeta(
    'partOfSpeech',
  );
  @override
  late final GeneratedColumn<String> partOfSpeech = GeneratedColumn<String>(
    'part_of_speech',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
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
  static const VerificationMeta _senseRankMeta = const VerificationMeta(
    'senseRank',
  );
  @override
  late final GeneratedColumn<int> senseRank = GeneratedColumn<int>(
    'sense_rank',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    wordId,
    language,
    definition,
    partOfSpeech,
    example,
    exampleTranslation,
    senseRank,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'senses';
  @override
  VerificationContext validateIntegrity(
    Insertable<SenseRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('word_id')) {
      context.handle(
        _wordIdMeta,
        wordId.isAcceptableOrUnknown(data['word_id']!, _wordIdMeta),
      );
    } else if (isInserting) {
      context.missing(_wordIdMeta);
    }
    if (data.containsKey('language')) {
      context.handle(
        _languageMeta,
        language.isAcceptableOrUnknown(data['language']!, _languageMeta),
      );
    }
    if (data.containsKey('definition')) {
      context.handle(
        _definitionMeta,
        definition.isAcceptableOrUnknown(data['definition']!, _definitionMeta),
      );
    } else if (isInserting) {
      context.missing(_definitionMeta);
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
    if (data.containsKey('sense_rank')) {
      context.handle(
        _senseRankMeta,
        senseRank.isAcceptableOrUnknown(data['sense_rank']!, _senseRankMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SenseRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SenseRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      wordId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}word_id'],
      )!,
      language: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}language'],
      )!,
      definition: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}definition'],
      )!,
      partOfSpeech: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}part_of_speech'],
      ),
      example: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}example'],
      ),
      exampleTranslation: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}example_translation'],
      ),
      senseRank: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sense_rank'],
      )!,
    );
  }

  @override
  $SensesTable createAlias(String alias) {
    return $SensesTable(attachedDatabase, alias);
  }
}

class SenseRow extends DataClass implements Insertable<SenseRow> {
  final String id;
  final String wordId;
  final String language;
  final String definition;
  final String? partOfSpeech;
  final String? example;
  final String? exampleTranslation;
  final int senseRank;
  const SenseRow({
    required this.id,
    required this.wordId,
    required this.language,
    required this.definition,
    this.partOfSpeech,
    this.example,
    this.exampleTranslation,
    required this.senseRank,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['word_id'] = Variable<String>(wordId);
    map['language'] = Variable<String>(language);
    map['definition'] = Variable<String>(definition);
    if (!nullToAbsent || partOfSpeech != null) {
      map['part_of_speech'] = Variable<String>(partOfSpeech);
    }
    if (!nullToAbsent || example != null) {
      map['example'] = Variable<String>(example);
    }
    if (!nullToAbsent || exampleTranslation != null) {
      map['example_translation'] = Variable<String>(exampleTranslation);
    }
    map['sense_rank'] = Variable<int>(senseRank);
    return map;
  }

  SensesCompanion toCompanion(bool nullToAbsent) {
    return SensesCompanion(
      id: Value(id),
      wordId: Value(wordId),
      language: Value(language),
      definition: Value(definition),
      partOfSpeech: partOfSpeech == null && nullToAbsent
          ? const Value.absent()
          : Value(partOfSpeech),
      example: example == null && nullToAbsent
          ? const Value.absent()
          : Value(example),
      exampleTranslation: exampleTranslation == null && nullToAbsent
          ? const Value.absent()
          : Value(exampleTranslation),
      senseRank: Value(senseRank),
    );
  }

  factory SenseRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SenseRow(
      id: serializer.fromJson<String>(json['id']),
      wordId: serializer.fromJson<String>(json['wordId']),
      language: serializer.fromJson<String>(json['language']),
      definition: serializer.fromJson<String>(json['definition']),
      partOfSpeech: serializer.fromJson<String?>(json['partOfSpeech']),
      example: serializer.fromJson<String?>(json['example']),
      exampleTranslation: serializer.fromJson<String?>(
        json['exampleTranslation'],
      ),
      senseRank: serializer.fromJson<int>(json['senseRank']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'wordId': serializer.toJson<String>(wordId),
      'language': serializer.toJson<String>(language),
      'definition': serializer.toJson<String>(definition),
      'partOfSpeech': serializer.toJson<String?>(partOfSpeech),
      'example': serializer.toJson<String?>(example),
      'exampleTranslation': serializer.toJson<String?>(exampleTranslation),
      'senseRank': serializer.toJson<int>(senseRank),
    };
  }

  SenseRow copyWith({
    String? id,
    String? wordId,
    String? language,
    String? definition,
    Value<String?> partOfSpeech = const Value.absent(),
    Value<String?> example = const Value.absent(),
    Value<String?> exampleTranslation = const Value.absent(),
    int? senseRank,
  }) => SenseRow(
    id: id ?? this.id,
    wordId: wordId ?? this.wordId,
    language: language ?? this.language,
    definition: definition ?? this.definition,
    partOfSpeech: partOfSpeech.present ? partOfSpeech.value : this.partOfSpeech,
    example: example.present ? example.value : this.example,
    exampleTranslation: exampleTranslation.present
        ? exampleTranslation.value
        : this.exampleTranslation,
    senseRank: senseRank ?? this.senseRank,
  );
  SenseRow copyWithCompanion(SensesCompanion data) {
    return SenseRow(
      id: data.id.present ? data.id.value : this.id,
      wordId: data.wordId.present ? data.wordId.value : this.wordId,
      language: data.language.present ? data.language.value : this.language,
      definition: data.definition.present
          ? data.definition.value
          : this.definition,
      partOfSpeech: data.partOfSpeech.present
          ? data.partOfSpeech.value
          : this.partOfSpeech,
      example: data.example.present ? data.example.value : this.example,
      exampleTranslation: data.exampleTranslation.present
          ? data.exampleTranslation.value
          : this.exampleTranslation,
      senseRank: data.senseRank.present ? data.senseRank.value : this.senseRank,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SenseRow(')
          ..write('id: $id, ')
          ..write('wordId: $wordId, ')
          ..write('language: $language, ')
          ..write('definition: $definition, ')
          ..write('partOfSpeech: $partOfSpeech, ')
          ..write('example: $example, ')
          ..write('exampleTranslation: $exampleTranslation, ')
          ..write('senseRank: $senseRank')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    wordId,
    language,
    definition,
    partOfSpeech,
    example,
    exampleTranslation,
    senseRank,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SenseRow &&
          other.id == this.id &&
          other.wordId == this.wordId &&
          other.language == this.language &&
          other.definition == this.definition &&
          other.partOfSpeech == this.partOfSpeech &&
          other.example == this.example &&
          other.exampleTranslation == this.exampleTranslation &&
          other.senseRank == this.senseRank);
}

class SensesCompanion extends UpdateCompanion<SenseRow> {
  final Value<String> id;
  final Value<String> wordId;
  final Value<String> language;
  final Value<String> definition;
  final Value<String?> partOfSpeech;
  final Value<String?> example;
  final Value<String?> exampleTranslation;
  final Value<int> senseRank;
  final Value<int> rowid;
  const SensesCompanion({
    this.id = const Value.absent(),
    this.wordId = const Value.absent(),
    this.language = const Value.absent(),
    this.definition = const Value.absent(),
    this.partOfSpeech = const Value.absent(),
    this.example = const Value.absent(),
    this.exampleTranslation = const Value.absent(),
    this.senseRank = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SensesCompanion.insert({
    required String id,
    required String wordId,
    this.language = const Value.absent(),
    required String definition,
    this.partOfSpeech = const Value.absent(),
    this.example = const Value.absent(),
    this.exampleTranslation = const Value.absent(),
    this.senseRank = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       wordId = Value(wordId),
       definition = Value(definition);
  static Insertable<SenseRow> custom({
    Expression<String>? id,
    Expression<String>? wordId,
    Expression<String>? language,
    Expression<String>? definition,
    Expression<String>? partOfSpeech,
    Expression<String>? example,
    Expression<String>? exampleTranslation,
    Expression<int>? senseRank,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (wordId != null) 'word_id': wordId,
      if (language != null) 'language': language,
      if (definition != null) 'definition': definition,
      if (partOfSpeech != null) 'part_of_speech': partOfSpeech,
      if (example != null) 'example': example,
      if (exampleTranslation != null) 'example_translation': exampleTranslation,
      if (senseRank != null) 'sense_rank': senseRank,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SensesCompanion copyWith({
    Value<String>? id,
    Value<String>? wordId,
    Value<String>? language,
    Value<String>? definition,
    Value<String?>? partOfSpeech,
    Value<String?>? example,
    Value<String?>? exampleTranslation,
    Value<int>? senseRank,
    Value<int>? rowid,
  }) {
    return SensesCompanion(
      id: id ?? this.id,
      wordId: wordId ?? this.wordId,
      language: language ?? this.language,
      definition: definition ?? this.definition,
      partOfSpeech: partOfSpeech ?? this.partOfSpeech,
      example: example ?? this.example,
      exampleTranslation: exampleTranslation ?? this.exampleTranslation,
      senseRank: senseRank ?? this.senseRank,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (wordId.present) {
      map['word_id'] = Variable<String>(wordId.value);
    }
    if (language.present) {
      map['language'] = Variable<String>(language.value);
    }
    if (definition.present) {
      map['definition'] = Variable<String>(definition.value);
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
    if (senseRank.present) {
      map['sense_rank'] = Variable<int>(senseRank.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SensesCompanion(')
          ..write('id: $id, ')
          ..write('wordId: $wordId, ')
          ..write('language: $language, ')
          ..write('definition: $definition, ')
          ..write('partOfSpeech: $partOfSpeech, ')
          ..write('example: $example, ')
          ..write('exampleTranslation: $exampleTranslation, ')
          ..write('senseRank: $senseRank, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $WordRelationsTable extends WordRelations
    with TableInfo<$WordRelationsTable, WordRelationRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $WordRelationsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _fromWordIdMeta = const VerificationMeta(
    'fromWordId',
  );
  @override
  late final GeneratedColumn<String> fromWordId = GeneratedColumn<String>(
    'from_word_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES words (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _toWordIdMeta = const VerificationMeta(
    'toWordId',
  );
  @override
  late final GeneratedColumn<String> toWordId = GeneratedColumn<String>(
    'to_word_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES words (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _relationTypeMeta = const VerificationMeta(
    'relationType',
  );
  @override
  late final GeneratedColumn<String> relationType = GeneratedColumn<String>(
    'relation_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _confidenceMeta = const VerificationMeta(
    'confidence',
  );
  @override
  late final GeneratedColumn<double> confidence = GeneratedColumn<double>(
    'confidence',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    fromWordId,
    toWordId,
    relationType,
    confidence,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'word_relations';
  @override
  VerificationContext validateIntegrity(
    Insertable<WordRelationRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('from_word_id')) {
      context.handle(
        _fromWordIdMeta,
        fromWordId.isAcceptableOrUnknown(
          data['from_word_id']!,
          _fromWordIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_fromWordIdMeta);
    }
    if (data.containsKey('to_word_id')) {
      context.handle(
        _toWordIdMeta,
        toWordId.isAcceptableOrUnknown(data['to_word_id']!, _toWordIdMeta),
      );
    } else if (isInserting) {
      context.missing(_toWordIdMeta);
    }
    if (data.containsKey('relation_type')) {
      context.handle(
        _relationTypeMeta,
        relationType.isAcceptableOrUnknown(
          data['relation_type']!,
          _relationTypeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_relationTypeMeta);
    }
    if (data.containsKey('confidence')) {
      context.handle(
        _confidenceMeta,
        confidence.isAcceptableOrUnknown(data['confidence']!, _confidenceMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {fromWordId, toWordId, relationType};
  @override
  WordRelationRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return WordRelationRow(
      fromWordId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}from_word_id'],
      )!,
      toWordId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}to_word_id'],
      )!,
      relationType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}relation_type'],
      )!,
      confidence: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}confidence'],
      ),
    );
  }

  @override
  $WordRelationsTable createAlias(String alias) {
    return $WordRelationsTable(attachedDatabase, alias);
  }
}

class WordRelationRow extends DataClass implements Insertable<WordRelationRow> {
  final String fromWordId;
  final String toWordId;
  final String relationType;
  final double? confidence;
  const WordRelationRow({
    required this.fromWordId,
    required this.toWordId,
    required this.relationType,
    this.confidence,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['from_word_id'] = Variable<String>(fromWordId);
    map['to_word_id'] = Variable<String>(toWordId);
    map['relation_type'] = Variable<String>(relationType);
    if (!nullToAbsent || confidence != null) {
      map['confidence'] = Variable<double>(confidence);
    }
    return map;
  }

  WordRelationsCompanion toCompanion(bool nullToAbsent) {
    return WordRelationsCompanion(
      fromWordId: Value(fromWordId),
      toWordId: Value(toWordId),
      relationType: Value(relationType),
      confidence: confidence == null && nullToAbsent
          ? const Value.absent()
          : Value(confidence),
    );
  }

  factory WordRelationRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return WordRelationRow(
      fromWordId: serializer.fromJson<String>(json['fromWordId']),
      toWordId: serializer.fromJson<String>(json['toWordId']),
      relationType: serializer.fromJson<String>(json['relationType']),
      confidence: serializer.fromJson<double?>(json['confidence']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'fromWordId': serializer.toJson<String>(fromWordId),
      'toWordId': serializer.toJson<String>(toWordId),
      'relationType': serializer.toJson<String>(relationType),
      'confidence': serializer.toJson<double?>(confidence),
    };
  }

  WordRelationRow copyWith({
    String? fromWordId,
    String? toWordId,
    String? relationType,
    Value<double?> confidence = const Value.absent(),
  }) => WordRelationRow(
    fromWordId: fromWordId ?? this.fromWordId,
    toWordId: toWordId ?? this.toWordId,
    relationType: relationType ?? this.relationType,
    confidence: confidence.present ? confidence.value : this.confidence,
  );
  WordRelationRow copyWithCompanion(WordRelationsCompanion data) {
    return WordRelationRow(
      fromWordId: data.fromWordId.present
          ? data.fromWordId.value
          : this.fromWordId,
      toWordId: data.toWordId.present ? data.toWordId.value : this.toWordId,
      relationType: data.relationType.present
          ? data.relationType.value
          : this.relationType,
      confidence: data.confidence.present
          ? data.confidence.value
          : this.confidence,
    );
  }

  @override
  String toString() {
    return (StringBuffer('WordRelationRow(')
          ..write('fromWordId: $fromWordId, ')
          ..write('toWordId: $toWordId, ')
          ..write('relationType: $relationType, ')
          ..write('confidence: $confidence')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(fromWordId, toWordId, relationType, confidence);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is WordRelationRow &&
          other.fromWordId == this.fromWordId &&
          other.toWordId == this.toWordId &&
          other.relationType == this.relationType &&
          other.confidence == this.confidence);
}

class WordRelationsCompanion extends UpdateCompanion<WordRelationRow> {
  final Value<String> fromWordId;
  final Value<String> toWordId;
  final Value<String> relationType;
  final Value<double?> confidence;
  final Value<int> rowid;
  const WordRelationsCompanion({
    this.fromWordId = const Value.absent(),
    this.toWordId = const Value.absent(),
    this.relationType = const Value.absent(),
    this.confidence = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  WordRelationsCompanion.insert({
    required String fromWordId,
    required String toWordId,
    required String relationType,
    this.confidence = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : fromWordId = Value(fromWordId),
       toWordId = Value(toWordId),
       relationType = Value(relationType);
  static Insertable<WordRelationRow> custom({
    Expression<String>? fromWordId,
    Expression<String>? toWordId,
    Expression<String>? relationType,
    Expression<double>? confidence,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (fromWordId != null) 'from_word_id': fromWordId,
      if (toWordId != null) 'to_word_id': toWordId,
      if (relationType != null) 'relation_type': relationType,
      if (confidence != null) 'confidence': confidence,
      if (rowid != null) 'rowid': rowid,
    });
  }

  WordRelationsCompanion copyWith({
    Value<String>? fromWordId,
    Value<String>? toWordId,
    Value<String>? relationType,
    Value<double?>? confidence,
    Value<int>? rowid,
  }) {
    return WordRelationsCompanion(
      fromWordId: fromWordId ?? this.fromWordId,
      toWordId: toWordId ?? this.toWordId,
      relationType: relationType ?? this.relationType,
      confidence: confidence ?? this.confidence,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (fromWordId.present) {
      map['from_word_id'] = Variable<String>(fromWordId.value);
    }
    if (toWordId.present) {
      map['to_word_id'] = Variable<String>(toWordId.value);
    }
    if (relationType.present) {
      map['relation_type'] = Variable<String>(relationType.value);
    }
    if (confidence.present) {
      map['confidence'] = Variable<double>(confidence.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('WordRelationsCompanion(')
          ..write('fromWordId: $fromWordId, ')
          ..write('toWordId: $toWordId, ')
          ..write('relationType: $relationType, ')
          ..write('confidence: $confidence, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $DecksTable extends Decks with TableInfo<$DecksTable, DeckRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DecksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _descriptionMeta = const VerificationMeta(
    'description',
  );
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isBuiltinMeta = const VerificationMeta(
    'isBuiltin',
  );
  @override
  late final GeneratedColumn<bool> isBuiltin = GeneratedColumn<bool>(
    'is_builtin',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_builtin" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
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
  static const VerificationMeta _licenseMeta = const VerificationMeta(
    'license',
  );
  @override
  late final GeneratedColumn<String> license = GeneratedColumn<String>(
    'license',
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
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    description,
    isBuiltin,
    sourceId,
    license,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'decks';
  @override
  VerificationContext validateIntegrity(
    Insertable<DeckRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('description')) {
      context.handle(
        _descriptionMeta,
        description.isAcceptableOrUnknown(
          data['description']!,
          _descriptionMeta,
        ),
      );
    }
    if (data.containsKey('is_builtin')) {
      context.handle(
        _isBuiltinMeta,
        isBuiltin.isAcceptableOrUnknown(data['is_builtin']!, _isBuiltinMeta),
      );
    }
    if (data.containsKey('source_id')) {
      context.handle(
        _sourceIdMeta,
        sourceId.isAcceptableOrUnknown(data['source_id']!, _sourceIdMeta),
      );
    }
    if (data.containsKey('license')) {
      context.handle(
        _licenseMeta,
        license.isAcceptableOrUnknown(data['license']!, _licenseMeta),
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
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  DeckRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DeckRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      description: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}description'],
      ),
      isBuiltin: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_builtin'],
      )!,
      sourceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_id'],
      ),
      license: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}license'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $DecksTable createAlias(String alias) {
    return $DecksTable(attachedDatabase, alias);
  }
}

class DeckRow extends DataClass implements Insertable<DeckRow> {
  final String id;
  final String name;
  final String? description;
  final bool isBuiltin;
  final String? sourceId;
  final String? license;
  final String createdAt;
  const DeckRow({
    required this.id,
    required this.name,
    this.description,
    required this.isBuiltin,
    this.sourceId,
    this.license,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || description != null) {
      map['description'] = Variable<String>(description);
    }
    map['is_builtin'] = Variable<bool>(isBuiltin);
    if (!nullToAbsent || sourceId != null) {
      map['source_id'] = Variable<String>(sourceId);
    }
    if (!nullToAbsent || license != null) {
      map['license'] = Variable<String>(license);
    }
    map['created_at'] = Variable<String>(createdAt);
    return map;
  }

  DecksCompanion toCompanion(bool nullToAbsent) {
    return DecksCompanion(
      id: Value(id),
      name: Value(name),
      description: description == null && nullToAbsent
          ? const Value.absent()
          : Value(description),
      isBuiltin: Value(isBuiltin),
      sourceId: sourceId == null && nullToAbsent
          ? const Value.absent()
          : Value(sourceId),
      license: license == null && nullToAbsent
          ? const Value.absent()
          : Value(license),
      createdAt: Value(createdAt),
    );
  }

  factory DeckRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DeckRow(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      description: serializer.fromJson<String?>(json['description']),
      isBuiltin: serializer.fromJson<bool>(json['isBuiltin']),
      sourceId: serializer.fromJson<String?>(json['sourceId']),
      license: serializer.fromJson<String?>(json['license']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'description': serializer.toJson<String?>(description),
      'isBuiltin': serializer.toJson<bool>(isBuiltin),
      'sourceId': serializer.toJson<String?>(sourceId),
      'license': serializer.toJson<String?>(license),
      'createdAt': serializer.toJson<String>(createdAt),
    };
  }

  DeckRow copyWith({
    String? id,
    String? name,
    Value<String?> description = const Value.absent(),
    bool? isBuiltin,
    Value<String?> sourceId = const Value.absent(),
    Value<String?> license = const Value.absent(),
    String? createdAt,
  }) => DeckRow(
    id: id ?? this.id,
    name: name ?? this.name,
    description: description.present ? description.value : this.description,
    isBuiltin: isBuiltin ?? this.isBuiltin,
    sourceId: sourceId.present ? sourceId.value : this.sourceId,
    license: license.present ? license.value : this.license,
    createdAt: createdAt ?? this.createdAt,
  );
  DeckRow copyWithCompanion(DecksCompanion data) {
    return DeckRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      description: data.description.present
          ? data.description.value
          : this.description,
      isBuiltin: data.isBuiltin.present ? data.isBuiltin.value : this.isBuiltin,
      sourceId: data.sourceId.present ? data.sourceId.value : this.sourceId,
      license: data.license.present ? data.license.value : this.license,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DeckRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('description: $description, ')
          ..write('isBuiltin: $isBuiltin, ')
          ..write('sourceId: $sourceId, ')
          ..write('license: $license, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    description,
    isBuiltin,
    sourceId,
    license,
    createdAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DeckRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.description == this.description &&
          other.isBuiltin == this.isBuiltin &&
          other.sourceId == this.sourceId &&
          other.license == this.license &&
          other.createdAt == this.createdAt);
}

class DecksCompanion extends UpdateCompanion<DeckRow> {
  final Value<String> id;
  final Value<String> name;
  final Value<String?> description;
  final Value<bool> isBuiltin;
  final Value<String?> sourceId;
  final Value<String?> license;
  final Value<String> createdAt;
  final Value<int> rowid;
  const DecksCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.description = const Value.absent(),
    this.isBuiltin = const Value.absent(),
    this.sourceId = const Value.absent(),
    this.license = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  DecksCompanion.insert({
    required String id,
    required String name,
    this.description = const Value.absent(),
    this.isBuiltin = const Value.absent(),
    this.sourceId = const Value.absent(),
    this.license = const Value.absent(),
    required String createdAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       createdAt = Value(createdAt);
  static Insertable<DeckRow> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? description,
    Expression<bool>? isBuiltin,
    Expression<String>? sourceId,
    Expression<String>? license,
    Expression<String>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (description != null) 'description': description,
      if (isBuiltin != null) 'is_builtin': isBuiltin,
      if (sourceId != null) 'source_id': sourceId,
      if (license != null) 'license': license,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  DecksCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String?>? description,
    Value<bool>? isBuiltin,
    Value<String?>? sourceId,
    Value<String?>? license,
    Value<String>? createdAt,
    Value<int>? rowid,
  }) {
    return DecksCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      isBuiltin: isBuiltin ?? this.isBuiltin,
      sourceId: sourceId ?? this.sourceId,
      license: license ?? this.license,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (isBuiltin.present) {
      map['is_builtin'] = Variable<bool>(isBuiltin.value);
    }
    if (sourceId.present) {
      map['source_id'] = Variable<String>(sourceId.value);
    }
    if (license.present) {
      map['license'] = Variable<String>(license.value);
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
    return (StringBuffer('DecksCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('description: $description, ')
          ..write('isBuiltin: $isBuiltin, ')
          ..write('sourceId: $sourceId, ')
          ..write('license: $license, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $DeckWordsTable extends DeckWords
    with TableInfo<$DeckWordsTable, DeckWordRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DeckWordsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _deckIdMeta = const VerificationMeta('deckId');
  @override
  late final GeneratedColumn<String> deckId = GeneratedColumn<String>(
    'deck_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES decks (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _wordIdMeta = const VerificationMeta('wordId');
  @override
  late final GeneratedColumn<String> wordId = GeneratedColumn<String>(
    'word_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES words (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _positionMeta = const VerificationMeta(
    'position',
  );
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
    'position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [deckId, wordId, position];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'deck_words';
  @override
  VerificationContext validateIntegrity(
    Insertable<DeckWordRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('deck_id')) {
      context.handle(
        _deckIdMeta,
        deckId.isAcceptableOrUnknown(data['deck_id']!, _deckIdMeta),
      );
    } else if (isInserting) {
      context.missing(_deckIdMeta);
    }
    if (data.containsKey('word_id')) {
      context.handle(
        _wordIdMeta,
        wordId.isAcceptableOrUnknown(data['word_id']!, _wordIdMeta),
      );
    } else if (isInserting) {
      context.missing(_wordIdMeta);
    }
    if (data.containsKey('position')) {
      context.handle(
        _positionMeta,
        position.isAcceptableOrUnknown(data['position']!, _positionMeta),
      );
    } else if (isInserting) {
      context.missing(_positionMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {deckId, wordId};
  @override
  DeckWordRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DeckWordRow(
      deckId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}deck_id'],
      )!,
      wordId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}word_id'],
      )!,
      position: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position'],
      )!,
    );
  }

  @override
  $DeckWordsTable createAlias(String alias) {
    return $DeckWordsTable(attachedDatabase, alias);
  }
}

class DeckWordRow extends DataClass implements Insertable<DeckWordRow> {
  final String deckId;
  final String wordId;
  final int position;
  const DeckWordRow({
    required this.deckId,
    required this.wordId,
    required this.position,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['deck_id'] = Variable<String>(deckId);
    map['word_id'] = Variable<String>(wordId);
    map['position'] = Variable<int>(position);
    return map;
  }

  DeckWordsCompanion toCompanion(bool nullToAbsent) {
    return DeckWordsCompanion(
      deckId: Value(deckId),
      wordId: Value(wordId),
      position: Value(position),
    );
  }

  factory DeckWordRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DeckWordRow(
      deckId: serializer.fromJson<String>(json['deckId']),
      wordId: serializer.fromJson<String>(json['wordId']),
      position: serializer.fromJson<int>(json['position']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'deckId': serializer.toJson<String>(deckId),
      'wordId': serializer.toJson<String>(wordId),
      'position': serializer.toJson<int>(position),
    };
  }

  DeckWordRow copyWith({String? deckId, String? wordId, int? position}) =>
      DeckWordRow(
        deckId: deckId ?? this.deckId,
        wordId: wordId ?? this.wordId,
        position: position ?? this.position,
      );
  DeckWordRow copyWithCompanion(DeckWordsCompanion data) {
    return DeckWordRow(
      deckId: data.deckId.present ? data.deckId.value : this.deckId,
      wordId: data.wordId.present ? data.wordId.value : this.wordId,
      position: data.position.present ? data.position.value : this.position,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DeckWordRow(')
          ..write('deckId: $deckId, ')
          ..write('wordId: $wordId, ')
          ..write('position: $position')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(deckId, wordId, position);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DeckWordRow &&
          other.deckId == this.deckId &&
          other.wordId == this.wordId &&
          other.position == this.position);
}

class DeckWordsCompanion extends UpdateCompanion<DeckWordRow> {
  final Value<String> deckId;
  final Value<String> wordId;
  final Value<int> position;
  final Value<int> rowid;
  const DeckWordsCompanion({
    this.deckId = const Value.absent(),
    this.wordId = const Value.absent(),
    this.position = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  DeckWordsCompanion.insert({
    required String deckId,
    required String wordId,
    required int position,
    this.rowid = const Value.absent(),
  }) : deckId = Value(deckId),
       wordId = Value(wordId),
       position = Value(position);
  static Insertable<DeckWordRow> custom({
    Expression<String>? deckId,
    Expression<String>? wordId,
    Expression<int>? position,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (deckId != null) 'deck_id': deckId,
      if (wordId != null) 'word_id': wordId,
      if (position != null) 'position': position,
      if (rowid != null) 'rowid': rowid,
    });
  }

  DeckWordsCompanion copyWith({
    Value<String>? deckId,
    Value<String>? wordId,
    Value<int>? position,
    Value<int>? rowid,
  }) {
    return DeckWordsCompanion(
      deckId: deckId ?? this.deckId,
      wordId: wordId ?? this.wordId,
      position: position ?? this.position,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (deckId.present) {
      map['deck_id'] = Variable<String>(deckId.value);
    }
    if (wordId.present) {
      map['word_id'] = Variable<String>(wordId.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DeckWordsCompanion(')
          ..write('deckId: $deckId, ')
          ..write('wordId: $wordId, ')
          ..write('position: $position, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $WordProgressRowsTable extends WordProgressRows
    with TableInfo<$WordProgressRowsTable, WordProgressRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $WordProgressRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local'),
  );
  static const VerificationMeta _wordIdMeta = const VerificationMeta('wordId');
  @override
  late final GeneratedColumn<String> wordId = GeneratedColumn<String>(
    'word_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES words (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _curriculumStateMeta = const VerificationMeta(
    'curriculumState',
  );
  @override
  late final GeneratedColumn<String> curriculumState = GeneratedColumn<String>(
    'curriculum_state',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('unseen'),
  );
  static const VerificationMeta _consecutiveCorrectMeta =
      const VerificationMeta('consecutiveCorrect');
  @override
  late final GeneratedColumn<int> consecutiveCorrect = GeneratedColumn<int>(
    'consecutive_correct',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _streakDayKeysMeta = const VerificationMeta(
    'streakDayKeys',
  );
  @override
  late final GeneratedColumn<String> streakDayKeys = GeneratedColumn<String>(
    'streak_day_keys',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _baseLearningCompleteAtMeta =
      const VerificationMeta('baseLearningCompleteAt');
  @override
  late final GeneratedColumn<String> baseLearningCompleteAt =
      GeneratedColumn<String>(
        'base_learning_complete_at',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _firstIntroducedAtMeta = const VerificationMeta(
    'firstIntroducedAt',
  );
  @override
  late final GeneratedColumn<String> firstIntroducedAt =
      GeneratedColumn<String>(
        'first_introduced_at',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _lastReviewedAtMeta = const VerificationMeta(
    'lastReviewedAt',
  );
  @override
  late final GeneratedColumn<String> lastReviewedAt = GeneratedColumn<String>(
    'last_reviewed_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dueAtMeta = const VerificationMeta('dueAt');
  @override
  late final GeneratedColumn<String> dueAt = GeneratedColumn<String>(
    'due_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dueDateMeta = const VerificationMeta(
    'dueDate',
  );
  @override
  late final GeneratedColumn<String> dueDate = GeneratedColumn<String>(
    'due_date',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _intervalDaysMeta = const VerificationMeta(
    'intervalDays',
  );
  @override
  late final GeneratedColumn<int> intervalDays = GeneratedColumn<int>(
    'interval_days',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _fsrsStabilityMeta = const VerificationMeta(
    'fsrsStability',
  );
  @override
  late final GeneratedColumn<double> fsrsStability = GeneratedColumn<double>(
    'fsrs_stability',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _fsrsDifficultyMeta = const VerificationMeta(
    'fsrsDifficulty',
  );
  @override
  late final GeneratedColumn<double> fsrsDifficulty = GeneratedColumn<double>(
    'fsrs_difficulty',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _fsrsStateMeta = const VerificationMeta(
    'fsrsState',
  );
  @override
  late final GeneratedColumn<String> fsrsState = GeneratedColumn<String>(
    'fsrs_state',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('newCard'),
  );
  static const VerificationMeta _fsrsStepMeta = const VerificationMeta(
    'fsrsStep',
  );
  @override
  late final GeneratedColumn<int> fsrsStep = GeneratedColumn<int>(
    'fsrs_step',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _fsrsRepsMeta = const VerificationMeta(
    'fsrsReps',
  );
  @override
  late final GeneratedColumn<int> fsrsReps = GeneratedColumn<int>(
    'fsrs_reps',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _fsrsLapsesMeta = const VerificationMeta(
    'fsrsLapses',
  );
  @override
  late final GeneratedColumn<int> fsrsLapses = GeneratedColumn<int>(
    'fsrs_lapses',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _reviewCountMeta = const VerificationMeta(
    'reviewCount',
  );
  @override
  late final GeneratedColumn<int> reviewCount = GeneratedColumn<int>(
    'review_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _lapseCountMeta = const VerificationMeta(
    'lapseCount',
  );
  @override
  late final GeneratedColumn<int> lapseCount = GeneratedColumn<int>(
    'lapse_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _lastRatingMeta = const VerificationMeta(
    'lastRating',
  );
  @override
  late final GeneratedColumn<String> lastRating = GeneratedColumn<String>(
    'last_rating',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _elapsedDaysAtReviewMeta =
      const VerificationMeta('elapsedDaysAtReview');
  @override
  late final GeneratedColumn<double> elapsedDaysAtReview =
      GeneratedColumn<double>(
        'elapsed_days_at_review',
        aliasedName,
        true,
        type: DriftSqlType.double,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _desiredRetentionMeta = const VerificationMeta(
    'desiredRetention',
  );
  @override
  late final GeneratedColumn<double> desiredRetention = GeneratedColumn<double>(
    'desired_retention',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.90),
  );
  static const VerificationMeta _masteredAtMeta = const VerificationMeta(
    'masteredAt',
  );
  @override
  late final GeneratedColumn<String> masteredAt = GeneratedColumn<String>(
    'mastered_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _suspendedAtMeta = const VerificationMeta(
    'suspendedAt',
  );
  @override
  late final GeneratedColumn<String> suspendedAt = GeneratedColumn<String>(
    'suspended_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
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
    userId,
    wordId,
    curriculumState,
    consecutiveCorrect,
    streakDayKeys,
    baseLearningCompleteAt,
    firstIntroducedAt,
    lastReviewedAt,
    dueAt,
    dueDate,
    intervalDays,
    fsrsStability,
    fsrsDifficulty,
    fsrsState,
    fsrsStep,
    fsrsReps,
    fsrsLapses,
    reviewCount,
    lapseCount,
    lastRating,
    elapsedDaysAtReview,
    desiredRetention,
    masteredAt,
    suspendedAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'word_progress';
  @override
  VerificationContext validateIntegrity(
    Insertable<WordProgressRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    }
    if (data.containsKey('word_id')) {
      context.handle(
        _wordIdMeta,
        wordId.isAcceptableOrUnknown(data['word_id']!, _wordIdMeta),
      );
    } else if (isInserting) {
      context.missing(_wordIdMeta);
    }
    if (data.containsKey('curriculum_state')) {
      context.handle(
        _curriculumStateMeta,
        curriculumState.isAcceptableOrUnknown(
          data['curriculum_state']!,
          _curriculumStateMeta,
        ),
      );
    }
    if (data.containsKey('consecutive_correct')) {
      context.handle(
        _consecutiveCorrectMeta,
        consecutiveCorrect.isAcceptableOrUnknown(
          data['consecutive_correct']!,
          _consecutiveCorrectMeta,
        ),
      );
    }
    if (data.containsKey('streak_day_keys')) {
      context.handle(
        _streakDayKeysMeta,
        streakDayKeys.isAcceptableOrUnknown(
          data['streak_day_keys']!,
          _streakDayKeysMeta,
        ),
      );
    }
    if (data.containsKey('base_learning_complete_at')) {
      context.handle(
        _baseLearningCompleteAtMeta,
        baseLearningCompleteAt.isAcceptableOrUnknown(
          data['base_learning_complete_at']!,
          _baseLearningCompleteAtMeta,
        ),
      );
    }
    if (data.containsKey('first_introduced_at')) {
      context.handle(
        _firstIntroducedAtMeta,
        firstIntroducedAt.isAcceptableOrUnknown(
          data['first_introduced_at']!,
          _firstIntroducedAtMeta,
        ),
      );
    }
    if (data.containsKey('last_reviewed_at')) {
      context.handle(
        _lastReviewedAtMeta,
        lastReviewedAt.isAcceptableOrUnknown(
          data['last_reviewed_at']!,
          _lastReviewedAtMeta,
        ),
      );
    }
    if (data.containsKey('due_at')) {
      context.handle(
        _dueAtMeta,
        dueAt.isAcceptableOrUnknown(data['due_at']!, _dueAtMeta),
      );
    }
    if (data.containsKey('due_date')) {
      context.handle(
        _dueDateMeta,
        dueDate.isAcceptableOrUnknown(data['due_date']!, _dueDateMeta),
      );
    }
    if (data.containsKey('interval_days')) {
      context.handle(
        _intervalDaysMeta,
        intervalDays.isAcceptableOrUnknown(
          data['interval_days']!,
          _intervalDaysMeta,
        ),
      );
    }
    if (data.containsKey('fsrs_stability')) {
      context.handle(
        _fsrsStabilityMeta,
        fsrsStability.isAcceptableOrUnknown(
          data['fsrs_stability']!,
          _fsrsStabilityMeta,
        ),
      );
    }
    if (data.containsKey('fsrs_difficulty')) {
      context.handle(
        _fsrsDifficultyMeta,
        fsrsDifficulty.isAcceptableOrUnknown(
          data['fsrs_difficulty']!,
          _fsrsDifficultyMeta,
        ),
      );
    }
    if (data.containsKey('fsrs_state')) {
      context.handle(
        _fsrsStateMeta,
        fsrsState.isAcceptableOrUnknown(data['fsrs_state']!, _fsrsStateMeta),
      );
    }
    if (data.containsKey('fsrs_step')) {
      context.handle(
        _fsrsStepMeta,
        fsrsStep.isAcceptableOrUnknown(data['fsrs_step']!, _fsrsStepMeta),
      );
    }
    if (data.containsKey('fsrs_reps')) {
      context.handle(
        _fsrsRepsMeta,
        fsrsReps.isAcceptableOrUnknown(data['fsrs_reps']!, _fsrsRepsMeta),
      );
    }
    if (data.containsKey('fsrs_lapses')) {
      context.handle(
        _fsrsLapsesMeta,
        fsrsLapses.isAcceptableOrUnknown(data['fsrs_lapses']!, _fsrsLapsesMeta),
      );
    }
    if (data.containsKey('review_count')) {
      context.handle(
        _reviewCountMeta,
        reviewCount.isAcceptableOrUnknown(
          data['review_count']!,
          _reviewCountMeta,
        ),
      );
    }
    if (data.containsKey('lapse_count')) {
      context.handle(
        _lapseCountMeta,
        lapseCount.isAcceptableOrUnknown(data['lapse_count']!, _lapseCountMeta),
      );
    }
    if (data.containsKey('last_rating')) {
      context.handle(
        _lastRatingMeta,
        lastRating.isAcceptableOrUnknown(data['last_rating']!, _lastRatingMeta),
      );
    }
    if (data.containsKey('elapsed_days_at_review')) {
      context.handle(
        _elapsedDaysAtReviewMeta,
        elapsedDaysAtReview.isAcceptableOrUnknown(
          data['elapsed_days_at_review']!,
          _elapsedDaysAtReviewMeta,
        ),
      );
    }
    if (data.containsKey('desired_retention')) {
      context.handle(
        _desiredRetentionMeta,
        desiredRetention.isAcceptableOrUnknown(
          data['desired_retention']!,
          _desiredRetentionMeta,
        ),
      );
    }
    if (data.containsKey('mastered_at')) {
      context.handle(
        _masteredAtMeta,
        masteredAt.isAcceptableOrUnknown(data['mastered_at']!, _masteredAtMeta),
      );
    }
    if (data.containsKey('suspended_at')) {
      context.handle(
        _suspendedAtMeta,
        suspendedAt.isAcceptableOrUnknown(
          data['suspended_at']!,
          _suspendedAtMeta,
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
  Set<GeneratedColumn> get $primaryKey => {userId, wordId};
  @override
  WordProgressRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return WordProgressRow(
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      wordId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}word_id'],
      )!,
      curriculumState: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}curriculum_state'],
      )!,
      consecutiveCorrect: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}consecutive_correct'],
      )!,
      streakDayKeys: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}streak_day_keys'],
      )!,
      baseLearningCompleteAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}base_learning_complete_at'],
      ),
      firstIntroducedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}first_introduced_at'],
      ),
      lastReviewedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_reviewed_at'],
      ),
      dueAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}due_at'],
      ),
      dueDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}due_date'],
      ),
      intervalDays: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}interval_days'],
      )!,
      fsrsStability: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}fsrs_stability'],
      ),
      fsrsDifficulty: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}fsrs_difficulty'],
      ),
      fsrsState: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}fsrs_state'],
      )!,
      fsrsStep: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}fsrs_step'],
      )!,
      fsrsReps: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}fsrs_reps'],
      )!,
      fsrsLapses: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}fsrs_lapses'],
      )!,
      reviewCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}review_count'],
      )!,
      lapseCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}lapse_count'],
      )!,
      lastRating: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_rating'],
      ),
      elapsedDaysAtReview: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}elapsed_days_at_review'],
      ),
      desiredRetention: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}desired_retention'],
      )!,
      masteredAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mastered_at'],
      ),
      suspendedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}suspended_at'],
      ),
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $WordProgressRowsTable createAlias(String alias) {
    return $WordProgressRowsTable(attachedDatabase, alias);
  }
}

class WordProgressRow extends DataClass implements Insertable<WordProgressRow> {
  final String userId;
  final String wordId;
  final String curriculumState;
  final int consecutiveCorrect;
  final String streakDayKeys;
  final String? baseLearningCompleteAt;
  final String? firstIntroducedAt;
  final String? lastReviewedAt;
  final String? dueAt;
  final String? dueDate;
  final int intervalDays;
  final double? fsrsStability;
  final double? fsrsDifficulty;
  final String fsrsState;
  final int fsrsStep;
  final int fsrsReps;
  final int fsrsLapses;
  final int reviewCount;
  final int lapseCount;
  final String? lastRating;
  final double? elapsedDaysAtReview;
  final double desiredRetention;
  final String? masteredAt;
  final String? suspendedAt;
  final String updatedAt;
  const WordProgressRow({
    required this.userId,
    required this.wordId,
    required this.curriculumState,
    required this.consecutiveCorrect,
    required this.streakDayKeys,
    this.baseLearningCompleteAt,
    this.firstIntroducedAt,
    this.lastReviewedAt,
    this.dueAt,
    this.dueDate,
    required this.intervalDays,
    this.fsrsStability,
    this.fsrsDifficulty,
    required this.fsrsState,
    required this.fsrsStep,
    required this.fsrsReps,
    required this.fsrsLapses,
    required this.reviewCount,
    required this.lapseCount,
    this.lastRating,
    this.elapsedDaysAtReview,
    required this.desiredRetention,
    this.masteredAt,
    this.suspendedAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['user_id'] = Variable<String>(userId);
    map['word_id'] = Variable<String>(wordId);
    map['curriculum_state'] = Variable<String>(curriculumState);
    map['consecutive_correct'] = Variable<int>(consecutiveCorrect);
    map['streak_day_keys'] = Variable<String>(streakDayKeys);
    if (!nullToAbsent || baseLearningCompleteAt != null) {
      map['base_learning_complete_at'] = Variable<String>(
        baseLearningCompleteAt,
      );
    }
    if (!nullToAbsent || firstIntroducedAt != null) {
      map['first_introduced_at'] = Variable<String>(firstIntroducedAt);
    }
    if (!nullToAbsent || lastReviewedAt != null) {
      map['last_reviewed_at'] = Variable<String>(lastReviewedAt);
    }
    if (!nullToAbsent || dueAt != null) {
      map['due_at'] = Variable<String>(dueAt);
    }
    if (!nullToAbsent || dueDate != null) {
      map['due_date'] = Variable<String>(dueDate);
    }
    map['interval_days'] = Variable<int>(intervalDays);
    if (!nullToAbsent || fsrsStability != null) {
      map['fsrs_stability'] = Variable<double>(fsrsStability);
    }
    if (!nullToAbsent || fsrsDifficulty != null) {
      map['fsrs_difficulty'] = Variable<double>(fsrsDifficulty);
    }
    map['fsrs_state'] = Variable<String>(fsrsState);
    map['fsrs_step'] = Variable<int>(fsrsStep);
    map['fsrs_reps'] = Variable<int>(fsrsReps);
    map['fsrs_lapses'] = Variable<int>(fsrsLapses);
    map['review_count'] = Variable<int>(reviewCount);
    map['lapse_count'] = Variable<int>(lapseCount);
    if (!nullToAbsent || lastRating != null) {
      map['last_rating'] = Variable<String>(lastRating);
    }
    if (!nullToAbsent || elapsedDaysAtReview != null) {
      map['elapsed_days_at_review'] = Variable<double>(elapsedDaysAtReview);
    }
    map['desired_retention'] = Variable<double>(desiredRetention);
    if (!nullToAbsent || masteredAt != null) {
      map['mastered_at'] = Variable<String>(masteredAt);
    }
    if (!nullToAbsent || suspendedAt != null) {
      map['suspended_at'] = Variable<String>(suspendedAt);
    }
    map['updated_at'] = Variable<String>(updatedAt);
    return map;
  }

  WordProgressRowsCompanion toCompanion(bool nullToAbsent) {
    return WordProgressRowsCompanion(
      userId: Value(userId),
      wordId: Value(wordId),
      curriculumState: Value(curriculumState),
      consecutiveCorrect: Value(consecutiveCorrect),
      streakDayKeys: Value(streakDayKeys),
      baseLearningCompleteAt: baseLearningCompleteAt == null && nullToAbsent
          ? const Value.absent()
          : Value(baseLearningCompleteAt),
      firstIntroducedAt: firstIntroducedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(firstIntroducedAt),
      lastReviewedAt: lastReviewedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastReviewedAt),
      dueAt: dueAt == null && nullToAbsent
          ? const Value.absent()
          : Value(dueAt),
      dueDate: dueDate == null && nullToAbsent
          ? const Value.absent()
          : Value(dueDate),
      intervalDays: Value(intervalDays),
      fsrsStability: fsrsStability == null && nullToAbsent
          ? const Value.absent()
          : Value(fsrsStability),
      fsrsDifficulty: fsrsDifficulty == null && nullToAbsent
          ? const Value.absent()
          : Value(fsrsDifficulty),
      fsrsState: Value(fsrsState),
      fsrsStep: Value(fsrsStep),
      fsrsReps: Value(fsrsReps),
      fsrsLapses: Value(fsrsLapses),
      reviewCount: Value(reviewCount),
      lapseCount: Value(lapseCount),
      lastRating: lastRating == null && nullToAbsent
          ? const Value.absent()
          : Value(lastRating),
      elapsedDaysAtReview: elapsedDaysAtReview == null && nullToAbsent
          ? const Value.absent()
          : Value(elapsedDaysAtReview),
      desiredRetention: Value(desiredRetention),
      masteredAt: masteredAt == null && nullToAbsent
          ? const Value.absent()
          : Value(masteredAt),
      suspendedAt: suspendedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(suspendedAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory WordProgressRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return WordProgressRow(
      userId: serializer.fromJson<String>(json['userId']),
      wordId: serializer.fromJson<String>(json['wordId']),
      curriculumState: serializer.fromJson<String>(json['curriculumState']),
      consecutiveCorrect: serializer.fromJson<int>(json['consecutiveCorrect']),
      streakDayKeys: serializer.fromJson<String>(json['streakDayKeys']),
      baseLearningCompleteAt: serializer.fromJson<String?>(
        json['baseLearningCompleteAt'],
      ),
      firstIntroducedAt: serializer.fromJson<String?>(
        json['firstIntroducedAt'],
      ),
      lastReviewedAt: serializer.fromJson<String?>(json['lastReviewedAt']),
      dueAt: serializer.fromJson<String?>(json['dueAt']),
      dueDate: serializer.fromJson<String?>(json['dueDate']),
      intervalDays: serializer.fromJson<int>(json['intervalDays']),
      fsrsStability: serializer.fromJson<double?>(json['fsrsStability']),
      fsrsDifficulty: serializer.fromJson<double?>(json['fsrsDifficulty']),
      fsrsState: serializer.fromJson<String>(json['fsrsState']),
      fsrsStep: serializer.fromJson<int>(json['fsrsStep']),
      fsrsReps: serializer.fromJson<int>(json['fsrsReps']),
      fsrsLapses: serializer.fromJson<int>(json['fsrsLapses']),
      reviewCount: serializer.fromJson<int>(json['reviewCount']),
      lapseCount: serializer.fromJson<int>(json['lapseCount']),
      lastRating: serializer.fromJson<String?>(json['lastRating']),
      elapsedDaysAtReview: serializer.fromJson<double?>(
        json['elapsedDaysAtReview'],
      ),
      desiredRetention: serializer.fromJson<double>(json['desiredRetention']),
      masteredAt: serializer.fromJson<String?>(json['masteredAt']),
      suspendedAt: serializer.fromJson<String?>(json['suspendedAt']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'userId': serializer.toJson<String>(userId),
      'wordId': serializer.toJson<String>(wordId),
      'curriculumState': serializer.toJson<String>(curriculumState),
      'consecutiveCorrect': serializer.toJson<int>(consecutiveCorrect),
      'streakDayKeys': serializer.toJson<String>(streakDayKeys),
      'baseLearningCompleteAt': serializer.toJson<String?>(
        baseLearningCompleteAt,
      ),
      'firstIntroducedAt': serializer.toJson<String?>(firstIntroducedAt),
      'lastReviewedAt': serializer.toJson<String?>(lastReviewedAt),
      'dueAt': serializer.toJson<String?>(dueAt),
      'dueDate': serializer.toJson<String?>(dueDate),
      'intervalDays': serializer.toJson<int>(intervalDays),
      'fsrsStability': serializer.toJson<double?>(fsrsStability),
      'fsrsDifficulty': serializer.toJson<double?>(fsrsDifficulty),
      'fsrsState': serializer.toJson<String>(fsrsState),
      'fsrsStep': serializer.toJson<int>(fsrsStep),
      'fsrsReps': serializer.toJson<int>(fsrsReps),
      'fsrsLapses': serializer.toJson<int>(fsrsLapses),
      'reviewCount': serializer.toJson<int>(reviewCount),
      'lapseCount': serializer.toJson<int>(lapseCount),
      'lastRating': serializer.toJson<String?>(lastRating),
      'elapsedDaysAtReview': serializer.toJson<double?>(elapsedDaysAtReview),
      'desiredRetention': serializer.toJson<double>(desiredRetention),
      'masteredAt': serializer.toJson<String?>(masteredAt),
      'suspendedAt': serializer.toJson<String?>(suspendedAt),
      'updatedAt': serializer.toJson<String>(updatedAt),
    };
  }

  WordProgressRow copyWith({
    String? userId,
    String? wordId,
    String? curriculumState,
    int? consecutiveCorrect,
    String? streakDayKeys,
    Value<String?> baseLearningCompleteAt = const Value.absent(),
    Value<String?> firstIntroducedAt = const Value.absent(),
    Value<String?> lastReviewedAt = const Value.absent(),
    Value<String?> dueAt = const Value.absent(),
    Value<String?> dueDate = const Value.absent(),
    int? intervalDays,
    Value<double?> fsrsStability = const Value.absent(),
    Value<double?> fsrsDifficulty = const Value.absent(),
    String? fsrsState,
    int? fsrsStep,
    int? fsrsReps,
    int? fsrsLapses,
    int? reviewCount,
    int? lapseCount,
    Value<String?> lastRating = const Value.absent(),
    Value<double?> elapsedDaysAtReview = const Value.absent(),
    double? desiredRetention,
    Value<String?> masteredAt = const Value.absent(),
    Value<String?> suspendedAt = const Value.absent(),
    String? updatedAt,
  }) => WordProgressRow(
    userId: userId ?? this.userId,
    wordId: wordId ?? this.wordId,
    curriculumState: curriculumState ?? this.curriculumState,
    consecutiveCorrect: consecutiveCorrect ?? this.consecutiveCorrect,
    streakDayKeys: streakDayKeys ?? this.streakDayKeys,
    baseLearningCompleteAt: baseLearningCompleteAt.present
        ? baseLearningCompleteAt.value
        : this.baseLearningCompleteAt,
    firstIntroducedAt: firstIntroducedAt.present
        ? firstIntroducedAt.value
        : this.firstIntroducedAt,
    lastReviewedAt: lastReviewedAt.present
        ? lastReviewedAt.value
        : this.lastReviewedAt,
    dueAt: dueAt.present ? dueAt.value : this.dueAt,
    dueDate: dueDate.present ? dueDate.value : this.dueDate,
    intervalDays: intervalDays ?? this.intervalDays,
    fsrsStability: fsrsStability.present
        ? fsrsStability.value
        : this.fsrsStability,
    fsrsDifficulty: fsrsDifficulty.present
        ? fsrsDifficulty.value
        : this.fsrsDifficulty,
    fsrsState: fsrsState ?? this.fsrsState,
    fsrsStep: fsrsStep ?? this.fsrsStep,
    fsrsReps: fsrsReps ?? this.fsrsReps,
    fsrsLapses: fsrsLapses ?? this.fsrsLapses,
    reviewCount: reviewCount ?? this.reviewCount,
    lapseCount: lapseCount ?? this.lapseCount,
    lastRating: lastRating.present ? lastRating.value : this.lastRating,
    elapsedDaysAtReview: elapsedDaysAtReview.present
        ? elapsedDaysAtReview.value
        : this.elapsedDaysAtReview,
    desiredRetention: desiredRetention ?? this.desiredRetention,
    masteredAt: masteredAt.present ? masteredAt.value : this.masteredAt,
    suspendedAt: suspendedAt.present ? suspendedAt.value : this.suspendedAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  WordProgressRow copyWithCompanion(WordProgressRowsCompanion data) {
    return WordProgressRow(
      userId: data.userId.present ? data.userId.value : this.userId,
      wordId: data.wordId.present ? data.wordId.value : this.wordId,
      curriculumState: data.curriculumState.present
          ? data.curriculumState.value
          : this.curriculumState,
      consecutiveCorrect: data.consecutiveCorrect.present
          ? data.consecutiveCorrect.value
          : this.consecutiveCorrect,
      streakDayKeys: data.streakDayKeys.present
          ? data.streakDayKeys.value
          : this.streakDayKeys,
      baseLearningCompleteAt: data.baseLearningCompleteAt.present
          ? data.baseLearningCompleteAt.value
          : this.baseLearningCompleteAt,
      firstIntroducedAt: data.firstIntroducedAt.present
          ? data.firstIntroducedAt.value
          : this.firstIntroducedAt,
      lastReviewedAt: data.lastReviewedAt.present
          ? data.lastReviewedAt.value
          : this.lastReviewedAt,
      dueAt: data.dueAt.present ? data.dueAt.value : this.dueAt,
      dueDate: data.dueDate.present ? data.dueDate.value : this.dueDate,
      intervalDays: data.intervalDays.present
          ? data.intervalDays.value
          : this.intervalDays,
      fsrsStability: data.fsrsStability.present
          ? data.fsrsStability.value
          : this.fsrsStability,
      fsrsDifficulty: data.fsrsDifficulty.present
          ? data.fsrsDifficulty.value
          : this.fsrsDifficulty,
      fsrsState: data.fsrsState.present ? data.fsrsState.value : this.fsrsState,
      fsrsStep: data.fsrsStep.present ? data.fsrsStep.value : this.fsrsStep,
      fsrsReps: data.fsrsReps.present ? data.fsrsReps.value : this.fsrsReps,
      fsrsLapses: data.fsrsLapses.present
          ? data.fsrsLapses.value
          : this.fsrsLapses,
      reviewCount: data.reviewCount.present
          ? data.reviewCount.value
          : this.reviewCount,
      lapseCount: data.lapseCount.present
          ? data.lapseCount.value
          : this.lapseCount,
      lastRating: data.lastRating.present
          ? data.lastRating.value
          : this.lastRating,
      elapsedDaysAtReview: data.elapsedDaysAtReview.present
          ? data.elapsedDaysAtReview.value
          : this.elapsedDaysAtReview,
      desiredRetention: data.desiredRetention.present
          ? data.desiredRetention.value
          : this.desiredRetention,
      masteredAt: data.masteredAt.present
          ? data.masteredAt.value
          : this.masteredAt,
      suspendedAt: data.suspendedAt.present
          ? data.suspendedAt.value
          : this.suspendedAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('WordProgressRow(')
          ..write('userId: $userId, ')
          ..write('wordId: $wordId, ')
          ..write('curriculumState: $curriculumState, ')
          ..write('consecutiveCorrect: $consecutiveCorrect, ')
          ..write('streakDayKeys: $streakDayKeys, ')
          ..write('baseLearningCompleteAt: $baseLearningCompleteAt, ')
          ..write('firstIntroducedAt: $firstIntroducedAt, ')
          ..write('lastReviewedAt: $lastReviewedAt, ')
          ..write('dueAt: $dueAt, ')
          ..write('dueDate: $dueDate, ')
          ..write('intervalDays: $intervalDays, ')
          ..write('fsrsStability: $fsrsStability, ')
          ..write('fsrsDifficulty: $fsrsDifficulty, ')
          ..write('fsrsState: $fsrsState, ')
          ..write('fsrsStep: $fsrsStep, ')
          ..write('fsrsReps: $fsrsReps, ')
          ..write('fsrsLapses: $fsrsLapses, ')
          ..write('reviewCount: $reviewCount, ')
          ..write('lapseCount: $lapseCount, ')
          ..write('lastRating: $lastRating, ')
          ..write('elapsedDaysAtReview: $elapsedDaysAtReview, ')
          ..write('desiredRetention: $desiredRetention, ')
          ..write('masteredAt: $masteredAt, ')
          ..write('suspendedAt: $suspendedAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    userId,
    wordId,
    curriculumState,
    consecutiveCorrect,
    streakDayKeys,
    baseLearningCompleteAt,
    firstIntroducedAt,
    lastReviewedAt,
    dueAt,
    dueDate,
    intervalDays,
    fsrsStability,
    fsrsDifficulty,
    fsrsState,
    fsrsStep,
    fsrsReps,
    fsrsLapses,
    reviewCount,
    lapseCount,
    lastRating,
    elapsedDaysAtReview,
    desiredRetention,
    masteredAt,
    suspendedAt,
    updatedAt,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is WordProgressRow &&
          other.userId == this.userId &&
          other.wordId == this.wordId &&
          other.curriculumState == this.curriculumState &&
          other.consecutiveCorrect == this.consecutiveCorrect &&
          other.streakDayKeys == this.streakDayKeys &&
          other.baseLearningCompleteAt == this.baseLearningCompleteAt &&
          other.firstIntroducedAt == this.firstIntroducedAt &&
          other.lastReviewedAt == this.lastReviewedAt &&
          other.dueAt == this.dueAt &&
          other.dueDate == this.dueDate &&
          other.intervalDays == this.intervalDays &&
          other.fsrsStability == this.fsrsStability &&
          other.fsrsDifficulty == this.fsrsDifficulty &&
          other.fsrsState == this.fsrsState &&
          other.fsrsStep == this.fsrsStep &&
          other.fsrsReps == this.fsrsReps &&
          other.fsrsLapses == this.fsrsLapses &&
          other.reviewCount == this.reviewCount &&
          other.lapseCount == this.lapseCount &&
          other.lastRating == this.lastRating &&
          other.elapsedDaysAtReview == this.elapsedDaysAtReview &&
          other.desiredRetention == this.desiredRetention &&
          other.masteredAt == this.masteredAt &&
          other.suspendedAt == this.suspendedAt &&
          other.updatedAt == this.updatedAt);
}

class WordProgressRowsCompanion extends UpdateCompanion<WordProgressRow> {
  final Value<String> userId;
  final Value<String> wordId;
  final Value<String> curriculumState;
  final Value<int> consecutiveCorrect;
  final Value<String> streakDayKeys;
  final Value<String?> baseLearningCompleteAt;
  final Value<String?> firstIntroducedAt;
  final Value<String?> lastReviewedAt;
  final Value<String?> dueAt;
  final Value<String?> dueDate;
  final Value<int> intervalDays;
  final Value<double?> fsrsStability;
  final Value<double?> fsrsDifficulty;
  final Value<String> fsrsState;
  final Value<int> fsrsStep;
  final Value<int> fsrsReps;
  final Value<int> fsrsLapses;
  final Value<int> reviewCount;
  final Value<int> lapseCount;
  final Value<String?> lastRating;
  final Value<double?> elapsedDaysAtReview;
  final Value<double> desiredRetention;
  final Value<String?> masteredAt;
  final Value<String?> suspendedAt;
  final Value<String> updatedAt;
  final Value<int> rowid;
  const WordProgressRowsCompanion({
    this.userId = const Value.absent(),
    this.wordId = const Value.absent(),
    this.curriculumState = const Value.absent(),
    this.consecutiveCorrect = const Value.absent(),
    this.streakDayKeys = const Value.absent(),
    this.baseLearningCompleteAt = const Value.absent(),
    this.firstIntroducedAt = const Value.absent(),
    this.lastReviewedAt = const Value.absent(),
    this.dueAt = const Value.absent(),
    this.dueDate = const Value.absent(),
    this.intervalDays = const Value.absent(),
    this.fsrsStability = const Value.absent(),
    this.fsrsDifficulty = const Value.absent(),
    this.fsrsState = const Value.absent(),
    this.fsrsStep = const Value.absent(),
    this.fsrsReps = const Value.absent(),
    this.fsrsLapses = const Value.absent(),
    this.reviewCount = const Value.absent(),
    this.lapseCount = const Value.absent(),
    this.lastRating = const Value.absent(),
    this.elapsedDaysAtReview = const Value.absent(),
    this.desiredRetention = const Value.absent(),
    this.masteredAt = const Value.absent(),
    this.suspendedAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  WordProgressRowsCompanion.insert({
    this.userId = const Value.absent(),
    required String wordId,
    this.curriculumState = const Value.absent(),
    this.consecutiveCorrect = const Value.absent(),
    this.streakDayKeys = const Value.absent(),
    this.baseLearningCompleteAt = const Value.absent(),
    this.firstIntroducedAt = const Value.absent(),
    this.lastReviewedAt = const Value.absent(),
    this.dueAt = const Value.absent(),
    this.dueDate = const Value.absent(),
    this.intervalDays = const Value.absent(),
    this.fsrsStability = const Value.absent(),
    this.fsrsDifficulty = const Value.absent(),
    this.fsrsState = const Value.absent(),
    this.fsrsStep = const Value.absent(),
    this.fsrsReps = const Value.absent(),
    this.fsrsLapses = const Value.absent(),
    this.reviewCount = const Value.absent(),
    this.lapseCount = const Value.absent(),
    this.lastRating = const Value.absent(),
    this.elapsedDaysAtReview = const Value.absent(),
    this.desiredRetention = const Value.absent(),
    this.masteredAt = const Value.absent(),
    this.suspendedAt = const Value.absent(),
    required String updatedAt,
    this.rowid = const Value.absent(),
  }) : wordId = Value(wordId),
       updatedAt = Value(updatedAt);
  static Insertable<WordProgressRow> custom({
    Expression<String>? userId,
    Expression<String>? wordId,
    Expression<String>? curriculumState,
    Expression<int>? consecutiveCorrect,
    Expression<String>? streakDayKeys,
    Expression<String>? baseLearningCompleteAt,
    Expression<String>? firstIntroducedAt,
    Expression<String>? lastReviewedAt,
    Expression<String>? dueAt,
    Expression<String>? dueDate,
    Expression<int>? intervalDays,
    Expression<double>? fsrsStability,
    Expression<double>? fsrsDifficulty,
    Expression<String>? fsrsState,
    Expression<int>? fsrsStep,
    Expression<int>? fsrsReps,
    Expression<int>? fsrsLapses,
    Expression<int>? reviewCount,
    Expression<int>? lapseCount,
    Expression<String>? lastRating,
    Expression<double>? elapsedDaysAtReview,
    Expression<double>? desiredRetention,
    Expression<String>? masteredAt,
    Expression<String>? suspendedAt,
    Expression<String>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (userId != null) 'user_id': userId,
      if (wordId != null) 'word_id': wordId,
      if (curriculumState != null) 'curriculum_state': curriculumState,
      if (consecutiveCorrect != null) 'consecutive_correct': consecutiveCorrect,
      if (streakDayKeys != null) 'streak_day_keys': streakDayKeys,
      if (baseLearningCompleteAt != null)
        'base_learning_complete_at': baseLearningCompleteAt,
      if (firstIntroducedAt != null) 'first_introduced_at': firstIntroducedAt,
      if (lastReviewedAt != null) 'last_reviewed_at': lastReviewedAt,
      if (dueAt != null) 'due_at': dueAt,
      if (dueDate != null) 'due_date': dueDate,
      if (intervalDays != null) 'interval_days': intervalDays,
      if (fsrsStability != null) 'fsrs_stability': fsrsStability,
      if (fsrsDifficulty != null) 'fsrs_difficulty': fsrsDifficulty,
      if (fsrsState != null) 'fsrs_state': fsrsState,
      if (fsrsStep != null) 'fsrs_step': fsrsStep,
      if (fsrsReps != null) 'fsrs_reps': fsrsReps,
      if (fsrsLapses != null) 'fsrs_lapses': fsrsLapses,
      if (reviewCount != null) 'review_count': reviewCount,
      if (lapseCount != null) 'lapse_count': lapseCount,
      if (lastRating != null) 'last_rating': lastRating,
      if (elapsedDaysAtReview != null)
        'elapsed_days_at_review': elapsedDaysAtReview,
      if (desiredRetention != null) 'desired_retention': desiredRetention,
      if (masteredAt != null) 'mastered_at': masteredAt,
      if (suspendedAt != null) 'suspended_at': suspendedAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  WordProgressRowsCompanion copyWith({
    Value<String>? userId,
    Value<String>? wordId,
    Value<String>? curriculumState,
    Value<int>? consecutiveCorrect,
    Value<String>? streakDayKeys,
    Value<String?>? baseLearningCompleteAt,
    Value<String?>? firstIntroducedAt,
    Value<String?>? lastReviewedAt,
    Value<String?>? dueAt,
    Value<String?>? dueDate,
    Value<int>? intervalDays,
    Value<double?>? fsrsStability,
    Value<double?>? fsrsDifficulty,
    Value<String>? fsrsState,
    Value<int>? fsrsStep,
    Value<int>? fsrsReps,
    Value<int>? fsrsLapses,
    Value<int>? reviewCount,
    Value<int>? lapseCount,
    Value<String?>? lastRating,
    Value<double?>? elapsedDaysAtReview,
    Value<double>? desiredRetention,
    Value<String?>? masteredAt,
    Value<String?>? suspendedAt,
    Value<String>? updatedAt,
    Value<int>? rowid,
  }) {
    return WordProgressRowsCompanion(
      userId: userId ?? this.userId,
      wordId: wordId ?? this.wordId,
      curriculumState: curriculumState ?? this.curriculumState,
      consecutiveCorrect: consecutiveCorrect ?? this.consecutiveCorrect,
      streakDayKeys: streakDayKeys ?? this.streakDayKeys,
      baseLearningCompleteAt:
          baseLearningCompleteAt ?? this.baseLearningCompleteAt,
      firstIntroducedAt: firstIntroducedAt ?? this.firstIntroducedAt,
      lastReviewedAt: lastReviewedAt ?? this.lastReviewedAt,
      dueAt: dueAt ?? this.dueAt,
      dueDate: dueDate ?? this.dueDate,
      intervalDays: intervalDays ?? this.intervalDays,
      fsrsStability: fsrsStability ?? this.fsrsStability,
      fsrsDifficulty: fsrsDifficulty ?? this.fsrsDifficulty,
      fsrsState: fsrsState ?? this.fsrsState,
      fsrsStep: fsrsStep ?? this.fsrsStep,
      fsrsReps: fsrsReps ?? this.fsrsReps,
      fsrsLapses: fsrsLapses ?? this.fsrsLapses,
      reviewCount: reviewCount ?? this.reviewCount,
      lapseCount: lapseCount ?? this.lapseCount,
      lastRating: lastRating ?? this.lastRating,
      elapsedDaysAtReview: elapsedDaysAtReview ?? this.elapsedDaysAtReview,
      desiredRetention: desiredRetention ?? this.desiredRetention,
      masteredAt: masteredAt ?? this.masteredAt,
      suspendedAt: suspendedAt ?? this.suspendedAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (wordId.present) {
      map['word_id'] = Variable<String>(wordId.value);
    }
    if (curriculumState.present) {
      map['curriculum_state'] = Variable<String>(curriculumState.value);
    }
    if (consecutiveCorrect.present) {
      map['consecutive_correct'] = Variable<int>(consecutiveCorrect.value);
    }
    if (streakDayKeys.present) {
      map['streak_day_keys'] = Variable<String>(streakDayKeys.value);
    }
    if (baseLearningCompleteAt.present) {
      map['base_learning_complete_at'] = Variable<String>(
        baseLearningCompleteAt.value,
      );
    }
    if (firstIntroducedAt.present) {
      map['first_introduced_at'] = Variable<String>(firstIntroducedAt.value);
    }
    if (lastReviewedAt.present) {
      map['last_reviewed_at'] = Variable<String>(lastReviewedAt.value);
    }
    if (dueAt.present) {
      map['due_at'] = Variable<String>(dueAt.value);
    }
    if (dueDate.present) {
      map['due_date'] = Variable<String>(dueDate.value);
    }
    if (intervalDays.present) {
      map['interval_days'] = Variable<int>(intervalDays.value);
    }
    if (fsrsStability.present) {
      map['fsrs_stability'] = Variable<double>(fsrsStability.value);
    }
    if (fsrsDifficulty.present) {
      map['fsrs_difficulty'] = Variable<double>(fsrsDifficulty.value);
    }
    if (fsrsState.present) {
      map['fsrs_state'] = Variable<String>(fsrsState.value);
    }
    if (fsrsStep.present) {
      map['fsrs_step'] = Variable<int>(fsrsStep.value);
    }
    if (fsrsReps.present) {
      map['fsrs_reps'] = Variable<int>(fsrsReps.value);
    }
    if (fsrsLapses.present) {
      map['fsrs_lapses'] = Variable<int>(fsrsLapses.value);
    }
    if (reviewCount.present) {
      map['review_count'] = Variable<int>(reviewCount.value);
    }
    if (lapseCount.present) {
      map['lapse_count'] = Variable<int>(lapseCount.value);
    }
    if (lastRating.present) {
      map['last_rating'] = Variable<String>(lastRating.value);
    }
    if (elapsedDaysAtReview.present) {
      map['elapsed_days_at_review'] = Variable<double>(
        elapsedDaysAtReview.value,
      );
    }
    if (desiredRetention.present) {
      map['desired_retention'] = Variable<double>(desiredRetention.value);
    }
    if (masteredAt.present) {
      map['mastered_at'] = Variable<String>(masteredAt.value);
    }
    if (suspendedAt.present) {
      map['suspended_at'] = Variable<String>(suspendedAt.value);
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
    return (StringBuffer('WordProgressRowsCompanion(')
          ..write('userId: $userId, ')
          ..write('wordId: $wordId, ')
          ..write('curriculumState: $curriculumState, ')
          ..write('consecutiveCorrect: $consecutiveCorrect, ')
          ..write('streakDayKeys: $streakDayKeys, ')
          ..write('baseLearningCompleteAt: $baseLearningCompleteAt, ')
          ..write('firstIntroducedAt: $firstIntroducedAt, ')
          ..write('lastReviewedAt: $lastReviewedAt, ')
          ..write('dueAt: $dueAt, ')
          ..write('dueDate: $dueDate, ')
          ..write('intervalDays: $intervalDays, ')
          ..write('fsrsStability: $fsrsStability, ')
          ..write('fsrsDifficulty: $fsrsDifficulty, ')
          ..write('fsrsState: $fsrsState, ')
          ..write('fsrsStep: $fsrsStep, ')
          ..write('fsrsReps: $fsrsReps, ')
          ..write('fsrsLapses: $fsrsLapses, ')
          ..write('reviewCount: $reviewCount, ')
          ..write('lapseCount: $lapseCount, ')
          ..write('lastRating: $lastRating, ')
          ..write('elapsedDaysAtReview: $elapsedDaysAtReview, ')
          ..write('desiredRetention: $desiredRetention, ')
          ..write('masteredAt: $masteredAt, ')
          ..write('suspendedAt: $suspendedAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $StudyEventsTable extends StudyEvents
    with TableInfo<$StudyEventsTable, StudyEventRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $StudyEventsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local'),
  );
  static const VerificationMeta _wordIdMeta = const VerificationMeta('wordId');
  @override
  late final GeneratedColumn<String> wordId = GeneratedColumn<String>(
    'word_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _sessionIdMeta = const VerificationMeta(
    'sessionId',
  );
  @override
  late final GeneratedColumn<String> sessionId = GeneratedColumn<String>(
    'session_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _eventTypeMeta = const VerificationMeta(
    'eventType',
  );
  @override
  late final GeneratedColumn<String> eventType = GeneratedColumn<String>(
    'event_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _questionTypeMeta = const VerificationMeta(
    'questionType',
  );
  @override
  late final GeneratedColumn<String> questionType = GeneratedColumn<String>(
    'question_type',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _wasCorrectMeta = const VerificationMeta(
    'wasCorrect',
  );
  @override
  late final GeneratedColumn<bool> wasCorrect = GeneratedColumn<bool>(
    'was_correct',
    aliasedName,
    true,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("was_correct" IN (0, 1))',
    ),
  );
  static const VerificationMeta _ratingMeta = const VerificationMeta('rating');
  @override
  late final GeneratedColumn<String> rating = GeneratedColumn<String>(
    'rating',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _hintUsedMeta = const VerificationMeta(
    'hintUsed',
  );
  @override
  late final GeneratedColumn<bool> hintUsed = GeneratedColumn<bool>(
    'hint_used',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("hint_used" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _responseMsMeta = const VerificationMeta(
    'responseMs',
  );
  @override
  late final GeneratedColumn<int> responseMs = GeneratedColumn<int>(
    'response_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _fsrsModelVersionMeta = const VerificationMeta(
    'fsrsModelVersion',
  );
  @override
  late final GeneratedColumn<String> fsrsModelVersion = GeneratedColumn<String>(
    'fsrs_model_version',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _fsrsParametersIdMeta = const VerificationMeta(
    'fsrsParametersId',
  );
  @override
  late final GeneratedColumn<String> fsrsParametersId = GeneratedColumn<String>(
    'fsrs_parameters_id',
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
  static const VerificationMeta _voidedAtMeta = const VerificationMeta(
    'voidedAt',
  );
  @override
  late final GeneratedColumn<String> voidedAt = GeneratedColumn<String>(
    'voided_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _payloadJsonMeta = const VerificationMeta(
    'payloadJson',
  );
  @override
  late final GeneratedColumn<String> payloadJson = GeneratedColumn<String>(
    'payload_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    userId,
    wordId,
    sessionId,
    eventType,
    questionType,
    wasCorrect,
    rating,
    hintUsed,
    responseMs,
    fsrsModelVersion,
    fsrsParametersId,
    createdAt,
    voidedAt,
    payloadJson,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'study_events';
  @override
  VerificationContext validateIntegrity(
    Insertable<StudyEventRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    }
    if (data.containsKey('word_id')) {
      context.handle(
        _wordIdMeta,
        wordId.isAcceptableOrUnknown(data['word_id']!, _wordIdMeta),
      );
    }
    if (data.containsKey('session_id')) {
      context.handle(
        _sessionIdMeta,
        sessionId.isAcceptableOrUnknown(data['session_id']!, _sessionIdMeta),
      );
    }
    if (data.containsKey('event_type')) {
      context.handle(
        _eventTypeMeta,
        eventType.isAcceptableOrUnknown(data['event_type']!, _eventTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_eventTypeMeta);
    }
    if (data.containsKey('question_type')) {
      context.handle(
        _questionTypeMeta,
        questionType.isAcceptableOrUnknown(
          data['question_type']!,
          _questionTypeMeta,
        ),
      );
    }
    if (data.containsKey('was_correct')) {
      context.handle(
        _wasCorrectMeta,
        wasCorrect.isAcceptableOrUnknown(data['was_correct']!, _wasCorrectMeta),
      );
    }
    if (data.containsKey('rating')) {
      context.handle(
        _ratingMeta,
        rating.isAcceptableOrUnknown(data['rating']!, _ratingMeta),
      );
    }
    if (data.containsKey('hint_used')) {
      context.handle(
        _hintUsedMeta,
        hintUsed.isAcceptableOrUnknown(data['hint_used']!, _hintUsedMeta),
      );
    }
    if (data.containsKey('response_ms')) {
      context.handle(
        _responseMsMeta,
        responseMs.isAcceptableOrUnknown(data['response_ms']!, _responseMsMeta),
      );
    }
    if (data.containsKey('fsrs_model_version')) {
      context.handle(
        _fsrsModelVersionMeta,
        fsrsModelVersion.isAcceptableOrUnknown(
          data['fsrs_model_version']!,
          _fsrsModelVersionMeta,
        ),
      );
    }
    if (data.containsKey('fsrs_parameters_id')) {
      context.handle(
        _fsrsParametersIdMeta,
        fsrsParametersId.isAcceptableOrUnknown(
          data['fsrs_parameters_id']!,
          _fsrsParametersIdMeta,
        ),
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
    if (data.containsKey('voided_at')) {
      context.handle(
        _voidedAtMeta,
        voidedAt.isAcceptableOrUnknown(data['voided_at']!, _voidedAtMeta),
      );
    }
    if (data.containsKey('payload_json')) {
      context.handle(
        _payloadJsonMeta,
        payloadJson.isAcceptableOrUnknown(
          data['payload_json']!,
          _payloadJsonMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  StudyEventRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StudyEventRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      wordId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}word_id'],
      )!,
      sessionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}session_id'],
      ),
      eventType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}event_type'],
      )!,
      questionType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}question_type'],
      ),
      wasCorrect: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}was_correct'],
      ),
      rating: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}rating'],
      ),
      hintUsed: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}hint_used'],
      )!,
      responseMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}response_ms'],
      ),
      fsrsModelVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}fsrs_model_version'],
      ),
      fsrsParametersId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}fsrs_parameters_id'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at'],
      )!,
      voidedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}voided_at'],
      ),
      payloadJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload_json'],
      ),
    );
  }

  @override
  $StudyEventsTable createAlias(String alias) {
    return $StudyEventsTable(attachedDatabase, alias);
  }
}

class StudyEventRow extends DataClass implements Insertable<StudyEventRow> {
  final String id;
  final String userId;
  final String wordId;
  final String? sessionId;
  final String eventType;
  final String? questionType;
  final bool? wasCorrect;
  final String? rating;
  final bool hintUsed;
  final int? responseMs;
  final String? fsrsModelVersion;
  final String? fsrsParametersId;
  final String createdAt;
  final String? voidedAt;
  final String? payloadJson;
  const StudyEventRow({
    required this.id,
    required this.userId,
    required this.wordId,
    this.sessionId,
    required this.eventType,
    this.questionType,
    this.wasCorrect,
    this.rating,
    required this.hintUsed,
    this.responseMs,
    this.fsrsModelVersion,
    this.fsrsParametersId,
    required this.createdAt,
    this.voidedAt,
    this.payloadJson,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['user_id'] = Variable<String>(userId);
    map['word_id'] = Variable<String>(wordId);
    if (!nullToAbsent || sessionId != null) {
      map['session_id'] = Variable<String>(sessionId);
    }
    map['event_type'] = Variable<String>(eventType);
    if (!nullToAbsent || questionType != null) {
      map['question_type'] = Variable<String>(questionType);
    }
    if (!nullToAbsent || wasCorrect != null) {
      map['was_correct'] = Variable<bool>(wasCorrect);
    }
    if (!nullToAbsent || rating != null) {
      map['rating'] = Variable<String>(rating);
    }
    map['hint_used'] = Variable<bool>(hintUsed);
    if (!nullToAbsent || responseMs != null) {
      map['response_ms'] = Variable<int>(responseMs);
    }
    if (!nullToAbsent || fsrsModelVersion != null) {
      map['fsrs_model_version'] = Variable<String>(fsrsModelVersion);
    }
    if (!nullToAbsent || fsrsParametersId != null) {
      map['fsrs_parameters_id'] = Variable<String>(fsrsParametersId);
    }
    map['created_at'] = Variable<String>(createdAt);
    if (!nullToAbsent || voidedAt != null) {
      map['voided_at'] = Variable<String>(voidedAt);
    }
    if (!nullToAbsent || payloadJson != null) {
      map['payload_json'] = Variable<String>(payloadJson);
    }
    return map;
  }

  StudyEventsCompanion toCompanion(bool nullToAbsent) {
    return StudyEventsCompanion(
      id: Value(id),
      userId: Value(userId),
      wordId: Value(wordId),
      sessionId: sessionId == null && nullToAbsent
          ? const Value.absent()
          : Value(sessionId),
      eventType: Value(eventType),
      questionType: questionType == null && nullToAbsent
          ? const Value.absent()
          : Value(questionType),
      wasCorrect: wasCorrect == null && nullToAbsent
          ? const Value.absent()
          : Value(wasCorrect),
      rating: rating == null && nullToAbsent
          ? const Value.absent()
          : Value(rating),
      hintUsed: Value(hintUsed),
      responseMs: responseMs == null && nullToAbsent
          ? const Value.absent()
          : Value(responseMs),
      fsrsModelVersion: fsrsModelVersion == null && nullToAbsent
          ? const Value.absent()
          : Value(fsrsModelVersion),
      fsrsParametersId: fsrsParametersId == null && nullToAbsent
          ? const Value.absent()
          : Value(fsrsParametersId),
      createdAt: Value(createdAt),
      voidedAt: voidedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(voidedAt),
      payloadJson: payloadJson == null && nullToAbsent
          ? const Value.absent()
          : Value(payloadJson),
    );
  }

  factory StudyEventRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StudyEventRow(
      id: serializer.fromJson<String>(json['id']),
      userId: serializer.fromJson<String>(json['userId']),
      wordId: serializer.fromJson<String>(json['wordId']),
      sessionId: serializer.fromJson<String?>(json['sessionId']),
      eventType: serializer.fromJson<String>(json['eventType']),
      questionType: serializer.fromJson<String?>(json['questionType']),
      wasCorrect: serializer.fromJson<bool?>(json['wasCorrect']),
      rating: serializer.fromJson<String?>(json['rating']),
      hintUsed: serializer.fromJson<bool>(json['hintUsed']),
      responseMs: serializer.fromJson<int?>(json['responseMs']),
      fsrsModelVersion: serializer.fromJson<String?>(json['fsrsModelVersion']),
      fsrsParametersId: serializer.fromJson<String?>(json['fsrsParametersId']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
      voidedAt: serializer.fromJson<String?>(json['voidedAt']),
      payloadJson: serializer.fromJson<String?>(json['payloadJson']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'userId': serializer.toJson<String>(userId),
      'wordId': serializer.toJson<String>(wordId),
      'sessionId': serializer.toJson<String?>(sessionId),
      'eventType': serializer.toJson<String>(eventType),
      'questionType': serializer.toJson<String?>(questionType),
      'wasCorrect': serializer.toJson<bool?>(wasCorrect),
      'rating': serializer.toJson<String?>(rating),
      'hintUsed': serializer.toJson<bool>(hintUsed),
      'responseMs': serializer.toJson<int?>(responseMs),
      'fsrsModelVersion': serializer.toJson<String?>(fsrsModelVersion),
      'fsrsParametersId': serializer.toJson<String?>(fsrsParametersId),
      'createdAt': serializer.toJson<String>(createdAt),
      'voidedAt': serializer.toJson<String?>(voidedAt),
      'payloadJson': serializer.toJson<String?>(payloadJson),
    };
  }

  StudyEventRow copyWith({
    String? id,
    String? userId,
    String? wordId,
    Value<String?> sessionId = const Value.absent(),
    String? eventType,
    Value<String?> questionType = const Value.absent(),
    Value<bool?> wasCorrect = const Value.absent(),
    Value<String?> rating = const Value.absent(),
    bool? hintUsed,
    Value<int?> responseMs = const Value.absent(),
    Value<String?> fsrsModelVersion = const Value.absent(),
    Value<String?> fsrsParametersId = const Value.absent(),
    String? createdAt,
    Value<String?> voidedAt = const Value.absent(),
    Value<String?> payloadJson = const Value.absent(),
  }) => StudyEventRow(
    id: id ?? this.id,
    userId: userId ?? this.userId,
    wordId: wordId ?? this.wordId,
    sessionId: sessionId.present ? sessionId.value : this.sessionId,
    eventType: eventType ?? this.eventType,
    questionType: questionType.present ? questionType.value : this.questionType,
    wasCorrect: wasCorrect.present ? wasCorrect.value : this.wasCorrect,
    rating: rating.present ? rating.value : this.rating,
    hintUsed: hintUsed ?? this.hintUsed,
    responseMs: responseMs.present ? responseMs.value : this.responseMs,
    fsrsModelVersion: fsrsModelVersion.present
        ? fsrsModelVersion.value
        : this.fsrsModelVersion,
    fsrsParametersId: fsrsParametersId.present
        ? fsrsParametersId.value
        : this.fsrsParametersId,
    createdAt: createdAt ?? this.createdAt,
    voidedAt: voidedAt.present ? voidedAt.value : this.voidedAt,
    payloadJson: payloadJson.present ? payloadJson.value : this.payloadJson,
  );
  StudyEventRow copyWithCompanion(StudyEventsCompanion data) {
    return StudyEventRow(
      id: data.id.present ? data.id.value : this.id,
      userId: data.userId.present ? data.userId.value : this.userId,
      wordId: data.wordId.present ? data.wordId.value : this.wordId,
      sessionId: data.sessionId.present ? data.sessionId.value : this.sessionId,
      eventType: data.eventType.present ? data.eventType.value : this.eventType,
      questionType: data.questionType.present
          ? data.questionType.value
          : this.questionType,
      wasCorrect: data.wasCorrect.present
          ? data.wasCorrect.value
          : this.wasCorrect,
      rating: data.rating.present ? data.rating.value : this.rating,
      hintUsed: data.hintUsed.present ? data.hintUsed.value : this.hintUsed,
      responseMs: data.responseMs.present
          ? data.responseMs.value
          : this.responseMs,
      fsrsModelVersion: data.fsrsModelVersion.present
          ? data.fsrsModelVersion.value
          : this.fsrsModelVersion,
      fsrsParametersId: data.fsrsParametersId.present
          ? data.fsrsParametersId.value
          : this.fsrsParametersId,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      voidedAt: data.voidedAt.present ? data.voidedAt.value : this.voidedAt,
      payloadJson: data.payloadJson.present
          ? data.payloadJson.value
          : this.payloadJson,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StudyEventRow(')
          ..write('id: $id, ')
          ..write('userId: $userId, ')
          ..write('wordId: $wordId, ')
          ..write('sessionId: $sessionId, ')
          ..write('eventType: $eventType, ')
          ..write('questionType: $questionType, ')
          ..write('wasCorrect: $wasCorrect, ')
          ..write('rating: $rating, ')
          ..write('hintUsed: $hintUsed, ')
          ..write('responseMs: $responseMs, ')
          ..write('fsrsModelVersion: $fsrsModelVersion, ')
          ..write('fsrsParametersId: $fsrsParametersId, ')
          ..write('createdAt: $createdAt, ')
          ..write('voidedAt: $voidedAt, ')
          ..write('payloadJson: $payloadJson')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    userId,
    wordId,
    sessionId,
    eventType,
    questionType,
    wasCorrect,
    rating,
    hintUsed,
    responseMs,
    fsrsModelVersion,
    fsrsParametersId,
    createdAt,
    voidedAt,
    payloadJson,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StudyEventRow &&
          other.id == this.id &&
          other.userId == this.userId &&
          other.wordId == this.wordId &&
          other.sessionId == this.sessionId &&
          other.eventType == this.eventType &&
          other.questionType == this.questionType &&
          other.wasCorrect == this.wasCorrect &&
          other.rating == this.rating &&
          other.hintUsed == this.hintUsed &&
          other.responseMs == this.responseMs &&
          other.fsrsModelVersion == this.fsrsModelVersion &&
          other.fsrsParametersId == this.fsrsParametersId &&
          other.createdAt == this.createdAt &&
          other.voidedAt == this.voidedAt &&
          other.payloadJson == this.payloadJson);
}

class StudyEventsCompanion extends UpdateCompanion<StudyEventRow> {
  final Value<String> id;
  final Value<String> userId;
  final Value<String> wordId;
  final Value<String?> sessionId;
  final Value<String> eventType;
  final Value<String?> questionType;
  final Value<bool?> wasCorrect;
  final Value<String?> rating;
  final Value<bool> hintUsed;
  final Value<int?> responseMs;
  final Value<String?> fsrsModelVersion;
  final Value<String?> fsrsParametersId;
  final Value<String> createdAt;
  final Value<String?> voidedAt;
  final Value<String?> payloadJson;
  final Value<int> rowid;
  const StudyEventsCompanion({
    this.id = const Value.absent(),
    this.userId = const Value.absent(),
    this.wordId = const Value.absent(),
    this.sessionId = const Value.absent(),
    this.eventType = const Value.absent(),
    this.questionType = const Value.absent(),
    this.wasCorrect = const Value.absent(),
    this.rating = const Value.absent(),
    this.hintUsed = const Value.absent(),
    this.responseMs = const Value.absent(),
    this.fsrsModelVersion = const Value.absent(),
    this.fsrsParametersId = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.voidedAt = const Value.absent(),
    this.payloadJson = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  StudyEventsCompanion.insert({
    required String id,
    this.userId = const Value.absent(),
    this.wordId = const Value.absent(),
    this.sessionId = const Value.absent(),
    required String eventType,
    this.questionType = const Value.absent(),
    this.wasCorrect = const Value.absent(),
    this.rating = const Value.absent(),
    this.hintUsed = const Value.absent(),
    this.responseMs = const Value.absent(),
    this.fsrsModelVersion = const Value.absent(),
    this.fsrsParametersId = const Value.absent(),
    required String createdAt,
    this.voidedAt = const Value.absent(),
    this.payloadJson = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       eventType = Value(eventType),
       createdAt = Value(createdAt);
  static Insertable<StudyEventRow> custom({
    Expression<String>? id,
    Expression<String>? userId,
    Expression<String>? wordId,
    Expression<String>? sessionId,
    Expression<String>? eventType,
    Expression<String>? questionType,
    Expression<bool>? wasCorrect,
    Expression<String>? rating,
    Expression<bool>? hintUsed,
    Expression<int>? responseMs,
    Expression<String>? fsrsModelVersion,
    Expression<String>? fsrsParametersId,
    Expression<String>? createdAt,
    Expression<String>? voidedAt,
    Expression<String>? payloadJson,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (userId != null) 'user_id': userId,
      if (wordId != null) 'word_id': wordId,
      if (sessionId != null) 'session_id': sessionId,
      if (eventType != null) 'event_type': eventType,
      if (questionType != null) 'question_type': questionType,
      if (wasCorrect != null) 'was_correct': wasCorrect,
      if (rating != null) 'rating': rating,
      if (hintUsed != null) 'hint_used': hintUsed,
      if (responseMs != null) 'response_ms': responseMs,
      if (fsrsModelVersion != null) 'fsrs_model_version': fsrsModelVersion,
      if (fsrsParametersId != null) 'fsrs_parameters_id': fsrsParametersId,
      if (createdAt != null) 'created_at': createdAt,
      if (voidedAt != null) 'voided_at': voidedAt,
      if (payloadJson != null) 'payload_json': payloadJson,
      if (rowid != null) 'rowid': rowid,
    });
  }

  StudyEventsCompanion copyWith({
    Value<String>? id,
    Value<String>? userId,
    Value<String>? wordId,
    Value<String?>? sessionId,
    Value<String>? eventType,
    Value<String?>? questionType,
    Value<bool?>? wasCorrect,
    Value<String?>? rating,
    Value<bool>? hintUsed,
    Value<int?>? responseMs,
    Value<String?>? fsrsModelVersion,
    Value<String?>? fsrsParametersId,
    Value<String>? createdAt,
    Value<String?>? voidedAt,
    Value<String?>? payloadJson,
    Value<int>? rowid,
  }) {
    return StudyEventsCompanion(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      wordId: wordId ?? this.wordId,
      sessionId: sessionId ?? this.sessionId,
      eventType: eventType ?? this.eventType,
      questionType: questionType ?? this.questionType,
      wasCorrect: wasCorrect ?? this.wasCorrect,
      rating: rating ?? this.rating,
      hintUsed: hintUsed ?? this.hintUsed,
      responseMs: responseMs ?? this.responseMs,
      fsrsModelVersion: fsrsModelVersion ?? this.fsrsModelVersion,
      fsrsParametersId: fsrsParametersId ?? this.fsrsParametersId,
      createdAt: createdAt ?? this.createdAt,
      voidedAt: voidedAt ?? this.voidedAt,
      payloadJson: payloadJson ?? this.payloadJson,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (wordId.present) {
      map['word_id'] = Variable<String>(wordId.value);
    }
    if (sessionId.present) {
      map['session_id'] = Variable<String>(sessionId.value);
    }
    if (eventType.present) {
      map['event_type'] = Variable<String>(eventType.value);
    }
    if (questionType.present) {
      map['question_type'] = Variable<String>(questionType.value);
    }
    if (wasCorrect.present) {
      map['was_correct'] = Variable<bool>(wasCorrect.value);
    }
    if (rating.present) {
      map['rating'] = Variable<String>(rating.value);
    }
    if (hintUsed.present) {
      map['hint_used'] = Variable<bool>(hintUsed.value);
    }
    if (responseMs.present) {
      map['response_ms'] = Variable<int>(responseMs.value);
    }
    if (fsrsModelVersion.present) {
      map['fsrs_model_version'] = Variable<String>(fsrsModelVersion.value);
    }
    if (fsrsParametersId.present) {
      map['fsrs_parameters_id'] = Variable<String>(fsrsParametersId.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<String>(createdAt.value);
    }
    if (voidedAt.present) {
      map['voided_at'] = Variable<String>(voidedAt.value);
    }
    if (payloadJson.present) {
      map['payload_json'] = Variable<String>(payloadJson.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('StudyEventsCompanion(')
          ..write('id: $id, ')
          ..write('userId: $userId, ')
          ..write('wordId: $wordId, ')
          ..write('sessionId: $sessionId, ')
          ..write('eventType: $eventType, ')
          ..write('questionType: $questionType, ')
          ..write('wasCorrect: $wasCorrect, ')
          ..write('rating: $rating, ')
          ..write('hintUsed: $hintUsed, ')
          ..write('responseMs: $responseMs, ')
          ..write('fsrsModelVersion: $fsrsModelVersion, ')
          ..write('fsrsParametersId: $fsrsParametersId, ')
          ..write('createdAt: $createdAt, ')
          ..write('voidedAt: $voidedAt, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $StudySessionsTable extends StudySessions
    with TableInfo<$StudySessionsTable, StudySessionRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $StudySessionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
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
  static const VerificationMeta _deckIdMeta = const VerificationMeta('deckId');
  @override
  late final GeneratedColumn<String> deckId = GeneratedColumn<String>(
    'deck_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _startedAtMeta = const VerificationMeta(
    'startedAt',
  );
  @override
  late final GeneratedColumn<String> startedAt = GeneratedColumn<String>(
    'started_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _finishedAtMeta = const VerificationMeta(
    'finishedAt',
  );
  @override
  late final GeneratedColumn<String> finishedAt = GeneratedColumn<String>(
    'finished_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('active'),
  );
  static const VerificationMeta _targetCountMeta = const VerificationMeta(
    'targetCount',
  );
  @override
  late final GeneratedColumn<int> targetCount = GeneratedColumn<int>(
    'target_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _batchSizeMeta = const VerificationMeta(
    'batchSize',
  );
  @override
  late final GeneratedColumn<int> batchSize = GeneratedColumn<int>(
    'batch_size',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _queueJsonMeta = const VerificationMeta(
    'queueJson',
  );
  @override
  late final GeneratedColumn<String> queueJson = GeneratedColumn<String>(
    'queue_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _cursorMeta = const VerificationMeta('cursor');
  @override
  late final GeneratedColumn<int> cursor = GeneratedColumn<int>(
    'cursor',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _summaryJsonMeta = const VerificationMeta(
    'summaryJson',
  );
  @override
  late final GeneratedColumn<String> summaryJson = GeneratedColumn<String>(
    'summary_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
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
    kind,
    deckId,
    startedAt,
    finishedAt,
    status,
    targetCount,
    batchSize,
    queueJson,
    cursor,
    summaryJson,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'study_sessions';
  @override
  VerificationContext validateIntegrity(
    Insertable<StudySessionRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('deck_id')) {
      context.handle(
        _deckIdMeta,
        deckId.isAcceptableOrUnknown(data['deck_id']!, _deckIdMeta),
      );
    }
    if (data.containsKey('started_at')) {
      context.handle(
        _startedAtMeta,
        startedAt.isAcceptableOrUnknown(data['started_at']!, _startedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_startedAtMeta);
    }
    if (data.containsKey('finished_at')) {
      context.handle(
        _finishedAtMeta,
        finishedAt.isAcceptableOrUnknown(data['finished_at']!, _finishedAtMeta),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('target_count')) {
      context.handle(
        _targetCountMeta,
        targetCount.isAcceptableOrUnknown(
          data['target_count']!,
          _targetCountMeta,
        ),
      );
    }
    if (data.containsKey('batch_size')) {
      context.handle(
        _batchSizeMeta,
        batchSize.isAcceptableOrUnknown(data['batch_size']!, _batchSizeMeta),
      );
    }
    if (data.containsKey('queue_json')) {
      context.handle(
        _queueJsonMeta,
        queueJson.isAcceptableOrUnknown(data['queue_json']!, _queueJsonMeta),
      );
    }
    if (data.containsKey('cursor')) {
      context.handle(
        _cursorMeta,
        cursor.isAcceptableOrUnknown(data['cursor']!, _cursorMeta),
      );
    }
    if (data.containsKey('summary_json')) {
      context.handle(
        _summaryJsonMeta,
        summaryJson.isAcceptableOrUnknown(
          data['summary_json']!,
          _summaryJsonMeta,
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
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  StudySessionRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StudySessionRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      deckId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}deck_id'],
      ),
      startedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}started_at'],
      )!,
      finishedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}finished_at'],
      ),
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      targetCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}target_count'],
      )!,
      batchSize: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}batch_size'],
      ),
      queueJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}queue_json'],
      )!,
      cursor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cursor'],
      )!,
      summaryJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}summary_json'],
      ),
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $StudySessionsTable createAlias(String alias) {
    return $StudySessionsTable(attachedDatabase, alias);
  }
}

class StudySessionRow extends DataClass implements Insertable<StudySessionRow> {
  final String id;
  final String kind;
  final String? deckId;
  final String startedAt;
  final String? finishedAt;
  final String status;
  final int targetCount;
  final int? batchSize;
  final String queueJson;
  final int cursor;
  final String? summaryJson;
  final String updatedAt;
  const StudySessionRow({
    required this.id,
    required this.kind,
    this.deckId,
    required this.startedAt,
    this.finishedAt,
    required this.status,
    required this.targetCount,
    this.batchSize,
    required this.queueJson,
    required this.cursor,
    this.summaryJson,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['kind'] = Variable<String>(kind);
    if (!nullToAbsent || deckId != null) {
      map['deck_id'] = Variable<String>(deckId);
    }
    map['started_at'] = Variable<String>(startedAt);
    if (!nullToAbsent || finishedAt != null) {
      map['finished_at'] = Variable<String>(finishedAt);
    }
    map['status'] = Variable<String>(status);
    map['target_count'] = Variable<int>(targetCount);
    if (!nullToAbsent || batchSize != null) {
      map['batch_size'] = Variable<int>(batchSize);
    }
    map['queue_json'] = Variable<String>(queueJson);
    map['cursor'] = Variable<int>(cursor);
    if (!nullToAbsent || summaryJson != null) {
      map['summary_json'] = Variable<String>(summaryJson);
    }
    map['updated_at'] = Variable<String>(updatedAt);
    return map;
  }

  StudySessionsCompanion toCompanion(bool nullToAbsent) {
    return StudySessionsCompanion(
      id: Value(id),
      kind: Value(kind),
      deckId: deckId == null && nullToAbsent
          ? const Value.absent()
          : Value(deckId),
      startedAt: Value(startedAt),
      finishedAt: finishedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(finishedAt),
      status: Value(status),
      targetCount: Value(targetCount),
      batchSize: batchSize == null && nullToAbsent
          ? const Value.absent()
          : Value(batchSize),
      queueJson: Value(queueJson),
      cursor: Value(cursor),
      summaryJson: summaryJson == null && nullToAbsent
          ? const Value.absent()
          : Value(summaryJson),
      updatedAt: Value(updatedAt),
    );
  }

  factory StudySessionRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StudySessionRow(
      id: serializer.fromJson<String>(json['id']),
      kind: serializer.fromJson<String>(json['kind']),
      deckId: serializer.fromJson<String?>(json['deckId']),
      startedAt: serializer.fromJson<String>(json['startedAt']),
      finishedAt: serializer.fromJson<String?>(json['finishedAt']),
      status: serializer.fromJson<String>(json['status']),
      targetCount: serializer.fromJson<int>(json['targetCount']),
      batchSize: serializer.fromJson<int?>(json['batchSize']),
      queueJson: serializer.fromJson<String>(json['queueJson']),
      cursor: serializer.fromJson<int>(json['cursor']),
      summaryJson: serializer.fromJson<String?>(json['summaryJson']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'kind': serializer.toJson<String>(kind),
      'deckId': serializer.toJson<String?>(deckId),
      'startedAt': serializer.toJson<String>(startedAt),
      'finishedAt': serializer.toJson<String?>(finishedAt),
      'status': serializer.toJson<String>(status),
      'targetCount': serializer.toJson<int>(targetCount),
      'batchSize': serializer.toJson<int?>(batchSize),
      'queueJson': serializer.toJson<String>(queueJson),
      'cursor': serializer.toJson<int>(cursor),
      'summaryJson': serializer.toJson<String?>(summaryJson),
      'updatedAt': serializer.toJson<String>(updatedAt),
    };
  }

  StudySessionRow copyWith({
    String? id,
    String? kind,
    Value<String?> deckId = const Value.absent(),
    String? startedAt,
    Value<String?> finishedAt = const Value.absent(),
    String? status,
    int? targetCount,
    Value<int?> batchSize = const Value.absent(),
    String? queueJson,
    int? cursor,
    Value<String?> summaryJson = const Value.absent(),
    String? updatedAt,
  }) => StudySessionRow(
    id: id ?? this.id,
    kind: kind ?? this.kind,
    deckId: deckId.present ? deckId.value : this.deckId,
    startedAt: startedAt ?? this.startedAt,
    finishedAt: finishedAt.present ? finishedAt.value : this.finishedAt,
    status: status ?? this.status,
    targetCount: targetCount ?? this.targetCount,
    batchSize: batchSize.present ? batchSize.value : this.batchSize,
    queueJson: queueJson ?? this.queueJson,
    cursor: cursor ?? this.cursor,
    summaryJson: summaryJson.present ? summaryJson.value : this.summaryJson,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  StudySessionRow copyWithCompanion(StudySessionsCompanion data) {
    return StudySessionRow(
      id: data.id.present ? data.id.value : this.id,
      kind: data.kind.present ? data.kind.value : this.kind,
      deckId: data.deckId.present ? data.deckId.value : this.deckId,
      startedAt: data.startedAt.present ? data.startedAt.value : this.startedAt,
      finishedAt: data.finishedAt.present
          ? data.finishedAt.value
          : this.finishedAt,
      status: data.status.present ? data.status.value : this.status,
      targetCount: data.targetCount.present
          ? data.targetCount.value
          : this.targetCount,
      batchSize: data.batchSize.present ? data.batchSize.value : this.batchSize,
      queueJson: data.queueJson.present ? data.queueJson.value : this.queueJson,
      cursor: data.cursor.present ? data.cursor.value : this.cursor,
      summaryJson: data.summaryJson.present
          ? data.summaryJson.value
          : this.summaryJson,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StudySessionRow(')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('deckId: $deckId, ')
          ..write('startedAt: $startedAt, ')
          ..write('finishedAt: $finishedAt, ')
          ..write('status: $status, ')
          ..write('targetCount: $targetCount, ')
          ..write('batchSize: $batchSize, ')
          ..write('queueJson: $queueJson, ')
          ..write('cursor: $cursor, ')
          ..write('summaryJson: $summaryJson, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    kind,
    deckId,
    startedAt,
    finishedAt,
    status,
    targetCount,
    batchSize,
    queueJson,
    cursor,
    summaryJson,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StudySessionRow &&
          other.id == this.id &&
          other.kind == this.kind &&
          other.deckId == this.deckId &&
          other.startedAt == this.startedAt &&
          other.finishedAt == this.finishedAt &&
          other.status == this.status &&
          other.targetCount == this.targetCount &&
          other.batchSize == this.batchSize &&
          other.queueJson == this.queueJson &&
          other.cursor == this.cursor &&
          other.summaryJson == this.summaryJson &&
          other.updatedAt == this.updatedAt);
}

class StudySessionsCompanion extends UpdateCompanion<StudySessionRow> {
  final Value<String> id;
  final Value<String> kind;
  final Value<String?> deckId;
  final Value<String> startedAt;
  final Value<String?> finishedAt;
  final Value<String> status;
  final Value<int> targetCount;
  final Value<int?> batchSize;
  final Value<String> queueJson;
  final Value<int> cursor;
  final Value<String?> summaryJson;
  final Value<String> updatedAt;
  final Value<int> rowid;
  const StudySessionsCompanion({
    this.id = const Value.absent(),
    this.kind = const Value.absent(),
    this.deckId = const Value.absent(),
    this.startedAt = const Value.absent(),
    this.finishedAt = const Value.absent(),
    this.status = const Value.absent(),
    this.targetCount = const Value.absent(),
    this.batchSize = const Value.absent(),
    this.queueJson = const Value.absent(),
    this.cursor = const Value.absent(),
    this.summaryJson = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  StudySessionsCompanion.insert({
    required String id,
    required String kind,
    this.deckId = const Value.absent(),
    required String startedAt,
    this.finishedAt = const Value.absent(),
    this.status = const Value.absent(),
    this.targetCount = const Value.absent(),
    this.batchSize = const Value.absent(),
    this.queueJson = const Value.absent(),
    this.cursor = const Value.absent(),
    this.summaryJson = const Value.absent(),
    required String updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       kind = Value(kind),
       startedAt = Value(startedAt),
       updatedAt = Value(updatedAt);
  static Insertable<StudySessionRow> custom({
    Expression<String>? id,
    Expression<String>? kind,
    Expression<String>? deckId,
    Expression<String>? startedAt,
    Expression<String>? finishedAt,
    Expression<String>? status,
    Expression<int>? targetCount,
    Expression<int>? batchSize,
    Expression<String>? queueJson,
    Expression<int>? cursor,
    Expression<String>? summaryJson,
    Expression<String>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (kind != null) 'kind': kind,
      if (deckId != null) 'deck_id': deckId,
      if (startedAt != null) 'started_at': startedAt,
      if (finishedAt != null) 'finished_at': finishedAt,
      if (status != null) 'status': status,
      if (targetCount != null) 'target_count': targetCount,
      if (batchSize != null) 'batch_size': batchSize,
      if (queueJson != null) 'queue_json': queueJson,
      if (cursor != null) 'cursor': cursor,
      if (summaryJson != null) 'summary_json': summaryJson,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  StudySessionsCompanion copyWith({
    Value<String>? id,
    Value<String>? kind,
    Value<String?>? deckId,
    Value<String>? startedAt,
    Value<String?>? finishedAt,
    Value<String>? status,
    Value<int>? targetCount,
    Value<int?>? batchSize,
    Value<String>? queueJson,
    Value<int>? cursor,
    Value<String?>? summaryJson,
    Value<String>? updatedAt,
    Value<int>? rowid,
  }) {
    return StudySessionsCompanion(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      deckId: deckId ?? this.deckId,
      startedAt: startedAt ?? this.startedAt,
      finishedAt: finishedAt ?? this.finishedAt,
      status: status ?? this.status,
      targetCount: targetCount ?? this.targetCount,
      batchSize: batchSize ?? this.batchSize,
      queueJson: queueJson ?? this.queueJson,
      cursor: cursor ?? this.cursor,
      summaryJson: summaryJson ?? this.summaryJson,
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
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (deckId.present) {
      map['deck_id'] = Variable<String>(deckId.value);
    }
    if (startedAt.present) {
      map['started_at'] = Variable<String>(startedAt.value);
    }
    if (finishedAt.present) {
      map['finished_at'] = Variable<String>(finishedAt.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (targetCount.present) {
      map['target_count'] = Variable<int>(targetCount.value);
    }
    if (batchSize.present) {
      map['batch_size'] = Variable<int>(batchSize.value);
    }
    if (queueJson.present) {
      map['queue_json'] = Variable<String>(queueJson.value);
    }
    if (cursor.present) {
      map['cursor'] = Variable<int>(cursor.value);
    }
    if (summaryJson.present) {
      map['summary_json'] = Variable<String>(summaryJson.value);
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
    return (StringBuffer('StudySessionsCompanion(')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('deckId: $deckId, ')
          ..write('startedAt: $startedAt, ')
          ..write('finishedAt: $finishedAt, ')
          ..write('status: $status, ')
          ..write('targetCount: $targetCount, ')
          ..write('batchSize: $batchSize, ')
          ..write('queueJson: $queueJson, ')
          ..write('cursor: $cursor, ')
          ..write('summaryJson: $summaryJson, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SettingsTable extends Settings
    with TableInfo<$SettingsTable, SettingRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SettingsTable(this.attachedDatabase, [this._alias]);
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
  static const String $name = 'settings';
  @override
  VerificationContext validateIntegrity(
    Insertable<SettingRow> instance, {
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
  SettingRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SettingRow(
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
  $SettingsTable createAlias(String alias) {
    return $SettingsTable(attachedDatabase, alias);
  }
}

class SettingRow extends DataClass implements Insertable<SettingRow> {
  final String key;
  final String value;
  final String updatedAt;
  const SettingRow({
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

  SettingsCompanion toCompanion(bool nullToAbsent) {
    return SettingsCompanion(
      key: Value(key),
      value: Value(value),
      updatedAt: Value(updatedAt),
    );
  }

  factory SettingRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SettingRow(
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

  SettingRow copyWith({String? key, String? value, String? updatedAt}) =>
      SettingRow(
        key: key ?? this.key,
        value: value ?? this.value,
        updatedAt: updatedAt ?? this.updatedAt,
      );
  SettingRow copyWithCompanion(SettingsCompanion data) {
    return SettingRow(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SettingRow(')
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
      (other is SettingRow &&
          other.key == this.key &&
          other.value == this.value &&
          other.updatedAt == this.updatedAt);
}

class SettingsCompanion extends UpdateCompanion<SettingRow> {
  final Value<String> key;
  final Value<String> value;
  final Value<String> updatedAt;
  final Value<int> rowid;
  const SettingsCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SettingsCompanion.insert({
    required String key,
    required String value,
    required String updatedAt,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value),
       updatedAt = Value(updatedAt);
  static Insertable<SettingRow> custom({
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

  SettingsCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<String>? updatedAt,
    Value<int>? rowid,
  }) {
    return SettingsCompanion(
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
    return (StringBuffer('SettingsCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ImportsTable extends Imports with TableInfo<$ImportsTable, ImportRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ImportsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deckIdMeta = const VerificationMeta('deckId');
  @override
  late final GeneratedColumn<String> deckId = GeneratedColumn<String>(
    'deck_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fileNameMeta = const VerificationMeta(
    'fileName',
  );
  @override
  late final GeneratedColumn<String> fileName = GeneratedColumn<String>(
    'file_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _formatMeta = const VerificationMeta('format');
  @override
  late final GeneratedColumn<String> format = GeneratedColumn<String>(
    'format',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _importedAtMeta = const VerificationMeta(
    'importedAt',
  );
  @override
  late final GeneratedColumn<String> importedAt = GeneratedColumn<String>(
    'imported_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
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
    requiredDuringInsert: true,
  );
  static const VerificationMeta _skippedCountMeta = const VerificationMeta(
    'skippedCount',
  );
  @override
  late final GeneratedColumn<int> skippedCount = GeneratedColumn<int>(
    'skipped_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _warningsJsonMeta = const VerificationMeta(
    'warningsJson',
  );
  @override
  late final GeneratedColumn<String> warningsJson = GeneratedColumn<String>(
    'warnings_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    deckId,
    fileName,
    format,
    importedAt,
    wordCount,
    skippedCount,
    warningsJson,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'imports';
  @override
  VerificationContext validateIntegrity(
    Insertable<ImportRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('deck_id')) {
      context.handle(
        _deckIdMeta,
        deckId.isAcceptableOrUnknown(data['deck_id']!, _deckIdMeta),
      );
    } else if (isInserting) {
      context.missing(_deckIdMeta);
    }
    if (data.containsKey('file_name')) {
      context.handle(
        _fileNameMeta,
        fileName.isAcceptableOrUnknown(data['file_name']!, _fileNameMeta),
      );
    } else if (isInserting) {
      context.missing(_fileNameMeta);
    }
    if (data.containsKey('format')) {
      context.handle(
        _formatMeta,
        format.isAcceptableOrUnknown(data['format']!, _formatMeta),
      );
    } else if (isInserting) {
      context.missing(_formatMeta);
    }
    if (data.containsKey('imported_at')) {
      context.handle(
        _importedAtMeta,
        importedAt.isAcceptableOrUnknown(data['imported_at']!, _importedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_importedAtMeta);
    }
    if (data.containsKey('word_count')) {
      context.handle(
        _wordCountMeta,
        wordCount.isAcceptableOrUnknown(data['word_count']!, _wordCountMeta),
      );
    } else if (isInserting) {
      context.missing(_wordCountMeta);
    }
    if (data.containsKey('skipped_count')) {
      context.handle(
        _skippedCountMeta,
        skippedCount.isAcceptableOrUnknown(
          data['skipped_count']!,
          _skippedCountMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_skippedCountMeta);
    }
    if (data.containsKey('warnings_json')) {
      context.handle(
        _warningsJsonMeta,
        warningsJson.isAcceptableOrUnknown(
          data['warnings_json']!,
          _warningsJsonMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ImportRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ImportRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      deckId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}deck_id'],
      )!,
      fileName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}file_name'],
      )!,
      format: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}format'],
      )!,
      importedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}imported_at'],
      )!,
      wordCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}word_count'],
      )!,
      skippedCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}skipped_count'],
      )!,
      warningsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}warnings_json'],
      ),
    );
  }

  @override
  $ImportsTable createAlias(String alias) {
    return $ImportsTable(attachedDatabase, alias);
  }
}

class ImportRow extends DataClass implements Insertable<ImportRow> {
  final String id;
  final String deckId;
  final String fileName;
  final String format;
  final String importedAt;
  final int wordCount;
  final int skippedCount;
  final String? warningsJson;
  const ImportRow({
    required this.id,
    required this.deckId,
    required this.fileName,
    required this.format,
    required this.importedAt,
    required this.wordCount,
    required this.skippedCount,
    this.warningsJson,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['deck_id'] = Variable<String>(deckId);
    map['file_name'] = Variable<String>(fileName);
    map['format'] = Variable<String>(format);
    map['imported_at'] = Variable<String>(importedAt);
    map['word_count'] = Variable<int>(wordCount);
    map['skipped_count'] = Variable<int>(skippedCount);
    if (!nullToAbsent || warningsJson != null) {
      map['warnings_json'] = Variable<String>(warningsJson);
    }
    return map;
  }

  ImportsCompanion toCompanion(bool nullToAbsent) {
    return ImportsCompanion(
      id: Value(id),
      deckId: Value(deckId),
      fileName: Value(fileName),
      format: Value(format),
      importedAt: Value(importedAt),
      wordCount: Value(wordCount),
      skippedCount: Value(skippedCount),
      warningsJson: warningsJson == null && nullToAbsent
          ? const Value.absent()
          : Value(warningsJson),
    );
  }

  factory ImportRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ImportRow(
      id: serializer.fromJson<String>(json['id']),
      deckId: serializer.fromJson<String>(json['deckId']),
      fileName: serializer.fromJson<String>(json['fileName']),
      format: serializer.fromJson<String>(json['format']),
      importedAt: serializer.fromJson<String>(json['importedAt']),
      wordCount: serializer.fromJson<int>(json['wordCount']),
      skippedCount: serializer.fromJson<int>(json['skippedCount']),
      warningsJson: serializer.fromJson<String?>(json['warningsJson']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'deckId': serializer.toJson<String>(deckId),
      'fileName': serializer.toJson<String>(fileName),
      'format': serializer.toJson<String>(format),
      'importedAt': serializer.toJson<String>(importedAt),
      'wordCount': serializer.toJson<int>(wordCount),
      'skippedCount': serializer.toJson<int>(skippedCount),
      'warningsJson': serializer.toJson<String?>(warningsJson),
    };
  }

  ImportRow copyWith({
    String? id,
    String? deckId,
    String? fileName,
    String? format,
    String? importedAt,
    int? wordCount,
    int? skippedCount,
    Value<String?> warningsJson = const Value.absent(),
  }) => ImportRow(
    id: id ?? this.id,
    deckId: deckId ?? this.deckId,
    fileName: fileName ?? this.fileName,
    format: format ?? this.format,
    importedAt: importedAt ?? this.importedAt,
    wordCount: wordCount ?? this.wordCount,
    skippedCount: skippedCount ?? this.skippedCount,
    warningsJson: warningsJson.present ? warningsJson.value : this.warningsJson,
  );
  ImportRow copyWithCompanion(ImportsCompanion data) {
    return ImportRow(
      id: data.id.present ? data.id.value : this.id,
      deckId: data.deckId.present ? data.deckId.value : this.deckId,
      fileName: data.fileName.present ? data.fileName.value : this.fileName,
      format: data.format.present ? data.format.value : this.format,
      importedAt: data.importedAt.present
          ? data.importedAt.value
          : this.importedAt,
      wordCount: data.wordCount.present ? data.wordCount.value : this.wordCount,
      skippedCount: data.skippedCount.present
          ? data.skippedCount.value
          : this.skippedCount,
      warningsJson: data.warningsJson.present
          ? data.warningsJson.value
          : this.warningsJson,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ImportRow(')
          ..write('id: $id, ')
          ..write('deckId: $deckId, ')
          ..write('fileName: $fileName, ')
          ..write('format: $format, ')
          ..write('importedAt: $importedAt, ')
          ..write('wordCount: $wordCount, ')
          ..write('skippedCount: $skippedCount, ')
          ..write('warningsJson: $warningsJson')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    deckId,
    fileName,
    format,
    importedAt,
    wordCount,
    skippedCount,
    warningsJson,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ImportRow &&
          other.id == this.id &&
          other.deckId == this.deckId &&
          other.fileName == this.fileName &&
          other.format == this.format &&
          other.importedAt == this.importedAt &&
          other.wordCount == this.wordCount &&
          other.skippedCount == this.skippedCount &&
          other.warningsJson == this.warningsJson);
}

class ImportsCompanion extends UpdateCompanion<ImportRow> {
  final Value<String> id;
  final Value<String> deckId;
  final Value<String> fileName;
  final Value<String> format;
  final Value<String> importedAt;
  final Value<int> wordCount;
  final Value<int> skippedCount;
  final Value<String?> warningsJson;
  final Value<int> rowid;
  const ImportsCompanion({
    this.id = const Value.absent(),
    this.deckId = const Value.absent(),
    this.fileName = const Value.absent(),
    this.format = const Value.absent(),
    this.importedAt = const Value.absent(),
    this.wordCount = const Value.absent(),
    this.skippedCount = const Value.absent(),
    this.warningsJson = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ImportsCompanion.insert({
    required String id,
    required String deckId,
    required String fileName,
    required String format,
    required String importedAt,
    required int wordCount,
    required int skippedCount,
    this.warningsJson = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       deckId = Value(deckId),
       fileName = Value(fileName),
       format = Value(format),
       importedAt = Value(importedAt),
       wordCount = Value(wordCount),
       skippedCount = Value(skippedCount);
  static Insertable<ImportRow> custom({
    Expression<String>? id,
    Expression<String>? deckId,
    Expression<String>? fileName,
    Expression<String>? format,
    Expression<String>? importedAt,
    Expression<int>? wordCount,
    Expression<int>? skippedCount,
    Expression<String>? warningsJson,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (deckId != null) 'deck_id': deckId,
      if (fileName != null) 'file_name': fileName,
      if (format != null) 'format': format,
      if (importedAt != null) 'imported_at': importedAt,
      if (wordCount != null) 'word_count': wordCount,
      if (skippedCount != null) 'skipped_count': skippedCount,
      if (warningsJson != null) 'warnings_json': warningsJson,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ImportsCompanion copyWith({
    Value<String>? id,
    Value<String>? deckId,
    Value<String>? fileName,
    Value<String>? format,
    Value<String>? importedAt,
    Value<int>? wordCount,
    Value<int>? skippedCount,
    Value<String?>? warningsJson,
    Value<int>? rowid,
  }) {
    return ImportsCompanion(
      id: id ?? this.id,
      deckId: deckId ?? this.deckId,
      fileName: fileName ?? this.fileName,
      format: format ?? this.format,
      importedAt: importedAt ?? this.importedAt,
      wordCount: wordCount ?? this.wordCount,
      skippedCount: skippedCount ?? this.skippedCount,
      warningsJson: warningsJson ?? this.warningsJson,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (deckId.present) {
      map['deck_id'] = Variable<String>(deckId.value);
    }
    if (fileName.present) {
      map['file_name'] = Variable<String>(fileName.value);
    }
    if (format.present) {
      map['format'] = Variable<String>(format.value);
    }
    if (importedAt.present) {
      map['imported_at'] = Variable<String>(importedAt.value);
    }
    if (wordCount.present) {
      map['word_count'] = Variable<int>(wordCount.value);
    }
    if (skippedCount.present) {
      map['skipped_count'] = Variable<int>(skippedCount.value);
    }
    if (warningsJson.present) {
      map['warnings_json'] = Variable<String>(warningsJson.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ImportsCompanion(')
          ..write('id: $id, ')
          ..write('deckId: $deckId, ')
          ..write('fileName: $fileName, ')
          ..write('format: $format, ')
          ..write('importedAt: $importedAt, ')
          ..write('wordCount: $wordCount, ')
          ..write('skippedCount: $skippedCount, ')
          ..write('warningsJson: $warningsJson, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$VocabularyDatabase extends GeneratedDatabase {
  _$VocabularyDatabase(QueryExecutor e) : super(e);
  $VocabularyDatabaseManager get managers => $VocabularyDatabaseManager(this);
  late final $WordsTable words = $WordsTable(this);
  late final $SensesTable senses = $SensesTable(this);
  late final $WordRelationsTable wordRelations = $WordRelationsTable(this);
  late final $DecksTable decks = $DecksTable(this);
  late final $DeckWordsTable deckWords = $DeckWordsTable(this);
  late final $WordProgressRowsTable wordProgressRows = $WordProgressRowsTable(
    this,
  );
  late final $StudyEventsTable studyEvents = $StudyEventsTable(this);
  late final $StudySessionsTable studySessions = $StudySessionsTable(this);
  late final $SettingsTable settings = $SettingsTable(this);
  late final $ImportsTable imports = $ImportsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    words,
    senses,
    wordRelations,
    decks,
    deckWords,
    wordProgressRows,
    studyEvents,
    studySessions,
    settings,
    imports,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'words',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('senses', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'words',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('word_relations', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'words',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('word_relations', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'decks',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('deck_words', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'words',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('deck_words', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'words',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('word_progress', kind: UpdateKind.delete)],
    ),
  ]);
}

typedef $$WordsTableCreateCompanionBuilder = WordsCompanion Function({
  required String id,
  required String lemma,
  required String normalizedLemma,
  Value<String?> pronunciation,
  required String partOfSpeech,
  Value<int?> frequencyRank,
  required String sourceId,
  required String contentLicense,
  required String createdAt,
  Value<int> rowid,
});
typedef $$WordsTableUpdateCompanionBuilder = WordsCompanion Function({
  Value<String> id,
  Value<String> lemma,
  Value<String> normalizedLemma,
  Value<String?> pronunciation,
  Value<String> partOfSpeech,
  Value<int?> frequencyRank,
  Value<String> sourceId,
  Value<String> contentLicense,
  Value<String> createdAt,
  Value<int> rowid,
});

final class $$WordsTableReferences
    extends BaseReferences<_$VocabularyDatabase, $WordsTable, WordRow> {
  $$WordsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$SensesTable, List<SenseRow>> _sensesRefsTable(
    _$VocabularyDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.senses,
    aliasName: 'words__id__senses__word_id',
  );

  $$SensesTableProcessedTableManager get sensesRefs {
    final manager = $$SensesTableTableManager(
      $_db,
      $_db.senses,
    ).filter((f) => f.wordId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_sensesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$DeckWordsTable, List<DeckWordRow>>
  _deckWordsRefsTable(_$VocabularyDatabase db) => MultiTypedResultKey.fromTable(
    db.deckWords,
    aliasName: 'words__id__deck_words__word_id',
  );

  $$DeckWordsTableProcessedTableManager get deckWordsRefs {
    final manager = $$DeckWordsTableTableManager(
      $_db,
      $_db.deckWords,
    ).filter((f) => f.wordId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_deckWordsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$WordProgressRowsTable, List<WordProgressRow>>
  _wordProgressRowsRefsTable(_$VocabularyDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.wordProgressRows,
        aliasName: 'words__id__word_progress__word_id',
      );

  $$WordProgressRowsTableProcessedTableManager get wordProgressRowsRefs {
    final manager = $$WordProgressRowsTableTableManager(
      $_db,
      $_db.wordProgressRows,
    ).filter((f) => f.wordId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _wordProgressRowsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$WordsTableFilterComposer
    extends Composer<_$VocabularyDatabase, $WordsTable> {
  $$WordsTableFilterComposer({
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

  ColumnFilters<String> get lemma => $composableBuilder(
    column: $table.lemma,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get normalizedLemma => $composableBuilder(
    column: $table.normalizedLemma,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get pronunciation => $composableBuilder(
    column: $table.pronunciation,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get partOfSpeech => $composableBuilder(
    column: $table.partOfSpeech,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get frequencyRank => $composableBuilder(
    column: $table.frequencyRank,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get contentLicense => $composableBuilder(
    column: $table.contentLicense,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> sensesRefs(
    Expression<bool> Function($$SensesTableFilterComposer f) f,
  ) {
    final $$SensesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.senses,
      getReferencedColumn: (t) => t.wordId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SensesTableFilterComposer(
            $db: $db,
            $table: $db.senses,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> deckWordsRefs(
    Expression<bool> Function($$DeckWordsTableFilterComposer f) f,
  ) {
    final $$DeckWordsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.deckWords,
      getReferencedColumn: (t) => t.wordId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DeckWordsTableFilterComposer(
            $db: $db,
            $table: $db.deckWords,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> wordProgressRowsRefs(
    Expression<bool> Function($$WordProgressRowsTableFilterComposer f) f,
  ) {
    final $$WordProgressRowsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.wordProgressRows,
      getReferencedColumn: (t) => t.wordId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$WordProgressRowsTableFilterComposer(
            $db: $db,
            $table: $db.wordProgressRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$WordsTableOrderingComposer
    extends Composer<_$VocabularyDatabase, $WordsTable> {
  $$WordsTableOrderingComposer({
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

  ColumnOrderings<String> get lemma => $composableBuilder(
    column: $table.lemma,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get normalizedLemma => $composableBuilder(
    column: $table.normalizedLemma,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get pronunciation => $composableBuilder(
    column: $table.pronunciation,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get partOfSpeech => $composableBuilder(
    column: $table.partOfSpeech,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get frequencyRank => $composableBuilder(
    column: $table.frequencyRank,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get contentLicense => $composableBuilder(
    column: $table.contentLicense,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$WordsTableAnnotationComposer
    extends Composer<_$VocabularyDatabase, $WordsTable> {
  $$WordsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get lemma =>
      $composableBuilder(column: $table.lemma, builder: (column) => column);

  GeneratedColumn<String> get normalizedLemma => $composableBuilder(
    column: $table.normalizedLemma,
    builder: (column) => column,
  );

  GeneratedColumn<String> get pronunciation => $composableBuilder(
    column: $table.pronunciation,
    builder: (column) => column,
  );

  GeneratedColumn<String> get partOfSpeech => $composableBuilder(
    column: $table.partOfSpeech,
    builder: (column) => column,
  );

  GeneratedColumn<int> get frequencyRank => $composableBuilder(
    column: $table.frequencyRank,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sourceId =>
      $composableBuilder(column: $table.sourceId, builder: (column) => column);

  GeneratedColumn<String> get contentLicense => $composableBuilder(
    column: $table.contentLicense,
    builder: (column) => column,
  );

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  Expression<T> sensesRefs<T extends Object>(
    Expression<T> Function($$SensesTableAnnotationComposer a) f,
  ) {
    final $$SensesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.senses,
      getReferencedColumn: (t) => t.wordId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SensesTableAnnotationComposer(
            $db: $db,
            $table: $db.senses,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> deckWordsRefs<T extends Object>(
    Expression<T> Function($$DeckWordsTableAnnotationComposer a) f,
  ) {
    final $$DeckWordsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.deckWords,
      getReferencedColumn: (t) => t.wordId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DeckWordsTableAnnotationComposer(
            $db: $db,
            $table: $db.deckWords,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> wordProgressRowsRefs<T extends Object>(
    Expression<T> Function($$WordProgressRowsTableAnnotationComposer a) f,
  ) {
    final $$WordProgressRowsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.wordProgressRows,
      getReferencedColumn: (t) => t.wordId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$WordProgressRowsTableAnnotationComposer(
            $db: $db,
            $table: $db.wordProgressRows,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$WordsTableTableManager
    extends
        RootTableManager<
          _$VocabularyDatabase,
          $WordsTable,
          WordRow,
          $$WordsTableFilterComposer,
          $$WordsTableOrderingComposer,
          $$WordsTableAnnotationComposer,
          $$WordsTableCreateCompanionBuilder,
          $$WordsTableUpdateCompanionBuilder,
          (WordRow, $$WordsTableReferences),
          WordRow,
          PrefetchHooks Function({
            bool sensesRefs,
            bool deckWordsRefs,
            bool wordProgressRowsRefs,
          })
        > {
  $$WordsTableTableManager(_$VocabularyDatabase db, $WordsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$WordsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$WordsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$WordsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> lemma = const Value.absent(),
                Value<String> normalizedLemma = const Value.absent(),
                Value<String?> pronunciation = const Value.absent(),
                Value<String> partOfSpeech = const Value.absent(),
                Value<int?> frequencyRank = const Value.absent(),
                Value<String> sourceId = const Value.absent(),
                Value<String> contentLicense = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => WordsCompanion(
                id: id,
                lemma: lemma,
                normalizedLemma: normalizedLemma,
                pronunciation: pronunciation,
                partOfSpeech: partOfSpeech,
                frequencyRank: frequencyRank,
                sourceId: sourceId,
                contentLicense: contentLicense,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String lemma,
                required String normalizedLemma,
                Value<String?> pronunciation = const Value.absent(),
                required String partOfSpeech,
                Value<int?> frequencyRank = const Value.absent(),
                required String sourceId,
                required String contentLicense,
                required String createdAt,
                Value<int> rowid = const Value.absent(),
              }) => WordsCompanion.insert(
                id: id,
                lemma: lemma,
                normalizedLemma: normalizedLemma,
                pronunciation: pronunciation,
                partOfSpeech: partOfSpeech,
                frequencyRank: frequencyRank,
                sourceId: sourceId,
                contentLicense: contentLicense,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$WordsTable, WordRow>(table),
                  $$WordsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                sensesRefs = false,
                deckWordsRefs = false,
                wordProgressRowsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (sensesRefs) db.senses,
                    if (deckWordsRefs) db.deckWords,
                    if (wordProgressRowsRefs) db.wordProgressRows,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (sensesRefs)
                        await $_getPrefetchedDataByColumns<
                          WordRow,
                          $WordsTable,
                          SenseRow,
                          $SensesTable
                        >(
                          currentTable: table,
                          referencedTable: $$WordsTableReferences
                              ._sensesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$WordsTableReferences(db, table, p0).sensesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'word_id',
                          typedResults: items,
                        ),
                      if (deckWordsRefs)
                        await $_getPrefetchedDataByColumns<
                          WordRow,
                          $WordsTable,
                          DeckWordRow,
                          $DeckWordsTable
                        >(
                          currentTable: table,
                          referencedTable: $$WordsTableReferences
                              ._deckWordsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$WordsTableReferences(
                                db,
                                table,
                                p0,
                              ).deckWordsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'word_id',
                          typedResults: items,
                        ),
                      if (wordProgressRowsRefs)
                        await $_getPrefetchedDataByColumns<
                          WordRow,
                          $WordsTable,
                          WordProgressRow,
                          $WordProgressRowsTable
                        >(
                          currentTable: table,
                          referencedTable: $$WordsTableReferences
                              ._wordProgressRowsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$WordsTableReferences(
                                db,
                                table,
                                p0,
                              ).wordProgressRowsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'word_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$WordsTableProcessedTableManager =
    ProcessedTableManager<
      _$VocabularyDatabase,
      $WordsTable,
      WordRow,
      $$WordsTableFilterComposer,
      $$WordsTableOrderingComposer,
      $$WordsTableAnnotationComposer,
      $$WordsTableCreateCompanionBuilder,
      $$WordsTableUpdateCompanionBuilder,
      (WordRow, $$WordsTableReferences),
      WordRow,
      PrefetchHooks Function({
        bool sensesRefs,
        bool deckWordsRefs,
        bool wordProgressRowsRefs,
      })
    >;
typedef $$SensesTableCreateCompanionBuilder = SensesCompanion Function({
  required String id,
  required String wordId,
  Value<String> language,
  required String definition,
  Value<String?> partOfSpeech,
  Value<String?> example,
  Value<String?> exampleTranslation,
  Value<int> senseRank,
  Value<int> rowid,
});
typedef $$SensesTableUpdateCompanionBuilder = SensesCompanion Function({
  Value<String> id,
  Value<String> wordId,
  Value<String> language,
  Value<String> definition,
  Value<String?> partOfSpeech,
  Value<String?> example,
  Value<String?> exampleTranslation,
  Value<int> senseRank,
  Value<int> rowid,
});

final class $$SensesTableReferences
    extends BaseReferences<_$VocabularyDatabase, $SensesTable, SenseRow> {
  $$SensesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $WordsTable _wordIdTable(_$VocabularyDatabase db) =>
      db.words.createAlias('senses__word_id__words__id');

  $$WordsTableProcessedTableManager get wordId {
    final $_column = $_itemColumn<String>('word_id')!;

    final manager = $$WordsTableTableManager(
      $_db,
      $_db.words,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_wordIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$SensesTableFilterComposer
    extends Composer<_$VocabularyDatabase, $SensesTable> {
  $$SensesTableFilterComposer({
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

  ColumnFilters<String> get language => $composableBuilder(
    column: $table.language,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get definition => $composableBuilder(
    column: $table.definition,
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

  ColumnFilters<int> get senseRank => $composableBuilder(
    column: $table.senseRank,
    builder: (column) => ColumnFilters(column),
  );

  $$WordsTableFilterComposer get wordId {
    final $$WordsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.wordId,
      referencedTable: $db.words,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$WordsTableFilterComposer(
            $db: $db,
            $table: $db.words,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SensesTableOrderingComposer
    extends Composer<_$VocabularyDatabase, $SensesTable> {
  $$SensesTableOrderingComposer({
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

  ColumnOrderings<String> get language => $composableBuilder(
    column: $table.language,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get definition => $composableBuilder(
    column: $table.definition,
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

  ColumnOrderings<int> get senseRank => $composableBuilder(
    column: $table.senseRank,
    builder: (column) => ColumnOrderings(column),
  );

  $$WordsTableOrderingComposer get wordId {
    final $$WordsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.wordId,
      referencedTable: $db.words,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$WordsTableOrderingComposer(
            $db: $db,
            $table: $db.words,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SensesTableAnnotationComposer
    extends Composer<_$VocabularyDatabase, $SensesTable> {
  $$SensesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get language =>
      $composableBuilder(column: $table.language, builder: (column) => column);

  GeneratedColumn<String> get definition => $composableBuilder(
    column: $table.definition,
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

  GeneratedColumn<int> get senseRank =>
      $composableBuilder(column: $table.senseRank, builder: (column) => column);

  $$WordsTableAnnotationComposer get wordId {
    final $$WordsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.wordId,
      referencedTable: $db.words,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$WordsTableAnnotationComposer(
            $db: $db,
            $table: $db.words,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SensesTableTableManager
    extends
        RootTableManager<
          _$VocabularyDatabase,
          $SensesTable,
          SenseRow,
          $$SensesTableFilterComposer,
          $$SensesTableOrderingComposer,
          $$SensesTableAnnotationComposer,
          $$SensesTableCreateCompanionBuilder,
          $$SensesTableUpdateCompanionBuilder,
          (SenseRow, $$SensesTableReferences),
          SenseRow,
          PrefetchHooks Function({bool wordId})
        > {
  $$SensesTableTableManager(_$VocabularyDatabase db, $SensesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SensesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SensesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SensesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> wordId = const Value.absent(),
                Value<String> language = const Value.absent(),
                Value<String> definition = const Value.absent(),
                Value<String?> partOfSpeech = const Value.absent(),
                Value<String?> example = const Value.absent(),
                Value<String?> exampleTranslation = const Value.absent(),
                Value<int> senseRank = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SensesCompanion(
                id: id,
                wordId: wordId,
                language: language,
                definition: definition,
                partOfSpeech: partOfSpeech,
                example: example,
                exampleTranslation: exampleTranslation,
                senseRank: senseRank,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String wordId,
                Value<String> language = const Value.absent(),
                required String definition,
                Value<String?> partOfSpeech = const Value.absent(),
                Value<String?> example = const Value.absent(),
                Value<String?> exampleTranslation = const Value.absent(),
                Value<int> senseRank = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SensesCompanion.insert(
                id: id,
                wordId: wordId,
                language: language,
                definition: definition,
                partOfSpeech: partOfSpeech,
                example: example,
                exampleTranslation: exampleTranslation,
                senseRank: senseRank,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SensesTable, SenseRow>(table),
                  $$SensesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({wordId = false}) {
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
                    if (wordId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.wordId,
                        referencedTable: $$SensesTableReferences._wordIdTable(
                          db,
                        ),
                        referencedColumn: $$SensesTableReferences
                            ._wordIdTable(db)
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

typedef $$SensesTableProcessedTableManager =
    ProcessedTableManager<
      _$VocabularyDatabase,
      $SensesTable,
      SenseRow,
      $$SensesTableFilterComposer,
      $$SensesTableOrderingComposer,
      $$SensesTableAnnotationComposer,
      $$SensesTableCreateCompanionBuilder,
      $$SensesTableUpdateCompanionBuilder,
      (SenseRow, $$SensesTableReferences),
      SenseRow,
      PrefetchHooks Function({bool wordId})
    >;
typedef $$WordRelationsTableCreateCompanionBuilder =
    WordRelationsCompanion Function({
      required String fromWordId,
      required String toWordId,
      required String relationType,
      Value<double?> confidence,
      Value<int> rowid,
    });
typedef $$WordRelationsTableUpdateCompanionBuilder =
    WordRelationsCompanion Function({
      Value<String> fromWordId,
      Value<String> toWordId,
      Value<String> relationType,
      Value<double?> confidence,
      Value<int> rowid,
    });

final class $$WordRelationsTableReferences
    extends
        BaseReferences<
          _$VocabularyDatabase,
          $WordRelationsTable,
          WordRelationRow
        > {
  $$WordRelationsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $WordsTable _fromWordIdTable(_$VocabularyDatabase db) =>
      db.words.createAlias('word_relations__from_word_id__words__id');

  $$WordsTableProcessedTableManager get fromWordId {
    final $_column = $_itemColumn<String>('from_word_id')!;

    final manager = $$WordsTableTableManager(
      $_db,
      $_db.words,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_fromWordIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $WordsTable _toWordIdTable(_$VocabularyDatabase db) =>
      db.words.createAlias('word_relations__to_word_id__words__id');

  $$WordsTableProcessedTableManager get toWordId {
    final $_column = $_itemColumn<String>('to_word_id')!;

    final manager = $$WordsTableTableManager(
      $_db,
      $_db.words,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_toWordIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$WordRelationsTableFilterComposer
    extends Composer<_$VocabularyDatabase, $WordRelationsTable> {
  $$WordRelationsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get relationType => $composableBuilder(
    column: $table.relationType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get confidence => $composableBuilder(
    column: $table.confidence,
    builder: (column) => ColumnFilters(column),
  );

  $$WordsTableFilterComposer get fromWordId {
    final $$WordsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.fromWordId,
      referencedTable: $db.words,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$WordsTableFilterComposer(
            $db: $db,
            $table: $db.words,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$WordsTableFilterComposer get toWordId {
    final $$WordsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.toWordId,
      referencedTable: $db.words,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$WordsTableFilterComposer(
            $db: $db,
            $table: $db.words,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$WordRelationsTableOrderingComposer
    extends Composer<_$VocabularyDatabase, $WordRelationsTable> {
  $$WordRelationsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get relationType => $composableBuilder(
    column: $table.relationType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get confidence => $composableBuilder(
    column: $table.confidence,
    builder: (column) => ColumnOrderings(column),
  );

  $$WordsTableOrderingComposer get fromWordId {
    final $$WordsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.fromWordId,
      referencedTable: $db.words,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$WordsTableOrderingComposer(
            $db: $db,
            $table: $db.words,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$WordsTableOrderingComposer get toWordId {
    final $$WordsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.toWordId,
      referencedTable: $db.words,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$WordsTableOrderingComposer(
            $db: $db,
            $table: $db.words,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$WordRelationsTableAnnotationComposer
    extends Composer<_$VocabularyDatabase, $WordRelationsTable> {
  $$WordRelationsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get relationType => $composableBuilder(
    column: $table.relationType,
    builder: (column) => column,
  );

  GeneratedColumn<double> get confidence => $composableBuilder(
    column: $table.confidence,
    builder: (column) => column,
  );

  $$WordsTableAnnotationComposer get fromWordId {
    final $$WordsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.fromWordId,
      referencedTable: $db.words,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$WordsTableAnnotationComposer(
            $db: $db,
            $table: $db.words,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$WordsTableAnnotationComposer get toWordId {
    final $$WordsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.toWordId,
      referencedTable: $db.words,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$WordsTableAnnotationComposer(
            $db: $db,
            $table: $db.words,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$WordRelationsTableTableManager
    extends
        RootTableManager<
          _$VocabularyDatabase,
          $WordRelationsTable,
          WordRelationRow,
          $$WordRelationsTableFilterComposer,
          $$WordRelationsTableOrderingComposer,
          $$WordRelationsTableAnnotationComposer,
          $$WordRelationsTableCreateCompanionBuilder,
          $$WordRelationsTableUpdateCompanionBuilder,
          (WordRelationRow, $$WordRelationsTableReferences),
          WordRelationRow,
          PrefetchHooks Function({bool fromWordId, bool toWordId})
        > {
  $$WordRelationsTableTableManager(
    _$VocabularyDatabase db,
    $WordRelationsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$WordRelationsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$WordRelationsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$WordRelationsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> fromWordId = const Value.absent(),
                Value<String> toWordId = const Value.absent(),
                Value<String> relationType = const Value.absent(),
                Value<double?> confidence = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => WordRelationsCompanion(
                fromWordId: fromWordId,
                toWordId: toWordId,
                relationType: relationType,
                confidence: confidence,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String fromWordId,
                required String toWordId,
                required String relationType,
                Value<double?> confidence = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => WordRelationsCompanion.insert(
                fromWordId: fromWordId,
                toWordId: toWordId,
                relationType: relationType,
                confidence: confidence,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$WordRelationsTable, WordRelationRow>(table),
                  $$WordRelationsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({fromWordId = false, toWordId = false}) {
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
                    if (fromWordId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.fromWordId,
                        referencedTable: $$WordRelationsTableReferences
                            ._fromWordIdTable(db),
                        referencedColumn: $$WordRelationsTableReferences
                            ._fromWordIdTable(db)
                            .id,
                      ) as T;
                    }
                    if (toWordId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.toWordId,
                        referencedTable: $$WordRelationsTableReferences
                            ._toWordIdTable(db),
                        referencedColumn: $$WordRelationsTableReferences
                            ._toWordIdTable(db)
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

typedef $$WordRelationsTableProcessedTableManager =
    ProcessedTableManager<
      _$VocabularyDatabase,
      $WordRelationsTable,
      WordRelationRow,
      $$WordRelationsTableFilterComposer,
      $$WordRelationsTableOrderingComposer,
      $$WordRelationsTableAnnotationComposer,
      $$WordRelationsTableCreateCompanionBuilder,
      $$WordRelationsTableUpdateCompanionBuilder,
      (WordRelationRow, $$WordRelationsTableReferences),
      WordRelationRow,
      PrefetchHooks Function({bool fromWordId, bool toWordId})
    >;
typedef $$DecksTableCreateCompanionBuilder = DecksCompanion Function({
  required String id,
  required String name,
  Value<String?> description,
  Value<bool> isBuiltin,
  Value<String?> sourceId,
  Value<String?> license,
  required String createdAt,
  Value<int> rowid,
});
typedef $$DecksTableUpdateCompanionBuilder = DecksCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<String?> description,
  Value<bool> isBuiltin,
  Value<String?> sourceId,
  Value<String?> license,
  Value<String> createdAt,
  Value<int> rowid,
});

final class $$DecksTableReferences
    extends BaseReferences<_$VocabularyDatabase, $DecksTable, DeckRow> {
  $$DecksTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$DeckWordsTable, List<DeckWordRow>>
  _deckWordsRefsTable(_$VocabularyDatabase db) => MultiTypedResultKey.fromTable(
    db.deckWords,
    aliasName: 'decks__id__deck_words__deck_id',
  );

  $$DeckWordsTableProcessedTableManager get deckWordsRefs {
    final manager = $$DeckWordsTableTableManager(
      $_db,
      $_db.deckWords,
    ).filter((f) => f.deckId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_deckWordsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$DecksTableFilterComposer
    extends Composer<_$VocabularyDatabase, $DecksTable> {
  $$DecksTableFilterComposer({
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

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isBuiltin => $composableBuilder(
    column: $table.isBuiltin,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get license => $composableBuilder(
    column: $table.license,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> deckWordsRefs(
    Expression<bool> Function($$DeckWordsTableFilterComposer f) f,
  ) {
    final $$DeckWordsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.deckWords,
      getReferencedColumn: (t) => t.deckId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DeckWordsTableFilterComposer(
            $db: $db,
            $table: $db.deckWords,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$DecksTableOrderingComposer
    extends Composer<_$VocabularyDatabase, $DecksTable> {
  $$DecksTableOrderingComposer({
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

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isBuiltin => $composableBuilder(
    column: $table.isBuiltin,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceId => $composableBuilder(
    column: $table.sourceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get license => $composableBuilder(
    column: $table.license,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DecksTableAnnotationComposer
    extends Composer<_$VocabularyDatabase, $DecksTable> {
  $$DecksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isBuiltin =>
      $composableBuilder(column: $table.isBuiltin, builder: (column) => column);

  GeneratedColumn<String> get sourceId =>
      $composableBuilder(column: $table.sourceId, builder: (column) => column);

  GeneratedColumn<String> get license =>
      $composableBuilder(column: $table.license, builder: (column) => column);

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  Expression<T> deckWordsRefs<T extends Object>(
    Expression<T> Function($$DeckWordsTableAnnotationComposer a) f,
  ) {
    final $$DeckWordsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.deckWords,
      getReferencedColumn: (t) => t.deckId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DeckWordsTableAnnotationComposer(
            $db: $db,
            $table: $db.deckWords,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$DecksTableTableManager
    extends
        RootTableManager<
          _$VocabularyDatabase,
          $DecksTable,
          DeckRow,
          $$DecksTableFilterComposer,
          $$DecksTableOrderingComposer,
          $$DecksTableAnnotationComposer,
          $$DecksTableCreateCompanionBuilder,
          $$DecksTableUpdateCompanionBuilder,
          (DeckRow, $$DecksTableReferences),
          DeckRow,
          PrefetchHooks Function({bool deckWordsRefs})
        > {
  $$DecksTableTableManager(_$VocabularyDatabase db, $DecksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DecksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DecksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DecksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String?> description = const Value.absent(),
                Value<bool> isBuiltin = const Value.absent(),
                Value<String?> sourceId = const Value.absent(),
                Value<String?> license = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DecksCompanion(
                id: id,
                name: name,
                description: description,
                isBuiltin: isBuiltin,
                sourceId: sourceId,
                license: license,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                Value<String?> description = const Value.absent(),
                Value<bool> isBuiltin = const Value.absent(),
                Value<String?> sourceId = const Value.absent(),
                Value<String?> license = const Value.absent(),
                required String createdAt,
                Value<int> rowid = const Value.absent(),
              }) => DecksCompanion.insert(
                id: id,
                name: name,
                description: description,
                isBuiltin: isBuiltin,
                sourceId: sourceId,
                license: license,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$DecksTable, DeckRow>(table),
                  $$DecksTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({deckWordsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (deckWordsRefs) db.deckWords],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (deckWordsRefs)
                    await $_getPrefetchedDataByColumns<
                      DeckRow,
                      $DecksTable,
                      DeckWordRow,
                      $DeckWordsTable
                    >(
                      currentTable: table,
                      referencedTable: $$DecksTableReferences
                          ._deckWordsRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$DecksTableReferences(db, table, p0).deckWordsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'deck_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$DecksTableProcessedTableManager =
    ProcessedTableManager<
      _$VocabularyDatabase,
      $DecksTable,
      DeckRow,
      $$DecksTableFilterComposer,
      $$DecksTableOrderingComposer,
      $$DecksTableAnnotationComposer,
      $$DecksTableCreateCompanionBuilder,
      $$DecksTableUpdateCompanionBuilder,
      (DeckRow, $$DecksTableReferences),
      DeckRow,
      PrefetchHooks Function({bool deckWordsRefs})
    >;
typedef $$DeckWordsTableCreateCompanionBuilder = DeckWordsCompanion Function({
  required String deckId,
  required String wordId,
  required int position,
  Value<int> rowid,
});
typedef $$DeckWordsTableUpdateCompanionBuilder = DeckWordsCompanion Function({
  Value<String> deckId,
  Value<String> wordId,
  Value<int> position,
  Value<int> rowid,
});

final class $$DeckWordsTableReferences
    extends BaseReferences<_$VocabularyDatabase, $DeckWordsTable, DeckWordRow> {
  $$DeckWordsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $DecksTable _deckIdTable(_$VocabularyDatabase db) =>
      db.decks.createAlias('deck_words__deck_id__decks__id');

  $$DecksTableProcessedTableManager get deckId {
    final $_column = $_itemColumn<String>('deck_id')!;

    final manager = $$DecksTableTableManager(
      $_db,
      $_db.decks,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_deckIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $WordsTable _wordIdTable(_$VocabularyDatabase db) =>
      db.words.createAlias('deck_words__word_id__words__id');

  $$WordsTableProcessedTableManager get wordId {
    final $_column = $_itemColumn<String>('word_id')!;

    final manager = $$WordsTableTableManager(
      $_db,
      $_db.words,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_wordIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$DeckWordsTableFilterComposer
    extends Composer<_$VocabularyDatabase, $DeckWordsTable> {
  $$DeckWordsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnFilters(column),
  );

  $$DecksTableFilterComposer get deckId {
    final $$DecksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.deckId,
      referencedTable: $db.decks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DecksTableFilterComposer(
            $db: $db,
            $table: $db.decks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$WordsTableFilterComposer get wordId {
    final $$WordsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.wordId,
      referencedTable: $db.words,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$WordsTableFilterComposer(
            $db: $db,
            $table: $db.words,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$DeckWordsTableOrderingComposer
    extends Composer<_$VocabularyDatabase, $DeckWordsTable> {
  $$DeckWordsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnOrderings(column),
  );

  $$DecksTableOrderingComposer get deckId {
    final $$DecksTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.deckId,
      referencedTable: $db.decks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DecksTableOrderingComposer(
            $db: $db,
            $table: $db.decks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$WordsTableOrderingComposer get wordId {
    final $$WordsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.wordId,
      referencedTable: $db.words,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$WordsTableOrderingComposer(
            $db: $db,
            $table: $db.words,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$DeckWordsTableAnnotationComposer
    extends Composer<_$VocabularyDatabase, $DeckWordsTable> {
  $$DeckWordsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);

  $$DecksTableAnnotationComposer get deckId {
    final $$DecksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.deckId,
      referencedTable: $db.decks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DecksTableAnnotationComposer(
            $db: $db,
            $table: $db.decks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$WordsTableAnnotationComposer get wordId {
    final $$WordsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.wordId,
      referencedTable: $db.words,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$WordsTableAnnotationComposer(
            $db: $db,
            $table: $db.words,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$DeckWordsTableTableManager
    extends
        RootTableManager<
          _$VocabularyDatabase,
          $DeckWordsTable,
          DeckWordRow,
          $$DeckWordsTableFilterComposer,
          $$DeckWordsTableOrderingComposer,
          $$DeckWordsTableAnnotationComposer,
          $$DeckWordsTableCreateCompanionBuilder,
          $$DeckWordsTableUpdateCompanionBuilder,
          (DeckWordRow, $$DeckWordsTableReferences),
          DeckWordRow,
          PrefetchHooks Function({bool deckId, bool wordId})
        > {
  $$DeckWordsTableTableManager(_$VocabularyDatabase db, $DeckWordsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DeckWordsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DeckWordsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DeckWordsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> deckId = const Value.absent(),
                Value<String> wordId = const Value.absent(),
                Value<int> position = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DeckWordsCompanion(
                deckId: deckId,
                wordId: wordId,
                position: position,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String deckId,
                required String wordId,
                required int position,
                Value<int> rowid = const Value.absent(),
              }) => DeckWordsCompanion.insert(
                deckId: deckId,
                wordId: wordId,
                position: position,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$DeckWordsTable, DeckWordRow>(table),
                  $$DeckWordsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({deckId = false, wordId = false}) {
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
                    if (deckId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.deckId,
                        referencedTable: $$DeckWordsTableReferences
                            ._deckIdTable(db),
                        referencedColumn: $$DeckWordsTableReferences
                            ._deckIdTable(db)
                            .id,
                      ) as T;
                    }
                    if (wordId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.wordId,
                        referencedTable: $$DeckWordsTableReferences
                            ._wordIdTable(db),
                        referencedColumn: $$DeckWordsTableReferences
                            ._wordIdTable(db)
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

typedef $$DeckWordsTableProcessedTableManager =
    ProcessedTableManager<
      _$VocabularyDatabase,
      $DeckWordsTable,
      DeckWordRow,
      $$DeckWordsTableFilterComposer,
      $$DeckWordsTableOrderingComposer,
      $$DeckWordsTableAnnotationComposer,
      $$DeckWordsTableCreateCompanionBuilder,
      $$DeckWordsTableUpdateCompanionBuilder,
      (DeckWordRow, $$DeckWordsTableReferences),
      DeckWordRow,
      PrefetchHooks Function({bool deckId, bool wordId})
    >;
typedef $$WordProgressRowsTableCreateCompanionBuilder =
    WordProgressRowsCompanion Function({
      Value<String> userId,
      required String wordId,
      Value<String> curriculumState,
      Value<int> consecutiveCorrect,
      Value<String> streakDayKeys,
      Value<String?> baseLearningCompleteAt,
      Value<String?> firstIntroducedAt,
      Value<String?> lastReviewedAt,
      Value<String?> dueAt,
      Value<String?> dueDate,
      Value<int> intervalDays,
      Value<double?> fsrsStability,
      Value<double?> fsrsDifficulty,
      Value<String> fsrsState,
      Value<int> fsrsStep,
      Value<int> fsrsReps,
      Value<int> fsrsLapses,
      Value<int> reviewCount,
      Value<int> lapseCount,
      Value<String?> lastRating,
      Value<double?> elapsedDaysAtReview,
      Value<double> desiredRetention,
      Value<String?> masteredAt,
      Value<String?> suspendedAt,
      required String updatedAt,
      Value<int> rowid,
    });
typedef $$WordProgressRowsTableUpdateCompanionBuilder =
    WordProgressRowsCompanion Function({
      Value<String> userId,
      Value<String> wordId,
      Value<String> curriculumState,
      Value<int> consecutiveCorrect,
      Value<String> streakDayKeys,
      Value<String?> baseLearningCompleteAt,
      Value<String?> firstIntroducedAt,
      Value<String?> lastReviewedAt,
      Value<String?> dueAt,
      Value<String?> dueDate,
      Value<int> intervalDays,
      Value<double?> fsrsStability,
      Value<double?> fsrsDifficulty,
      Value<String> fsrsState,
      Value<int> fsrsStep,
      Value<int> fsrsReps,
      Value<int> fsrsLapses,
      Value<int> reviewCount,
      Value<int> lapseCount,
      Value<String?> lastRating,
      Value<double?> elapsedDaysAtReview,
      Value<double> desiredRetention,
      Value<String?> masteredAt,
      Value<String?> suspendedAt,
      Value<String> updatedAt,
      Value<int> rowid,
    });

final class $$WordProgressRowsTableReferences
    extends
        BaseReferences<
          _$VocabularyDatabase,
          $WordProgressRowsTable,
          WordProgressRow
        > {
  $$WordProgressRowsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $WordsTable _wordIdTable(_$VocabularyDatabase db) =>
      db.words.createAlias('word_progress__word_id__words__id');

  $$WordsTableProcessedTableManager get wordId {
    final $_column = $_itemColumn<String>('word_id')!;

    final manager = $$WordsTableTableManager(
      $_db,
      $_db.words,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_wordIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$WordProgressRowsTableFilterComposer
    extends Composer<_$VocabularyDatabase, $WordProgressRowsTable> {
  $$WordProgressRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get curriculumState => $composableBuilder(
    column: $table.curriculumState,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get consecutiveCorrect => $composableBuilder(
    column: $table.consecutiveCorrect,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get streakDayKeys => $composableBuilder(
    column: $table.streakDayKeys,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get baseLearningCompleteAt => $composableBuilder(
    column: $table.baseLearningCompleteAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get firstIntroducedAt => $composableBuilder(
    column: $table.firstIntroducedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastReviewedAt => $composableBuilder(
    column: $table.lastReviewedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dueAt => $composableBuilder(
    column: $table.dueAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dueDate => $composableBuilder(
    column: $table.dueDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get intervalDays => $composableBuilder(
    column: $table.intervalDays,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get fsrsStability => $composableBuilder(
    column: $table.fsrsStability,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get fsrsDifficulty => $composableBuilder(
    column: $table.fsrsDifficulty,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fsrsState => $composableBuilder(
    column: $table.fsrsState,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get fsrsStep => $composableBuilder(
    column: $table.fsrsStep,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get fsrsReps => $composableBuilder(
    column: $table.fsrsReps,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get fsrsLapses => $composableBuilder(
    column: $table.fsrsLapses,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get reviewCount => $composableBuilder(
    column: $table.reviewCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lapseCount => $composableBuilder(
    column: $table.lapseCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastRating => $composableBuilder(
    column: $table.lastRating,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get elapsedDaysAtReview => $composableBuilder(
    column: $table.elapsedDaysAtReview,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get desiredRetention => $composableBuilder(
    column: $table.desiredRetention,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get masteredAt => $composableBuilder(
    column: $table.masteredAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get suspendedAt => $composableBuilder(
    column: $table.suspendedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  $$WordsTableFilterComposer get wordId {
    final $$WordsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.wordId,
      referencedTable: $db.words,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$WordsTableFilterComposer(
            $db: $db,
            $table: $db.words,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$WordProgressRowsTableOrderingComposer
    extends Composer<_$VocabularyDatabase, $WordProgressRowsTable> {
  $$WordProgressRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get curriculumState => $composableBuilder(
    column: $table.curriculumState,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get consecutiveCorrect => $composableBuilder(
    column: $table.consecutiveCorrect,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get streakDayKeys => $composableBuilder(
    column: $table.streakDayKeys,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get baseLearningCompleteAt => $composableBuilder(
    column: $table.baseLearningCompleteAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get firstIntroducedAt => $composableBuilder(
    column: $table.firstIntroducedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastReviewedAt => $composableBuilder(
    column: $table.lastReviewedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dueAt => $composableBuilder(
    column: $table.dueAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dueDate => $composableBuilder(
    column: $table.dueDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get intervalDays => $composableBuilder(
    column: $table.intervalDays,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get fsrsStability => $composableBuilder(
    column: $table.fsrsStability,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get fsrsDifficulty => $composableBuilder(
    column: $table.fsrsDifficulty,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fsrsState => $composableBuilder(
    column: $table.fsrsState,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get fsrsStep => $composableBuilder(
    column: $table.fsrsStep,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get fsrsReps => $composableBuilder(
    column: $table.fsrsReps,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get fsrsLapses => $composableBuilder(
    column: $table.fsrsLapses,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get reviewCount => $composableBuilder(
    column: $table.reviewCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lapseCount => $composableBuilder(
    column: $table.lapseCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastRating => $composableBuilder(
    column: $table.lastRating,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get elapsedDaysAtReview => $composableBuilder(
    column: $table.elapsedDaysAtReview,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get desiredRetention => $composableBuilder(
    column: $table.desiredRetention,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get masteredAt => $composableBuilder(
    column: $table.masteredAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get suspendedAt => $composableBuilder(
    column: $table.suspendedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$WordsTableOrderingComposer get wordId {
    final $$WordsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.wordId,
      referencedTable: $db.words,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$WordsTableOrderingComposer(
            $db: $db,
            $table: $db.words,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$WordProgressRowsTableAnnotationComposer
    extends Composer<_$VocabularyDatabase, $WordProgressRowsTable> {
  $$WordProgressRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get curriculumState => $composableBuilder(
    column: $table.curriculumState,
    builder: (column) => column,
  );

  GeneratedColumn<int> get consecutiveCorrect => $composableBuilder(
    column: $table.consecutiveCorrect,
    builder: (column) => column,
  );

  GeneratedColumn<String> get streakDayKeys => $composableBuilder(
    column: $table.streakDayKeys,
    builder: (column) => column,
  );

  GeneratedColumn<String> get baseLearningCompleteAt => $composableBuilder(
    column: $table.baseLearningCompleteAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get firstIntroducedAt => $composableBuilder(
    column: $table.firstIntroducedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastReviewedAt => $composableBuilder(
    column: $table.lastReviewedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get dueAt =>
      $composableBuilder(column: $table.dueAt, builder: (column) => column);

  GeneratedColumn<String> get dueDate =>
      $composableBuilder(column: $table.dueDate, builder: (column) => column);

  GeneratedColumn<int> get intervalDays => $composableBuilder(
    column: $table.intervalDays,
    builder: (column) => column,
  );

  GeneratedColumn<double> get fsrsStability => $composableBuilder(
    column: $table.fsrsStability,
    builder: (column) => column,
  );

  GeneratedColumn<double> get fsrsDifficulty => $composableBuilder(
    column: $table.fsrsDifficulty,
    builder: (column) => column,
  );

  GeneratedColumn<String> get fsrsState =>
      $composableBuilder(column: $table.fsrsState, builder: (column) => column);

  GeneratedColumn<int> get fsrsStep =>
      $composableBuilder(column: $table.fsrsStep, builder: (column) => column);

  GeneratedColumn<int> get fsrsReps =>
      $composableBuilder(column: $table.fsrsReps, builder: (column) => column);

  GeneratedColumn<int> get fsrsLapses => $composableBuilder(
    column: $table.fsrsLapses,
    builder: (column) => column,
  );

  GeneratedColumn<int> get reviewCount => $composableBuilder(
    column: $table.reviewCount,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lapseCount => $composableBuilder(
    column: $table.lapseCount,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastRating => $composableBuilder(
    column: $table.lastRating,
    builder: (column) => column,
  );

  GeneratedColumn<double> get elapsedDaysAtReview => $composableBuilder(
    column: $table.elapsedDaysAtReview,
    builder: (column) => column,
  );

  GeneratedColumn<double> get desiredRetention => $composableBuilder(
    column: $table.desiredRetention,
    builder: (column) => column,
  );

  GeneratedColumn<String> get masteredAt => $composableBuilder(
    column: $table.masteredAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get suspendedAt => $composableBuilder(
    column: $table.suspendedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  $$WordsTableAnnotationComposer get wordId {
    final $$WordsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.wordId,
      referencedTable: $db.words,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$WordsTableAnnotationComposer(
            $db: $db,
            $table: $db.words,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$WordProgressRowsTableTableManager
    extends
        RootTableManager<
          _$VocabularyDatabase,
          $WordProgressRowsTable,
          WordProgressRow,
          $$WordProgressRowsTableFilterComposer,
          $$WordProgressRowsTableOrderingComposer,
          $$WordProgressRowsTableAnnotationComposer,
          $$WordProgressRowsTableCreateCompanionBuilder,
          $$WordProgressRowsTableUpdateCompanionBuilder,
          (WordProgressRow, $$WordProgressRowsTableReferences),
          WordProgressRow,
          PrefetchHooks Function({bool wordId})
        > {
  $$WordProgressRowsTableTableManager(
    _$VocabularyDatabase db,
    $WordProgressRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$WordProgressRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$WordProgressRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$WordProgressRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> userId = const Value.absent(),
                Value<String> wordId = const Value.absent(),
                Value<String> curriculumState = const Value.absent(),
                Value<int> consecutiveCorrect = const Value.absent(),
                Value<String> streakDayKeys = const Value.absent(),
                Value<String?> baseLearningCompleteAt = const Value.absent(),
                Value<String?> firstIntroducedAt = const Value.absent(),
                Value<String?> lastReviewedAt = const Value.absent(),
                Value<String?> dueAt = const Value.absent(),
                Value<String?> dueDate = const Value.absent(),
                Value<int> intervalDays = const Value.absent(),
                Value<double?> fsrsStability = const Value.absent(),
                Value<double?> fsrsDifficulty = const Value.absent(),
                Value<String> fsrsState = const Value.absent(),
                Value<int> fsrsStep = const Value.absent(),
                Value<int> fsrsReps = const Value.absent(),
                Value<int> fsrsLapses = const Value.absent(),
                Value<int> reviewCount = const Value.absent(),
                Value<int> lapseCount = const Value.absent(),
                Value<String?> lastRating = const Value.absent(),
                Value<double?> elapsedDaysAtReview = const Value.absent(),
                Value<double> desiredRetention = const Value.absent(),
                Value<String?> masteredAt = const Value.absent(),
                Value<String?> suspendedAt = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => WordProgressRowsCompanion(
                userId: userId,
                wordId: wordId,
                curriculumState: curriculumState,
                consecutiveCorrect: consecutiveCorrect,
                streakDayKeys: streakDayKeys,
                baseLearningCompleteAt: baseLearningCompleteAt,
                firstIntroducedAt: firstIntroducedAt,
                lastReviewedAt: lastReviewedAt,
                dueAt: dueAt,
                dueDate: dueDate,
                intervalDays: intervalDays,
                fsrsStability: fsrsStability,
                fsrsDifficulty: fsrsDifficulty,
                fsrsState: fsrsState,
                fsrsStep: fsrsStep,
                fsrsReps: fsrsReps,
                fsrsLapses: fsrsLapses,
                reviewCount: reviewCount,
                lapseCount: lapseCount,
                lastRating: lastRating,
                elapsedDaysAtReview: elapsedDaysAtReview,
                desiredRetention: desiredRetention,
                masteredAt: masteredAt,
                suspendedAt: suspendedAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                Value<String> userId = const Value.absent(),
                required String wordId,
                Value<String> curriculumState = const Value.absent(),
                Value<int> consecutiveCorrect = const Value.absent(),
                Value<String> streakDayKeys = const Value.absent(),
                Value<String?> baseLearningCompleteAt = const Value.absent(),
                Value<String?> firstIntroducedAt = const Value.absent(),
                Value<String?> lastReviewedAt = const Value.absent(),
                Value<String?> dueAt = const Value.absent(),
                Value<String?> dueDate = const Value.absent(),
                Value<int> intervalDays = const Value.absent(),
                Value<double?> fsrsStability = const Value.absent(),
                Value<double?> fsrsDifficulty = const Value.absent(),
                Value<String> fsrsState = const Value.absent(),
                Value<int> fsrsStep = const Value.absent(),
                Value<int> fsrsReps = const Value.absent(),
                Value<int> fsrsLapses = const Value.absent(),
                Value<int> reviewCount = const Value.absent(),
                Value<int> lapseCount = const Value.absent(),
                Value<String?> lastRating = const Value.absent(),
                Value<double?> elapsedDaysAtReview = const Value.absent(),
                Value<double> desiredRetention = const Value.absent(),
                Value<String?> masteredAt = const Value.absent(),
                Value<String?> suspendedAt = const Value.absent(),
                required String updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => WordProgressRowsCompanion.insert(
                userId: userId,
                wordId: wordId,
                curriculumState: curriculumState,
                consecutiveCorrect: consecutiveCorrect,
                streakDayKeys: streakDayKeys,
                baseLearningCompleteAt: baseLearningCompleteAt,
                firstIntroducedAt: firstIntroducedAt,
                lastReviewedAt: lastReviewedAt,
                dueAt: dueAt,
                dueDate: dueDate,
                intervalDays: intervalDays,
                fsrsStability: fsrsStability,
                fsrsDifficulty: fsrsDifficulty,
                fsrsState: fsrsState,
                fsrsStep: fsrsStep,
                fsrsReps: fsrsReps,
                fsrsLapses: fsrsLapses,
                reviewCount: reviewCount,
                lapseCount: lapseCount,
                lastRating: lastRating,
                elapsedDaysAtReview: elapsedDaysAtReview,
                desiredRetention: desiredRetention,
                masteredAt: masteredAt,
                suspendedAt: suspendedAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$WordProgressRowsTable, WordProgressRow>(table),
                  $$WordProgressRowsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({wordId = false}) {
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
                    if (wordId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.wordId,
                        referencedTable: $$WordProgressRowsTableReferences
                            ._wordIdTable(db),
                        referencedColumn: $$WordProgressRowsTableReferences
                            ._wordIdTable(db)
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

typedef $$WordProgressRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$VocabularyDatabase,
      $WordProgressRowsTable,
      WordProgressRow,
      $$WordProgressRowsTableFilterComposer,
      $$WordProgressRowsTableOrderingComposer,
      $$WordProgressRowsTableAnnotationComposer,
      $$WordProgressRowsTableCreateCompanionBuilder,
      $$WordProgressRowsTableUpdateCompanionBuilder,
      (WordProgressRow, $$WordProgressRowsTableReferences),
      WordProgressRow,
      PrefetchHooks Function({bool wordId})
    >;
typedef $$StudyEventsTableCreateCompanionBuilder =
    StudyEventsCompanion Function({
      required String id,
      Value<String> userId,
      Value<String> wordId,
      Value<String?> sessionId,
      required String eventType,
      Value<String?> questionType,
      Value<bool?> wasCorrect,
      Value<String?> rating,
      Value<bool> hintUsed,
      Value<int?> responseMs,
      Value<String?> fsrsModelVersion,
      Value<String?> fsrsParametersId,
      required String createdAt,
      Value<String?> voidedAt,
      Value<String?> payloadJson,
      Value<int> rowid,
    });
typedef $$StudyEventsTableUpdateCompanionBuilder =
    StudyEventsCompanion Function({
      Value<String> id,
      Value<String> userId,
      Value<String> wordId,
      Value<String?> sessionId,
      Value<String> eventType,
      Value<String?> questionType,
      Value<bool?> wasCorrect,
      Value<String?> rating,
      Value<bool> hintUsed,
      Value<int?> responseMs,
      Value<String?> fsrsModelVersion,
      Value<String?> fsrsParametersId,
      Value<String> createdAt,
      Value<String?> voidedAt,
      Value<String?> payloadJson,
      Value<int> rowid,
    });

class $$StudyEventsTableFilterComposer
    extends Composer<_$VocabularyDatabase, $StudyEventsTable> {
  $$StudyEventsTableFilterComposer({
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

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get wordId => $composableBuilder(
    column: $table.wordId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sessionId => $composableBuilder(
    column: $table.sessionId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get eventType => $composableBuilder(
    column: $table.eventType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get questionType => $composableBuilder(
    column: $table.questionType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get wasCorrect => $composableBuilder(
    column: $table.wasCorrect,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get rating => $composableBuilder(
    column: $table.rating,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get hintUsed => $composableBuilder(
    column: $table.hintUsed,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get responseMs => $composableBuilder(
    column: $table.responseMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fsrsModelVersion => $composableBuilder(
    column: $table.fsrsModelVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fsrsParametersId => $composableBuilder(
    column: $table.fsrsParametersId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get voidedAt => $composableBuilder(
    column: $table.voidedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => ColumnFilters(column),
  );
}

class $$StudyEventsTableOrderingComposer
    extends Composer<_$VocabularyDatabase, $StudyEventsTable> {
  $$StudyEventsTableOrderingComposer({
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

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get wordId => $composableBuilder(
    column: $table.wordId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sessionId => $composableBuilder(
    column: $table.sessionId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get eventType => $composableBuilder(
    column: $table.eventType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get questionType => $composableBuilder(
    column: $table.questionType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get wasCorrect => $composableBuilder(
    column: $table.wasCorrect,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get rating => $composableBuilder(
    column: $table.rating,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get hintUsed => $composableBuilder(
    column: $table.hintUsed,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get responseMs => $composableBuilder(
    column: $table.responseMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fsrsModelVersion => $composableBuilder(
    column: $table.fsrsModelVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fsrsParametersId => $composableBuilder(
    column: $table.fsrsParametersId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get voidedAt => $composableBuilder(
    column: $table.voidedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$StudyEventsTableAnnotationComposer
    extends Composer<_$VocabularyDatabase, $StudyEventsTable> {
  $$StudyEventsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get wordId =>
      $composableBuilder(column: $table.wordId, builder: (column) => column);

  GeneratedColumn<String> get sessionId =>
      $composableBuilder(column: $table.sessionId, builder: (column) => column);

  GeneratedColumn<String> get eventType =>
      $composableBuilder(column: $table.eventType, builder: (column) => column);

  GeneratedColumn<String> get questionType => $composableBuilder(
    column: $table.questionType,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get wasCorrect => $composableBuilder(
    column: $table.wasCorrect,
    builder: (column) => column,
  );

  GeneratedColumn<String> get rating =>
      $composableBuilder(column: $table.rating, builder: (column) => column);

  GeneratedColumn<bool> get hintUsed =>
      $composableBuilder(column: $table.hintUsed, builder: (column) => column);

  GeneratedColumn<int> get responseMs => $composableBuilder(
    column: $table.responseMs,
    builder: (column) => column,
  );

  GeneratedColumn<String> get fsrsModelVersion => $composableBuilder(
    column: $table.fsrsModelVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get fsrsParametersId => $composableBuilder(
    column: $table.fsrsParametersId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get voidedAt =>
      $composableBuilder(column: $table.voidedAt, builder: (column) => column);

  GeneratedColumn<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => column,
  );
}

class $$StudyEventsTableTableManager
    extends
        RootTableManager<
          _$VocabularyDatabase,
          $StudyEventsTable,
          StudyEventRow,
          $$StudyEventsTableFilterComposer,
          $$StudyEventsTableOrderingComposer,
          $$StudyEventsTableAnnotationComposer,
          $$StudyEventsTableCreateCompanionBuilder,
          $$StudyEventsTableUpdateCompanionBuilder,
          (
            StudyEventRow,
            BaseReferences<
              _$VocabularyDatabase,
              $StudyEventsTable,
              StudyEventRow
            >,
          ),
          StudyEventRow,
          PrefetchHooks Function()
        > {
  $$StudyEventsTableTableManager(
    _$VocabularyDatabase db,
    $StudyEventsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$StudyEventsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$StudyEventsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$StudyEventsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> wordId = const Value.absent(),
                Value<String?> sessionId = const Value.absent(),
                Value<String> eventType = const Value.absent(),
                Value<String?> questionType = const Value.absent(),
                Value<bool?> wasCorrect = const Value.absent(),
                Value<String?> rating = const Value.absent(),
                Value<bool> hintUsed = const Value.absent(),
                Value<int?> responseMs = const Value.absent(),
                Value<String?> fsrsModelVersion = const Value.absent(),
                Value<String?> fsrsParametersId = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<String?> voidedAt = const Value.absent(),
                Value<String?> payloadJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => StudyEventsCompanion(
                id: id,
                userId: userId,
                wordId: wordId,
                sessionId: sessionId,
                eventType: eventType,
                questionType: questionType,
                wasCorrect: wasCorrect,
                rating: rating,
                hintUsed: hintUsed,
                responseMs: responseMs,
                fsrsModelVersion: fsrsModelVersion,
                fsrsParametersId: fsrsParametersId,
                createdAt: createdAt,
                voidedAt: voidedAt,
                payloadJson: payloadJson,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> userId = const Value.absent(),
                Value<String> wordId = const Value.absent(),
                Value<String?> sessionId = const Value.absent(),
                required String eventType,
                Value<String?> questionType = const Value.absent(),
                Value<bool?> wasCorrect = const Value.absent(),
                Value<String?> rating = const Value.absent(),
                Value<bool> hintUsed = const Value.absent(),
                Value<int?> responseMs = const Value.absent(),
                Value<String?> fsrsModelVersion = const Value.absent(),
                Value<String?> fsrsParametersId = const Value.absent(),
                required String createdAt,
                Value<String?> voidedAt = const Value.absent(),
                Value<String?> payloadJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => StudyEventsCompanion.insert(
                id: id,
                userId: userId,
                wordId: wordId,
                sessionId: sessionId,
                eventType: eventType,
                questionType: questionType,
                wasCorrect: wasCorrect,
                rating: rating,
                hintUsed: hintUsed,
                responseMs: responseMs,
                fsrsModelVersion: fsrsModelVersion,
                fsrsParametersId: fsrsParametersId,
                createdAt: createdAt,
                voidedAt: voidedAt,
                payloadJson: payloadJson,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$StudyEventsTable, StudyEventRow>(table),
                  BaseReferences<
                    _$VocabularyDatabase,
                    $StudyEventsTable,
                    StudyEventRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$StudyEventsTableProcessedTableManager =
    ProcessedTableManager<
      _$VocabularyDatabase,
      $StudyEventsTable,
      StudyEventRow,
      $$StudyEventsTableFilterComposer,
      $$StudyEventsTableOrderingComposer,
      $$StudyEventsTableAnnotationComposer,
      $$StudyEventsTableCreateCompanionBuilder,
      $$StudyEventsTableUpdateCompanionBuilder,
      (
        StudyEventRow,
        BaseReferences<_$VocabularyDatabase, $StudyEventsTable, StudyEventRow>,
      ),
      StudyEventRow,
      PrefetchHooks Function()
    >;
typedef $$StudySessionsTableCreateCompanionBuilder =
    StudySessionsCompanion Function({
      required String id,
      required String kind,
      Value<String?> deckId,
      required String startedAt,
      Value<String?> finishedAt,
      Value<String> status,
      Value<int> targetCount,
      Value<int?> batchSize,
      Value<String> queueJson,
      Value<int> cursor,
      Value<String?> summaryJson,
      required String updatedAt,
      Value<int> rowid,
    });
typedef $$StudySessionsTableUpdateCompanionBuilder =
    StudySessionsCompanion Function({
      Value<String> id,
      Value<String> kind,
      Value<String?> deckId,
      Value<String> startedAt,
      Value<String?> finishedAt,
      Value<String> status,
      Value<int> targetCount,
      Value<int?> batchSize,
      Value<String> queueJson,
      Value<int> cursor,
      Value<String?> summaryJson,
      Value<String> updatedAt,
      Value<int> rowid,
    });

class $$StudySessionsTableFilterComposer
    extends Composer<_$VocabularyDatabase, $StudySessionsTable> {
  $$StudySessionsTableFilterComposer({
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

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get deckId => $composableBuilder(
    column: $table.deckId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get startedAt => $composableBuilder(
    column: $table.startedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get finishedAt => $composableBuilder(
    column: $table.finishedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get targetCount => $composableBuilder(
    column: $table.targetCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get batchSize => $composableBuilder(
    column: $table.batchSize,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get queueJson => $composableBuilder(
    column: $table.queueJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cursor => $composableBuilder(
    column: $table.cursor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get summaryJson => $composableBuilder(
    column: $table.summaryJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$StudySessionsTableOrderingComposer
    extends Composer<_$VocabularyDatabase, $StudySessionsTable> {
  $$StudySessionsTableOrderingComposer({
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

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get deckId => $composableBuilder(
    column: $table.deckId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get startedAt => $composableBuilder(
    column: $table.startedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get finishedAt => $composableBuilder(
    column: $table.finishedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get targetCount => $composableBuilder(
    column: $table.targetCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get batchSize => $composableBuilder(
    column: $table.batchSize,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get queueJson => $composableBuilder(
    column: $table.queueJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cursor => $composableBuilder(
    column: $table.cursor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get summaryJson => $composableBuilder(
    column: $table.summaryJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$StudySessionsTableAnnotationComposer
    extends Composer<_$VocabularyDatabase, $StudySessionsTable> {
  $$StudySessionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get deckId =>
      $composableBuilder(column: $table.deckId, builder: (column) => column);

  GeneratedColumn<String> get startedAt =>
      $composableBuilder(column: $table.startedAt, builder: (column) => column);

  GeneratedColumn<String> get finishedAt => $composableBuilder(
    column: $table.finishedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<int> get targetCount => $composableBuilder(
    column: $table.targetCount,
    builder: (column) => column,
  );

  GeneratedColumn<int> get batchSize =>
      $composableBuilder(column: $table.batchSize, builder: (column) => column);

  GeneratedColumn<String> get queueJson =>
      $composableBuilder(column: $table.queueJson, builder: (column) => column);

  GeneratedColumn<int> get cursor =>
      $composableBuilder(column: $table.cursor, builder: (column) => column);

  GeneratedColumn<String> get summaryJson => $composableBuilder(
    column: $table.summaryJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$StudySessionsTableTableManager
    extends
        RootTableManager<
          _$VocabularyDatabase,
          $StudySessionsTable,
          StudySessionRow,
          $$StudySessionsTableFilterComposer,
          $$StudySessionsTableOrderingComposer,
          $$StudySessionsTableAnnotationComposer,
          $$StudySessionsTableCreateCompanionBuilder,
          $$StudySessionsTableUpdateCompanionBuilder,
          (
            StudySessionRow,
            BaseReferences<
              _$VocabularyDatabase,
              $StudySessionsTable,
              StudySessionRow
            >,
          ),
          StudySessionRow,
          PrefetchHooks Function()
        > {
  $$StudySessionsTableTableManager(
    _$VocabularyDatabase db,
    $StudySessionsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$StudySessionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$StudySessionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$StudySessionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String?> deckId = const Value.absent(),
                Value<String> startedAt = const Value.absent(),
                Value<String?> finishedAt = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<int> targetCount = const Value.absent(),
                Value<int?> batchSize = const Value.absent(),
                Value<String> queueJson = const Value.absent(),
                Value<int> cursor = const Value.absent(),
                Value<String?> summaryJson = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => StudySessionsCompanion(
                id: id,
                kind: kind,
                deckId: deckId,
                startedAt: startedAt,
                finishedAt: finishedAt,
                status: status,
                targetCount: targetCount,
                batchSize: batchSize,
                queueJson: queueJson,
                cursor: cursor,
                summaryJson: summaryJson,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String kind,
                Value<String?> deckId = const Value.absent(),
                required String startedAt,
                Value<String?> finishedAt = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<int> targetCount = const Value.absent(),
                Value<int?> batchSize = const Value.absent(),
                Value<String> queueJson = const Value.absent(),
                Value<int> cursor = const Value.absent(),
                Value<String?> summaryJson = const Value.absent(),
                required String updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => StudySessionsCompanion.insert(
                id: id,
                kind: kind,
                deckId: deckId,
                startedAt: startedAt,
                finishedAt: finishedAt,
                status: status,
                targetCount: targetCount,
                batchSize: batchSize,
                queueJson: queueJson,
                cursor: cursor,
                summaryJson: summaryJson,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$StudySessionsTable, StudySessionRow>(table),
                  BaseReferences<
                    _$VocabularyDatabase,
                    $StudySessionsTable,
                    StudySessionRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$StudySessionsTableProcessedTableManager =
    ProcessedTableManager<
      _$VocabularyDatabase,
      $StudySessionsTable,
      StudySessionRow,
      $$StudySessionsTableFilterComposer,
      $$StudySessionsTableOrderingComposer,
      $$StudySessionsTableAnnotationComposer,
      $$StudySessionsTableCreateCompanionBuilder,
      $$StudySessionsTableUpdateCompanionBuilder,
      (
        StudySessionRow,
        BaseReferences<
          _$VocabularyDatabase,
          $StudySessionsTable,
          StudySessionRow
        >,
      ),
      StudySessionRow,
      PrefetchHooks Function()
    >;
typedef $$SettingsTableCreateCompanionBuilder = SettingsCompanion Function({
  required String key,
  required String value,
  required String updatedAt,
  Value<int> rowid,
});
typedef $$SettingsTableUpdateCompanionBuilder = SettingsCompanion Function({
  Value<String> key,
  Value<String> value,
  Value<String> updatedAt,
  Value<int> rowid,
});

class $$SettingsTableFilterComposer
    extends Composer<_$VocabularyDatabase, $SettingsTable> {
  $$SettingsTableFilterComposer({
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

class $$SettingsTableOrderingComposer
    extends Composer<_$VocabularyDatabase, $SettingsTable> {
  $$SettingsTableOrderingComposer({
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

class $$SettingsTableAnnotationComposer
    extends Composer<_$VocabularyDatabase, $SettingsTable> {
  $$SettingsTableAnnotationComposer({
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

class $$SettingsTableTableManager
    extends
        RootTableManager<
          _$VocabularyDatabase,
          $SettingsTable,
          SettingRow,
          $$SettingsTableFilterComposer,
          $$SettingsTableOrderingComposer,
          $$SettingsTableAnnotationComposer,
          $$SettingsTableCreateCompanionBuilder,
          $$SettingsTableUpdateCompanionBuilder,
          (
            SettingRow,
            BaseReferences<_$VocabularyDatabase, $SettingsTable, SettingRow>,
          ),
          SettingRow,
          PrefetchHooks Function()
        > {
  $$SettingsTableTableManager(_$VocabularyDatabase db, $SettingsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SettingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SettingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SettingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> key = const Value.absent(),
                Value<String> value = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SettingsCompanion(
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
              }) => SettingsCompanion.insert(
                key: key,
                value: value,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SettingsTable, SettingRow>(table),
                  BaseReferences<
                    _$VocabularyDatabase,
                    $SettingsTable,
                    SettingRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SettingsTableProcessedTableManager =
    ProcessedTableManager<
      _$VocabularyDatabase,
      $SettingsTable,
      SettingRow,
      $$SettingsTableFilterComposer,
      $$SettingsTableOrderingComposer,
      $$SettingsTableAnnotationComposer,
      $$SettingsTableCreateCompanionBuilder,
      $$SettingsTableUpdateCompanionBuilder,
      (
        SettingRow,
        BaseReferences<_$VocabularyDatabase, $SettingsTable, SettingRow>,
      ),
      SettingRow,
      PrefetchHooks Function()
    >;
typedef $$ImportsTableCreateCompanionBuilder = ImportsCompanion Function({
  required String id,
  required String deckId,
  required String fileName,
  required String format,
  required String importedAt,
  required int wordCount,
  required int skippedCount,
  Value<String?> warningsJson,
  Value<int> rowid,
});
typedef $$ImportsTableUpdateCompanionBuilder = ImportsCompanion Function({
  Value<String> id,
  Value<String> deckId,
  Value<String> fileName,
  Value<String> format,
  Value<String> importedAt,
  Value<int> wordCount,
  Value<int> skippedCount,
  Value<String?> warningsJson,
  Value<int> rowid,
});

class $$ImportsTableFilterComposer
    extends Composer<_$VocabularyDatabase, $ImportsTable> {
  $$ImportsTableFilterComposer({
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

  ColumnFilters<String> get deckId => $composableBuilder(
    column: $table.deckId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fileName => $composableBuilder(
    column: $table.fileName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get format => $composableBuilder(
    column: $table.format,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get importedAt => $composableBuilder(
    column: $table.importedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get wordCount => $composableBuilder(
    column: $table.wordCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get skippedCount => $composableBuilder(
    column: $table.skippedCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get warningsJson => $composableBuilder(
    column: $table.warningsJson,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ImportsTableOrderingComposer
    extends Composer<_$VocabularyDatabase, $ImportsTable> {
  $$ImportsTableOrderingComposer({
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

  ColumnOrderings<String> get deckId => $composableBuilder(
    column: $table.deckId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fileName => $composableBuilder(
    column: $table.fileName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get format => $composableBuilder(
    column: $table.format,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get importedAt => $composableBuilder(
    column: $table.importedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get wordCount => $composableBuilder(
    column: $table.wordCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get skippedCount => $composableBuilder(
    column: $table.skippedCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get warningsJson => $composableBuilder(
    column: $table.warningsJson,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ImportsTableAnnotationComposer
    extends Composer<_$VocabularyDatabase, $ImportsTable> {
  $$ImportsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get deckId =>
      $composableBuilder(column: $table.deckId, builder: (column) => column);

  GeneratedColumn<String> get fileName =>
      $composableBuilder(column: $table.fileName, builder: (column) => column);

  GeneratedColumn<String> get format =>
      $composableBuilder(column: $table.format, builder: (column) => column);

  GeneratedColumn<String> get importedAt => $composableBuilder(
    column: $table.importedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get wordCount =>
      $composableBuilder(column: $table.wordCount, builder: (column) => column);

  GeneratedColumn<int> get skippedCount => $composableBuilder(
    column: $table.skippedCount,
    builder: (column) => column,
  );

  GeneratedColumn<String> get warningsJson => $composableBuilder(
    column: $table.warningsJson,
    builder: (column) => column,
  );
}

class $$ImportsTableTableManager
    extends
        RootTableManager<
          _$VocabularyDatabase,
          $ImportsTable,
          ImportRow,
          $$ImportsTableFilterComposer,
          $$ImportsTableOrderingComposer,
          $$ImportsTableAnnotationComposer,
          $$ImportsTableCreateCompanionBuilder,
          $$ImportsTableUpdateCompanionBuilder,
          (
            ImportRow,
            BaseReferences<_$VocabularyDatabase, $ImportsTable, ImportRow>,
          ),
          ImportRow,
          PrefetchHooks Function()
        > {
  $$ImportsTableTableManager(_$VocabularyDatabase db, $ImportsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ImportsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ImportsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ImportsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> deckId = const Value.absent(),
                Value<String> fileName = const Value.absent(),
                Value<String> format = const Value.absent(),
                Value<String> importedAt = const Value.absent(),
                Value<int> wordCount = const Value.absent(),
                Value<int> skippedCount = const Value.absent(),
                Value<String?> warningsJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ImportsCompanion(
                id: id,
                deckId: deckId,
                fileName: fileName,
                format: format,
                importedAt: importedAt,
                wordCount: wordCount,
                skippedCount: skippedCount,
                warningsJson: warningsJson,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String deckId,
                required String fileName,
                required String format,
                required String importedAt,
                required int wordCount,
                required int skippedCount,
                Value<String?> warningsJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ImportsCompanion.insert(
                id: id,
                deckId: deckId,
                fileName: fileName,
                format: format,
                importedAt: importedAt,
                wordCount: wordCount,
                skippedCount: skippedCount,
                warningsJson: warningsJson,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ImportsTable, ImportRow>(table),
                  BaseReferences<
                    _$VocabularyDatabase,
                    $ImportsTable,
                    ImportRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ImportsTableProcessedTableManager =
    ProcessedTableManager<
      _$VocabularyDatabase,
      $ImportsTable,
      ImportRow,
      $$ImportsTableFilterComposer,
      $$ImportsTableOrderingComposer,
      $$ImportsTableAnnotationComposer,
      $$ImportsTableCreateCompanionBuilder,
      $$ImportsTableUpdateCompanionBuilder,
      (
        ImportRow,
        BaseReferences<_$VocabularyDatabase, $ImportsTable, ImportRow>,
      ),
      ImportRow,
      PrefetchHooks Function()
    >;

class $VocabularyDatabaseManager {
  final _$VocabularyDatabase _db;
  $VocabularyDatabaseManager(this._db);
  $$WordsTableTableManager get words =>
      $$WordsTableTableManager(_db, _db.words);
  $$SensesTableTableManager get senses =>
      $$SensesTableTableManager(_db, _db.senses);
  $$WordRelationsTableTableManager get wordRelations =>
      $$WordRelationsTableTableManager(_db, _db.wordRelations);
  $$DecksTableTableManager get decks =>
      $$DecksTableTableManager(_db, _db.decks);
  $$DeckWordsTableTableManager get deckWords =>
      $$DeckWordsTableTableManager(_db, _db.deckWords);
  $$WordProgressRowsTableTableManager get wordProgressRows =>
      $$WordProgressRowsTableTableManager(_db, _db.wordProgressRows);
  $$StudyEventsTableTableManager get studyEvents =>
      $$StudyEventsTableTableManager(_db, _db.studyEvents);
  $$StudySessionsTableTableManager get studySessions =>
      $$StudySessionsTableTableManager(_db, _db.studySessions);
  $$SettingsTableTableManager get settings =>
      $$SettingsTableTableManager(_db, _db.settings);
  $$ImportsTableTableManager get imports =>
      $$ImportsTableTableManager(_db, _db.imports);
}
