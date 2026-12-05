// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $PracticeAttemptsTable extends PracticeAttempts
    with TableInfo<$PracticeAttemptsTable, PracticeAttemptRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PracticeAttemptsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _modeMeta = const VerificationMeta('mode');
  @override
  late final GeneratedColumn<String> mode = GeneratedColumn<String>(
    'mode',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _paperIdMeta = const VerificationMeta(
    'paperId',
  );
  @override
  late final GeneratedColumn<String> paperId = GeneratedColumn<String>(
    'paper_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _unitIdMeta = const VerificationMeta('unitId');
  @override
  late final GeneratedColumn<String> unitId = GeneratedColumn<String>(
    'unit_id',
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
    requiredDuringInsert: true,
  );
  static const VerificationMeta _timerModeMeta = const VerificationMeta(
    'timerMode',
  );
  @override
  late final GeneratedColumn<String> timerMode = GeneratedColumn<String>(
    'timer_mode',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _timeLimitSecondsMeta = const VerificationMeta(
    'timeLimitSeconds',
  );
  @override
  late final GeneratedColumn<int> timeLimitSeconds = GeneratedColumn<int>(
    'time_limit_seconds',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _elapsedSecondsMeta = const VerificationMeta(
    'elapsedSeconds',
  );
  @override
  late final GeneratedColumn<int> elapsedSeconds = GeneratedColumn<int>(
    'elapsed_seconds',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _objectiveScoreMeta = const VerificationMeta(
    'objectiveScore',
  );
  @override
  late final GeneratedColumn<double> objectiveScore = GeneratedColumn<double>(
    'objective_score',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _objectiveMaxScoreMeta = const VerificationMeta(
    'objectiveMaxScore',
  );
  @override
  late final GeneratedColumn<double> objectiveMaxScore =
      GeneratedColumn<double>(
        'objective_max_score',
        aliasedName,
        false,
        type: DriftSqlType.double,
        requiredDuringInsert: false,
        defaultValue: const Constant(0.0),
      );
  static const VerificationMeta _subjectiveScoreMeta = const VerificationMeta(
    'subjectiveScore',
  );
  @override
  late final GeneratedColumn<double> subjectiveScore = GeneratedColumn<double>(
    'subjective_score',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _subjectiveMaxScoreMeta =
      const VerificationMeta('subjectiveMaxScore');
  @override
  late final GeneratedColumn<double> subjectiveMaxScore =
      GeneratedColumn<double>(
        'subjective_max_score',
        aliasedName,
        false,
        type: DriftSqlType.double,
        requiredDuringInsert: false,
        defaultValue: const Constant(0.0),
      );
  static const VerificationMeta _totalObjectiveCountMeta =
      const VerificationMeta('totalObjectiveCount');
  @override
  late final GeneratedColumn<int> totalObjectiveCount = GeneratedColumn<int>(
    'total_objective_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _correctObjectiveCountMeta =
      const VerificationMeta('correctObjectiveCount');
  @override
  late final GeneratedColumn<int> correctObjectiveCount = GeneratedColumn<int>(
    'correct_objective_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _startedAtMeta = const VerificationMeta(
    'startedAt',
  );
  @override
  late final GeneratedColumn<int> startedAt = GeneratedColumn<int>(
    'started_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _submittedAtMeta = const VerificationMeta(
    'submittedAt',
  );
  @override
  late final GeneratedColumn<int> submittedAt = GeneratedColumn<int>(
    'submitted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    mode,
    paperId,
    unitId,
    status,
    timerMode,
    timeLimitSeconds,
    elapsedSeconds,
    objectiveScore,
    objectiveMaxScore,
    subjectiveScore,
    subjectiveMaxScore,
    totalObjectiveCount,
    correctObjectiveCount,
    startedAt,
    updatedAt,
    submittedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'practice_attempts';
  @override
  VerificationContext validateIntegrity(
    Insertable<PracticeAttemptRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('mode')) {
      context.handle(
        _modeMeta,
        mode.isAcceptableOrUnknown(data['mode']!, _modeMeta),
      );
    } else if (isInserting) {
      context.missing(_modeMeta);
    }
    if (data.containsKey('paper_id')) {
      context.handle(
        _paperIdMeta,
        paperId.isAcceptableOrUnknown(data['paper_id']!, _paperIdMeta),
      );
    } else if (isInserting) {
      context.missing(_paperIdMeta);
    }
    if (data.containsKey('unit_id')) {
      context.handle(
        _unitIdMeta,
        unitId.isAcceptableOrUnknown(data['unit_id']!, _unitIdMeta),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('timer_mode')) {
      context.handle(
        _timerModeMeta,
        timerMode.isAcceptableOrUnknown(data['timer_mode']!, _timerModeMeta),
      );
    } else if (isInserting) {
      context.missing(_timerModeMeta);
    }
    if (data.containsKey('time_limit_seconds')) {
      context.handle(
        _timeLimitSecondsMeta,
        timeLimitSeconds.isAcceptableOrUnknown(
          data['time_limit_seconds']!,
          _timeLimitSecondsMeta,
        ),
      );
    }
    if (data.containsKey('elapsed_seconds')) {
      context.handle(
        _elapsedSecondsMeta,
        elapsedSeconds.isAcceptableOrUnknown(
          data['elapsed_seconds']!,
          _elapsedSecondsMeta,
        ),
      );
    }
    if (data.containsKey('objective_score')) {
      context.handle(
        _objectiveScoreMeta,
        objectiveScore.isAcceptableOrUnknown(
          data['objective_score']!,
          _objectiveScoreMeta,
        ),
      );
    }
    if (data.containsKey('objective_max_score')) {
      context.handle(
        _objectiveMaxScoreMeta,
        objectiveMaxScore.isAcceptableOrUnknown(
          data['objective_max_score']!,
          _objectiveMaxScoreMeta,
        ),
      );
    }
    if (data.containsKey('subjective_score')) {
      context.handle(
        _subjectiveScoreMeta,
        subjectiveScore.isAcceptableOrUnknown(
          data['subjective_score']!,
          _subjectiveScoreMeta,
        ),
      );
    }
    if (data.containsKey('subjective_max_score')) {
      context.handle(
        _subjectiveMaxScoreMeta,
        subjectiveMaxScore.isAcceptableOrUnknown(
          data['subjective_max_score']!,
          _subjectiveMaxScoreMeta,
        ),
      );
    }
    if (data.containsKey('total_objective_count')) {
      context.handle(
        _totalObjectiveCountMeta,
        totalObjectiveCount.isAcceptableOrUnknown(
          data['total_objective_count']!,
          _totalObjectiveCountMeta,
        ),
      );
    }
    if (data.containsKey('correct_objective_count')) {
      context.handle(
        _correctObjectiveCountMeta,
        correctObjectiveCount.isAcceptableOrUnknown(
          data['correct_objective_count']!,
          _correctObjectiveCountMeta,
        ),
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
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('submitted_at')) {
      context.handle(
        _submittedAtMeta,
        submittedAt.isAcceptableOrUnknown(
          data['submitted_at']!,
          _submittedAtMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PracticeAttemptRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PracticeAttemptRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      mode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mode'],
      )!,
      paperId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}paper_id'],
      )!,
      unitId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}unit_id'],
      ),
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      timerMode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}timer_mode'],
      )!,
      timeLimitSeconds: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}time_limit_seconds'],
      ),
      elapsedSeconds: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}elapsed_seconds'],
      )!,
      objectiveScore: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}objective_score'],
      ),
      objectiveMaxScore: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}objective_max_score'],
      )!,
      subjectiveScore: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}subjective_score'],
      ),
      subjectiveMaxScore: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}subjective_max_score'],
      )!,
      totalObjectiveCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}total_objective_count'],
      )!,
      correctObjectiveCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}correct_objective_count'],
      )!,
      startedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}started_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      submittedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}submitted_at'],
      ),
    );
  }

  @override
  $PracticeAttemptsTable createAlias(String alias) {
    return $PracticeAttemptsTable(attachedDatabase, alias);
  }
}

