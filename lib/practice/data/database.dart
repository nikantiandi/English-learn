import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;

import 'tables.dart';

part 'database.g.dart';

@DriftDatabase(
  tables: [
    PracticeAttempts,
    AttemptAnswers,
    WrongBookEntries,
    AiExplanations,
    PracticeSettingsRows,
  ],
)
class PracticeDatabase extends _$PracticeDatabase {
  PracticeDatabase(super.e);

  @override
  int get schemaVersion => 1;

  static const _indexes = [
    'CREATE INDEX IF NOT EXISTS idx_attempts_status_updated '
        'ON practice_attempts(status, updated_at)',
    'CREATE INDEX IF NOT EXISTS idx_attempts_paper_status '
        'ON practice_attempts(paper_id, status)',
    'CREATE INDEX IF NOT EXISTS idx_wrong_book_filter '
        'ON wrong_book_entries(status, exam_type, section_kind, last_wrong_at)',
    'CREATE INDEX IF NOT EXISTS idx_ai_question '
        'ON ai_explanations(question_key)',
  ];

  Future<void> _ensureIndexes() async {
    for (final stmt in _indexes) {
      await customStatement(stmt);
    }
  }

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (m) async {
        await m.createAll();
        await _ensureIndexes();
      },
      beforeOpen: (details) async {
        await customStatement('PRAGMA foreign_keys = ON');
      },
    );
  }

  static PracticeDatabase open({String? directory}) {
    final base = directory ??
        p.join(
          Platform.environment['APPDATA'] ?? Directory.current.path,
          'English-learn',
        );
    Directory(base).createSync(recursive: true);
    final file = File(p.join(base, 'practice.sqlite'));
    return PracticeDatabase(NativeDatabase.createInBackground(file));
  }
}