class PracticeAttemptRow extends DataClass
    implements Insertable<PracticeAttemptRow> {
  final int id;
  final String mode;
  final String paperId;
  final String? unitId;
  final String status;
  final String timerMode;
  final int? timeLimitSeconds;
  final int elapsedSeconds;
  final double? objectiveScore;
  final double objectiveMaxScore;
  final double? subjectiveScore;
  final double subjectiveMaxScore;
  final int totalObjectiveCount;
  final int correctObjectiveCount;
  final int startedAt;
  final int updatedAt;
  final int? submittedAt;
  const PracticeAttemptRow({
    required this.id,
    required this.mode,
    required this.paperId,
    this.unitId,
    required this.status,
    required this.timerMode,
    this.timeLimitSeconds,
    required this.elapsedSeconds,
    this.objectiveScore,
    required this.objectiveMaxScore,
    this.subjectiveScore,
    required this.subjectiveMaxScore,
    required this.totalObjectiveCount,
    required this.correctObjectiveCount,
    required this.startedAt,
    required this.updatedAt,
    this.submittedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['mode'] = Variable<String>(mode);
    map['paper_id'] = Variable<String>(paperId);
    if (!nullToAbsent || unitId != null) {
      map['unit_id'] = Variable<String>(unitId);
    }
    map['status'] = Variable<String>(status);
    map['timer_mode'] = Variable<String>(timerMode);
    if (!nullToAbsent || timeLimitSeconds != null) {
      map['time_limit_seconds'] = Variable<int>(timeLimitSeconds);
    }
    map['elapsed_seconds'] = Variable<int>(elapsedSeconds);
    if (!nullToAbsent || objectiveScore != null) {
      map['objective_score'] = Variable<double>(objectiveScore);
    }
    map['objective_max_score'] = Variable<double>(objectiveMaxScore);
    if (!nullToAbsent || subjectiveScore != null) {
      map['subjective_score'] = Variable<double>(subjectiveScore);
    }
    map['subjective_max_score'] = Variable<double>(subjectiveMaxScore);
    map['total_objective_count'] = Variable<int>(totalObjectiveCount);
    map['correct_objective_count'] = Variable<int>(correctObjectiveCount);
    map['started_at'] = Variable<int>(startedAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || submittedAt != null) {
      map['submitted_at'] = Variable<int>(submittedAt);
    }
    return map;
  }

  PracticeAttemptsCompanion toCompanion(bool nullToAbsent) {
    return PracticeAttemptsCompanion(
      id: Value(id),
      mode: Value(mode),
      paperId: Value(paperId),
      unitId: unitId == null && nullToAbsent
          ? const Value.absent()
          : Value(unitId),
      status: Value(status),
      timerMode: Value(timerMode),
      timeLimitSeconds: timeLimitSeconds == null && nullToAbsent
          ? const Value.absent()
          : Value(timeLimitSeconds),
      elapsedSeconds: Value(elapsedSeconds),
      objectiveScore: objectiveScore == null && nullToAbsent
          ? const Value.absent()
          : Value(objectiveScore),
      objectiveMaxScore: Value(objectiveMaxScore),
      subjectiveScore: subjectiveScore == null && nullToAbsent
          ? const Value.absent()
          : Value(subjectiveScore),
      subjectiveMaxScore: Value(subjectiveMaxScore),
      totalObjectiveCount: Value(totalObjectiveCount),
      correctObjectiveCount: Value(correctObjectiveCount),
      startedAt: Value(startedAt),
      updatedAt: Value(updatedAt),
      submittedAt: submittedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(submittedAt),
    );
  }

  factory PracticeAttemptRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PracticeAttemptRow(
      id: serializer.fromJson<int>(json['id']),
      mode: serializer.fromJson<String>(json['mode']),
      paperId: serializer.fromJson<String>(json['paperId']),
      unitId: serializer.fromJson<String?>(json['unitId']),
      status: serializer.fromJson<String>(json['status']),
      timerMode: serializer.fromJson<String>(json['timerMode']),
      timeLimitSeconds: serializer.fromJson<int?>(json['timeLimitSeconds']),
      elapsedSeconds: serializer.fromJson<int>(json['elapsedSeconds']),
      objectiveScore: serializer.fromJson<double?>(json['objectiveScore']),
      objectiveMaxScore: serializer.fromJson<double>(json['objectiveMaxScore']),
      subjectiveScore: serializer.fromJson<double?>(json['subjectiveScore']),
      subjectiveMaxScore: serializer.fromJson<double>(
        json['subjectiveMaxScore'],
      ),
      totalObjectiveCount: serializer.fromJson<int>(
        json['totalObjectiveCount'],
      ),
      correctObjectiveCount: serializer.fromJson<int>(
        json['correctObjectiveCount'],
      ),
      startedAt: serializer.fromJson<int>(json['startedAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      submittedAt: serializer.fromJson<int?>(json['submittedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'mode': serializer.toJson<String>(mode),
      'paperId': serializer.toJson<String>(paperId),
      'unitId': serializer.toJson<String?>(unitId),
      'status': serializer.toJson<String>(status),
      'timerMode': serializer.toJson<String>(timerMode),
      'timeLimitSeconds': serializer.toJson<int?>(timeLimitSeconds),
      'elapsedSeconds': serializer.toJson<int>(elapsedSeconds),
      'objectiveScore': serializer.toJson<double?>(objectiveScore),
      'objectiveMaxScore': serializer.toJson<double>(objectiveMaxScore),
      'subjectiveScore': serializer.toJson<double?>(subjectiveScore),
      'subjectiveMaxScore': serializer.toJson<double>(subjectiveMaxScore),
      'totalObjectiveCount': serializer.toJson<int>(totalObjectiveCount),
      'correctObjectiveCount': serializer.toJson<int>(correctObjectiveCount),
      'startedAt': serializer.toJson<int>(startedAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'submittedAt': serializer.toJson<int?>(submittedAt),
    };
  }

  PracticeAttemptRow copyWith({
    int? id,
    String? mode,
    String? paperId,
    Value<String?> unitId = const Value.absent(),
    String? status,
    String? timerMode,
    Value<int?> timeLimitSeconds = const Value.absent(),
    int? elapsedSeconds,
    Value<double?> objectiveScore = const Value.absent(),
    double? objectiveMaxScore,
    Value<double?> subjectiveScore = const Value.absent(),
    double? subjectiveMaxScore,
    int? totalObjectiveCount,
    int? correctObjectiveCount,
    int? startedAt,
    int? updatedAt,
    Value<int?> submittedAt = const Value.absent(),
  }) => PracticeAttemptRow(
    id: id ?? this.id,
    mode: mode ?? this.mode,
    paperId: paperId ?? this.paperId,
    unitId: unitId.present ? unitId.value : this.unitId,
    status: status ?? this.status,
    timerMode: timerMode ?? this.timerMode,
    timeLimitSeconds: timeLimitSeconds.present
        ? timeLimitSeconds.value
        : this.timeLimitSeconds,
    elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
    objectiveScore: objectiveScore.present
        ? objectiveScore.value
        : this.objectiveScore,
    objectiveMaxScore: objectiveMaxScore ?? this.objectiveMaxScore,
    subjectiveScore: subjectiveScore.present
        ? subjectiveScore.value
        : this.subjectiveScore,
    subjectiveMaxScore: subjectiveMaxScore ?? this.subjectiveMaxScore,
    totalObjectiveCount: totalObjectiveCount ?? this.totalObjectiveCount,
    correctObjectiveCount: correctObjectiveCount ?? this.correctObjectiveCount,
    startedAt: startedAt ?? this.startedAt,
    updatedAt: updatedAt ?? this.updatedAt,
    submittedAt: submittedAt.present ? submittedAt.value : this.submittedAt,
  );
  PracticeAttemptRow copyWithCompanion(PracticeAttemptsCompanion data) {
    return PracticeAttemptRow(
      id: data.id.present ? data.id.value : this.id,
      mode: data.mode.present ? data.mode.value : this.mode,
      paperId: data.paperId.present ? data.paperId.value : this.paperId,
      unitId: data.unitId.present ? data.unitId.value : this.unitId,
      status: data.status.present ? data.status.value : this.status,
      timerMode: data.timerMode.present ? data.timerMode.value : this.timerMode,
      timeLimitSeconds: data.timeLimitSeconds.present
          ? data.timeLimitSeconds.value
          : this.timeLimitSeconds,
      elapsedSeconds: data.elapsedSeconds.present
          ? data.elapsedSeconds.value
          : this.elapsedSeconds,
      objectiveScore: data.objectiveScore.present
          ? data.objectiveScore.value
          : this.objectiveScore,
      objectiveMaxScore: data.objectiveMaxScore.present
          ? data.objectiveMaxScore.value
          : this.objectiveMaxScore,
      subjectiveScore: data.subjectiveScore.present
          ? data.subjectiveScore.value
          : this.subjectiveScore,
      subjectiveMaxScore: data.subjectiveMaxScore.present
          ? data.subjectiveMaxScore.value
          : this.subjectiveMaxScore,
      totalObjectiveCount: data.totalObjectiveCount.present
          ? data.totalObjectiveCount.value
          : this.totalObjectiveCount,
      correctObjectiveCount: data.correctObjectiveCount.present
          ? data.correctObjectiveCount.value
          : this.correctObjectiveCount,
      startedAt: data.startedAt.present ? data.startedAt.value : this.startedAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      submittedAt: data.submittedAt.present
          ? data.submittedAt.value
          : this.submittedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PracticeAttemptRow(')
          ..write('id: $id, ')
          ..write('mode: $mode, ')
          ..write('paperId: $paperId, ')
          ..write('unitId: $unitId, ')
          ..write('status: $status, ')
          ..write('timerMode: $timerMode, ')
          ..write('timeLimitSeconds: $timeLimitSeconds, ')
          ..write('elapsedSeconds: $elapsedSeconds, ')
          ..write('objectiveScore: $objectiveScore, ')
          ..write('objectiveMaxScore: $objectiveMaxScore, ')
          ..write('subjectiveScore: $subjectiveScore, ')
          ..write('subjectiveMaxScore: $subjectiveMaxScore, ')
          ..write('totalObjectiveCount: $totalObjectiveCount, ')
          ..write('correctObjectiveCount: $correctObjectiveCount, ')
          ..write('startedAt: $startedAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('submittedAt: $submittedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    mode,
    paperId,
    unitId,
    status,
    timerMode,
    timeLimitSeconds,
    elapsedSeconds,
    objectiveScore,
    objectiveMaxScore,
    subjectiveScore,
    subjectiveMaxScore,
    totalObjectiveCount,
    correctObjectiveCount,
    startedAt,
    updatedAt,
    submittedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PracticeAttemptRow &&
          other.id == this.id &&
          other.mode == this.mode &&
          other.paperId == this.paperId &&
          other.unitId == this.unitId &&
          other.status == this.status &&
          other.timerMode == this.timerMode &&
          other.timeLimitSeconds == this.timeLimitSeconds &&
          other.elapsedSeconds == this.elapsedSeconds &&
          other.objectiveScore == this.objectiveScore &&
          other.objectiveMaxScore == this.objectiveMaxScore &&
          other.subjectiveScore == this.subjectiveScore &&
          other.subjectiveMaxScore == this.subjectiveMaxScore &&
          other.totalObjectiveCount == this.totalObjectiveCount &&
          other.correctObjectiveCount == this.correctObjectiveCount &&
          other.startedAt == this.startedAt &&
          other.updatedAt == this.updatedAt &&
          other.submittedAt == this.submittedAt);
}

class PracticeAttemptsCompanion extends UpdateCompanion<PracticeAttemptRow> {
  final Value<int> id;
  final Value<String> mode;
  final Value<String> paperId;
  final Value<String?> unitId;
  final Value<String> status;
  final Value<String> timerMode;
  final Value<int?> timeLimitSeconds;
  final Value<int> elapsedSeconds;
  final Value<double?> objectiveScore;
  final Value<double> objectiveMaxScore;
  final Value<double?> subjectiveScore;
  final Value<double> subjectiveMaxScore;
  final Value<int> totalObjectiveCount;
  final Value<int> correctObjectiveCount;
  final Value<int> startedAt;
  final Value<int> updatedAt;
  final Value<int?> submittedAt;
  const PracticeAttemptsCompanion({
    this.id = const Value.absent(),
    this.mode = const Value.absent(),
    this.paperId = const Value.absent(),
    this.unitId = const Value.absent(),
    this.status = const Value.absent(),
    this.timerMode = const Value.absent(),
    this.timeLimitSeconds = const Value.absent(),
    this.elapsedSeconds = const Value.absent(),
    this.objectiveScore = const Value.absent(),
    this.objectiveMaxScore = const Value.absent(),
    this.subjectiveScore = const Value.absent(),
    this.subjectiveMaxScore = const Value.absent(),
    this.totalObjectiveCount = const Value.absent(),
    this.correctObjectiveCount = const Value.absent(),
    this.startedAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.submittedAt = const Value.absent(),
  });
  PracticeAttemptsCompanion.insert({
    this.id = const Value.absent(),
    required String mode,
    required String paperId,
    this.unitId = const Value.absent(),
    required String status,
    required String timerMode,
    this.timeLimitSeconds = const Value.absent(),
    this.elapsedSeconds = const Value.absent(),
    this.objectiveScore = const Value.absent(),
    this.objectiveMaxScore = const Value.absent(),
    this.subjectiveScore = const Value.absent(),
    this.subjectiveMaxScore = const Value.absent(),
    this.totalObjectiveCount = const Value.absent(),
    this.correctObjectiveCount = const Value.absent(),
    required int startedAt,
    required int updatedAt,
    this.submittedAt = const Value.absent(),
  }) : mode = Value(mode),
       paperId = Value(paperId),
       status = Value(status),
       timerMode = Value(timerMode),
       startedAt = Value(startedAt),
       updatedAt = Value(updatedAt);
  static Insertable<PracticeAttemptRow> custom({
    Expression<int>? id,
    Expression<String>? mode,
    Expression<String>? paperId,
    Expression<String>? unitId,
    Expression<String>? status,
    Expression<String>? timerMode,
    Expression<int>? timeLimitSeconds,
    Expression<int>? elapsedSeconds,
    Expression<double>? objectiveScore,
    Expression<double>? objectiveMaxScore,
    Expression<double>? subjectiveScore,
    Expression<double>? subjectiveMaxScore,
    Expression<int>? totalObjectiveCount,
    Expression<int>? correctObjectiveCount,
    Expression<int>? startedAt,
    Expression<int>? updatedAt,
    Expression<int>? submittedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (mode != null) 'mode': mode,
      if (paperId != null) 'paper_id': paperId,
      if (unitId != null) 'unit_id': unitId,
      if (status != null) 'status': status,
      if (timerMode != null) 'timer_mode': timerMode,
      if (timeLimitSeconds != null) 'time_limit_seconds': timeLimitSeconds,
      if (elapsedSeconds != null) 'elapsed_seconds': elapsedSeconds,
      if (objectiveScore != null) 'objective_score': objectiveScore,
      if (objectiveMaxScore != null) 'objective_max_score': objectiveMaxScore,
      if (subjectiveScore != null) 'subjective_score': subjectiveScore,
      if (subjectiveMaxScore != null)
        'subjective_max_score': subjectiveMaxScore,
      if (totalObjectiveCount != null)
        'total_objective_count': totalObjectiveCount,
      if (correctObjectiveCount != null)
        'correct_objective_count': correctObjectiveCount,
      if (startedAt != null) 'started_at': startedAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (submittedAt != null) 'submitted_at': submittedAt,
    });
  }

  PracticeAttemptsCompanion copyWith({
    Value<int>? id,
    Value<String>? mode,
    Value<String>? paperId,
    Value<String?>? unitId,
    Value<String>? status,
    Value<String>? timerMode,
    Value<int?>? timeLimitSeconds,
    Value<int>? elapsedSeconds,
    Value<double?>? objectiveScore,
    Value<double>? objectiveMaxScore,
    Value<double?>? subjectiveScore,
    Value<double>? subjectiveMaxScore,
    Value<int>? totalObjectiveCount,
    Value<int>? correctObjectiveCount,
    Value<int>? startedAt,
    Value<int>? updatedAt,
    Value<int?>? submittedAt,
  }) {
    return PracticeAttemptsCompanion(
      id: id ?? this.id,
      mode: mode ?? this.mode,
      paperId: paperId ?? this.paperId,
      unitId: unitId ?? this.unitId,
      status: status ?? this.status,
      timerMode: timerMode ?? this.timerMode,
      timeLimitSeconds: timeLimitSeconds ?? this.timeLimitSeconds,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      objectiveScore: objectiveScore ?? this.objectiveScore,
      objectiveMaxScore: objectiveMaxScore ?? this.objectiveMaxScore,
      subjectiveScore: subjectiveScore ?? this.subjectiveScore,
      subjectiveMaxScore: subjectiveMaxScore ?? this.subjectiveMaxScore,
      totalObjectiveCount: totalObjectiveCount ?? this.totalObjectiveCount,
      correctObjectiveCount:
          correctObjectiveCount ?? this.correctObjectiveCount,
      startedAt: startedAt ?? this.startedAt,
      updatedAt: updatedAt ?? this.updatedAt,
      submittedAt: submittedAt ?? this.submittedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (mode.present) {
      map['mode'] = Variable<String>(mode.value);
    }
    if (paperId.present) {
      map['paper_id'] = Variable<String>(paperId.value);
    }
    if (unitId.present) {
      map['unit_id'] = Variable<String>(unitId.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (timerMode.present) {
      map['timer_mode'] = Variable<String>(timerMode.value);
    }
    if (timeLimitSeconds.present) {
      map['time_limit_seconds'] = Variable<int>(timeLimitSeconds.value);
    }
    if (elapsedSeconds.present) {
      map['elapsed_seconds'] = Variable<int>(elapsedSeconds.value);
    }
    if (objectiveScore.present) {
      map['objective_score'] = Variable<double>(objectiveScore.value);
    }
    if (objectiveMaxScore.present) {
      map['objective_max_score'] = Variable<double>(objectiveMaxScore.value);
    }
    if (subjectiveScore.present) {
      map['subjective_score'] = Variable<double>(subjectiveScore.value);
    }
    if (subjectiveMaxScore.present) {
      map['subjective_max_score'] = Variable<double>(subjectiveMaxScore.value);
    }
    if (totalObjectiveCount.present) {
      map['total_objective_count'] = Variable<int>(totalObjectiveCount.value);
    }
    if (correctObjectiveCount.present) {
      map['correct_objective_count'] = Variable<int>(
        correctObjectiveCount.value,
      );
    }
    if (startedAt.present) {
      map['started_at'] = Variable<int>(startedAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (submittedAt.present) {
      map['submitted_at'] = Variable<int>(submittedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PracticeAttemptsCompanion(')
          ..write('id: $id, ')
          ..write('mode: $mode, ')
          ..write('paperId: $paperId, ')
          ..write('unitId: $unitId, ')
          ..write('status: $status, ')
          ..write('timerMode: $timerMode, ')
          ..write('timeLimitSeconds: $timeLimitSeconds, ')
          ..write('elapsedSeconds: $elapsedSeconds, ')
          ..write('objectiveScore: $objectiveScore, ')
          ..write('objectiveMaxScore: $objectiveMaxScore, ')
          ..write('subjectiveScore: $subjectiveScore, ')
          ..write('subjectiveMaxScore: $subjectiveMaxScore, ')
          ..write('totalObjectiveCount: $totalObjectiveCount, ')
          ..write('correctObjectiveCount: $correctObjectiveCount, ')
          ..write('startedAt: $startedAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('submittedAt: $submittedAt')
          ..write(')'))
        .toString();
  }
}

class $AttemptAnswersTable extends AttemptAnswers
    with TableInfo<$AttemptAnswersTable, AttemptAnswerRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AttemptAnswersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _attemptIdMeta = const VerificationMeta(
    'attemptId',
  );
  @override
  late final GeneratedColumn<int> attemptId = GeneratedColumn<int>(
    'attempt_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES practice_attempts (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _questionKeyMeta = const VerificationMeta(
    'questionKey',
  );
  @override
  late final GeneratedColumn<String> questionKey = GeneratedColumn<String>(
    'question_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _unitIdMeta = const VerificationMeta('unitId');
  @override
  late final GeneratedColumn<String> unitId = GeneratedColumn<String>(
    'unit_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _answerTextMeta = const VerificationMeta(
    'answerText',
  );
  @override
  late final GeneratedColumn<String> answerText = GeneratedColumn<String>(
    'answer_text',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _isFlaggedMeta = const VerificationMeta(
    'isFlagged',
  );
  @override
  late final GeneratedColumn<bool> isFlagged = GeneratedColumn<bool>(
    'is_flagged',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_flagged" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _isCorrectMeta = const VerificationMeta(
    'isCorrect',
  );
  @override
  late final GeneratedColumn<bool> isCorrect = GeneratedColumn<bool>(
    'is_correct',
    aliasedName,
    true,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_correct" IN (0, 1))',
    ),
  );
  static const VerificationMeta _awardedScoreMeta = const VerificationMeta(
    'awardedScore',
  );
  @override
  late final GeneratedColumn<double> awardedScore = GeneratedColumn<double>(
    'awarded_score',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _scoreSourceMeta = const VerificationMeta(
    'scoreSource',
  );
  @override
  late final GeneratedColumn<String> scoreSource = GeneratedColumn<String>(
    'score_source',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    attemptId,
    questionKey,
    unitId,
    answerText,
    isFlagged,
    isCorrect,
    awardedScore,
    scoreSource,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'attempt_answers';
  @override
  VerificationContext validateIntegrity(
    Insertable<AttemptAnswerRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('attempt_id')) {
      context.handle(
        _attemptIdMeta,
        attemptId.isAcceptableOrUnknown(data['attempt_id']!, _attemptIdMeta),
      );
    } else if (isInserting) {
      context.missing(_attemptIdMeta);
    }
    if (data.containsKey('question_key')) {
      context.handle(
        _questionKeyMeta,
        questionKey.isAcceptableOrUnknown(
          data['question_key']!,
          _questionKeyMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_questionKeyMeta);
    }
    if (data.containsKey('unit_id')) {
      context.handle(
        _unitIdMeta,
        unitId.isAcceptableOrUnknown(data['unit_id']!, _unitIdMeta),
      );
    } else if (isInserting) {
      context.missing(_unitIdMeta);
    }
    if (data.containsKey('answer_text')) {
      context.handle(
        _answerTextMeta,
        answerText.isAcceptableOrUnknown(data['answer_text']!, _answerTextMeta),
      );
    }
    if (data.containsKey('is_flagged')) {
      context.handle(
        _isFlaggedMeta,
        isFlagged.isAcceptableOrUnknown(data['is_flagged']!, _isFlaggedMeta),
      );
    }
    if (data.containsKey('is_correct')) {
      context.handle(
        _isCorrectMeta,
        isCorrect.isAcceptableOrUnknown(data['is_correct']!, _isCorrectMeta),
      );
    }
    if (data.containsKey('awarded_score')) {
      context.handle(
        _awardedScoreMeta,
        awardedScore.isAcceptableOrUnknown(
          data['awarded_score']!,
          _awardedScoreMeta,
        ),
      );
    }
    if (data.containsKey('score_source')) {
      context.handle(
        _scoreSourceMeta,
        scoreSource.isAcceptableOrUnknown(
          data['score_source']!,
          _scoreSourceMeta,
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
  Set<GeneratedColumn> get $primaryKey => {attemptId, questionKey};
  @override
  AttemptAnswerRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AttemptAnswerRow(
      attemptId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}attempt_id'],
      )!,
      questionKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}question_key'],
      )!,
      unitId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}unit_id'],
      )!,
      answerText: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}answer_text'],
      )!,
      isFlagged: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_flagged'],
      )!,
      isCorrect: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_correct'],
      ),
      awardedScore: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}awarded_score'],
      ),
      scoreSource: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}score_source'],
      ),
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $AttemptAnswersTable createAlias(String alias) {
    return $AttemptAnswersTable(attachedDatabase, alias);
  }
}

class AttemptAnswerRow extends DataClass
    implements Insertable<AttemptAnswerRow> {
  final int attemptId;
  final String questionKey;
  final String unitId;
  final String answerText;
  final bool isFlagged;
  final bool? isCorrect;
  final double? awardedScore;
  final String? scoreSource;
  final int updatedAt;
  const AttemptAnswerRow({
    required this.attemptId,
    required this.questionKey,
    required this.unitId,
    required this.answerText,
    required this.isFlagged,
    this.isCorrect,
    this.awardedScore,
    this.scoreSource,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['attempt_id'] = Variable<int>(attemptId);
    map['question_key'] = Variable<String>(questionKey);
    map['unit_id'] = Variable<String>(unitId);
    map['answer_text'] = Variable<String>(answerText);
    map['is_flagged'] = Variable<bool>(isFlagged);
    if (!nullToAbsent || isCorrect != null) {
      map['is_correct'] = Variable<bool>(isCorrect);
    }
    if (!nullToAbsent || awardedScore != null) {
      map['awarded_score'] = Variable<double>(awardedScore);
    }
    if (!nullToAbsent || scoreSource != null) {
      map['score_source'] = Variable<String>(scoreSource);
    }
    map['updated_at'] = Variable<int>(updatedAt);
    return map;
  }

  AttemptAnswersCompanion toCompanion(bool nullToAbsent) {
    return AttemptAnswersCompanion(
      attemptId: Value(attemptId),
      questionKey: Value(questionKey),
      unitId: Value(unitId),
      answerText: Value(answerText),
      isFlagged: Value(isFlagged),
      isCorrect: isCorrect == null && nullToAbsent
          ? const Value.absent()
          : Value(isCorrect),
      awardedScore: awardedScore == null && nullToAbsent
          ? const Value.absent()
          : Value(awardedScore),
      scoreSource: scoreSource == null && nullToAbsent
          ? const Value.absent()
          : Value(scoreSource),
      updatedAt: Value(updatedAt),
    );
  }

  factory AttemptAnswerRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AttemptAnswerRow(
      attemptId: serializer.fromJson<int>(json['attemptId']),
      questionKey: serializer.fromJson<String>(json['questionKey']),
      unitId: serializer.fromJson<String>(json['unitId']),
      answerText: serializer.fromJson<String>(json['answerText']),
      isFlagged: serializer.fromJson<bool>(json['isFlagged']),
      isCorrect: serializer.fromJson<bool?>(json['isCorrect']),
      awardedScore: serializer.fromJson<double?>(json['awardedScore']),
      scoreSource: serializer.fromJson<String?>(json['scoreSource']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'attemptId': serializer.toJson<int>(attemptId),
      'questionKey': serializer.toJson<String>(questionKey),
      'unitId': serializer.toJson<String>(unitId),
      'answerText': serializer.toJson<String>(answerText),
      'isFlagged': serializer.toJson<bool>(isFlagged),
      'isCorrect': serializer.toJson<bool?>(isCorrect),
      'awardedScore': serializer.toJson<double?>(awardedScore),
      'scoreSource': serializer.toJson<String?>(scoreSource),
      'updatedAt': serializer.toJson<int>(updatedAt),
    };
  }

  AttemptAnswerRow copyWith({
    int? attemptId,
    String? questionKey,
    String? unitId,
    String? answerText,
    bool? isFlagged,
    Value<bool?> isCorrect = const Value.absent(),
    Value<double?> awardedScore = const Value.absent(),
    Value<String?> scoreSource = const Value.absent(),
    int? updatedAt,
  }) => AttemptAnswerRow(
    attemptId: attemptId ?? this.attemptId,
    questionKey: questionKey ?? this.questionKey,
    unitId: unitId ?? this.unitId,
    answerText: answerText ?? this.answerText,
    isFlagged: isFlagged ?? this.isFlagged,
    isCorrect: isCorrect.present ? isCorrect.value : this.isCorrect,
    awardedScore: awardedScore.present ? awardedScore.value : this.awardedScore,
    scoreSource: scoreSource.present ? scoreSource.value : this.scoreSource,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  AttemptAnswerRow copyWithCompanion(AttemptAnswersCompanion data) {
    return AttemptAnswerRow(
      attemptId: data.attemptId.present ? data.attemptId.value : this.attemptId,
      questionKey: data.questionKey.present
          ? data.questionKey.value
          : this.questionKey,
      unitId: data.unitId.present ? data.unitId.value : this.unitId,
      answerText: data.answerText.present
          ? data.answerText.value
          : this.answerText,
      isFlagged: data.isFlagged.present ? data.isFlagged.value : this.isFlagged,
      isCorrect: data.isCorrect.present ? data.isCorrect.value : this.isCorrect,
      awardedScore: data.awardedScore.present
          ? data.awardedScore.value
          : this.awardedScore,
      scoreSource: data.scoreSource.present
          ? data.scoreSource.value
          : this.scoreSource,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AttemptAnswerRow(')
          ..write('attemptId: $attemptId, ')
          ..write('questionKey: $questionKey, ')
          ..write('unitId: $unitId, ')
          ..write('answerText: $answerText, ')
          ..write('isFlagged: $isFlagged, ')
          ..write('isCorrect: $isCorrect, ')
          ..write('awardedScore: $awardedScore, ')
          ..write('scoreSource: $scoreSource, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    attemptId,
    questionKey,
    unitId,
    answerText,
    isFlagged,
    isCorrect,
    awardedScore,
    scoreSource,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AttemptAnswerRow &&
          other.attemptId == this.attemptId &&
          other.questionKey == this.questionKey &&
          other.unitId == this.unitId &&
          other.answerText == this.answerText &&
          other.isFlagged == this.isFlagged &&
          other.isCorrect == this.isCorrect &&
          other.awardedScore == this.awardedScore &&
          other.scoreSource == this.scoreSource &&
          other.updatedAt == this.updatedAt);
}

class AttemptAnswersCompanion extends UpdateCompanion<AttemptAnswerRow> {
  final Value<int> attemptId;
  final Value<String> questionKey;
  final Value<String> unitId;
  final Value<String> answerText;
  final Value<bool> isFlagged;
  final Value<bool?> isCorrect;
  final Value<double?> awardedScore;
  final Value<String?> scoreSource;
  final Value<int> updatedAt;
  final Value<int> rowid;
  const AttemptAnswersCompanion({
    this.attemptId = const Value.absent(),
    this.questionKey = const Value.absent(),
    this.unitId = const Value.absent(),
    this.answerText = const Value.absent(),
    this.isFlagged = const Value.absent(),
    this.isCorrect = const Value.absent(),
    this.awardedScore = const Value.absent(),
    this.scoreSource = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AttemptAnswersCompanion.insert({
    required int attemptId,
    required String questionKey,
    required String unitId,
    this.answerText = const Value.absent(),
    this.isFlagged = const Value.absent(),
    this.isCorrect = const Value.absent(),
    this.awardedScore = const Value.absent(),
    this.scoreSource = const Value.absent(),
    required int updatedAt,
    this.rowid = const Value.absent(),
  }) : attemptId = Value(attemptId),
       questionKey = Value(questionKey),
       unitId = Value(unitId),
       updatedAt = Value(updatedAt);
  static Insertable<AttemptAnswerRow> custom({
    Expression<int>? attemptId,
    Expression<String>? questionKey,
    Expression<String>? unitId,
    Expression<String>? answerText,
    Expression<bool>? isFlagged,
    Expression<bool>? isCorrect,
    Expression<double>? awardedScore,
    Expression<String>? scoreSource,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (attemptId != null) 'attempt_id': attemptId,
      if (questionKey != null) 'question_key': questionKey,
      if (unitId != null) 'unit_id': unitId,
      if (answerText != null) 'answer_text': answerText,
      if (isFlagged != null) 'is_flagged': isFlagged,
      if (isCorrect != null) 'is_correct': isCorrect,
      if (awardedScore != null) 'awarded_score': awardedScore,
      if (scoreSource != null) 'score_source': scoreSource,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AttemptAnswersCompanion copyWith({
    Value<int>? attemptId,
    Value<String>? questionKey,
    Value<String>? unitId,
    Value<String>? answerText,
    Value<bool>? isFlagged,
    Value<bool?>? isCorrect,
    Value<double?>? awardedScore,
    Value<String?>? scoreSource,
    Value<int>? updatedAt,
    Value<int>? rowid,
  }) {
    return AttemptAnswersCompanion(
      attemptId: attemptId ?? this.attemptId,
      questionKey: questionKey ?? this.questionKey,
      unitId: unitId ?? this.unitId,
      answerText: answerText ?? this.answerText,
      isFlagged: isFlagged ?? this.isFlagged,
      isCorrect: isCorrect ?? this.isCorrect,
      awardedScore: awardedScore ?? this.awardedScore,
      scoreSource: scoreSource ?? this.scoreSource,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (attemptId.present) {
      map['attempt_id'] = Variable<int>(attemptId.value);
    }
    if (questionKey.present) {
      map['question_key'] = Variable<String>(questionKey.value);
    }
    if (unitId.present) {
      map['unit_id'] = Variable<String>(unitId.value);
    }
    if (answerText.present) {
      map['answer_text'] = Variable<String>(answerText.value);
    }
    if (isFlagged.present) {
      map['is_flagged'] = Variable<bool>(isFlagged.value);
    }
    if (isCorrect.present) {
      map['is_correct'] = Variable<bool>(isCorrect.value);
    }
    if (awardedScore.present) {
      map['awarded_score'] = Variable<double>(awardedScore.value);
    }
    if (scoreSource.present) {
      map['score_source'] = Variable<String>(scoreSource.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AttemptAnswersCompanion(')
          ..write('attemptId: $attemptId, ')
          ..write('questionKey: $questionKey, ')
          ..write('unitId: $unitId, ')
          ..write('answerText: $answerText, ')
          ..write('isFlagged: $isFlagged, ')
          ..write('isCorrect: $isCorrect, ')
          ..write('awardedScore: $awardedScore, ')
          ..write('scoreSource: $scoreSource, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $WrongBookEntriesTable extends WrongBookEntries
    with TableInfo<$WrongBookEntriesTable, WrongBookEntryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $WrongBookEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _questionKeyMeta = const VerificationMeta(
    'questionKey',
  );
  @override
  late final GeneratedColumn<String> questionKey = GeneratedColumn<String>(
    'question_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _paperIdMeta = const VerificationMeta(
    'paperId',
  );
  @override
  late final GeneratedColumn<String> paperId = GeneratedColumn<String>(
    'paper_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _unitIdMeta = const VerificationMeta('unitId');
  @override
  late final GeneratedColumn<String> unitId = GeneratedColumn<String>(
    'unit_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _examTypeMeta = const VerificationMeta(
    'examType',
  );
  @override
  late final GeneratedColumn<String> examType = GeneratedColumn<String>(
    'exam_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _yearMeta = const VerificationMeta('year');
  @override
  late final GeneratedColumn<int> year = GeneratedColumn<int>(
    'year',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sectionKindMeta = const VerificationMeta(
    'sectionKind',
  );
  @override
  late final GeneratedColumn<String> sectionKind = GeneratedColumn<String>(
    'section_kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _questionNumberMeta = const VerificationMeta(
    'questionNumber',
  );
  @override
  late final GeneratedColumn<int> questionNumber = GeneratedColumn<int>(
    'question_number',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _wrongCountMeta = const VerificationMeta(
    'wrongCount',
  );
  @override
  late final GeneratedColumn<int> wrongCount = GeneratedColumn<int>(
    'wrong_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _lastWrongAnswerMeta = const VerificationMeta(
    'lastWrongAnswer',
  );
  @override
  late final GeneratedColumn<String> lastWrongAnswer = GeneratedColumn<String>(
    'last_wrong_answer',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _lastWrongAtMeta = const VerificationMeta(
    'lastWrongAt',
  );
  @override
  late final GeneratedColumn<int> lastWrongAt = GeneratedColumn<int>(
    'last_wrong_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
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
  static const VerificationMeta _masteredAtMeta = const VerificationMeta(
    'masteredAt',
  );
  @override
  late final GeneratedColumn<int> masteredAt = GeneratedColumn<int>(
    'mastered_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _userNoteMeta = const VerificationMeta(
    'userNote',
  );
  @override
  late final GeneratedColumn<String> userNote = GeneratedColumn<String>(
    'user_note',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  @override
  List<GeneratedColumn> get $columns => [
    questionKey,
    paperId,
    unitId,
    examType,
    year,
    sectionKind,
    questionNumber,
    wrongCount,
    lastWrongAnswer,
    lastWrongAt,
    status,
    masteredAt,
    userNote,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'wrong_book_entries';
  @override
  VerificationContext validateIntegrity(
    Insertable<WrongBookEntryRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('question_key')) {
      context.handle(
        _questionKeyMeta,
        questionKey.isAcceptableOrUnknown(
          data['question_key']!,
          _questionKeyMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_questionKeyMeta);
    }
    if (data.containsKey('paper_id')) {
      context.handle(
        _paperIdMeta,
        paperId.isAcceptableOrUnknown(data['paper_id']!, _paperIdMeta),
      );
    } else if (isInserting) {
      context.missing(_paperIdMeta);
    }
    if (data.containsKey('unit_id')) {
      context.handle(
        _unitIdMeta,
        unitId.isAcceptableOrUnknown(data['unit_id']!, _unitIdMeta),
      );
    } else if (isInserting) {
      context.missing(_unitIdMeta);
    }
    if (data.containsKey('exam_type')) {
      context.handle(
        _examTypeMeta,
        examType.isAcceptableOrUnknown(data['exam_type']!, _examTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_examTypeMeta);
    }
    if (data.containsKey('year')) {
      context.handle(
        _yearMeta,
        year.isAcceptableOrUnknown(data['year']!, _yearMeta),
      );
    } else if (isInserting) {
      context.missing(_yearMeta);
    }
    if (data.containsKey('section_kind')) {
      context.handle(
        _sectionKindMeta,
        sectionKind.isAcceptableOrUnknown(
          data['section_kind']!,
          _sectionKindMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_sectionKindMeta);
    }
    if (data.containsKey('question_number')) {
      context.handle(
        _questionNumberMeta,
        questionNumber.isAcceptableOrUnknown(
          data['question_number']!,
          _questionNumberMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_questionNumberMeta);
    }
    if (data.containsKey('wrong_count')) {
      context.handle(
        _wrongCountMeta,
        wrongCount.isAcceptableOrUnknown(data['wrong_count']!, _wrongCountMeta),
      );
    }
    if (data.containsKey('last_wrong_answer')) {
      context.handle(
        _lastWrongAnswerMeta,
        lastWrongAnswer.isAcceptableOrUnknown(
          data['last_wrong_answer']!,
          _lastWrongAnswerMeta,
        ),
      );
    }
    if (data.containsKey('last_wrong_at')) {
      context.handle(
        _lastWrongAtMeta,
        lastWrongAt.isAcceptableOrUnknown(
          data['last_wrong_at']!,
          _lastWrongAtMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_lastWrongAtMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('mastered_at')) {
      context.handle(
        _masteredAtMeta,
        masteredAt.isAcceptableOrUnknown(data['mastered_at']!, _masteredAtMeta),
      );
    }
    if (data.containsKey('user_note')) {
      context.handle(
        _userNoteMeta,
        userNote.isAcceptableOrUnknown(data['user_note']!, _userNoteMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {questionKey};
  @override
  WrongBookEntryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return WrongBookEntryRow(
      questionKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}question_key'],
      )!,
      paperId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}paper_id'],
      )!,
      unitId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}unit_id'],
      )!,
      examType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}exam_type'],
      )!,
      year: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}year'],
      )!,
      sectionKind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}section_kind'],
      )!,
      questionNumber: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}question_number'],
      )!,
      wrongCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}wrong_count'],
      )!,
      lastWrongAnswer: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_wrong_answer'],
      )!,
      lastWrongAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_wrong_at'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      masteredAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}mastered_at'],
      ),
      userNote: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_note'],
      )!,
    );
  }

  @override
  $WrongBookEntriesTable createAlias(String alias) {
    return $WrongBookEntriesTable(attachedDatabase, alias);
  }
}

class WrongBookEntryRow extends DataClass
    implements Insertable<WrongBookEntryRow> {
  final String questionKey;
  final String paperId;
  final String unitId;
  final String examType;
  final int year;
  final String sectionKind;
  final int questionNumber;
  final int wrongCount;
  final String lastWrongAnswer;
  final int lastWrongAt;
  final String status;
  final int? masteredAt;
  final String userNote;
  const WrongBookEntryRow({
    required this.questionKey,
    required this.paperId,
    required this.unitId,
    required this.examType,
    required this.year,
    required this.sectionKind,
    required this.questionNumber,
    required this.wrongCount,
    required this.lastWrongAnswer,
    required this.lastWrongAt,
    required this.status,
    this.masteredAt,
    required this.userNote,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['question_key'] = Variable<String>(questionKey);
    map['paper_id'] = Variable<String>(paperId);
    map['unit_id'] = Variable<String>(unitId);
    map['exam_type'] = Variable<String>(examType);
    map['year'] = Variable<int>(year);
    map['section_kind'] = Variable<String>(sectionKind);
    map['question_number'] = Variable<int>(questionNumber);
    map['wrong_count'] = Variable<int>(wrongCount);
    map['last_wrong_answer'] = Variable<String>(lastWrongAnswer);
    map['last_wrong_at'] = Variable<int>(lastWrongAt);
    map['status'] = Variable<String>(status);
    if (!nullToAbsent || masteredAt != null) {
      map['mastered_at'] = Variable<int>(masteredAt);
    }
    map['user_note'] = Variable<String>(userNote);
    return map;
  }

  WrongBookEntriesCompanion toCompanion(bool nullToAbsent) {
    return WrongBookEntriesCompanion(
      questionKey: Value(questionKey),
      paperId: Value(paperId),
      unitId: Value(unitId),
      examType: Value(examType),
      year: Value(year),
      sectionKind: Value(sectionKind),
      questionNumber: Value(questionNumber),
      wrongCount: Value(wrongCount),
      lastWrongAnswer: Value(lastWrongAnswer),
      lastWrongAt: Value(lastWrongAt),
      status: Value(status),
      masteredAt: masteredAt == null && nullToAbsent
          ? const Value.absent()
          : Value(masteredAt),
      userNote: Value(userNote),
    );
  }

  factory WrongBookEntryRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return WrongBookEntryRow(
      questionKey: serializer.fromJson<String>(json['questionKey']),
      paperId: serializer.fromJson<String>(json['paperId']),
      unitId: serializer.fromJson<String>(json['unitId']),
      examType: serializer.fromJson<String>(json['examType']),
      year: serializer.fromJson<int>(json['year']),
      sectionKind: serializer.fromJson<String>(json['sectionKind']),
      questionNumber: serializer.fromJson<int>(json['questionNumber']),
      wrongCount: serializer.fromJson<int>(json['wrongCount']),
      lastWrongAnswer: serializer.fromJson<String>(json['lastWrongAnswer']),
      lastWrongAt: serializer.fromJson<int>(json['lastWrongAt']),
      status: serializer.fromJson<String>(json['status']),
      masteredAt: serializer.fromJson<int?>(json['masteredAt']),
      userNote: serializer.fromJson<String>(json['userNote']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'questionKey': serializer.toJson<String>(questionKey),
      'paperId': serializer.toJson<String>(paperId),
      'unitId': serializer.toJson<String>(unitId),
      'examType': serializer.toJson<String>(examType),
      'year': serializer.toJson<int>(year),
      'sectionKind': serializer.toJson<String>(sectionKind),
      'questionNumber': serializer.toJson<int>(questionNumber),
      'wrongCount': serializer.toJson<int>(wrongCount),
      'lastWrongAnswer': serializer.toJson<String>(lastWrongAnswer),
      'lastWrongAt': serializer.toJson<int>(lastWrongAt),
      'status': serializer.toJson<String>(status),
      'masteredAt': serializer.toJson<int?>(masteredAt),
      'userNote': serializer.toJson<String>(userNote),
    };
  }

  WrongBookEntryRow copyWith({
    String? questionKey,
    String? paperId,
    String? unitId,
    String? examType,
    int? year,
    String? sectionKind,
    int? questionNumber,
    int? wrongCount,
    String? lastWrongAnswer,
    int? lastWrongAt,
    String? status,
    Value<int?> masteredAt = const Value.absent(),
    String? userNote,
  }) => WrongBookEntryRow(
    questionKey: questionKey ?? this.questionKey,
    paperId: paperId ?? this.paperId,
    unitId: unitId ?? this.unitId,
    examType: examType ?? this.examType,
    year: year ?? this.year,
    sectionKind: sectionKind ?? this.sectionKind,
    questionNumber: questionNumber ?? this.questionNumber,
    wrongCount: wrongCount ?? this.wrongCount,
    lastWrongAnswer: lastWrongAnswer ?? this.lastWrongAnswer,
    lastWrongAt: lastWrongAt ?? this.lastWrongAt,
    status: status ?? this.status,
    masteredAt: masteredAt.present ? masteredAt.value : this.masteredAt,
    userNote: userNote ?? this.userNote,
  );
  WrongBookEntryRow copyWithCompanion(WrongBookEntriesCompanion data) {
    return WrongBookEntryRow(
      questionKey: data.questionKey.present
          ? data.questionKey.value
          : this.questionKey,
      paperId: data.paperId.present ? data.paperId.value : this.paperId,
      unitId: data.unitId.present ? data.unitId.value : this.unitId,
      examType: data.examType.present ? data.examType.value : this.examType,
      year: data.year.present ? data.year.value : this.year,
      sectionKind: data.sectionKind.present
          ? data.sectionKind.value
          : this.sectionKind,
      questionNumber: data.questionNumber.present
          ? data.questionNumber.value
          : this.questionNumber,
      wrongCount: data.wrongCount.present
          ? data.wrongCount.value
          : this.wrongCount,
      lastWrongAnswer: data.lastWrongAnswer.present
          ? data.lastWrongAnswer.value
          : this.lastWrongAnswer,
      lastWrongAt: data.lastWrongAt.present
          ? data.lastWrongAt.value
          : this.lastWrongAt,
      status: data.status.present ? data.status.value : this.status,
      masteredAt: data.masteredAt.present
          ? data.masteredAt.value
          : this.masteredAt,
      userNote: data.userNote.present ? data.userNote.value : this.userNote,
    );
  }

  @override
  String toString() {
    return (StringBuffer('WrongBookEntryRow(')
          ..write('questionKey: $questionKey, ')
          ..write('paperId: $paperId, ')
          ..write('unitId: $unitId, ')
          ..write('examType: $examType, ')
          ..write('year: $year, ')
          ..write('sectionKind: $sectionKind, ')
          ..write('questionNumber: $questionNumber, ')
          ..write('wrongCount: $wrongCount, ')
          ..write('lastWrongAnswer: $lastWrongAnswer, ')
          ..write('lastWrongAt: $lastWrongAt, ')
          ..write('status: $status, ')
          ..write('masteredAt: $masteredAt, ')
          ..write('userNote: $userNote')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    questionKey,
    paperId,
    unitId,
    examType,
    year,
    sectionKind,
    questionNumber,
    wrongCount,
    lastWrongAnswer,
    lastWrongAt,
    status,
    masteredAt,
    userNote,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is WrongBookEntryRow &&
          other.questionKey == this.questionKey &&
          other.paperId == this.paperId &&
          other.unitId == this.unitId &&
          other.examType == this.examType &&
          other.year == this.year &&
          other.sectionKind == this.sectionKind &&
          other.questionNumber == this.questionNumber &&
          other.wrongCount == this.wrongCount &&
          other.lastWrongAnswer == this.lastWrongAnswer &&
          other.lastWrongAt == this.lastWrongAt &&
          other.status == this.status &&
          other.masteredAt == this.masteredAt &&
          other.userNote == this.userNote);
}

class WrongBookEntriesCompanion extends UpdateCompanion<WrongBookEntryRow> {
  final Value<String> questionKey;
  final Value<String> paperId;
  final Value<String> unitId;
  final Value<String> examType;
  final Value<int> year;
  final Value<String> sectionKind;
  final Value<int> questionNumber;
  final Value<int> wrongCount;
  final Value<String> lastWrongAnswer;
  final Value<int> lastWrongAt;
  final Value<String> status;
  final Value<int?> masteredAt;
  final Value<String> userNote;
  final Value<int> rowid;
  const WrongBookEntriesCompanion({
    this.questionKey = const Value.absent(),
    this.paperId = const Value.absent(),
    this.unitId = const Value.absent(),
    this.examType = const Value.absent(),
    this.year = const Value.absent(),
    this.sectionKind = const Value.absent(),
    this.questionNumber = const Value.absent(),
    this.wrongCount = const Value.absent(),
    this.lastWrongAnswer = const Value.absent(),
    this.lastWrongAt = const Value.absent(),
    this.status = const Value.absent(),
    this.masteredAt = const Value.absent(),
    this.userNote = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  WrongBookEntriesCompanion.insert({
    required String questionKey,
    required String paperId,
    required String unitId,
    required String examType,
    required int year,
    required String sectionKind,
    required int questionNumber,
    this.wrongCount = const Value.absent(),
    this.lastWrongAnswer = const Value.absent(),
    required int lastWrongAt,
    this.status = const Value.absent(),
    this.masteredAt = const Value.absent(),
    this.userNote = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : questionKey = Value(questionKey),
       paperId = Value(paperId),
       unitId = Value(unitId),
       examType = Value(examType),
       year = Value(year),
       sectionKind = Value(sectionKind),
       questionNumber = Value(questionNumber),
       lastWrongAt = Value(lastWrongAt);
  static Insertable<WrongBookEntryRow> custom({
    Expression<String>? questionKey,
    Expression<String>? paperId,
    Expression<String>? unitId,
    Expression<String>? examType,
    Expression<int>? year,
    Expression<String>? sectionKind,
    Expression<int>? questionNumber,
    Expression<int>? wrongCount,
    Expression<String>? lastWrongAnswer,
    Expression<int>? lastWrongAt,
    Expression<String>? status,
    Expression<int>? masteredAt,
    Expression<String>? userNote,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (questionKey != null) 'question_key': questionKey,
      if (paperId != null) 'paper_id': paperId,
      if (unitId != null) 'unit_id': unitId,
      if (examType != null) 'exam_type': examType,
      if (year != null) 'year': year,
      if (sectionKind != null) 'section_kind': sectionKind,
      if (questionNumber != null) 'question_number': questionNumber,
      if (wrongCount != null) 'wrong_count': wrongCount,
      if (lastWrongAnswer != null) 'last_wrong_answer': lastWrongAnswer,
      if (lastWrongAt != null) 'last_wrong_at': lastWrongAt,
      if (status != null) 'status': status,
      if (masteredAt != null) 'mastered_at': masteredAt,
      if (userNote != null) 'user_note': userNote,
      if (rowid != null) 'rowid': rowid,
    });
  }

  WrongBookEntriesCompanion copyWith({
    Value<String>? questionKey,
    Value<String>? paperId,
    Value<String>? unitId,
    Value<String>? examType,
    Value<int>? year,
    Value<String>? sectionKind,
    Value<int>? questionNumber,
    Value<int>? wrongCount,
    Value<String>? lastWrongAnswer,
    Value<int>? lastWrongAt,
    Value<String>? status,
    Value<int?>? masteredAt,
    Value<String>? userNote,
    Value<int>? rowid,
  }) {
    return WrongBookEntriesCompanion(
      questionKey: questionKey ?? this.questionKey,
      paperId: paperId ?? this.paperId,
      unitId: unitId ?? this.unitId,
      examType: examType ?? this.examType,
      year: year ?? this.year,
      sectionKind: sectionKind ?? this.sectionKind,
      questionNumber: questionNumber ?? this.questionNumber,
      wrongCount: wrongCount ?? this.wrongCount,
      lastWrongAnswer: lastWrongAnswer ?? this.lastWrongAnswer,
      lastWrongAt: lastWrongAt ?? this.lastWrongAt,
      status: status ?? this.status,
      masteredAt: masteredAt ?? this.masteredAt,
      userNote: userNote ?? this.userNote,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (questionKey.present) {
      map['question_key'] = Variable<String>(questionKey.value);
    }
    if (paperId.present) {
      map['paper_id'] = Variable<String>(paperId.value);
    }
    if (unitId.present) {
      map['unit_id'] = Variable<String>(unitId.value);
    }
    if (examType.present) {
      map['exam_type'] = Variable<String>(examType.value);
    }
    if (year.present) {
      map['year'] = Variable<int>(year.value);
    }
    if (sectionKind.present) {
      map['section_kind'] = Variable<String>(sectionKind.value);
    }
    if (questionNumber.present) {
      map['question_number'] = Variable<int>(questionNumber.value);
    }
    if (wrongCount.present) {
      map['wrong_count'] = Variable<int>(wrongCount.value);
    }
    if (lastWrongAnswer.present) {
      map['last_wrong_answer'] = Variable<String>(lastWrongAnswer.value);
    }
    if (lastWrongAt.present) {
      map['last_wrong_at'] = Variable<int>(lastWrongAt.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (masteredAt.present) {
      map['mastered_at'] = Variable<int>(masteredAt.value);
    }
    if (userNote.present) {
      map['user_note'] = Variable<String>(userNote.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('WrongBookEntriesCompanion(')
          ..write('questionKey: $questionKey, ')
          ..write('paperId: $paperId, ')
          ..write('unitId: $unitId, ')
          ..write('examType: $examType, ')
          ..write('year: $year, ')
          ..write('sectionKind: $sectionKind, ')
          ..write('questionNumber: $questionNumber, ')
          ..write('wrongCount: $wrongCount, ')
          ..write('lastWrongAnswer: $lastWrongAnswer, ')
          ..write('lastWrongAt: $lastWrongAt, ')
          ..write('status: $status, ')
          ..write('masteredAt: $masteredAt, ')
          ..write('userNote: $userNote, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AiExplanationsTable extends AiExplanations
    with TableInfo<$AiExplanationsTable, AiExplanationRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AiExplanationsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _cacheKeyMeta = const VerificationMeta(
    'cacheKey',
  );
  @override
  late final GeneratedColumn<String> cacheKey = GeneratedColumn<String>(
    'cache_key',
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
  static const VerificationMeta _questionKeyMeta = const VerificationMeta(
    'questionKey',
  );
  @override
  late final GeneratedColumn<String> questionKey = GeneratedColumn<String>(
    'question_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _modelNameMeta = const VerificationMeta(
    'modelName',
  );
  @override
  late final GeneratedColumn<String> modelName = GeneratedColumn<String>(
    'model_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _contentMarkdownMeta = const VerificationMeta(
    'contentMarkdown',
  );
  @override
  late final GeneratedColumn<String> contentMarkdown = GeneratedColumn<String>(
    'content_markdown',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _suggestedScoreMeta = const VerificationMeta(
    'suggestedScore',
  );
  @override
  late final GeneratedColumn<double> suggestedScore = GeneratedColumn<double>(
    'suggested_score',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    cacheKey,
    kind,
    questionKey,
    modelName,
    contentMarkdown,
    suggestedScore,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'ai_explanations';
  @override
  VerificationContext validateIntegrity(
    Insertable<AiExplanationRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('cache_key')) {
      context.handle(
        _cacheKeyMeta,
        cacheKey.isAcceptableOrUnknown(data['cache_key']!, _cacheKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_cacheKeyMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('question_key')) {
      context.handle(
        _questionKeyMeta,
        questionKey.isAcceptableOrUnknown(
          data['question_key']!,
          _questionKeyMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_questionKeyMeta);
    }
    if (data.containsKey('model_name')) {
      context.handle(
        _modelNameMeta,
        modelName.isAcceptableOrUnknown(data['model_name']!, _modelNameMeta),
      );
    } else if (isInserting) {
      context.missing(_modelNameMeta);
    }
    if (data.containsKey('content_markdown')) {
      context.handle(
        _contentMarkdownMeta,
        contentMarkdown.isAcceptableOrUnknown(
          data['content_markdown']!,
          _contentMarkdownMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_contentMarkdownMeta);
    }
    if (data.containsKey('suggested_score')) {
      context.handle(
        _suggestedScoreMeta,
        suggestedScore.isAcceptableOrUnknown(
          data['suggested_score']!,
          _suggestedScoreMeta,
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
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {cacheKey};
  @override
  AiExplanationRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AiExplanationRow(
      cacheKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cache_key'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      questionKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}question_key'],
      )!,
      modelName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}model_name'],
      )!,
      contentMarkdown: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content_markdown'],
      )!,
      suggestedScore: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}suggested_score'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $AiExplanationsTable createAlias(String alias) {
    return $AiExplanationsTable(attachedDatabase, alias);
  }
}

class AiExplanationRow extends DataClass
    implements Insertable<AiExplanationRow> {
  final String cacheKey;
  final String kind;
  final String questionKey;
  final String modelName;
  final String contentMarkdown;
  final double? suggestedScore;
  final int createdAt;
  const AiExplanationRow({
    required this.cacheKey,
    required this.kind,
    required this.questionKey,
    required this.modelName,
    required this.contentMarkdown,
    this.suggestedScore,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['cache_key'] = Variable<String>(cacheKey);
    map['kind'] = Variable<String>(kind);
    map['question_key'] = Variable<String>(questionKey);
    map['model_name'] = Variable<String>(modelName);
    map['content_markdown'] = Variable<String>(contentMarkdown);
    if (!nullToAbsent || suggestedScore != null) {
      map['suggested_score'] = Variable<double>(suggestedScore);
    }
    map['created_at'] = Variable<int>(createdAt);
    return map;
  }

  AiExplanationsCompanion toCompanion(bool nullToAbsent) {
    return AiExplanationsCompanion(
      cacheKey: Value(cacheKey),
      kind: Value(kind),
      questionKey: Value(questionKey),
      modelName: Value(modelName),
      contentMarkdown: Value(contentMarkdown),
      suggestedScore: suggestedScore == null && nullToAbsent
          ? const Value.absent()
          : Value(suggestedScore),
      createdAt: Value(createdAt),
    );
  }

  factory AiExplanationRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AiExplanationRow(
      cacheKey: serializer.fromJson<String>(json['cacheKey']),
      kind: serializer.fromJson<String>(json['kind']),
      questionKey: serializer.fromJson<String>(json['questionKey']),
      modelName: serializer.fromJson<String>(json['modelName']),
      contentMarkdown: serializer.fromJson<String>(json['contentMarkdown']),
      suggestedScore: serializer.fromJson<double?>(json['suggestedScore']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'cacheKey': serializer.toJson<String>(cacheKey),
      'kind': serializer.toJson<String>(kind),
      'questionKey': serializer.toJson<String>(questionKey),
      'modelName': serializer.toJson<String>(modelName),
      'contentMarkdown': serializer.toJson<String>(contentMarkdown),
      'suggestedScore': serializer.toJson<double?>(suggestedScore),
      'createdAt': serializer.toJson<int>(createdAt),
    };
  }

  AiExplanationRow copyWith({
    String? cacheKey,
    String? kind,
    String? questionKey,
    String? modelName,
    String? contentMarkdown,
    Value<double?> suggestedScore = const Value.absent(),
    int? createdAt,
  }) => AiExplanationRow(
    cacheKey: cacheKey ?? this.cacheKey,
    kind: kind ?? this.kind,
    questionKey: questionKey ?? this.questionKey,
    modelName: modelName ?? this.modelName,
    contentMarkdown: contentMarkdown ?? this.contentMarkdown,
    suggestedScore: suggestedScore.present
        ? suggestedScore.value
        : this.suggestedScore,
    createdAt: createdAt ?? this.createdAt,
  );
  AiExplanationRow copyWithCompanion(AiExplanationsCompanion data) {
    return AiExplanationRow(
      cacheKey: data.cacheKey.present ? data.cacheKey.value : this.cacheKey,
      kind: data.kind.present ? data.kind.value : this.kind,
      questionKey: data.questionKey.present
          ? data.questionKey.value
          : this.questionKey,
      modelName: data.modelName.present ? data.modelName.value : this.modelName,
      contentMarkdown: data.contentMarkdown.present
          ? data.contentMarkdown.value
          : this.contentMarkdown,
      suggestedScore: data.suggestedScore.present
          ? data.suggestedScore.value
          : this.suggestedScore,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AiExplanationRow(')
          ..write('cacheKey: $cacheKey, ')
          ..write('kind: $kind, ')
          ..write('questionKey: $questionKey, ')
          ..write('modelName: $modelName, ')
          ..write('contentMarkdown: $contentMarkdown, ')
          ..write('suggestedScore: $suggestedScore, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    cacheKey,
    kind,
    questionKey,
    modelName,
    contentMarkdown,
    suggestedScore,
    createdAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AiExplanationRow &&
          other.cacheKey == this.cacheKey &&
          other.kind == this.kind &&
          other.questionKey == this.questionKey &&
          other.modelName == this.modelName &&
          other.contentMarkdown == this.contentMarkdown &&
          other.suggestedScore == this.suggestedScore &&
          other.createdAt == this.createdAt);
}

class AiExplanationsCompanion extends UpdateCompanion<AiExplanationRow> {
  final Value<String> cacheKey;
  final Value<String> kind;
  final Value<String> questionKey;
  final Value<String> modelName;
  final Value<String> contentMarkdown;
  final Value<double?> suggestedScore;
  final Value<int> createdAt;
  final Value<int> rowid;
  const AiExplanationsCompanion({
    this.cacheKey = const Value.absent(),
    this.kind = const Value.absent(),
    this.questionKey = const Value.absent(),
    this.modelName = const Value.absent(),
    this.contentMarkdown = const Value.absent(),
    this.suggestedScore = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AiExplanationsCompanion.insert({
    required String cacheKey,
    required String kind,
    required String questionKey,
    required String modelName,
    required String contentMarkdown,
    this.suggestedScore = const Value.absent(),
    required int createdAt,
    this.rowid = const Value.absent(),
  }) : cacheKey = Value(cacheKey),
       kind = Value(kind),
       questionKey = Value(questionKey),
       modelName = Value(modelName),
       contentMarkdown = Value(contentMarkdown),
       createdAt = Value(createdAt);
  static Insertable<AiExplanationRow> custom({
    Expression<String>? cacheKey,
    Expression<String>? kind,
    Expression<String>? questionKey,
    Expression<String>? modelName,
    Expression<String>? contentMarkdown,
    Expression<double>? suggestedScore,
    Expression<int>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (cacheKey != null) 'cache_key': cacheKey,
      if (kind != null) 'kind': kind,
      if (questionKey != null) 'question_key': questionKey,
      if (modelName != null) 'model_name': modelName,
      if (contentMarkdown != null) 'content_markdown': contentMarkdown,
      if (suggestedScore != null) 'suggested_score': suggestedScore,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AiExplanationsCompanion copyWith({
    Value<String>? cacheKey,
    Value<String>? kind,
    Value<String>? questionKey,
    Value<String>? modelName,
    Value<String>? contentMarkdown,
    Value<double?>? suggestedScore,
    Value<int>? createdAt,
    Value<int>? rowid,
  }) {
    return AiExplanationsCompanion(
      cacheKey: cacheKey ?? this.cacheKey,
      kind: kind ?? this.kind,
      questionKey: questionKey ?? this.questionKey,
      modelName: modelName ?? this.modelName,
      contentMarkdown: contentMarkdown ?? this.contentMarkdown,
      suggestedScore: suggestedScore ?? this.suggestedScore,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (cacheKey.present) {
      map['cache_key'] = Variable<String>(cacheKey.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (questionKey.present) {
      map['question_key'] = Variable<String>(questionKey.value);
    }
    if (modelName.present) {
      map['model_name'] = Variable<String>(modelName.value);
    }
    if (contentMarkdown.present) {
      map['content_markdown'] = Variable<String>(contentMarkdown.value);
    }
    if (suggestedScore.present) {
      map['suggested_score'] = Variable<double>(suggestedScore.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AiExplanationsCompanion(')
          ..write('cacheKey: $cacheKey, ')
          ..write('kind: $kind, ')
          ..write('questionKey: $questionKey, ')
          ..write('modelName: $modelName, ')
          ..write('contentMarkdown: $contentMarkdown, ')
          ..write('suggestedScore: $suggestedScore, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PracticeSettingsRowsTable extends PracticeSettingsRows
    with TableInfo<$PracticeSettingsRowsTable, PracticeSettingsRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PracticeSettingsRowsTable(this.attachedDatabase, [this._alias]);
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
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'practice_settings';
  @override
  VerificationContext validateIntegrity(
    Insertable<PracticeSettingsRow> instance, {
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
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  PracticeSettingsRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PracticeSettingsRow(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $PracticeSettingsRowsTable createAlias(String alias) {
    return $PracticeSettingsRowsTable(attachedDatabase, alias);
  }
}

class PracticeSettingsRow extends DataClass
    implements Insertable<PracticeSettingsRow> {
  final String key;
  final String value;
  const PracticeSettingsRow({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  PracticeSettingsRowsCompanion toCompanion(bool nullToAbsent) {
    return PracticeSettingsRowsCompanion(key: Value(key), value: Value(value));
  }

  factory PracticeSettingsRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PracticeSettingsRow(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  PracticeSettingsRow copyWith({String? key, String? value}) =>
      PracticeSettingsRow(key: key ?? this.key, value: value ?? this.value);
  PracticeSettingsRow copyWithCompanion(PracticeSettingsRowsCompanion data) {
    return PracticeSettingsRow(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PracticeSettingsRow(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PracticeSettingsRow &&
          other.key == this.key &&
          other.value == this.value);
}

class PracticeSettingsRowsCompanion
    extends UpdateCompanion<PracticeSettingsRow> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const PracticeSettingsRowsCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PracticeSettingsRowsCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<PracticeSettingsRow> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PracticeSettingsRowsCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return PracticeSettingsRowsCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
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
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PracticeSettingsRowsCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$PracticeDatabase extends GeneratedDatabase {
  _$PracticeDatabase(QueryExecutor e) : super(e);
  $PracticeDatabaseManager get managers => $PracticeDatabaseManager(this);
  late final $PracticeAttemptsTable practiceAttempts = $PracticeAttemptsTable(
    this,
  );
  late final $AttemptAnswersTable attemptAnswers = $AttemptAnswersTable(this);
  late final $WrongBookEntriesTable wrongBookEntries = $WrongBookEntriesTable(
    this,
  );
  late final $AiExplanationsTable aiExplanations = $AiExplanationsTable(this);
  late final $PracticeSettingsRowsTable practiceSettingsRows =
      $PracticeSettingsRowsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    practiceAttempts,
    attemptAnswers,
    wrongBookEntries,
    aiExplanations,
    practiceSettingsRows,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'practice_attempts',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('attempt_answers', kind: UpdateKind.delete)],
    ),
  ]);
}

typedef $$PracticeAttemptsTableCreateCompanionBuilder =
    PracticeAttemptsCompanion Function({
      Value<int> id,
      required String mode,
      required String paperId,
      Value<String?> unitId,
      required String status,
      required String timerMode,
      Value<int?> timeLimitSeconds,
      Value<int> elapsedSeconds,
      Value<double?> objectiveScore,
      Value<double> objectiveMaxScore,
      Value<double?> subjectiveScore,
      Value<double> subjectiveMaxScore,
      Value<int> totalObjectiveCount,
      Value<int> correctObjectiveCount,
      required int startedAt,
      required int updatedAt,
      Value<int?> submittedAt,
    });
typedef $$PracticeAttemptsTableUpdateCompanionBuilder =
    PracticeAttemptsCompanion Function({
      Value<int> id,
      Value<String> mode,
      Value<String> paperId,
      Value<String?> unitId,
      Value<String> status,
      Value<String> timerMode,
      Value<int?> timeLimitSeconds,
      Value<int> elapsedSeconds,
      Value<double?> objectiveScore,
      Value<double> objectiveMaxScore,
      Value<double?> subjectiveScore,
      Value<double> subjectiveMaxScore,
      Value<int> totalObjectiveCount,
      Value<int> correctObjectiveCount,
      Value<int> startedAt,
      Value<int> updatedAt,
      Value<int?> submittedAt,
    });

final class $$PracticeAttemptsTableReferences
    extends
        BaseReferences<
          _$PracticeDatabase,
          $PracticeAttemptsTable,
          PracticeAttemptRow
        > {
  $$PracticeAttemptsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static MultiTypedResultKey<$AttemptAnswersTable, List<AttemptAnswerRow>>
  _attemptAnswersRefsTable(_$PracticeDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.attemptAnswers,
        aliasName: 'practice_attempts__id__attempt_answers__attempt_id',
      );

  $$AttemptAnswersTableProcessedTableManager get attemptAnswersRefs {
    final manager = $$AttemptAnswersTableTableManager(
      $_db,
      $_db.attemptAnswers,
    ).filter((f) => f.attemptId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_attemptAnswersRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$PracticeAttemptsTableFilterComposer
    extends Composer<_$PracticeDatabase, $PracticeAttemptsTable> {
  $$PracticeAttemptsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mode => $composableBuilder(
    column: $table.mode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get paperId => $composableBuilder(
    column: $table.paperId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get unitId => $composableBuilder(
    column: $table.unitId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get timerMode => $composableBuilder(
    column: $table.timerMode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get timeLimitSeconds => $composableBuilder(
    column: $table.timeLimitSeconds,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get elapsedSeconds => $composableBuilder(
    column: $table.elapsedSeconds,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get objectiveScore => $composableBuilder(
    column: $table.objectiveScore,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get objectiveMaxScore => $composableBuilder(
    column: $table.objectiveMaxScore,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get subjectiveScore => $composableBuilder(
    column: $table.subjectiveScore,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get subjectiveMaxScore => $composableBuilder(
    column: $table.subjectiveMaxScore,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get totalObjectiveCount => $composableBuilder(
    column: $table.totalObjectiveCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get correctObjectiveCount => $composableBuilder(
    column: $table.correctObjectiveCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get startedAt => $composableBuilder(
    column: $table.startedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get submittedAt => $composableBuilder(
    column: $table.submittedAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> attemptAnswersRefs(
    Expression<bool> Function($$AttemptAnswersTableFilterComposer f) f,
  ) {
    final $$AttemptAnswersTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.attemptAnswers,
      getReferencedColumn: (t) => t.attemptId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AttemptAnswersTableFilterComposer(
            $db: $db,
            $table: $db.attemptAnswers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$PracticeAttemptsTableOrderingComposer
    extends Composer<_$PracticeDatabase, $PracticeAttemptsTable> {
  $$PracticeAttemptsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mode => $composableBuilder(
    column: $table.mode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get paperId => $composableBuilder(
    column: $table.paperId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get unitId => $composableBuilder(
    column: $table.unitId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get timerMode => $composableBuilder(
    column: $table.timerMode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get timeLimitSeconds => $composableBuilder(
    column: $table.timeLimitSeconds,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get elapsedSeconds => $composableBuilder(
    column: $table.elapsedSeconds,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get objectiveScore => $composableBuilder(
    column: $table.objectiveScore,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get objectiveMaxScore => $composableBuilder(
    column: $table.objectiveMaxScore,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get subjectiveScore => $composableBuilder(
    column: $table.subjectiveScore,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get subjectiveMaxScore => $composableBuilder(
    column: $table.subjectiveMaxScore,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get totalObjectiveCount => $composableBuilder(
    column: $table.totalObjectiveCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get correctObjectiveCount => $composableBuilder(
    column: $table.correctObjectiveCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get startedAt => $composableBuilder(
    column: $table.startedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get submittedAt => $composableBuilder(
    column: $table.submittedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PracticeAttemptsTableAnnotationComposer
    extends Composer<_$PracticeDatabase, $PracticeAttemptsTable> {
  $$PracticeAttemptsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get mode =>
      $composableBuilder(column: $table.mode, builder: (column) => column);

  GeneratedColumn<String> get paperId =>
      $composableBuilder(column: $table.paperId, builder: (column) => column);

  GeneratedColumn<String> get unitId =>
      $composableBuilder(column: $table.unitId, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get timerMode =>
      $composableBuilder(column: $table.timerMode, builder: (column) => column);

  GeneratedColumn<int> get timeLimitSeconds => $composableBuilder(
    column: $table.timeLimitSeconds,
    builder: (column) => column,
  );

  GeneratedColumn<int> get elapsedSeconds => $composableBuilder(
    column: $table.elapsedSeconds,
    builder: (column) => column,
  );

  GeneratedColumn<double> get objectiveScore => $composableBuilder(
    column: $table.objectiveScore,
    builder: (column) => column,
  );

  GeneratedColumn<double> get objectiveMaxScore => $composableBuilder(
    column: $table.objectiveMaxScore,
    builder: (column) => column,
  );

  GeneratedColumn<double> get subjectiveScore => $composableBuilder(
    column: $table.subjectiveScore,
    builder: (column) => column,
  );

  GeneratedColumn<double> get subjectiveMaxScore => $composableBuilder(
    column: $table.subjectiveMaxScore,
    builder: (column) => column,
  );

  GeneratedColumn<int> get totalObjectiveCount => $composableBuilder(
    column: $table.totalObjectiveCount,
    builder: (column) => column,
  );

  GeneratedColumn<int> get correctObjectiveCount => $composableBuilder(
    column: $table.correctObjectiveCount,
    builder: (column) => column,
  );

  GeneratedColumn<int> get startedAt =>
      $composableBuilder(column: $table.startedAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get submittedAt => $composableBuilder(
    column: $table.submittedAt,
    builder: (column) => column,
  );

  Expression<T> attemptAnswersRefs<T extends Object>(
    Expression<T> Function($$AttemptAnswersTableAnnotationComposer a) f,
  ) {
    final $$AttemptAnswersTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.attemptAnswers,
      getReferencedColumn: (t) => t.attemptId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AttemptAnswersTableAnnotationComposer(
            $db: $db,
            $table: $db.attemptAnswers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$PracticeAttemptsTableTableManager
    extends
        RootTableManager<
          _$PracticeDatabase,
          $PracticeAttemptsTable,
          PracticeAttemptRow,
          $$PracticeAttemptsTableFilterComposer,
          $$PracticeAttemptsTableOrderingComposer,
          $$PracticeAttemptsTableAnnotationComposer,
          $$PracticeAttemptsTableCreateCompanionBuilder,
          $$PracticeAttemptsTableUpdateCompanionBuilder,
          (PracticeAttemptRow, $$PracticeAttemptsTableReferences),
          PracticeAttemptRow,
          PrefetchHooks Function({bool attemptAnswersRefs})
        > {
  $$PracticeAttemptsTableTableManager(
    _$PracticeDatabase db,
    $PracticeAttemptsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PracticeAttemptsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PracticeAttemptsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PracticeAttemptsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> mode = const Value.absent(),
                Value<String> paperId = const Value.absent(),
                Value<String?> unitId = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String> timerMode = const Value.absent(),
                Value<int?> timeLimitSeconds = const Value.absent(),
                Value<int> elapsedSeconds = const Value.absent(),
                Value<double?> objectiveScore = const Value.absent(),
                Value<double> objectiveMaxScore = const Value.absent(),
                Value<double?> subjectiveScore = const Value.absent(),
                Value<double> subjectiveMaxScore = const Value.absent(),
                Value<int> totalObjectiveCount = const Value.absent(),
                Value<int> correctObjectiveCount = const Value.absent(),
                Value<int> startedAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> submittedAt = const Value.absent(),
              }) => PracticeAttemptsCompanion(
                id: id,
                mode: mode,
                paperId: paperId,
                unitId: unitId,
                status: status,
                timerMode: timerMode,
                timeLimitSeconds: timeLimitSeconds,
                elapsedSeconds: elapsedSeconds,
                objectiveScore: objectiveScore,
                objectiveMaxScore: objectiveMaxScore,
                subjectiveScore: subjectiveScore,
                subjectiveMaxScore: subjectiveMaxScore,
                totalObjectiveCount: totalObjectiveCount,
                correctObjectiveCount: correctObjectiveCount,
                startedAt: startedAt,
                updatedAt: updatedAt,
                submittedAt: submittedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String mode,
                required String paperId,
                Value<String?> unitId = const Value.absent(),
                required String status,
                required String timerMode,
                Value<int?> timeLimitSeconds = const Value.absent(),
                Value<int> elapsedSeconds = const Value.absent(),
                Value<double?> objectiveScore = const Value.absent(),
                Value<double> objectiveMaxScore = const Value.absent(),
                Value<double?> subjectiveScore = const Value.absent(),
                Value<double> subjectiveMaxScore = const Value.absent(),
                Value<int> totalObjectiveCount = const Value.absent(),
                Value<int> correctObjectiveCount = const Value.absent(),
                required int startedAt,
                required int updatedAt,
                Value<int?> submittedAt = const Value.absent(),
              }) => PracticeAttemptsCompanion.insert(
                id: id,
                mode: mode,
                paperId: paperId,
                unitId: unitId,
                status: status,
                timerMode: timerMode,
                timeLimitSeconds: timeLimitSeconds,
                elapsedSeconds: elapsedSeconds,
                objectiveScore: objectiveScore,
                objectiveMaxScore: objectiveMaxScore,
                subjectiveScore: subjectiveScore,
                subjectiveMaxScore: subjectiveMaxScore,
                totalObjectiveCount: totalObjectiveCount,
                correctObjectiveCount: correctObjectiveCount,
                startedAt: startedAt,
                updatedAt: updatedAt,
                submittedAt: submittedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PracticeAttemptsTable, PracticeAttemptRow>(
                    table,
                  ),
                  $$PracticeAttemptsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({attemptAnswersRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (attemptAnswersRefs) db.attemptAnswers,
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (attemptAnswersRefs)
                    await $_getPrefetchedDataByColumns<
                      PracticeAttemptRow,
                      $PracticeAttemptsTable,
                      AttemptAnswerRow,
                      $AttemptAnswersTable
                    >(
                      currentTable: table,
                      referencedTable: $$PracticeAttemptsTableReferences
                          ._attemptAnswersRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$PracticeAttemptsTableReferences(
                            db,
                            table,
                            p0,
                          ).attemptAnswersRefs,
                      currentColumn: 'id',
                      referencedColumn: 'attempt_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$PracticeAttemptsTableProcessedTableManager =
    ProcessedTableManager<
      _$PracticeDatabase,
      $PracticeAttemptsTable,
      PracticeAttemptRow,
      $$PracticeAttemptsTableFilterComposer,
      $$PracticeAttemptsTableOrderingComposer,
      $$PracticeAttemptsTableAnnotationComposer,
      $$PracticeAttemptsTableCreateCompanionBuilder,
      $$PracticeAttemptsTableUpdateCompanionBuilder,
      (PracticeAttemptRow, $$PracticeAttemptsTableReferences),
      PracticeAttemptRow,
      PrefetchHooks Function({bool attemptAnswersRefs})
    >;
typedef $$AttemptAnswersTableCreateCompanionBuilder =
    AttemptAnswersCompanion Function({
      required int attemptId,
      required String questionKey,
      required String unitId,
      Value<String> answerText,
      Value<bool> isFlagged,
      Value<bool?> isCorrect,
      Value<double?> awardedScore,
      Value<String?> scoreSource,
      required int updatedAt,
      Value<int> rowid,
    });
typedef $$AttemptAnswersTableUpdateCompanionBuilder =
    AttemptAnswersCompanion Function({
      Value<int> attemptId,
      Value<String> questionKey,
      Value<String> unitId,
      Value<String> answerText,
      Value<bool> isFlagged,
      Value<bool?> isCorrect,
      Value<double?> awardedScore,
      Value<String?> scoreSource,
      Value<int> updatedAt,
      Value<int> rowid,
    });

final class $$AttemptAnswersTableReferences
    extends
        BaseReferences<
          _$PracticeDatabase,
          $AttemptAnswersTable,
          AttemptAnswerRow
        > {
  $$AttemptAnswersTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $PracticeAttemptsTable _attemptIdTable(_$PracticeDatabase db) => db
      .practiceAttempts
      .createAlias('attempt_answers__attempt_id__practice_attempts__id');

  $$PracticeAttemptsTableProcessedTableManager get attemptId {
    final $_column = $_itemColumn<int>('attempt_id')!;

    final manager = $$PracticeAttemptsTableTableManager(
      $_db,
      $_db.practiceAttempts,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_attemptIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$AttemptAnswersTableFilterComposer
    extends Composer<_$PracticeDatabase, $AttemptAnswersTable> {
  $$AttemptAnswersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get questionKey => $composableBuilder(
    column: $table.questionKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get unitId => $composableBuilder(
    column: $table.unitId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get answerText => $composableBuilder(
    column: $table.answerText,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isFlagged => $composableBuilder(
    column: $table.isFlagged,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isCorrect => $composableBuilder(
    column: $table.isCorrect,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get awardedScore => $composableBuilder(
    column: $table.awardedScore,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get scoreSource => $composableBuilder(
    column: $table.scoreSource,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  $$PracticeAttemptsTableFilterComposer get attemptId {
    final $$PracticeAttemptsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.attemptId,
      referencedTable: $db.practiceAttempts,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PracticeAttemptsTableFilterComposer(
            $db: $db,
            $table: $db.practiceAttempts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AttemptAnswersTableOrderingComposer
    extends Composer<_$PracticeDatabase, $AttemptAnswersTable> {
  $$AttemptAnswersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get questionKey => $composableBuilder(
    column: $table.questionKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get unitId => $composableBuilder(
    column: $table.unitId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get answerText => $composableBuilder(
    column: $table.answerText,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isFlagged => $composableBuilder(
    column: $table.isFlagged,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isCorrect => $composableBuilder(
    column: $table.isCorrect,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get awardedScore => $composableBuilder(
    column: $table.awardedScore,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get scoreSource => $composableBuilder(
    column: $table.scoreSource,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$PracticeAttemptsTableOrderingComposer get attemptId {
    final $$PracticeAttemptsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.attemptId,
      referencedTable: $db.practiceAttempts,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PracticeAttemptsTableOrderingComposer(
            $db: $db,
            $table: $db.practiceAttempts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AttemptAnswersTableAnnotationComposer
    extends Composer<_$PracticeDatabase, $AttemptAnswersTable> {
  $$AttemptAnswersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get questionKey => $composableBuilder(
    column: $table.questionKey,
    builder: (column) => column,
  );

  GeneratedColumn<String> get unitId =>
      $composableBuilder(column: $table.unitId, builder: (column) => column);

  GeneratedColumn<String> get answerText => $composableBuilder(
    column: $table.answerText,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isFlagged =>
      $composableBuilder(column: $table.isFlagged, builder: (column) => column);

  GeneratedColumn<bool> get isCorrect =>
      $composableBuilder(column: $table.isCorrect, builder: (column) => column);

  GeneratedColumn<double> get awardedScore => $composableBuilder(
    column: $table.awardedScore,
    builder: (column) => column,
  );

  GeneratedColumn<String> get scoreSource => $composableBuilder(
    column: $table.scoreSource,
    builder: (column) => column,
  );

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  $$PracticeAttemptsTableAnnotationComposer get attemptId {
    final $$PracticeAttemptsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.attemptId,
      referencedTable: $db.practiceAttempts,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PracticeAttemptsTableAnnotationComposer(
            $db: $db,
            $table: $db.practiceAttempts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AttemptAnswersTableTableManager
    extends
        RootTableManager<
          _$PracticeDatabase,
          $AttemptAnswersTable,
          AttemptAnswerRow,
          $$AttemptAnswersTableFilterComposer,
          $$AttemptAnswersTableOrderingComposer,
          $$AttemptAnswersTableAnnotationComposer,
          $$AttemptAnswersTableCreateCompanionBuilder,
          $$AttemptAnswersTableUpdateCompanionBuilder,
          (AttemptAnswerRow, $$AttemptAnswersTableReferences),
          AttemptAnswerRow,
          PrefetchHooks Function({bool attemptId})
        > {
  $$AttemptAnswersTableTableManager(
    _$PracticeDatabase db,
    $AttemptAnswersTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AttemptAnswersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AttemptAnswersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AttemptAnswersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> attemptId = const Value.absent(),
                Value<String> questionKey = const Value.absent(),
                Value<String> unitId = const Value.absent(),
                Value<String> answerText = const Value.absent(),
                Value<bool> isFlagged = const Value.absent(),
                Value<bool?> isCorrect = const Value.absent(),
                Value<double?> awardedScore = const Value.absent(),
                Value<String?> scoreSource = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AttemptAnswersCompanion(
                attemptId: attemptId,
                questionKey: questionKey,
                unitId: unitId,
                answerText: answerText,
                isFlagged: isFlagged,
                isCorrect: isCorrect,
                awardedScore: awardedScore,
                scoreSource: scoreSource,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required int attemptId,
                required String questionKey,
                required String unitId,
                Value<String> answerText = const Value.absent(),
                Value<bool> isFlagged = const Value.absent(),
                Value<bool?> isCorrect = const Value.absent(),
                Value<double?> awardedScore = const Value.absent(),
                Value<String?> scoreSource = const Value.absent(),
                required int updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => AttemptAnswersCompanion.insert(
                attemptId: attemptId,
                questionKey: questionKey,
                unitId: unitId,
                answerText: answerText,
                isFlagged: isFlagged,
                isCorrect: isCorrect,
                awardedScore: awardedScore,
                scoreSource: scoreSource,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AttemptAnswersTable, AttemptAnswerRow>(table),
                  $$AttemptAnswersTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({attemptId = false}) {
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
                    if (attemptId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.attemptId,
                        referencedTable: $$AttemptAnswersTableReferences
                            ._attemptIdTable(db),
                        referencedColumn: $$AttemptAnswersTableReferences
                            ._attemptIdTable(db)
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

typedef $$AttemptAnswersTableProcessedTableManager =
    ProcessedTableManager<
      _$PracticeDatabase,
      $AttemptAnswersTable,
      AttemptAnswerRow,
      $$AttemptAnswersTableFilterComposer,
      $$AttemptAnswersTableOrderingComposer,
      $$AttemptAnswersTableAnnotationComposer,
      $$AttemptAnswersTableCreateCompanionBuilder,
      $$AttemptAnswersTableUpdateCompanionBuilder,
      (AttemptAnswerRow, $$AttemptAnswersTableReferences),
      AttemptAnswerRow,
      PrefetchHooks Function({bool attemptId})
    >;
typedef $$WrongBookEntriesTableCreateCompanionBuilder =
    WrongBookEntriesCompanion Function({
      required String questionKey,
      required String paperId,
      required String unitId,
      required String examType,
      required int year,
      required String sectionKind,
      required int questionNumber,
      Value<int> wrongCount,
      Value<String> lastWrongAnswer,
      required int lastWrongAt,
      Value<String> status,
      Value<int?> masteredAt,
      Value<String> userNote,
      Value<int> rowid,
    });
typedef $$WrongBookEntriesTableUpdateCompanionBuilder =
    WrongBookEntriesCompanion Function({
      Value<String> questionKey,
      Value<String> paperId,
      Value<String> unitId,
      Value<String> examType,
      Value<int> year,
      Value<String> sectionKind,
      Value<int> questionNumber,
      Value<int> wrongCount,
      Value<String> lastWrongAnswer,
      Value<int> lastWrongAt,
      Value<String> status,
      Value<int?> masteredAt,
      Value<String> userNote,
      Value<int> rowid,
    });

class $$WrongBookEntriesTableFilterComposer
    extends Composer<_$PracticeDatabase, $WrongBookEntriesTable> {
  $$WrongBookEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get questionKey => $composableBuilder(
    column: $table.questionKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get paperId => $composableBuilder(
    column: $table.paperId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get unitId => $composableBuilder(
    column: $table.unitId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get examType => $composableBuilder(
    column: $table.examType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get year => $composableBuilder(
    column: $table.year,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sectionKind => $composableBuilder(
    column: $table.sectionKind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get questionNumber => $composableBuilder(
    column: $table.questionNumber,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get wrongCount => $composableBuilder(
    column: $table.wrongCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastWrongAnswer => $composableBuilder(
    column: $table.lastWrongAnswer,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastWrongAt => $composableBuilder(
    column: $table.lastWrongAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get masteredAt => $composableBuilder(
    column: $table.masteredAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userNote => $composableBuilder(
    column: $table.userNote,
    builder: (column) => ColumnFilters(column),
  );
}

class $$WrongBookEntriesTableOrderingComposer
    extends Composer<_$PracticeDatabase, $WrongBookEntriesTable> {
  $$WrongBookEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get questionKey => $composableBuilder(
    column: $table.questionKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get paperId => $composableBuilder(
    column: $table.paperId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get unitId => $composableBuilder(
    column: $table.unitId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get examType => $composableBuilder(
    column: $table.examType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get year => $composableBuilder(
    column: $table.year,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sectionKind => $composableBuilder(
    column: $table.sectionKind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get questionNumber => $composableBuilder(
    column: $table.questionNumber,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get wrongCount => $composableBuilder(
    column: $table.wrongCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastWrongAnswer => $composableBuilder(
    column: $table.lastWrongAnswer,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastWrongAt => $composableBuilder(
    column: $table.lastWrongAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get masteredAt => $composableBuilder(
    column: $table.masteredAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userNote => $composableBuilder(
    column: $table.userNote,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$WrongBookEntriesTableAnnotationComposer
    extends Composer<_$PracticeDatabase, $WrongBookEntriesTable> {
  $$WrongBookEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get questionKey => $composableBuilder(
    column: $table.questionKey,
    builder: (column) => column,
  );

  GeneratedColumn<String> get paperId =>
      $composableBuilder(column: $table.paperId, builder: (column) => column);

  GeneratedColumn<String> get unitId =>
      $composableBuilder(column: $table.unitId, builder: (column) => column);

  GeneratedColumn<String> get examType =>
      $composableBuilder(column: $table.examType, builder: (column) => column);

  GeneratedColumn<int> get year =>
      $composableBuilder(column: $table.year, builder: (column) => column);

  GeneratedColumn<String> get sectionKind => $composableBuilder(
    column: $table.sectionKind,
    builder: (column) => column,
  );

  GeneratedColumn<int> get questionNumber => $composableBuilder(
    column: $table.questionNumber,
    builder: (column) => column,
  );

  GeneratedColumn<int> get wrongCount => $composableBuilder(
    column: $table.wrongCount,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastWrongAnswer => $composableBuilder(
    column: $table.lastWrongAnswer,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastWrongAt => $composableBuilder(
    column: $table.lastWrongAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<int> get masteredAt => $composableBuilder(
    column: $table.masteredAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get userNote =>
      $composableBuilder(column: $table.userNote, builder: (column) => column);
}

class $$WrongBookEntriesTableTableManager
    extends
        RootTableManager<
          _$PracticeDatabase,
          $WrongBookEntriesTable,
          WrongBookEntryRow,
          $$WrongBookEntriesTableFilterComposer,
          $$WrongBookEntriesTableOrderingComposer,
          $$WrongBookEntriesTableAnnotationComposer,
          $$WrongBookEntriesTableCreateCompanionBuilder,
          $$WrongBookEntriesTableUpdateCompanionBuilder,
          (
            WrongBookEntryRow,
            BaseReferences<
              _$PracticeDatabase,
              $WrongBookEntriesTable,
              WrongBookEntryRow
            >,
          ),
          WrongBookEntryRow,
          PrefetchHooks Function()
        > {
  $$WrongBookEntriesTableTableManager(
    _$PracticeDatabase db,
    $WrongBookEntriesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$WrongBookEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$WrongBookEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$WrongBookEntriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> questionKey = const Value.absent(),
                Value<String> paperId = const Value.absent(),
                Value<String> unitId = const Value.absent(),
                Value<String> examType = const Value.absent(),
                Value<int> year = const Value.absent(),
                Value<String> sectionKind = const Value.absent(),
                Value<int> questionNumber = const Value.absent(),
                Value<int> wrongCount = const Value.absent(),
                Value<String> lastWrongAnswer = const Value.absent(),
                Value<int> lastWrongAt = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<int?> masteredAt = const Value.absent(),
                Value<String> userNote = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => WrongBookEntriesCompanion(
                questionKey: questionKey,
                paperId: paperId,
                unitId: unitId,
                examType: examType,
                year: year,
                sectionKind: sectionKind,
                questionNumber: questionNumber,
                wrongCount: wrongCount,
                lastWrongAnswer: lastWrongAnswer,
                lastWrongAt: lastWrongAt,
                status: status,
                masteredAt: masteredAt,
                userNote: userNote,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String questionKey,
                required String paperId,
                required String unitId,
                required String examType,
                required int year,
                required String sectionKind,
                required int questionNumber,
                Value<int> wrongCount = const Value.absent(),
                Value<String> lastWrongAnswer = const Value.absent(),
                required int lastWrongAt,
                Value<String> status = const Value.absent(),
                Value<int?> masteredAt = const Value.absent(),
                Value<String> userNote = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => WrongBookEntriesCompanion.insert(
                questionKey: questionKey,
                paperId: paperId,
                unitId: unitId,
                examType: examType,
                year: year,
                sectionKind: sectionKind,
                questionNumber: questionNumber,
                wrongCount: wrongCount,
                lastWrongAnswer: lastWrongAnswer,
                lastWrongAt: lastWrongAt,
                status: status,
                masteredAt: masteredAt,
                userNote: userNote,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$WrongBookEntriesTable, WrongBookEntryRow>(table),
                  BaseReferences<
                    _$PracticeDatabase,
                    $WrongBookEntriesTable,
                    WrongBookEntryRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$WrongBookEntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$PracticeDatabase,
      $WrongBookEntriesTable,
      WrongBookEntryRow,
      $$WrongBookEntriesTableFilterComposer,
      $$WrongBookEntriesTableOrderingComposer,
      $$WrongBookEntriesTableAnnotationComposer,
      $$WrongBookEntriesTableCreateCompanionBuilder,
      $$WrongBookEntriesTableUpdateCompanionBuilder,
      (
        WrongBookEntryRow,
        BaseReferences<
          _$PracticeDatabase,
          $WrongBookEntriesTable,
          WrongBookEntryRow
        >,
      ),
      WrongBookEntryRow,
      PrefetchHooks Function()
    >;
typedef $$AiExplanationsTableCreateCompanionBuilder =
    AiExplanationsCompanion Function({
      required String cacheKey,
      required String kind,
      required String questionKey,
      required String modelName,
      required String contentMarkdown,
      Value<double?> suggestedScore,
      required int createdAt,
      Value<int> rowid,
    });
typedef $$AiExplanationsTableUpdateCompanionBuilder =
    AiExplanationsCompanion Function({
      Value<String> cacheKey,
      Value<String> kind,
      Value<String> questionKey,
      Value<String> modelName,
      Value<String> contentMarkdown,
      Value<double?> suggestedScore,
      Value<int> createdAt,
      Value<int> rowid,
    });

class $$AiExplanationsTableFilterComposer
    extends Composer<_$PracticeDatabase, $AiExplanationsTable> {
  $$AiExplanationsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get cacheKey => $composableBuilder(
    column: $table.cacheKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get questionKey => $composableBuilder(
    column: $table.questionKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get modelName => $composableBuilder(
    column: $table.modelName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get contentMarkdown => $composableBuilder(
    column: $table.contentMarkdown,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get suggestedScore => $composableBuilder(
    column: $table.suggestedScore,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AiExplanationsTableOrderingComposer
    extends Composer<_$PracticeDatabase, $AiExplanationsTable> {
  $$AiExplanationsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get cacheKey => $composableBuilder(
    column: $table.cacheKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get questionKey => $composableBuilder(
    column: $table.questionKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get modelName => $composableBuilder(
    column: $table.modelName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get contentMarkdown => $composableBuilder(
    column: $table.contentMarkdown,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get suggestedScore => $composableBuilder(
    column: $table.suggestedScore,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AiExplanationsTableAnnotationComposer
    extends Composer<_$PracticeDatabase, $AiExplanationsTable> {
  $$AiExplanationsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get cacheKey =>
      $composableBuilder(column: $table.cacheKey, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get questionKey => $composableBuilder(
    column: $table.questionKey,
    builder: (column) => column,
  );

  GeneratedColumn<String> get modelName =>
      $composableBuilder(column: $table.modelName, builder: (column) => column);

  GeneratedColumn<String> get contentMarkdown => $composableBuilder(
    column: $table.contentMarkdown,
    builder: (column) => column,
  );

  GeneratedColumn<double> get suggestedScore => $composableBuilder(
    column: $table.suggestedScore,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$AiExplanationsTableTableManager
    extends
        RootTableManager<
          _$PracticeDatabase,
          $AiExplanationsTable,
          AiExplanationRow,
          $$AiExplanationsTableFilterComposer,
          $$AiExplanationsTableOrderingComposer,
          $$AiExplanationsTableAnnotationComposer,
          $$AiExplanationsTableCreateCompanionBuilder,
          $$AiExplanationsTableUpdateCompanionBuilder,
          (
            AiExplanationRow,
            BaseReferences<
              _$PracticeDatabase,
              $AiExplanationsTable,
              AiExplanationRow
            >,
          ),
          AiExplanationRow,
          PrefetchHooks Function()
        > {
  $$AiExplanationsTableTableManager(
    _$PracticeDatabase db,
    $AiExplanationsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AiExplanationsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AiExplanationsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AiExplanationsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> cacheKey = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> questionKey = const Value.absent(),
                Value<String> modelName = const Value.absent(),
                Value<String> contentMarkdown = const Value.absent(),
                Value<double?> suggestedScore = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AiExplanationsCompanion(
                cacheKey: cacheKey,
                kind: kind,
                questionKey: questionKey,
                modelName: modelName,
                contentMarkdown: contentMarkdown,
                suggestedScore: suggestedScore,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String cacheKey,
                required String kind,
                required String questionKey,
                required String modelName,
                required String contentMarkdown,
                Value<double?> suggestedScore = const Value.absent(),
                required int createdAt,
                Value<int> rowid = const Value.absent(),
              }) => AiExplanationsCompanion.insert(
                cacheKey: cacheKey,
                kind: kind,
                questionKey: questionKey,
                modelName: modelName,
                contentMarkdown: contentMarkdown,
                suggestedScore: suggestedScore,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AiExplanationsTable, AiExplanationRow>(table),
                  BaseReferences<
                    _$PracticeDatabase,
                    $AiExplanationsTable,
                    AiExplanationRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AiExplanationsTableProcessedTableManager =
    ProcessedTableManager<
      _$PracticeDatabase,
      $AiExplanationsTable,
      AiExplanationRow,
      $$AiExplanationsTableFilterComposer,
      $$AiExplanationsTableOrderingComposer,
      $$AiExplanationsTableAnnotationComposer,
      $$AiExplanationsTableCreateCompanionBuilder,
      $$AiExplanationsTableUpdateCompanionBuilder,
      (
        AiExplanationRow,
        BaseReferences<
          _$PracticeDatabase,
          $AiExplanationsTable,
          AiExplanationRow
        >,
      ),
      AiExplanationRow,
      PrefetchHooks Function()
    >;
typedef $$PracticeSettingsRowsTableCreateCompanionBuilder =
    PracticeSettingsRowsCompanion Function({
      required String key,
      required String value,
      Value<int> rowid,
    });
typedef $$PracticeSettingsRowsTableUpdateCompanionBuilder =
    PracticeSettingsRowsCompanion Function({
      Value<String> key,
      Value<String> value,
      Value<int> rowid,
    });

class $$PracticeSettingsRowsTableFilterComposer
    extends Composer<_$PracticeDatabase, $PracticeSettingsRowsTable> {
  $$PracticeSettingsRowsTableFilterComposer({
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
}

class $$PracticeSettingsRowsTableOrderingComposer
    extends Composer<_$PracticeDatabase, $PracticeSettingsRowsTable> {
  $$PracticeSettingsRowsTableOrderingComposer({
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
}

class $$PracticeSettingsRowsTableAnnotationComposer
    extends Composer<_$PracticeDatabase, $PracticeSettingsRowsTable> {
  $$PracticeSettingsRowsTableAnnotationComposer({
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
}

class $$PracticeSettingsRowsTableTableManager
    extends
        RootTableManager<
          _$PracticeDatabase,
          $PracticeSettingsRowsTable,
          PracticeSettingsRow,
          $$PracticeSettingsRowsTableFilterComposer,
          $$PracticeSettingsRowsTableOrderingComposer,
          $$PracticeSettingsRowsTableAnnotationComposer,
          $$PracticeSettingsRowsTableCreateCompanionBuilder,
          $$PracticeSettingsRowsTableUpdateCompanionBuilder,
          (
            PracticeSettingsRow,
            BaseReferences<
              _$PracticeDatabase,
              $PracticeSettingsRowsTable,
              PracticeSettingsRow
            >,
          ),
          PracticeSettingsRow,
          PrefetchHooks Function()
        > {
  $$PracticeSettingsRowsTableTableManager(
    _$PracticeDatabase db,
    $PracticeSettingsRowsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PracticeSettingsRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PracticeSettingsRowsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$PracticeSettingsRowsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> key = const Value.absent(),
                Value<String> value = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PracticeSettingsRowsCompanion(
                key: key,
                value: value,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String key,
                required String value,
                Value<int> rowid = const Value.absent(),
              }) => PracticeSettingsRowsCompanion.insert(
                key: key,
                value: value,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PracticeSettingsRowsTable, PracticeSettingsRow>(
                    table,
                  ),
                  BaseReferences<
                    _$PracticeDatabase,
                    $PracticeSettingsRowsTable,
                    PracticeSettingsRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PracticeSettingsRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$PracticeDatabase,
      $PracticeSettingsRowsTable,
      PracticeSettingsRow,
      $$PracticeSettingsRowsTableFilterComposer,
      $$PracticeSettingsRowsTableOrderingComposer,
      $$PracticeSettingsRowsTableAnnotationComposer,
      $$PracticeSettingsRowsTableCreateCompanionBuilder,
      $$PracticeSettingsRowsTableUpdateCompanionBuilder,
      (
        PracticeSettingsRow,
        BaseReferences<
          _$PracticeDatabase,
          $PracticeSettingsRowsTable,
          PracticeSettingsRow
        >,
      ),
      PracticeSettingsRow,
      PrefetchHooks Function()
    >;

class $PracticeDatabaseManager {
  final _$PracticeDatabase _db;
  $PracticeDatabaseManager(this._db);
  $$PracticeAttemptsTableTableManager get practiceAttempts =>
      $$PracticeAttemptsTableTableManager(_db, _db.practiceAttempts);
  $$AttemptAnswersTableTableManager get attemptAnswers =>
      $$AttemptAnswersTableTableManager(_db, _db.attemptAnswers);
  $$WrongBookEntriesTableTableManager get wrongBookEntries =>
      $$WrongBookEntriesTableTableManager(_db, _db.wrongBookEntries);
  $$AiExplanationsTableTableManager get aiExplanations =>
      $$AiExplanationsTableTableManager(_db, _db.aiExplanations);
  $$PracticeSettingsRowsTableTableManager get practiceSettingsRows =>
      $$PracticeSettingsRowsTableTableManager(_db, _db.practiceSettingsRows);
}
