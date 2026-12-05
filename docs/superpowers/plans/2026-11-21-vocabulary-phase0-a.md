# 单词背诵 · 阶段 0 + A 实施计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在现有 Flutter Windows 应用中落地单词背诵的地基：验证 FSRS-6 原生引擎可用，建立 SQLite/Drift 数据层、领域时钟与四连对规则、内置词库种子，以及可浏览的今日/词库界面。

**Architecture:** 新建 `lib/vocabulary/` 子系统，严格分为纯 Dart `domain`、Drift `data`、`application` 控制器和 `presentation` 界面。`VocabularyController` 与现有 `AppState` 并列通过 Provider 提供；听力模块不改。阶段 A 只交付“可浏览、可计数”的工作区，学习与复习闭环在后续计划中实现。

**Tech Stack:** Flutter 3.50.0 / Dart 3.14.0；`fsrs_dart 0.2.0`（官方 FSRS-6 Rust 引擎，FFI）；Drift + SQLite；Provider；`material_ui` 现有 UI 栈。

**Spec:** `docs/superpowers/specs/2026-11-21-vocabulary-mvp-design.md`

## Global Constraints

- 仅支持 Windows 桌面；沿用现有 `material_ui`、`AppColors`、浅黄绿风格与中文文案。
- 项目当前**不是 git 仓库**。本计划中的“Checkpoint”代替提交：运行 `flutter analyze` / 定向 `flutter test`，记录实际输出，不创建 git 仓库、不执行 `git commit`。
- 领域层（`lib/vocabulary/domain/`）只允许纯 Dart；不得 import Flutter、Drift、Provider。时间统一通过 `Clock` 注入，禁止在领域层调用 `DateTime.now()`。
- `fsrs_dart` 固定 `0.2.0`；`enableFuzz: false`；学习/复习步骤均 10 分钟；目标回忆率从设置读取（阶段 A 默认 0.90）。
- 时间戳存 ISO-8601 UTC 文本；用户到期日存 `yyyy-MM-dd` 本地日历日；不得用 `timestamp + 86400*n` 推本地日期。
- 学习数据数据库：`%APPDATA%\English-learn\vocabulary.sqlite`。测试使用 Drift 内存库，不读写用户 APPDATA。
- 不引入账号、云同步、网络请求、音频、系统通知。
- 所有新用户可见文案使用中文；不复制第三方词库、例句、品牌或界面资产。
- 每个任务结束必须通过该任务的定向测试；阶段 A 结束必须通过全量 `flutter analyze` 与 `flutter test`。
- 现有 `test/` 下的听力测试必须保持通过；修改 `ShellScreen`/`TopStrip`/`Sidebar` 时不得改变听力行为。

---

### Task 1: 依赖与 FSRS-6 原生冒烟（阶段 0 门禁）

**Files:**
- Modify: `pubspec.yaml`
- Create: `test/vocabulary/fsrs_smoke_test.dart`

**Interfaces:**
- Consumes: 无。
- Produces: `fsrs_dart`、Drift、sqlite3 等依赖可用；确认 Windows release 包含 FSRS 原生库。

- [ ] **Step 1: 添加依赖**

在 `D:\English-learn\app` 执行：

```bash
flutter pub add fsrs_dart:0.2.0 drift sqlite3_flutter_libs sqlite3 uuid csv
flutter pub add --dev drift_dev build_runner
```

打开 `pubspec.yaml`，把 `fsrs_dart` 改为精确版本（不带 `^`）：

```yaml
dependencies:
  fsrs_dart: 0.2.0
```

确认 `uuid`、`csv`、`drift`、`sqlite3`、`sqlite3_flutter_libs` 已出现在 `dependencies`，`drift_dev`、`build_runner` 出现在 `dev_dependencies`。

- [ ] **Step 2: 写失败测试**

创建 `test/vocabulary/fsrs_smoke_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:fsrs_dart/fsrs_dart.dart';

void main() {
  test('fsrs_dart loads and schedules deterministically', () {
    final fsrs = Fsrs(
      desiredRetention: 0.9,
      learningSteps: const [Duration(minutes: 10)],
      relearningSteps: const [Duration(minutes: 10)],
      enableShortTerm: true,
      enableFuzz: false,
    );
    addTearDown(fsrs.close);

    final now = DateTime.utc(2026, 11, 21, 8);
    final card = fsrs.createEmptyCard(now: now);

    final preview = fsrs.repeat(card, now: now);
    expect(
      preview.keys,
      containsAll([FsrsRating.again, FsrsRating.hard, FsrsRating.good]),
    );

    final first = fsrs.next(card, FsrsRating.good, now: now);
    expect(first.card.due.isAfter(now), isTrue);
    expect(first.card.stability, isNotNull);
    expect(first.card.stability, greaterThan(0));

    final second = fsrs.next(card, FsrsRating.good, now: now);
    expect(second.card.due, first.card.due);
    expect(second.card.stability, first.card.stability);
  });
}
```

- [ ] **Step 3: 运行测试**

```bash
flutter test test/vocabulary/fsrs_smoke_test.dart -r expanded
```

预期：PASS。如果出现 `Failed to load dynamic library`，先执行：

```bash
dart test test/vocabulary/fsrs_smoke_test.dart -r expanded
```

记录哪一个 runner 能加载原生库。若两者都失败，停止本计划，按设计 ADR-V4 回退为纯 Dart FSRS-6 适配并先更新设计，不得继续后面任务。

- [ ] **Step 4: 验证 Windows release 打包了原生库**

```bash
flutter build windows --release
find build/windows/x64/runner/Release -maxdepth 2 -iname "*fsrs*" -o -iname "native_assets.json"
grep -i "fsrs" build/windows/x64/runner/Release/native_assets.json || true
```

预期：存在 `fsrs_dart` 相关的 DLL/清单条目，或 `native_assets.json` 中有 `fsrs_dart`。若清单为空且没有 DLL，停止并更新设计，不得把“未打包原生库”当成通过。

> 实施记录（2026-11-21）：本机 GitHub 直连超时，`fsrs_dart` 的 15 秒预编译下载失败后退回 Rust 构建，但包内缺少 `rust-toolchain.toml`；Rust 也未安装。改用 `ghproxy.net` 镜像下载 `windows_x64_fsrs_dart.dll`（SHA-256 `f90df933…`）与 `sqlite3.x64.windows.dll`（SHA-256 `643956b0…`），放入两个包 hook 的 `prebuilt_cache`/`download-…` 目录后，`flutter test` 与 release 构建均通过。已新增 `tool/prepare_native_assets.sh`，用于 `flutter clean` 后恢复这两个缓存；release 目录实际包含 `fsrs_dart.dll` 与 `sqlite3.dll`，`native_assets.json` 不再生成。

- [ ] **Step 5: Checkpoint**

```bash
flutter analyze
flutter test test/vocabulary/fsrs_smoke_test.dart -r expanded
```

记录实际命令输出。不要创建 git 提交。

---

### Task 2: Clock 与 LocalDate

**Files:**
- Create: `lib/vocabulary/domain/clock.dart`
- Create: `lib/vocabulary/domain/local_date.dart`
- Test: `test/vocabulary/clock_local_date_test.dart`

**Interfaces:**
- Consumes: 无。
- Produces:
  - `abstract interface class Clock { DateTime nowUtc(); DateTime nowLocal(); }`
  - `class SystemClock implements Clock`
  - `class FixedClock implements Clock`
  - `class LocalDate implements Comparable<LocalDate>`，含 `LocalDate.fromDateTime`、`LocalDate.today(Clock)`、`tryParse`、`toString()`、`addDays`、比较与相等。

- [ ] **Step 1: 写失败测试**

创建 `test/vocabulary/clock_local_date_test.dart`：

```dart
import 'package:bilisub_studio/vocabulary/domain/clock.dart';
import 'package:bilisub_studio/vocabulary/domain/local_date.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LocalDate', () {
    test('extracts calendar date from a late-night DateTime', () {
      final date = LocalDate.fromDateTime(DateTime(2026, 11, 21, 23, 59, 59));
      expect(date, const LocalDate(2026, 11, 21));
      expect(date.toString(), '2026-11-21');
    });

    test('parses and rejects invalid values', () {
      expect(LocalDate.tryParse('2026-11-21'), const LocalDate(2026, 11, 21));
      expect(LocalDate.tryParse('2026-13-01'), isNull);
      expect(LocalDate.tryParse('not-a-date'), isNull);
    });

    test('adds days across month and year boundaries', () {
      expect(
        const LocalDate(2026, 12, 31).addDays(1),
        const LocalDate(2027, 1, 1),
      );
      expect(
        const LocalDate(2026, 3, 1).addDays(-1),
        const LocalDate(2026, 2, 28),
      );
    });

    test('compares and hashes by value', () {
      const a = LocalDate(2026, 11, 21);
      const b = LocalDate(2026, 11, 22);
      expect(a.isBefore(b), isTrue);
      expect(b.isAfter(a), isTrue);
      expect(a, const LocalDate(2026, 11, 21));
      expect(a.hashCode, const LocalDate(2026, 11, 21).hashCode);
    });
  });

  group('FixedClock', () {
    test('exposes the injected instant for UTC and local time', () {
      final clock = FixedClock(DateTime(2026, 11, 21, 9, 30));
      expect(clock.nowLocal(), DateTime(2026, 11, 21, 9, 30));
      expect(clock.nowUtc().isUtc, isTrue);
      expect(
        clock.nowUtc(),
        DateTime(2026, 11, 21, 9, 30).toUtc(),
      );
    });

    test('advances deterministically', () {
      final clock = FixedClock(DateTime(2026, 11, 21, 9));
      clock.advance(const Duration(days: 1));
      expect(clock.nowLocal(), DateTime(2026, 11, 22, 9));
    });
  });
}
```

- [ ] **Step 2: 运行测试确认失败**

```bash
flutter test test/vocabulary/clock_local_date_test.dart -r expanded
```

预期：FAIL，提示找不到 `clock.dart` / `local_date.dart`。

- [ ] **Step 3: 实现 Clock**

创建 `lib/vocabulary/domain/clock.dart`：

```dart
/// 领域层唯一的时间入口。领域代码不得直接调用 DateTime.now()。
abstract interface class Clock {
  DateTime nowUtc();
  DateTime nowLocal();
}

class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime nowUtc() => DateTime.now().toUtc();

  @override
  DateTime nowLocal() => DateTime.now();
}

class FixedClock implements Clock {
  FixedClock(this.instant);

  DateTime instant;

  void advance(Duration duration) {
    instant = instant.add(duration);
  }

  @override
  DateTime nowUtc() => instant.toUtc();

  @override
  DateTime nowLocal() => instant.toLocal();
}
```

- [ ] **Step 4: 实现 LocalDate**

创建 `lib/vocabulary/domain/local_date.dart`：

```dart
import 'package:meta/meta.dart';

import 'clock.dart';

@immutable
class LocalDate implements Comparable<LocalDate> {
  const LocalDate(this.year, this.month, this.day)
    : assert(month >= 1 && month <= 12),
      assert(day >= 1 && day <= 31);

  final int year;
  final int month;
  final int day;

  factory LocalDate.fromDateTime(DateTime value) {
    return LocalDate(value.year, value.month, value.day);
  }

  factory LocalDate.today(Clock clock) {
    return LocalDate.fromDateTime(clock.nowLocal());
  }

  static LocalDate? tryParse(String? value) {
    if (value == null) return null;
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
    if (match == null) return null;
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final normalized = DateTime(year, month, day);
    if (normalized.year != year ||
        normalized.month != month ||
        normalized.day != day) {
      return null;
    }
    return LocalDate(year, month, day);
  }

  DateTime toLocalDateTime() => DateTime(year, month, day);

  LocalDate addDays(int days) {
    return LocalDate.fromDateTime(
      DateTime(year, month, day).add(Duration(days: days)),
    );
  }

  bool isBefore(LocalDate other) => compareTo(other) < 0;
  bool isAfter(LocalDate other) => compareTo(other) > 0;

  @override
  int compareTo(LocalDate other) {
    if (year != other.year) return year.compareTo(other.year);
    if (month != other.month) return month.compareTo(other.month);
    return day.compareTo(other.day);
  }

  @override
  String toString() {
    final m = month.toString().padLeft(2, '0');
    final d = day.toString().padLeft(2, '0');
    return '$year-$m-$d';
  }

  @override
  bool operator ==(Object other) {
    return other is LocalDate &&
        other.year == year &&
        other.month == month &&
        other.day == day;
  }

  @override
  int get hashCode => Object.hash(year, month, day);
}
```

- [ ] **Step 5: 运行测试确认通过**

```bash
flutter test test/vocabulary/clock_local_date_test.dart -r expanded
```

预期：全部 PASS。

- [ ] **Step 6: Checkpoint**

```bash
flutter analyze lib/vocabulary/domain test/vocabulary/clock_local_date_test.dart
```

---

### Task 3: 领域模型与序列化

**Files:**
- Create: `lib/vocabulary/domain/models.dart`
- Test: `test/vocabulary/models_test.dart`

**Interfaces:**
- Consumes: `LocalDate`。
- Produces:
  - 枚举：`CurriculumState`、`Rating`、`QuestionType`、`SessionKind`、`SessionStatus`。
  - `Word`、`Sense`、`Deck`、`VocabularySettings`、`WordProgress`、`StudyEventRecord`、`StudySessionRecord`。
  - `VocabularySettings.defaults`、`copyWith`。
  - `WordProgress.copyWith`、`toJson`、`fromJson`。

- [ ] **Step 1: 写失败测试**

创建 `test/vocabulary/models_test.dart`：

```dart
import 'package:bilisub_studio/vocabulary/domain/local_date.dart';
import 'package:bilisub_studio/vocabulary/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('settings expose the spec defaults', () {
    const settings = VocabularySettings.defaults();
    expect(settings.dailyNewGoal, 10);
    expect(settings.learnBatchSize, 10);
    expect(settings.reviewBatchSize, 20);
    expect(settings.desiredRetention, 0.90);
    expect(settings.dailyMinuteBudget, 15);
    expect(settings.learnSpellingEnabled, isFalse);
    expect(settings.reviewSpellingEnabled, isFalse);
    expect(settings.reviewMeaningChoiceEnabled, isFalse);
    expect(settings.autoMasterSuggestion, isTrue);
  });

  test('word progress copyWith keeps untouched fields', () {
    final progress = WordProgress(
      wordId: 'w1',
      curriculumState: CurriculumState.learning,
      consecutiveCorrect: 2,
      streakDays: const [LocalDate(2026, 11, 21)],
      firstIntroducedAt: DateTime.utc(2026, 11, 21, 8),
      dueAt: DateTime.utc(2026, 11, 21, 8, 10),
      dueDate: const LocalDate(2026, 11, 21),
      fsrsState: FsrsState.newCard,
      updatedAt: DateTime.utc(2026, 11, 21, 8),
    );
    final next = progress.copyWith(consecutiveCorrect: 3);
    expect(next.wordId, 'w1');
    expect(next.consecutiveCorrect, 3);
    expect(next.curriculumState, CurriculumState.learning);
    expect(next.streakDays.single, const LocalDate(2026, 11, 21));
  });

  test('word progress survives a JSON round trip', () {
    final progress = WordProgress(
      wordId: 'w1',
      curriculumState: CurriculumState.learned,
      consecutiveCorrect: 4,
      streakDays: const [
        LocalDate(2026, 11, 20),
        LocalDate(2026, 11, 21),
      ],
      baseLearningCompleteAt: DateTime.utc(2026, 11, 21, 9),
      firstIntroducedAt: DateTime.utc(2026, 11, 20, 8),
      lastReviewedAt: DateTime.utc(2026, 11, 21, 9),
      dueAt: DateTime.utc(2026, 11, 25, 9),
      dueDate: const LocalDate(2026, 11, 25),
      intervalDays: 4,
      fsrsStability: 3.2,
      fsrsDifficulty: 4.1,
      fsrsState: FsrsState.review,
      fsrsStep: 0,
      fsrsReps: 4,
      fsrsLapses: 0,
      reviewCount: 2,
      lapseCount: 0,
      lastRating: Rating.good,
      elapsedDaysAtReview: 1.0,
      desiredRetention: 0.9,
      updatedAt: DateTime.utc(2026, 11, 21, 9),
    );
    final restored = WordProgress.fromJson(progress.toJson());
    expect(restored.wordId, progress.wordId);
    expect(restored.curriculumState, progress.curriculumState);
    expect(restored.consecutiveCorrect, 4);
    expect(restored.streakDays, progress.streakDays);
    expect(restored.dueDate, progress.dueDate);
    expect(restored.fsrsState, progress.fsrsState);
    expect(restored.lastRating, Rating.good);
  });
}
```

- [ ] **Step 2: 运行测试确认失败**

```bash
flutter test test/vocabulary/models_test.dart -r expanded
```

预期：FAIL，找不到 `models.dart`。

- [ ] **Step 3: 实现模型**

创建 `lib/vocabulary/domain/models.dart`。分为基础枚举、内容模型、设置、进度与事件：

```dart
import 'package:meta/meta.dart';

import 'local_date.dart';

enum CurriculumState {
  unseen,
  learning,
  learned,
  relearning,
  suspended,
  known,
  mastered,
}

enum FsrsState { newCard, learning, review, relearning }

enum Rating { again, hard, good }

enum QuestionType {
  meaningChoice,
  delayedRecall,
  finalTest,
  wordToMeaning,
  spelling,
}

enum SessionKind { learn, review }

enum SessionStatus { active, completed, abandoned }

@immutable
class Word {
  const Word({
    required this.id,
    required this.lemma,
    required this.normalizedLemma,
    this.pronunciation,
    required this.partOfSpeech,
    this.frequencyRank,
    required this.sourceId,
    required this.contentLicense,
  });

  final String id;
  final String lemma;
  final String normalizedLemma;
  final String? pronunciation;
  final String partOfSpeech;
  final int? frequencyRank;
  final String sourceId;
  final String contentLicense;
}

@immutable
class Sense {
  const Sense({
    required this.id,
    required this.wordId,
    required this.definition,
    this.example,
    this.exampleTranslation,
    this.senseRank = 1,
  });

  final String id;
  final String wordId;
  final String definition;
  final String? example;
  final String? exampleTranslation;
  final int senseRank;
}

@immutable
class Deck {
  const Deck({
    required this.id,
    required this.name,
    this.description,
    this.isBuiltin = false,
    this.sourceId,
    this.license,
  });

  final String id;
  final String name;
  final String? description;
  final bool isBuiltin;
  final String? sourceId;
  final String? license;
}

@immutable
class VocabularySettings {
  const VocabularySettings({
    required this.dailyNewGoal,
    required this.learnBatchSize,
    required this.reviewBatchSize,
    required this.desiredRetention,
    required this.dailyMinuteBudget,
    required this.learnSpellingEnabled,
    required this.reviewSpellingEnabled,
    required this.reviewMeaningChoiceEnabled,
    required this.autoMasterSuggestion,
  });

  const VocabularySettings.defaults()
    : this(
        dailyNewGoal: 10,
        learnBatchSize: 10,
        reviewBatchSize: 20,
        desiredRetention: 0.90,
        dailyMinuteBudget: 15,
        learnSpellingEnabled: false,
        reviewSpellingEnabled: false,
        reviewMeaningChoiceEnabled: false,
        autoMasterSuggestion: true,
      );

  final int dailyNewGoal;
  final int learnBatchSize;
  final int reviewBatchSize;
  final double desiredRetention;
  final int dailyMinuteBudget;
  final bool learnSpellingEnabled;
  final bool reviewSpellingEnabled;
  final bool reviewMeaningChoiceEnabled;
  final bool autoMasterSuggestion;

  VocabularySettings copyWith({
    int? dailyNewGoal,
    int? learnBatchSize,
    int? reviewBatchSize,
    double? desiredRetention,
    int? dailyMinuteBudget,
    bool? learnSpellingEnabled,
    bool? reviewSpellingEnabled,
    bool? reviewMeaningChoiceEnabled,
    bool? autoMasterSuggestion,
  }) {
    return VocabularySettings(
      dailyNewGoal: dailyNewGoal ?? this.dailyNewGoal,
      learnBatchSize: learnBatchSize ?? this.learnBatchSize,
      reviewBatchSize: reviewBatchSize ?? this.reviewBatchSize,
      desiredRetention: desiredRetention ?? this.desiredRetention,
      dailyMinuteBudget: dailyMinuteBudget ?? this.dailyMinuteBudget,
      learnSpellingEnabled:
          learnSpellingEnabled ?? this.learnSpellingEnabled,
      reviewSpellingEnabled:
          reviewSpellingEnabled ?? this.reviewSpellingEnabled,
      reviewMeaningChoiceEnabled:
          reviewMeaningChoiceEnabled ?? this.reviewMeaningChoiceEnabled,
      autoMasterSuggestion:
          autoMasterSuggestion ?? this.autoMasterSuggestion,
    );
  }
}

@immutable
class WordProgress {
  const WordProgress({
    required this.wordId,
    this.curriculumState = CurriculumState.unseen,
    this.consecutiveCorrect = 0,
    this.streakDays = const <LocalDate>[],
    this.baseLearningCompleteAt,
    this.firstIntroducedAt,
    this.lastReviewedAt,
    this.dueAt,
    this.dueDate,
    this.intervalDays = 0,
    this.fsrsStability,
    this.fsrsDifficulty,
    this.fsrsState = FsrsState.newCard,
    this.fsrsStep = 0,
    this.fsrsReps = 0,
    this.fsrsLapses = 0,
    this.reviewCount = 0,
    this.lapseCount = 0,
    this.lastRating,
    this.elapsedDaysAtReview,
    this.desiredRetention = 0.90,
    this.masteredAt,
    this.suspendedAt,
    required this.updatedAt,
  });

  final String wordId;
  final CurriculumState curriculumState;
  final int consecutiveCorrect;
  final List<LocalDate> streakDays;
  final DateTime? baseLearningCompleteAt;
  final DateTime? firstIntroducedAt;
  final DateTime? lastReviewedAt;
  final DateTime? dueAt;
  final LocalDate? dueDate;
  final int intervalDays;
  final double? fsrsStability;
  final double? fsrsDifficulty;
  final FsrsState fsrsState;
  final int fsrsStep;
  final int fsrsReps;
  final int fsrsLapses;
  final int reviewCount;
  final int lapseCount;
  final Rating? lastRating;
  final double? elapsedDaysAtReview;
  final double desiredRetention;
  final DateTime? masteredAt;
  final DateTime? suspendedAt;
  final DateTime updatedAt;

  WordProgress copyWith({
    CurriculumState? curriculumState,
    int? consecutiveCorrect,
    List<LocalDate>? streakDays,
    DateTime? baseLearningCompleteAt,
    DateTime? firstIntroducedAt,
    DateTime? lastReviewedAt,
    DateTime? dueAt,
    LocalDate? dueDate,
    int? intervalDays,
    double? fsrsStability,
    double? fsrsDifficulty,
    FsrsState? fsrsState,
    int? fsrsStep,
    int? fsrsReps,
    int? fsrsLapses,
    int? reviewCount,
    int? lapseCount,
    Rating? lastRating,
    double? elapsedDaysAtReview,
    double? desiredRetention,
    DateTime? masteredAt,
    DateTime? suspendedAt,
    DateTime? updatedAt,
  }) {
    return WordProgress(
      wordId: wordId,
      curriculumState: curriculumState ?? this.curriculumState,
      consecutiveCorrect: consecutiveCorrect ?? this.consecutiveCorrect,
      streakDays: streakDays ?? this.streakDays,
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
      elapsedDaysAtReview:
          elapsedDaysAtReview ?? this.elapsedDaysAtReview,
      desiredRetention: desiredRetention ?? this.desiredRetention,
      masteredAt: masteredAt ?? this.masteredAt,
      suspendedAt: suspendedAt ?? this.suspendedAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'wordId': wordId,
      'curriculumState': curriculumState.name,
      'consecutiveCorrect': consecutiveCorrect,
      'streakDays': streakDays.map((d) => d.toString()).toList(),
      'baseLearningCompleteAt': baseLearningCompleteAt?.toIso8601String(),
      'firstIntroducedAt': firstIntroducedAt?.toIso8601String(),
      'lastReviewedAt': lastReviewedAt?.toIso8601String(),
      'dueAt': dueAt?.toIso8601String(),
      'dueDate': dueDate?.toString(),
      'intervalDays': intervalDays,
      'fsrsStability': fsrsStability,
      'fsrsDifficulty': fsrsDifficulty,
      'fsrsState': fsrsState.name,
      'fsrsStep': fsrsStep,
      'fsrsReps': fsrsReps,
      'fsrsLapses': fsrsLapses,
      'reviewCount': reviewCount,
      'lapseCount': lapseCount,
      'lastRating': lastRating?.name,
      'elapsedDaysAtReview': elapsedDaysAtReview,
      'desiredRetention': desiredRetention,
      'masteredAt': masteredAt?.toIso8601String(),
      'suspendedAt': suspendedAt?.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory WordProgress.fromJson(Map<String, dynamic> json) {
    DateTime? readDate(Object? value) {
      if (value is! String || value.isEmpty) return null;
      return DateTime.parse(value).toUtc();
    }

    T? readEnum<T extends Enum>(List<T> values, Object? raw) {
      if (raw is! String) return null;
      for (final value in values) {
        if (value.name == raw) return value;
      }
      return null;
    }

    return WordProgress(
      wordId: json['wordId'] as String,
      curriculumState:
          readEnum(CurriculumState.values, json['curriculumState']) ??
          CurriculumState.unseen,
      consecutiveCorrect:
          (json['consecutiveCorrect'] as num?)?.toInt() ?? 0,
      streakDays: (json['streakDays'] as List<dynamic>? ?? const [])
          .map((raw) => LocalDate.tryParse(raw as String?))
          .whereType<LocalDate>()
          .toList(growable: false),
      baseLearningCompleteAt: readDate(json['baseLearningCompleteAt']),
      firstIntroducedAt: readDate(json['firstIntroducedAt']),
      lastReviewedAt: readDate(json['lastReviewedAt']),
      dueAt: readDate(json['dueAt']),
      dueDate: LocalDate.tryParse(json['dueDate'] as String?),
      intervalDays: (json['intervalDays'] as num?)?.toInt() ?? 0,
      fsrsStability: (json['fsrsStability'] as num?)?.toDouble(),
      fsrsDifficulty: (json['fsrsDifficulty'] as num?)?.toDouble(),
      fsrsState:
          readEnum(FsrsState.values, json['fsrsState']) ??
          FsrsState.newCard,
      fsrsStep: (json['fsrsStep'] as num?)?.toInt() ?? 0,
      fsrsReps: (json['fsrsReps'] as num?)?.toInt() ?? 0,
      fsrsLapses: (json['fsrsLapses'] as num?)?.toInt() ?? 0,
      reviewCount: (json['reviewCount'] as num?)?.toInt() ?? 0,
      lapseCount: (json['lapseCount'] as num?)?.toInt() ?? 0,
      lastRating: readEnum(Rating.values, json['lastRating']),
      elapsedDaysAtReview:
          (json['elapsedDaysAtReview'] as num?)?.toDouble(),
      desiredRetention:
          (json['desiredRetention'] as num?)?.toDouble() ?? 0.90,
      masteredAt: readDate(json['masteredAt']),
      suspendedAt: readDate(json['suspendedAt']),
      updatedAt:
          readDate(json['updatedAt']) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}

@immutable
class StudyEventRecord {
  const StudyEventRecord({
    required this.id,
    required this.wordId,
    required this.eventType,
    required this.createdAt,
    this.sessionId,
    this.questionType,
    this.wasCorrect,
    this.rating,
    this.hintUsed = false,
    this.responseMs,
    this.payloadJson,
  });

  final String id;
  final String wordId;
  final String eventType;
  final DateTime createdAt;
  final String? sessionId;
  final QuestionType? questionType;
  final bool? wasCorrect;
  final Rating? rating;
  final bool hintUsed;
  final int? responseMs;
  final String? payloadJson;
}

@immutable
class StudySessionRecord {
  const StudySessionRecord({
    required this.id,
    required this.kind,
    required this.status,
    required this.startedAt,
    required this.queueJson,
    required this.cursor,
    this.deckId,
    this.finishedAt,
    this.targetCount = 0,
    this.batchSize,
    this.summaryJson,
  });

  final String id;
  final SessionKind kind;
  final SessionStatus status;
  final DateTime startedAt;
  final String queueJson;
  final int cursor;
  final String? deckId;
  final DateTime? finishedAt;
  final int targetCount;
  final int? batchSize;
  final String? summaryJson;
}
```

注意：`WordProgress.fromJson` 的 `updatedAt` 兜底使用 Unix epoch，保证领域层不出现 `DateTime.now()`；正常进度永远由仓库写入 `updatedAt`。

- [ ] **Step 4: 运行测试确认通过**

```bash
flutter test test/vocabulary/models_test.dart -r expanded
```

预期：全部 PASS。

- [ ] **Step 5: Checkpoint**

```bash
flutter analyze lib/vocabulary/domain test/vocabulary/models_test.dart
```

---

### Task 4: 四连对与课程状态机

**Files:**
- Create: `lib/vocabulary/domain/curriculum.dart`
- Test: `test/vocabulary/curriculum_test.dart`

**Interfaces:**
- Consumes: `WordProgress`、`CurriculumState`、`Rating`、`LocalDate`。
- Produces:
  - `WordProgress applyCorrectAnswer(WordProgress progress, {required LocalDate today, required DateTime nowUtc, required bool countStreak})`
  - `WordProgress applyWrongAnswer(WordProgress progress, {required DateTime nowUtc})`
  - `WordProgress applyRating(WordProgress progress, {required Rating rating, required LocalDate today, required DateTime nowUtc, required bool hintUsed, required bool wasReviewState})`
  - `bool isBaseLearningComplete(WordProgress progress)`

- [ ] **Step 1: 写失败测试**

创建 `test/vocabulary/curriculum_test.dart`：

```dart
import 'package:bilisub_studio/vocabulary/domain/curriculum.dart';
import 'package:bilisub_studio/vocabulary/domain/local_date.dart';
import 'package:bilisub_studio/vocabulary/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

WordProgress _progress({
  int correct = 0,
  List<LocalDate> days = const [],
  CurriculumState state = CurriculumState.learning,
}) {
  return WordProgress(
    wordId: 'w1',
    curriculumState: state,
    consecutiveCorrect: correct,
    streakDays: days,
    firstIntroducedAt: DateTime.utc(2026, 11, 20, 8),
    updatedAt: DateTime.utc(2026, 11, 20, 8),
  );
}

void main() {
  test('correct answers increment to four and add the local day', () {
    final result = applyCorrectAnswer(
      _progress(),
      today: const LocalDate(2026, 11, 21),
      nowUtc: DateTime.utc(2026, 11, 21, 8),
      countStreak: true,
    );
    expect(result.consecutiveCorrect, 1);
    expect(result.streakDays, const [LocalDate(2026, 11, 21)]);
    expect(result.curriculumState, CurriculumState.learning);
  });

  test('four correct on one day do not complete base learning', () {
    var progress = _progress();
    for (var i = 0; i < 4; i++) {
      progress = applyCorrectAnswer(
        progress,
        today: const LocalDate(2026, 11, 21),
        nowUtc: DateTime.utc(2026, 11, 21, 8 + i),
        countStreak: true,
      );
    }
    expect(progress.consecutiveCorrect, 4);
    expect(progress.streakDays, const [LocalDate(2026, 11, 21)]);
    expect(progress.curriculumState, CurriculumState.learning);
  });

  test('a cross-day correct answer completes base learning at four', () {
    var progress = _progress(
      correct: 4,
      days: const [LocalDate(2026, 11, 21)],
    );
    progress = applyCorrectAnswer(
      progress,
      today: const LocalDate(2026, 11, 22),
      nowUtc: DateTime.utc(2026, 11, 22, 8),
      countStreak: true,
    );
    expect(progress.consecutiveCorrect, 4);
    expect(
      progress.streakDays,
      const [LocalDate(2026, 11, 21), LocalDate(2026, 11, 22)],
    );
    expect(progress.curriculumState, CurriculumState.learned);
    expect(progress.baseLearningCompleteAt, DateTime.utc(2026, 11, 22, 8));
  });

  test('wrong answer resets the streak and days', () {
    final result = applyWrongAnswer(
      _progress(
        correct: 3,
        days: const [LocalDate(2026, 11, 21)],
      ),
      nowUtc: DateTime.utc(2026, 11, 21, 9),
    );
    expect(result.consecutiveCorrect, 0);
    expect(result.streakDays, isEmpty);
    expect(result.curriculumState, CurriculumState.learning);
  });

  test('wrong answer on a learned word enters relearning', () {
    final result = applyWrongAnswer(
      _progress(
        correct: 4,
        days: const [
          LocalDate(2026, 11, 20),
          LocalDate(2026, 11, 21),
        ],
        state: CurriculumState.learned,
      ),
      nowUtc: DateTime.utc(2026, 11, 21, 9),
    );
    expect(result.curriculumState, CurriculumState.relearning);
    expect(result.consecutiveCorrect, 0);
  });

  test('hint-assisted correct does not increment or reset', () {
    final result = applyRating(
      _progress(
        correct: 2,
        days: const [LocalDate(2026, 11, 21)],
      ),
      rating: Rating.good,
      today: const LocalDate(2026, 11, 21),
      nowUtc: DateTime.utc(2026, 11, 21, 9),
      hintUsed: true,
      wasReviewState: false,
    );
    expect(result.consecutiveCorrect, 2);
    expect(result.streakDays, const [LocalDate(2026, 11, 21)]);
  });

  test('Again resets even when hint was used', () {
    final result = applyRating(
      _progress(
        correct: 2,
        days: const [LocalDate(2026, 11, 21)],
      ),
      rating: Rating.again,
      today: const LocalDate(2026, 11, 21),
      nowUtc: DateTime.utc(2026, 11, 21, 9),
      hintUsed: true,
      wasReviewState: true,
    );
    expect(result.consecutiveCorrect, 0);
    expect(result.streakDays, isEmpty);
  });

  test('Hard without hint counts as a correct extraction', () {
    final result = applyRating(
      _progress(),
      rating: Rating.hard,
      today: const LocalDate(2026, 11, 21),
      nowUtc: DateTime.utc(2026, 11, 21, 9),
      hintUsed: false,
      wasReviewState: true,
    );
    expect(result.consecutiveCorrect, 1);
    expect(result.streakDays, const [LocalDate(2026, 11, 21)]);
  });
}
```

- [ ] **Step 2: 运行测试确认失败**

```bash
flutter test test/vocabulary/curriculum_test.dart -r expanded
```

预期：FAIL。

- [ ] **Step 3: 实现状态机**

创建 `lib/vocabulary/domain/curriculum.dart`：

```dart
import 'dart:math' as math;

import 'local_date.dart';
import 'models.dart';

WordProgress applyCorrectAnswer(
  WordProgress progress, {
  required LocalDate today,
  required DateTime nowUtc,
  required bool countStreak,
}) {
  if (!countStreak) {
    return progress.copyWith(updatedAt: nowUtc.toUtc());
  }

  final nextCorrect = math.min(4, progress.consecutiveCorrect + 1);
  final days = <LocalDate>[];
  for (final day in progress.streakDays) {
    if (!days.contains(day)) days.add(day);
  }
  if (!days.contains(today)) days.add(today);
  final trimmed = days.length > 4
      ? days.sublist(days.length - 4)
      : days;

  final completed =
      nextCorrect >= 4 &&
      trimmed.map((day) => day.toString()).toSet().length >= 2;

  return progress.copyWith(
    consecutiveCorrect: nextCorrect,
    streakDays: List<LocalDate>.unmodifiable(trimmed),
    curriculumState: completed
        ? CurriculumState.learned
        : (progress.curriculumState == CurriculumState.relearning
              ? CurriculumState.relearning
              : CurriculumState.learning),
    baseLearningCompleteAt:
        completed && progress.baseLearningCompleteAt == null
        ? nowUtc.toUtc()
        : progress.baseLearningCompleteAt,
    updatedAt: nowUtc.toUtc(),
  );
}

WordProgress applyWrongAnswer(
  WordProgress progress, {
  required DateTime nowUtc,
}) {
  final nextState =
      progress.curriculumState == CurriculumState.learned
      ? CurriculumState.relearning
      : (progress.curriculumState == CurriculumState.relearning
            ? CurriculumState.relearning
            : CurriculumState.learning);
  return progress.copyWith(
    consecutiveCorrect: 0,
    streakDays: const <LocalDate>[],
    curriculumState: nextState,
    updatedAt: nowUtc.toUtc(),
  );
}

WordProgress applyRating(
  WordProgress progress, {
  required Rating rating,
  required LocalDate today,
  required DateTime nowUtc,
  required bool hintUsed,
  required bool wasReviewState,
}) {
  if (rating == Rating.again) {
    return applyWrongAnswer(progress, nowUtc: nowUtc);
  }
  return applyCorrectAnswer(
    progress,
    today: today,
    nowUtc: nowUtc,
    countStreak: !hintUsed,
  );
}

bool isBaseLearningComplete(WordProgress progress) {
  final distinctDays =
      progress.streakDays.map((day) => day.toString()).toSet().length;
  return progress.consecutiveCorrect >= 4 && distinctDays >= 2;
}
```

`wasReviewState` 参数保留给后续复习仓库使用；阶段 A 的学习题目传 `false`，阶段 C 的复习传评分前 FSRS 状态是否为 review/relearning。它不改变本函数的计数规则，避免未来签名漂移。

- [ ] **Step 4: 运行测试确认通过**

```bash
flutter test test/vocabulary/curriculum_test.dart -r expanded
```

预期：全部 PASS。

- [ ] **Step 5: Checkpoint**

```bash
flutter analyze lib/vocabulary/domain test/vocabulary/curriculum_test.dart
```

---

### Task 5: Drift 表、数据库与测试 SQLite 引导

**Files:**
- Create: `lib/vocabulary/data/tables.dart`
- Create: `lib/vocabulary/data/database.dart`
- Test: `test/vocabulary/database_test.dart`
- Generated: `lib/vocabulary/data/database.g.dart`

**Interfaces:**
- Consumes: 无（表定义独立）。
- Produces:
  - `class VocabularyDatabase extends _$VocabularyDatabase`
  - `VocabularyDatabase(NativeDatabase executor)`
  - `VocabularyDatabase.open({String? directory})`
  - Drift 表生成类：`WordRow`、`SenseRow`、`DeckRow`、`DeckWordRow`、`WordProgressRow`、`StudyEventRow`、`StudySessionRow`、`SettingRow`、`ImportRow`。

- [ ] **Step 1: 写失败测试**

创建 `test/vocabulary/database_test.dart`：

```dart
import 'package:bilisub_studio/vocabulary/data/database.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late VocabularyDatabase db;

  setUp(() {
    db = VocabularyDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('creates words, senses, decks and reads them back', () async {
    await db.into(db.words).insert(
      WordsCompanion.insert(
        id: 'w1',
        lemma: 'abandon',
        normalizedLemma: 'abandon',
        partOfSpeech: 'v.',
        sourceId: 'test',
        contentLicense: 'original',
        createdAt: '2026-11-21T00:00:00.000Z',
      ),
    );
    await db.into(db.senses).insert(
      SensesCompanion.insert(
        id: 's1',
        wordId: 'w1',
        definition: '放弃；抛弃',
        senseRank: const Value(1),
      ),
    );
    await db.into(db.decks).insert(
      DecksCompanion.insert(
        id: 'd1',
        name: '测试词书',
        isBuiltin: const Value(false),
        createdAt: '2026-11-21T00:00:00.000Z',
      ),
    );
    await db.into(db.deckWords).insert(
      DeckWordsCompanion.insert(deckId: 'd1', wordId: 'w1', position: 0),
    );

    final words = await db.select(db.words).get();
    final senses = await db.select(db.senses).get();
    final deckWords = await db.select(db.deckWords).get();

    expect(words.single.lemma, 'abandon');
    expect(senses.single.definition, '放弃；抛弃');
    expect(deckWords.single.position, 0);
  });

  test('event ids are unique (idempotency foundation)', () async {
    Future<void> insertEvent(String id) {
      return db.into(db.studyEvents).insert(
        StudyEventsCompanion.insert(
          id: id,
          userId: const Value('local'),
          wordId: const Value('w1'),
          eventType: 'learn_answer',
          createdAt: '2026-11-21T00:00:00.000Z',
        ),
      );
    }

    await insertEvent('e1');
    await expectLater(insertEvent('e1'), throwsA(isA<SqliteException>()));
  });

  test('transaction rollback leaves no partial writes', () async {
    await expectLater(
      db.transaction(() async {
        await db.into(db.words).insert(
          WordsCompanion.insert(
            id: 'w2',
            lemma: 'avoid',
            normalizedLemma: 'avoid',
            partOfSpeech: 'v.',
            sourceId: 'test',
            contentLicense: 'original',
            createdAt: '2026-11-21T00:00:00.000Z',
          ),
        );
        throw StateError('boom');
      }),
      throwsA(isA<StateError>()),
    );

    final words = await db.select(db.words).get();
    expect(words, isEmpty);
  });
}
```

- [ ] **Step 2: 运行测试确认失败**

```bash
dart run build_runner build --delete-conflicting-outputs
flutter test test/vocabulary/database_test.dart -r expanded
```

预期：FAIL，缺少 `database.dart` / 生成的表类。

- [ ] **Step 3: 实现表定义**

创建 `lib/vocabulary/data/tables.dart`：

```dart
import 'package:drift/drift.dart';

@DataClassName('WordRow')
class Words extends Table {
  @override
  String get tableName => 'words';

  TextColumn get id => text()();
  TextColumn get lemma => text()();
  TextColumn get normalizedLemma => text().unique()();
  TextColumn get pronunciation => text().nullable()();
  TextColumn get partOfSpeech => text()();
  IntColumn get frequencyRank => integer().nullable()();
  TextColumn get sourceId => text()();
  TextColumn get contentLicense => text()();
  TextColumn get createdAt => text()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('SenseRow')
class Senses extends Table {
  @override
  String get tableName => 'senses';

  TextColumn get id => text()();
  TextColumn get wordId =>
      text().references(Words, #id, onDelete: KeyAction.cascade)();
  TextColumn get language => text().withDefault(const Constant('zh'))();
  TextColumn get definition => text()();
  TextColumn get example => text().nullable()();
  TextColumn get exampleTranslation => text().nullable()();
  IntColumn get senseRank => integer().withDefault(const Constant(1))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('WordRelationRow')
class WordRelations extends Table {
  @override
  String get tableName => 'word_relations';

  TextColumn get fromWordId =>
      text().references(Words, #id, onDelete: KeyAction.cascade)();
  TextColumn get toWordId =>
      text().references(Words, #id, onDelete: KeyAction.cascade)();
  TextColumn get relationType => text()();
  RealColumn get confidence => real().nullable()();

  @override
  Set<Column> get primaryKey => {fromWordId, toWordId, relationType};
}

@DataClassName('DeckRow')
class Decks extends Table {
  @override
  String get tableName => 'decks';

  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get description => text().nullable()();
  BoolColumn get isBuiltin => boolean().withDefault(const Constant(false))();
  TextColumn get sourceId => text().nullable()();
  TextColumn get license => text().nullable()();
  TextColumn get createdAt => text()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('DeckWordRow')
class DeckWords extends Table {
  @override
  String get tableName => 'deck_words';

  TextColumn get deckId =>
      text().references(Decks, #id, onDelete: KeyAction.cascade)();
  TextColumn get wordId =>
      text().references(Words, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer()();

  @override
  Set<Column> get primaryKey => {deckId, wordId};
}

@DataClassName('WordProgressRow')
class WordProgressRows extends Table {
  @override
  String get tableName => 'word_progress';

  TextColumn get userId => text().withDefault(const Constant('local'))();
  TextColumn get wordId =>
      text().references(Words, #id, onDelete: KeyAction.cascade)();
  TextColumn get curriculumState =>
      text().withDefault(const Constant('unseen'))();
  IntColumn get consecutiveCorrect =>
      integer().withDefault(const Constant(0))();
  TextColumn get streakDayKeys => text().withDefault(const Constant('[]'))();
  TextColumn get baseLearningCompleteAt => text().nullable()();
  TextColumn get firstIntroducedAt => text().nullable()();
  TextColumn get lastReviewedAt => text().nullable()();
  TextColumn get dueAt => text().nullable()();
  TextColumn get dueDate => text().nullable()();
  IntColumn get intervalDays => integer().withDefault(const Constant(0))();
  RealColumn get fsrsStability => real().nullable()();
  RealColumn get fsrsDifficulty => real().nullable()();
  TextColumn get fsrsState => text().withDefault(const Constant('newCard'))();
  IntColumn get fsrsStep => integer().withDefault(const Constant(0))();
  IntColumn get fsrsReps => integer().withDefault(const Constant(0))();
  IntColumn get fsrsLapses => integer().withDefault(const Constant(0))();
  IntColumn get reviewCount => integer().withDefault(const Constant(0))();
  IntColumn get lapseCount => integer().withDefault(const Constant(0))();
  TextColumn get lastRating => text().nullable()();
  RealColumn get elapsedDaysAtReview => real().nullable()();
  RealColumn get desiredRetention =>
      real().withDefault(const Constant(0.90))();
  TextColumn get masteredAt => text().nullable()();
  TextColumn get suspendedAt => text().nullable()();
  TextColumn get updatedAt => text()();

  @override
  Set<Column> get primaryKey => {userId, wordId};
}

@DataClassName('StudyEventRow')
class StudyEvents extends Table {
  @override
  String get tableName => 'study_events';

  TextColumn get id => text()();
  TextColumn get userId => text().withDefault(const Constant('local'))();
  TextColumn get wordId => text().withDefault(const Constant(''))();
  TextColumn get sessionId => text().nullable()();
  TextColumn get eventType => text()();
  TextColumn get questionType => text().nullable()();
  BoolColumn get wasCorrect => boolean().nullable()();
  TextColumn get rating => text().nullable()();
  BoolColumn get hintUsed => boolean().withDefault(const Constant(false))();
  IntColumn get responseMs => integer().nullable()();
  TextColumn get fsrsModelVersion => text().nullable()();
  TextColumn get fsrsParametersId => text().nullable()();
  TextColumn get createdAt => text()();
  TextColumn get voidedAt => text().nullable()();
  TextColumn get payloadJson => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('StudySessionRow')
class StudySessions extends Table {
  @override
  String get tableName => 'study_sessions';

  TextColumn get id => text()();
  TextColumn get kind => text()();
  TextColumn get deckId => text().nullable()();
  TextColumn get startedAt => text()();
  TextColumn get finishedAt => text().nullable()();
  TextColumn get status => text().withDefault(const Constant('active'))();
  IntColumn get targetCount => integer().withDefault(const Constant(0))();
  IntColumn get batchSize => integer().nullable()();
  TextColumn get queueJson => text().withDefault(const Constant('[]'))();
  IntColumn get cursor => integer().withDefault(const Constant(0))();
  TextColumn get summaryJson => text().nullable()();
  TextColumn get updatedAt => text()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('SettingRow')
class Settings extends Table {
  @override
  String get tableName => 'settings';

  TextColumn get key => text()();
  TextColumn get value => text()();
  TextColumn get updatedAt => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@DataClassName('ImportRow')
class Imports extends Table {
  @override
  String get tableName => 'imports';

  TextColumn get id => text()();
  TextColumn get deckId => text()();
  TextColumn get fileName => text()();
  TextColumn get format => text()();
  TextColumn get importedAt => text()();
  IntColumn get wordCount => integer()();
  IntColumn get skippedCount => integer()();
  TextColumn get warningsJson => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
```

- [ ] **Step 4: 实现数据库**

创建 `lib/vocabulary/data/database.dart`：

```dart
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;

import 'tables.dart';

part 'database.g.dart';

@DriftDatabase(
  tables: [
    Words,
    Senses,
    WordRelations,
    Decks,
    DeckWords,
    WordProgressRows,
    StudyEvents,
    StudySessions,
    Settings,
    Imports,
  ],
)
class VocabularyDatabase extends _$VocabularyDatabase {
  VocabularyDatabase(super.e);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (m) async {
        await m.createAll();
      },
      beforeOpen: (details) async {
        await customStatement('PRAGMA foreign_keys = ON');
      },
    );
  }

  static VocabularyDatabase open({String? directory}) {
    final base = directory ??
        p.join(
          Platform.environment['APPDATA'] ?? Directory.current.path,
          'English-learn',
        );
    Directory(base).createSync(recursive: true);
    final file = File(p.join(base, 'vocabulary.sqlite'));
    return VocabularyDatabase(NativeDatabase.createInBackground(file));
  }
}
```

- [ ] **Step 5: 测试 SQLite 引导（已按实际版本调整）**

`sqlite3 3.9.1` 已改为原生资产（native assets），不再提供 `package:sqlite3/open.dart`，`flutter test` 会通过 hook 自动加载 `sqlite3.dll`。因此**不需要**创建 `test/flutter_test_config.dart` 或复制 DLL 到 `test/support/`；实测 `flutter test test/vocabulary/database_test.dart` 可直接通过。若未来 SDK 或 sqlite3 版本回退到旧式动态库加载，再在本 Step 补充 override。

> 版本适配记录：Drift 2.35 移除了 `@TableName` 注解，表名改为覆盖 `String get tableName => '...'`。Task 5 的代码块已按实际 API 更新。

- [ ] **Step 6: 生成 Drift 代码并运行测试**

```bash
dart run build_runner build --delete-conflicting-outputs
flutter test test/vocabulary/database_test.dart -r expanded
```

预期：生成 `database.g.dart`，测试 PASS。

- [ ] **Step 7: Checkpoint**

```bash
flutter analyze lib/vocabulary/data test/vocabulary/database_test.dart
```

---

### Task 6: 设置仓库

**Files:**
- Create: `lib/vocabulary/data/repositories/settings_repository.dart`
- Test: `test/vocabulary/settings_repository_test.dart`

**Interfaces:**
- Consumes: `VocabularyDatabase`、`VocabularySettings`。
- Produces:
  - `class SettingsRepository { SettingsRepository(VocabularyDatabase db); Future<VocabularySettings> load(); Future<void> save(VocabularySettings settings); Future<String?> read(String key); Future<void> write(String key, String value); }`

- [ ] **Step 1: 写失败测试**

创建 `test/vocabulary/settings_repository_test.dart`：

```dart
import 'package:bilisub_studio/vocabulary/data/database.dart';
import 'package:bilisub_studio/vocabulary/data/repositories/settings_repository.dart';
import 'package:bilisub_studio/vocabulary/domain/models.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late VocabularyDatabase db;
  late SettingsRepository repo;

  setUp(() {
    db = VocabularyDatabase(NativeDatabase.memory());
    repo = SettingsRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('returns defaults when nothing has been saved', () async {
    final settings = await repo.load();
    expect(settings.dailyNewGoal, 10);
    expect(settings.desiredRetention, 0.90);
    expect(settings.autoMasterSuggestion, isTrue);
  });

  test('saves and loads settings', () async {
    await repo.save(
      const VocabularySettings.defaults().copyWith(
        dailyNewGoal: 15,
        reviewBatchSize: 40,
        desiredRetention: 0.85,
        learnSpellingEnabled: true,
      ),
    );
    final settings = await repo.load();
    expect(settings.dailyNewGoal, 15);
    expect(settings.reviewBatchSize, 40);
    expect(settings.desiredRetention, 0.85);
    expect(settings.learnSpellingEnabled, isTrue);
  });

  test('reads and writes arbitrary seed metadata', () async {
    expect(await repo.read('builtin_seed_version'), isNull);
    await repo.write('builtin_seed_version', '1');
    expect(await repo.read('builtin_seed_version'), '1');
  });
}
```

- [ ] **Step 2: 运行测试确认失败**

```bash
flutter test test/vocabulary/settings_repository_test.dart -r expanded
```

预期：FAIL。

- [ ] **Step 3: 实现仓库**

创建 `lib/vocabulary/data/repositories/settings_repository.dart`：

```dart
import '../../domain/models.dart';
import '../database.dart';

class SettingsRepository {
  SettingsRepository(this._db);

  final VocabularyDatabase _db;

  Future<String?> read(String key) async {
    final row = await (_db.select(_db.settings)
          ..where((t) => t.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  Future<void> write(String key, String value) async {
    await _db.into(_db.settings).insertOnConflictUpdate(
      SettingsCompanion.insert(
        key: key,
        value: value,
        updatedAt: DateTime.now().toUtc().toIso8601String(),
      ),
    );
  }

  Future<VocabularySettings> load() async {
    final rows = await _db.select(_db.settings).get();
    final values = {for (final row in rows) row.key: row.value};
    return VocabularySettings.defaults().copyWith(
      dailyNewGoal: _int(values['daily_new_goal'], 10),
      learnBatchSize: _int(values['learn_batch_size'], 10),
      reviewBatchSize: _int(values['review_batch_size'], 20),
      desiredRetention: _double(values['desired_retention'], 0.90),
      dailyMinuteBudget: _int(values['daily_minute_budget'], 15),
      learnSpellingEnabled: _bool(values['learn_spelling_enabled'], false),
      reviewSpellingEnabled: _bool(values['review_spelling_enabled'], false),
      reviewMeaningChoiceEnabled:
          _bool(values['review_meaning_choice_enabled'], false),
      autoMasterSuggestion:
          _bool(values['auto_master_suggestion'], true),
    );
  }

  Future<void> save(VocabularySettings settings) async {
    final values = <String, String>{
      'daily_new_goal': '${settings.dailyNewGoal}',
      'learn_batch_size': '${settings.learnBatchSize}',
      'review_batch_size': '${settings.reviewBatchSize}',
      'desired_retention': '${settings.desiredRetention}',
      'daily_minute_budget': '${settings.dailyMinuteBudget}',
      'learn_spelling_enabled': '${settings.learnSpellingEnabled}',
      'review_spelling_enabled': '${settings.reviewSpellingEnabled}',
      'review_meaning_choice_enabled':
          '${settings.reviewMeaningChoiceEnabled}',
      'auto_master_suggestion': '${settings.autoMasterSuggestion}',
    };
    final now = DateTime.now().toUtc().toIso8601String();
    await _db.transaction(() async {
      for (final entry in values.entries) {
        await _db.into(_db.settings).insertOnConflictUpdate(
          SettingsCompanion.insert(
            key: entry.key,
            value: entry.value,
            updatedAt: now,
          ),
        );
      }
    });
  }

  int _int(String? raw, int fallback) {
    final value = int.tryParse(raw ?? '');
    return value ?? fallback;
  }

  double _double(String? raw, double fallback) {
    final value = double.tryParse(raw ?? '');
    return value ?? fallback;
  }

  bool _bool(String? raw, bool fallback) {
    if (raw == 'true') return true;
    if (raw == 'false') return false;
    return fallback;
  }
}
```

注意：仓库层允许使用 `DateTime.now()`；领域层不允许。后续如需确定性测试，可给仓库注入 `Clock`，本阶段保持简单。

- [ ] **Step 4: 运行测试确认通过**

```bash
flutter test test/vocabulary/settings_repository_test.dart -r expanded
```

预期：PASS。

- [ ] **Step 5: Checkpoint**

```bash
flutter analyze lib/vocabulary/data test/vocabulary/settings_repository_test.dart
```

---

### Task 7: 词书浏览读取层与今日摘要

**Files:**
- Create: `lib/vocabulary/domain/read_models.dart`
- Create: `lib/vocabulary/data/repositories/word_repository.dart`
- Test: `test/vocabulary/word_repository_test.dart`

**Interfaces:**
- Consumes: `VocabularyDatabase`、`LocalDate`、`Word`、`Sense`、`Deck`、`WordProgress`。
- Produces:
  - `class DeckCounts { final int total, unseen, learning, learned, relearning, suspended, known, mastered; }`
  - `class WordListItem { final String id, lemma, partOfSpeech; final String? pronunciation, primaryDefinition; final CurriculumState state; final LocalDate? dueDate; }`
  - `class WordDetail { final Word word; final List<Sense> senses; final List<Word> family; final WordProgress? progress; }`
  - `class TodaySummary { final int introducedToday, dailyNewGoal, dueCount, learnedCount, masteredCount, streakDays; final double accuracy7d; }`
  - `class WordRepository { Future<List<Deck>> listDecks(); Future<DeckCounts> deckCounts(String deckId); Future<List<WordListItem>> listWords(String deckId, {String query = '', CurriculumState? stateFilter, String? partOfSpeech}); Future<WordDetail?> getWordDetail(String wordId); Future<TodaySummary> todaySummary({required LocalDate today, required int dailyNewGoal}); }`

- [ ] **Step 1: 写失败测试**

创建 `test/vocabulary/word_repository_test.dart`：

```dart
import 'package:bilisub_studio/vocabulary/data/database.dart';
import 'package:bilisub_studio/vocabulary/data/repositories/word_repository.dart';
import 'package:bilisub_studio/vocabulary/domain/local_date.dart';
import 'package:bilisub_studio/vocabulary/domain/models.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late VocabularyDatabase db;
  late WordRepository repo;

  setUp(() async {
    db = VocabularyDatabase(NativeDatabase.memory());
    repo = WordRepository(db);
    await db.into(db.words).insert(
      WordsCompanion.insert(
        id: 'w1',
        lemma: 'abandon',
        normalizedLemma: 'abandon',
        partOfSpeech: 'v.',
        sourceId: 'test',
        contentLicense: 'original',
        createdAt: '2026-11-21T00:00:00.000Z',
      ),
    );
    await db.into(db.senses).insert(
      SensesCompanion.insert(
        id: 's1',
        wordId: 'w1',
        definition: '放弃；抛弃',
        example: 'They had to abandon the plan.',
        exampleTranslation: '他们不得不放弃这个计划。',
        senseRank: const Value(1),
      ),
    );
    await db.into(db.words).insert(
      WordsCompanion.insert(
        id: 'w2',
        lemma: 'ability',
        normalizedLemma: 'ability',
        partOfSpeech: 'n.',
        sourceId: 'test',
        contentLicense: 'original',
        createdAt: '2026-11-21T00:00:01.000Z',
      ),
    );
    await db.into(db.senses).insert(
      SensesCompanion.insert(
        id: 's2',
        wordId: 'w2',
        definition: '能力',
        senseRank: const Value(1),
      ),
    );
    await db.into(db.decks).insert(
      DecksCompanion.insert(
        id: 'd1',
        name: '测试词书',
        isBuiltin: const Value(true),
        createdAt: '2026-11-21T00:00:00.000Z',
      ),
    );
    await db.into(db.deckWords).insert(
      DeckWordsCompanion.insert(deckId: 'd1', wordId: 'w1', position: 0),
    );
    await db.into(db.deckWords).insert(
      DeckWordsCompanion.insert(deckId: 'd1', wordId: 'w2', position: 1),
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('lists decks', () async {
    final decks = await repo.listDecks();
    expect(decks.single.name, '测试词书');
    expect(decks.single.isBuiltin, isTrue);
  });

  test('lists words with primary definition and defaults to unseen', () async {
    final words = await repo.listWords('d1');
    expect(words.length, 2);
    expect(words.first.lemma, 'abandon');
    expect(words.first.primaryDefinition, '放弃；抛弃');
    expect(words.first.state, CurriculumState.unseen);
  });

  test('searches by lemma and definition', () async {
    expect((await repo.listWords('d1', query: 'aban')).single.id, 'w1');
    expect((await repo.listWords('d1', query: '能力')).single.id, 'w2');
    expect(await repo.listWords('d1', query: 'zzz'), isEmpty);
  });

  test('filters by state and part of speech', () async {
    await db.into(db.wordProgressRows).insert(
      WordProgressRowsCompanion.insert(
        wordId: 'w1',
        curriculumState: const Value('learned'),
        updatedAt: '2026-11-21T00:00:00.000Z',
      ),
    );
    final learned = await repo.listWords(
      'd1',
      stateFilter: CurriculumState.learned,
    );
    expect(learned.single.id, 'w1');
    final nouns = await repo.listWords('d1', partOfSpeech: 'n.');
    expect(nouns.single.id, 'w2');
  });

  test('returns deck counts and word detail', () async {
    final counts = await repo.deckCounts('d1');
    expect(counts.total, 2);
    expect(counts.unseen, 2);

    final detail = await repo.getWordDetail('w1');
    expect(detail, isNotNull);
    expect(detail!.senses.single.definition, '放弃；抛弃');
    expect(detail.progress, isNull);
  });

  test('today summary counts introduced words for the local date', () async {
    await db.into(db.wordProgressRows).insert(
      WordProgressRowsCompanion.insert(
        wordId: 'w1',
        curriculumState: const Value('learning'),
        firstIntroducedAt: const Value('2026-11-21T01:00:00.000Z'),
        updatedAt: '2026-11-21T01:00:00.000Z',
      ),
    );
    await db.into(db.wordProgressRows).insert(
      WordProgressRowsCompanion.insert(
        wordId: 'w2',
        curriculumState: const Value('learned'),
        updatedAt: '2026-11-21T02:00:00.000Z',
      ),
    );
    final summary = await repo.todaySummary(
      today: const LocalDate(2026, 11, 21),
      dailyNewGoal: 10,
    );
    expect(summary.introducedToday, 1);
    expect(summary.dailyNewGoal, 10);
    expect(summary.dueCount, 0);
    expect(summary.learnedCount, 1);
  });
}
```

- [ ] **Step 2: 运行测试确认失败**

```bash
flutter test test/vocabulary/word_repository_test.dart -r expanded
```

预期：FAIL。

- [ ] **Step 3: 实现读取模型**

创建 `lib/vocabulary/domain/read_models.dart`：

```dart
import 'models.dart';
import 'local_date.dart';

class DeckCounts {
  const DeckCounts({
    required this.total,
    required this.unseen,
    required this.learning,
    required this.learned,
    required this.relearning,
    required this.suspended,
    required this.known,
    required this.mastered,
  });

  final int total;
  final int unseen;
  final int learning;
  final int learned;
  final int relearning;
  final int suspended;
  final int known;
  final int mastered;
}

class WordListItem {
  const WordListItem({
    required this.id,
    required this.lemma,
    required this.partOfSpeech,
    required this.state,
    this.pronunciation,
    this.primaryDefinition,
    this.dueDate,
  });

  final String id;
  final String lemma;
  final String partOfSpeech;
  final CurriculumState state;
  final String? pronunciation;
  final String? primaryDefinition;
  final LocalDate? dueDate;
}

class WordDetail {
  const WordDetail({
    required this.word,
    required this.senses,
    required this.family,
    this.progress,
  });

  final Word word;
  final List<Sense> senses;
  final List<Word> family;
  final WordProgress? progress;
}

class TodaySummary {
  const TodaySummary({
    required this.introducedToday,
    required this.dailyNewGoal,
    required this.dueCount,
    required this.learnedCount,
    required this.masteredCount,
    required this.streakDays,
    required this.accuracy7d,
  });

  final int introducedToday;
  final int dailyNewGoal;
  final int dueCount;
  final int learnedCount;
  final int masteredCount;
  final int streakDays;
  final double accuracy7d;
}
```

- [ ] **Step 4: 实现 WordRepository**

创建 `lib/vocabulary/data/repositories/word_repository.dart`：

```dart
import 'package:drift/drift.dart';

import '../../domain/local_date.dart';
import '../../domain/models.dart';
import '../../domain/read_models.dart';
import '../database.dart';

class WordRepository {
  WordRepository(this._db);

  final VocabularyDatabase _db;

  Future<List<Deck>> listDecks() async {
    final rows = await (_db.select(_db.decks)
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
    return rows
        .map(
          (row) => Deck(
            id: row.id,
            name: row.name,
            description: row.description,
            isBuiltin: row.isBuiltin,
            sourceId: row.sourceId,
            license: row.license,
          ),
        )
        .toList(growable: false);
  }

  Future<DeckCounts> deckCounts(String deckId) async {
    final rows = await _db.customSelect(
      '''
      SELECT COALESCE(p.curriculum_state, 'unseen') AS state, COUNT(*) AS n
      FROM deck_words dw
      LEFT JOIN word_progress p
        ON p.word_id = dw.word_id AND p.user_id = 'local'
      WHERE dw.deck_id = ?
      GROUP BY COALESCE(p.curriculum_state, 'unseen')
      ''',
      variables: [Variable.withString(deckId)],
      readsFrom: {_db.deckWords, _db.wordProgressRows},
    ).get();

    var total = 0;
    final counts = <String, int>{};
    for (final row in rows) {
      final state = row.read<String>('state');
      final count = row.read<int>('n');
      counts[state] = count;
      total += count;
    }
    int read(CurriculumState state) => counts[state.name] ?? 0;
    return DeckCounts(
      total: total,
      unseen: read(CurriculumState.unseen),
      learning: read(CurriculumState.learning),
      learned: read(CurriculumState.learned),
      relearning: read(CurriculumState.relearning),
      suspended: read(CurriculumState.suspended),
      known: read(CurriculumState.known),
      mastered: read(CurriculumState.mastered),
    );
  }

  Future<List<WordListItem>> listWords(
    String deckId, {
    String query = '',
    CurriculumState? stateFilter,
    String? partOfSpeech,
  }) async {
    final normalized = query.trim();
    final like = '%$normalized%';
    final state = stateFilter?.name ?? '';
    final pos = partOfSpeech ?? '';
    final rows = await _db.customSelect(
      '''
      SELECT w.id, w.lemma, w.pronunciation, w.part_of_speech,
             s.definition AS primary_definition,
             COALESCE(p.curriculum_state, 'unseen') AS curriculum_state,
             p.due_date
      FROM deck_words dw
      JOIN words w ON w.id = dw.word_id
      LEFT JOIN senses s ON s.word_id = w.id AND s.sense_rank = 1
      LEFT JOIN word_progress p
        ON p.word_id = w.id AND p.user_id = 'local'
      WHERE dw.deck_id = ?
        AND (? = '' OR w.lemma LIKE ? OR s.definition LIKE ?)
        AND (? = '' OR COALESCE(p.curriculum_state, 'unseen') = ?)
        AND (? = '' OR w.part_of_speech = ?)
      ORDER BY dw.position
      LIMIT 500
      ''',
      variables: [
        Variable.withString(deckId),
        Variable.withString(normalized),
        Variable.withString(like),
        Variable.withString(like),
        Variable.withString(state),
        Variable.withString(state),
        Variable.withString(pos),
        Variable.withString(pos),
      ],
      readsFrom: {
        _db.deckWords,
        _db.words,
        _db.senses,
        _db.wordProgressRows,
      },
    ).get();

    return rows.map((row) {
      final stateName = row.read<String>('curriculum_state');
      return WordListItem(
        id: row.read<String>('id'),
        lemma: row.read<String>('lemma'),
        partOfSpeech: row.read<String>('part_of_speech'),
        pronunciation: row.readNullable<String>('pronunciation'),
        primaryDefinition: row.readNullable<String>('primary_definition'),
        state: CurriculumState.values.firstWhere(
          (value) => value.name == stateName,
          orElse: () => CurriculumState.unseen,
        ),
        dueDate: LocalDate.tryParse(row.readNullable<String>('due_date')),
      );
    }).toList(growable: false);
  }

  Future<WordDetail?> getWordDetail(String wordId) async {
    final wordRow = await (_db.select(_db.words)
          ..where((t) => t.id.equals(wordId)))
        .getSingleOrNull();
    if (wordRow == null) return null;

    final senseRows = await (_db.select(_db.senses)
          ..where((t) => t.wordId.equals(wordId))
          ..orderBy([(t) => OrderingTerm.asc(t.senseRank)]))
        .get();
    final progressRow = await (_db.select(_db.wordProgressRows)
          ..where((t) => t.wordId.equals(wordId) & t.userId.equals('local')))
        .getSingleOrNull();

    final relationRows = await _db.customSelect(
      '''
      SELECT w.* FROM word_relations r
      JOIN words w ON w.id = r.to_word_id
      WHERE r.from_word_id = ? AND r.relation_type = 'family'
      UNION
      SELECT w.* FROM word_relations r
      JOIN words w ON w.id = r.from_word_id
      WHERE r.to_word_id = ? AND r.relation_type = 'family'
      ''',
      variables: [Variable.withString(wordId), Variable.withString(wordId)],
      readsFrom: {_db.wordRelations, _db.words},
    ).get();

    return WordDetail(
      word: Word(
        id: wordRow.id,
        lemma: wordRow.lemma,
        normalizedLemma: wordRow.normalizedLemma,
        pronunciation: wordRow.pronunciation,
        partOfSpeech: wordRow.partOfSpeech,
        frequencyRank: wordRow.frequencyRank,
        sourceId: wordRow.sourceId,
        contentLicense: wordRow.contentLicense,
      ),
      senses: senseRows
          .map(
            (row) => Sense(
              id: row.id,
              wordId: row.wordId,
              definition: row.definition,
              example: row.example,
              exampleTranslation: row.exampleTranslation,
              senseRank: row.senseRank,
            ),
          )
          .toList(growable: false),
      family: relationRows
          .map(
            (row) => Word(
              id: row.read<String>('id'),
              lemma: row.read<String>('lemma'),
              normalizedLemma: row.read<String>('normalized_lemma'),
              pronunciation: row.readNullable<String>('pronunciation'),
              partOfSpeech: row.read<String>('part_of_speech'),
              frequencyRank: row.readNullable<int>('frequency_rank'),
              sourceId: row.read<String>('source_id'),
              contentLicense: row.read<String>('content_license'),
            ),
          )
          .toList(growable: false),
      progress: progressRow == null
          ? null
          : WordProgress(
              wordId: progressRow.wordId,
              curriculumState: CurriculumState.values.firstWhere(
                (value) => value.name == progressRow.curriculumState,
                orElse: () => CurriculumState.unseen,
              ),
              consecutiveCorrect: progressRow.consecutiveCorrect,
              streakDays: const [],
              firstIntroducedAt: DateTime.tryParse(
                progressRow.firstIntroducedAt ?? '',
              )?.toUtc(),
              lastReviewedAt: DateTime.tryParse(
                progressRow.lastReviewedAt ?? '',
              )?.toUtc(),
              dueAt: DateTime.tryParse(progressRow.dueAt ?? '')?.toUtc(),
              dueDate: LocalDate.tryParse(progressRow.dueDate),
              intervalDays: progressRow.intervalDays,
              fsrsStability: progressRow.fsrsStability,
              fsrsDifficulty: progressRow.fsrsDifficulty,
              fsrsState: FsrsState.values.firstWhere(
                (value) => value.name == progressRow.fsrsState,
                orElse: () => FsrsState.newCard,
              ),
              fsrsStep: progressRow.fsrsStep,
              fsrsReps: progressRow.fsrsReps,
              fsrsLapses: progressRow.fsrsLapses,
              reviewCount: progressRow.reviewCount,
              lapseCount: progressRow.lapseCount,
              desiredRetention: progressRow.desiredRetention,
              updatedAt:
                  DateTime.tryParse(progressRow.updatedAt)?.toUtc() ??
                  DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
            ),
    );
  }

  Future<TodaySummary> todaySummary({
    required LocalDate today,
    required int dailyNewGoal,
  }) async {
    final introduced = await _db.customSelect(
      '''
      SELECT COUNT(*) AS n FROM word_progress
      WHERE user_id = 'local'
        AND first_introduced_at IS NOT NULL
        AND substr(first_introduced_at, 1, 10) = ?
      ''',
      variables: [Variable.withString(today.toString())],
      readsFrom: {_db.wordProgressRows},
    ).getSingle();
    final learned = await _db.customSelect(
      '''
      SELECT COUNT(*) AS n FROM word_progress
      WHERE user_id = 'local'
        AND curriculum_state = 'learned'
      ''',
      readsFrom: {_db.wordProgressRows},
    ).getSingle();
    final mastered = await _db.customSelect(
      '''
      SELECT COUNT(*) AS n FROM word_progress
      WHERE user_id = 'local' AND curriculum_state = 'mastered'
      ''',
      readsFrom: {_db.wordProgressRows},
    ).getSingle();

    return TodaySummary(
      introducedToday: introduced.read<int>('n'),
      dailyNewGoal: dailyNewGoal,
      dueCount: 0,
      learnedCount: learned.read<int>('n'),
      masteredCount: mastered.read<int>('n'),
      streakDays: 0,
      accuracy7d: 0,
    );
  }
}
```

注意：`first_introduced_at` 存 ISO UTC 文本，用 `substr(...,1,10)` 比较本地日期只在时间戳按本地日期写入时才正确。阶段 A 的今日引入计数应由后续写入层把 `first_introduced_at` 写成“本地日期 + 时间”或额外存 `first_introduced_local_date`。本阶段为了不阻塞浏览，先按 UTC 前缀计数；阶段 B 引入真正写入时改为显式本地日期字段或按仓库传入的 `today` 计算。**不要把这段 SQL 当成最终的四连对日期逻辑。**

- [ ] **Step 5: 运行测试确认通过**

```bash
flutter test test/vocabulary/word_repository_test.dart -r expanded
```

预期：PASS。若 `readNullable<int>('frequency_rank')` 在 SQLite 返回 BigInt 时报类型错误，改用 `row.read<int?>('frequency_rank')` 或 `row.data['frequency_rank'] as int?`。

- [ ] **Step 6: Checkpoint**

```bash
flutter analyze lib/vocabulary/data lib/vocabulary/domain test/vocabulary/word_repository_test.dart
```

---

### Task 8: 内置词库种子（阶段 A 子集）

**Files:**
- Create: `assets/vocabulary/builtin_words.json`
- Create: `lib/vocabulary/data/seed/builtin_seeder.dart`
- Modify: `pubspec.yaml`（assets）
- Test: `test/vocabulary/builtin_seeder_test.dart`

**Interfaces:**
- Consumes: `VocabularyDatabase`、`SettingsRepository`。
- Produces:
  - `class BuiltinSeeder { BuiltinSeeder(VocabularyDatabase db); Future<void> seedFromJson(String json); }`
  - 资产 `assets/vocabulary/builtin_words.json`。

- [ ] **Step 1: 创建种子资产**

创建 `assets/vocabulary/builtin_words.json`（阶段 A 用 14 个词，阶段 D 扩展到约 120 个；全部原创释义与例句）：

```json
{
  "version": 1,
  "name": "起步词书",
  "description": "内置示例词书，释义与例句为自有原创内容。",
  "license": "original",
  "words": [
    {
      "lemma": "abandon",
      "pronunciation": "/əˈbændən/",
      "part_of_speech": "v.",
      "frequency_rank": 1200,
      "senses": [
        {
          "definition": "放弃；抛弃",
          "example": "They had to abandon the plan.",
          "example_translation": "他们不得不放弃这个计划。"
        }
      ]
    },
    {
      "lemma": "ability",
      "pronunciation": "/əˈbɪləti/",
      "part_of_speech": "n.",
      "frequency_rank": 700,
      "senses": [
        {
          "definition": "能力；本领",
          "example": "She has the ability to explain hard ideas clearly.",
          "example_translation": "她有把复杂想法讲清楚的能力。"
        }
      ]
    },
    {
      "lemma": "absorb",
      "pronunciation": "/əbˈzɔːrb/",
      "part_of_speech": "v.",
      "frequency_rank": 2100,
      "senses": [
        {
          "definition": "吸收；理解",
          "example": "Plants absorb water through their roots.",
          "example_translation": "植物通过根部吸收水分。"
        }
      ]
    },
    {
      "lemma": "accurate",
      "pronunciation": "/ˈækjərət/",
      "part_of_speech": "adj.",
      "frequency_rank": 1500,
      "senses": [
        {
          "definition": "准确的；精确的",
          "example": "The map gives an accurate picture of the coast.",
          "example_translation": "这张地图准确呈现了海岸线。"
        }
      ]
    },
    {
      "lemma": "achieve",
      "pronunciation": "/əˈtʃiːv/",
      "part_of_speech": "v.",
      "frequency_rank": 800,
      "senses": [
        {
          "definition": "实现；达到",
          "example": "He worked hard to achieve his goal.",
          "example_translation": "他努力工作以实现目标。"
        }
      ]
    },
    {
      "lemma": "achievement",
      "pronunciation": "/əˈtʃiːvmənt/",
      "part_of_speech": "n.",
      "frequency_rank": 1600,
      "family": ["achieve"],
      "senses": [
        {
          "definition": "成就；成绩",
          "example": "Finishing the course was a real achievement.",
          "example_translation": "完成这门课程是一项真正的成就。"
        }
      ]
    },
    {
      "lemma": "adapt",
      "pronunciation": "/əˈdæpt/",
      "part_of_speech": "v.",
      "frequency_rank": 1900,
      "family": ["adaptation"],
      "senses": [
        {
          "definition": "适应；改编",
          "example": "It takes time to adapt to a new routine.",
          "example_translation": "适应新的日常安排需要时间。"
        }
      ]
    },
    {
      "lemma": "adaptation",
      "pronunciation": "/ˌædæpˈteɪʃn/",
      "part_of_speech": "n.",
      "frequency_rank": 2600,
      "family": ["adapt"],
      "senses": [
        {
          "definition": "适应；改编本",
          "example": "The film is an adaptation of a short novel.",
          "example_translation": "这部电影是一部短篇小说的改编本。"
        }
      ]
    },
    {
      "lemma": "adequate",
      "pronunciation": "/ˈædɪkwət/",
      "part_of_speech": "adj.",
      "frequency_rank": 2200,
      "senses": [
        {
          "definition": "足够的；适当的",
          "example": "The room is adequate for a small meeting.",
          "example_translation": "这个房间足够开一个小型会议。"
        }
      ]
    },
    {
      "lemma": "advantage",
      "pronunciation": "/ədˈvæntɪdʒ/",
      "part_of_speech": "n.",
      "frequency_rank": 1100,
      "senses": [
        {
          "definition": "优势；有利条件",
          "example": "Speaking two languages is a real advantage.",
          "example_translation": "会说两种语言是一项真正的优势。"
        }
      ]
    },
    {
      "lemma": "appreciate",
      "pronunciation": "/əˈpriːʃieɪt/",
      "part_of_speech": "v.",
      "frequency_rank": 1400,
      "senses": [
        {
          "definition": "欣赏；感激",
          "example": "I appreciate your help with the report.",
          "example_translation": "我很感激你帮我处理这份报告。"
        }
      ]
    },
    {
      "lemma": "avoid",
      "pronunciation": "/əˈvɔɪd/",
      "part_of_speech": "v.",
      "frequency_rank": 900,
      "senses": [
        {
          "definition": "避免；避开",
          "example": "Try to avoid checking your phone too often.",
          "example_translation": "尽量不要频繁查看手机。"
        }
      ]
    },
    {
      "lemma": "barely",
      "pronunciation": "/ˈberli/",
      "part_of_speech": "adv.",
      "frequency_rank": 2300,
      "senses": [
        {
          "definition": "几乎不；勉强",
          "example": "I could barely hear the speaker.",
          "example_translation": "我几乎听不见演讲者的声音。"
        }
      ]
    },
    {
      "lemma": "benefit",
      "pronunciation": "/ˈbenɪfɪt/",
      "part_of_speech": "n.",
      "frequency_rank": 1000,
      "senses": [
        {
          "definition": "好处；益处",
          "example": "Daily reading has a clear benefit for vocabulary.",
          "example_translation": "每天阅读对词汇量有明显好处。"
        }
      ]
    }
  ]
}
```

在 `pubspec.yaml` 的 `flutter.assets` 中加入：

```yaml
    - assets/vocabulary/builtin_words.json
```

- [ ] **Step 2: 写失败测试**

创建 `test/vocabulary/builtin_seeder_test.dart`：

```dart
import 'package:bilisub_studio/vocabulary/data/database.dart';
import 'package:bilisub_studio/vocabulary/data/seed/builtin_seeder.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

const _json = '''
{
  "version": 1,
  "name": "测试内置词书",
  "description": "test",
  "license": "original",
  "words": [
    {
      "lemma": "abandon",
      "pronunciation": "/əˈbændən/",
      "part_of_speech": "v.",
      "frequency_rank": 1200,
      "senses": [
        {"definition": "放弃", "example": "They abandon the plan.", "example_translation": "他们放弃计划。"}
      ]
    },
    {
      "lemma": "ability",
      "pronunciation": "/əˈbɪləti/",
      "part_of_speech": "n.",
      "frequency_rank": 700,
      "senses": [
        {"definition": "能力", "example": "She has ability.", "example_translation": "她有能力。"}
      ]
    }
  ]
}
''';

void main() {
  late VocabularyDatabase db;

  setUp(() {
    db = VocabularyDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('seeds words, senses, deck and deck words once', () async {
    final seeder = BuiltinSeeder(db);
    await seeder.seedFromJson(_json);

    final words = await db.select(db.words).get();
    final senses = await db.select(db.senses).get();
    final decks = await db.select(db.decks).get();
    final deckWords = await db.select(db.deckWords).get();

    expect(words.length, 2);
    expect(senses.length, 2);
    expect(decks.single.name, '测试内置词书');
    expect(decks.single.isBuiltin, isTrue);
    expect(deckWords.length, 2);

    await seeder.seedFromJson(_json);
    expect((await db.select(db.words).get()).length, 2);
    expect((await db.select(db.deckWords).get()).length, 2);
  });

  test('does not overwrite existing progress when re-seeding', () async {
    final seeder = BuiltinSeeder(db);
    await seeder.seedFromJson(_json);

    await db.into(db.wordProgressRows).insert(
      WordProgressRowsCompanion.insert(
        wordId: 'builtin:abandon',
        curriculumState: const Value('learned'),
        consecutiveCorrect: const Value(4),
        updatedAt: '2026-11-21T00:00:00.000Z',
      ),
    );

    await seeder.seedFromJson(_json);

    final progress = await db.select(db.wordProgressRows).getSingle();
    expect(progress.curriculumState, 'learned');
    expect(progress.consecutiveCorrect, 4);
  });
}
```

- [ ] **Step 3: 运行测试确认失败**

```bash
dart run build_runner build --delete-conflicting-outputs
flutter test test/vocabulary/builtin_seeder_test.dart -r expanded
```

预期：FAIL，找不到 `BuiltinSeeder`。

- [ ] **Step 4: 实现 Seeder**

创建 `lib/vocabulary/data/seed/builtin_seeder.dart`：

```dart
import 'dart:convert';

import 'package:drift/drift.dart';

import '../database.dart';
import '../tables.dart';

class BuiltinSeeder {
  BuiltinSeeder(this._db);

  final VocabularyDatabase _db;

  static const deckId = 'deck:builtin';
  static const sourceId = 'builtin-original';
  static const license = 'original';

  Future<void> seedFromJson(String json) async {
    final decoded = jsonDecode(json) as Map<String, dynamic>;
    final version = (decoded['version'] as num?)?.toInt() ?? 1;
    final currentVersion = await _readSeedVersion();
    if (currentVersion >= version) return;

    final name = (decoded['name'] as String?)?.trim().isNotEmpty == true
        ? decoded['name'] as String
        : '起步词书';
    final description = decoded['description'] as String?;
    final words = (decoded['words'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList(growable: false);

    await _db.transaction(() async {
      await _db.into(_db.decks).insertOnConflictUpdate(
        DecksCompanion.insert(
          id: deckId,
          name: name,
          description: Value(description),
          isBuiltin: const Value(true),
          sourceId: const Value(sourceId),
          license: const Value(license),
          createdAt: DateTime.now().toUtc().toIso8601String(),
        ),
      );

      var position = 0;
      for (final item in words) {
        final lemma = (item['lemma'] as String?)?.trim();
        final pos = (item['part_of_speech'] as String?)?.trim();
        final senses = (item['senses'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .toList(growable: false);
        if (lemma == null ||
            lemma.isEmpty ||
            pos == null ||
            pos.isEmpty ||
            senses.isEmpty) {
          continue;
        }
        final normalized = _normalize(lemma);
        final wordId = 'builtin:$normalized';
        final existing = await (_db.select(_db.words)
              ..where((t) => t.normalizedLemma.equals(normalized)))
            .getSingleOrNull();
        final id = existing?.id ?? wordId;
        await _db.into(_db.words).insertOnConflictUpdate(
          WordsCompanion.insert(
            id: id,
            lemma: lemma,
            normalizedLemma: normalized,
            pronunciation: Value(
              (item['pronunciation'] as String?)?.trim(),
            ),
            partOfSpeech: pos,
            frequencyRank: Value(
              (item['frequency_rank'] as num?)?.toInt(),
            ),
            sourceId: sourceId,
            contentLicense: license,
            createdAt: DateTime.now().toUtc().toIso8601String(),
          ),
        );

        for (var i = 0; i < senses.length; i++) {
          final sense = senses[i];
          final definition = (sense['definition'] as String?)?.trim();
          if (definition == null || definition.isEmpty) continue;
          final senseId = 'builtin:$normalized:s${i + 1}';
          await _db.into(_db.senses).insertOnConflictUpdate(
            SensesCompanion.insert(
              id: senseId,
              wordId: id,
              definition: definition,
              example: Value((sense['example'] as String?)?.trim()),
              exampleTranslation: Value(
                (sense['example_translation'] as String?)?.trim(),
              ),
              senseRank: Value(i + 1),
            ),
          );
        }

        await _db.into(_db.deckWords).insert(
          DeckWordsCompanion.insert(
            deckId: deckId,
            wordId: id,
            position: position++,
          ),
          mode: InsertMode.insertOrIgnore,
        );

        final family = (item['family'] as List<dynamic>? ?? const [])
            .whereType<String>()
            .map(_normalize)
            .toList(growable: false);
        for (final familyLemma in family) {
          final related = await (_db.select(_db.words)
                ..where((t) => t.normalizedLemma.equals(familyLemma)))
              .getSingleOrNull();
          if (related == null) continue;
          await _db.into(_db.wordRelations).insert(
            WordRelationsCompanion.insert(
              fromWordId: id,
              toWordId: related.id,
              relationType: 'family',
              confidence: const Value(1.0),
            ),
            mode: InsertMode.insertOrIgnore,
          );
        }
      }

      await _db.into(_db.settings).insertOnConflictUpdate(
        SettingsCompanion.insert(
          key: 'builtin_seed_version',
          value: '$version',
          updatedAt: DateTime.now().toUtc().toIso8601String(),
        ),
      );
    });
  }

  Future<int> _readSeedVersion() async {
    final row = await (_db.select(_db.settings)
          ..where((t) => t.key.equals('builtin_seed_version')))
        .getSingleOrNull();
    return int.tryParse(row?.value ?? '') ?? 0;
  }

  String _normalize(String value) {
    return value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }
}
```

注意：种子内的 `family` 关系在同一个循环里建立，若家族词排在后面还未写入，会跳过。阶段 A 的资产把 `achieve` 排在 `achievement` 前、`adapt` 排在 `adaptation` 前，因此关系会建立；阶段 D 改为两遍处理（先全部写词，再统一写关系）。

- [ ] **Step 5: 运行测试确认通过**

```bash
dart run build_runner build --delete-conflicting-outputs
flutter test test/vocabulary/builtin_seeder_test.dart -r expanded
```

预期：PASS。

- [ ] **Step 6: Checkpoint**

```bash
flutter analyze lib/vocabulary/data test/vocabulary/builtin_seeder_test.dart
```

---

### Task 9: FSRS 探针与 VocabularyController

**Files:**
- Create: `lib/vocabulary/domain/scheduler/fsrs_scheduler.dart`
- Create: `lib/vocabulary/application/vocabulary_controller.dart`
- Test: `test/vocabulary/vocabulary_controller_test.dart`

**Interfaces:**
- Consumes: `VocabularyDatabase`、`SettingsRepository`、`WordRepository`、`BuiltinSeeder`、`Clock`、`VocabularySettings`、`TodaySummary`、`Deck`。
- Produces:
  - `class FsrsScheduler { FsrsScheduler({double desiredRetention = 0.9}); void probe(); void close(); }`
  - `class VocabularyController extends ChangeNotifier { VocabularyController({required VocabularyDatabase db, required Clock clock, required Future<String> Function() seedLoader, FsrsScheduler? scheduler}); bool loading; String? error; TodaySummary? today; List<Deck> decks; VocabularySettings settings; String? selectedDeckId; Clock get clock; Future<void> init(); Future<void> selectDeck(String id); Future<void> refreshToday(); Future<List<WordListItem>> listWords(String deckId, {String query = '', CurriculumState? stateFilter, String? partOfSpeech}); Future<DeckCounts> deckCounts(String deckId); Future<WordDetail?> wordDetail(String wordId); }`

- [ ] **Step 1: 写失败测试**

创建 `test/vocabulary/vocabulary_controller_test.dart`：

```dart
import 'package:bilisub_studio/vocabulary/application/vocabulary_controller.dart';
import 'package:bilisub_studio/vocabulary/data/database.dart';
import 'package:bilisub_studio/vocabulary/domain/clock.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

const _seed = '''
{
  "version": 1,
  "name": "测试词书",
  "description": "test",
  "license": "original",
  "words": [
    {
      "lemma": "abandon",
      "pronunciation": "/əˈbændən/",
      "part_of_speech": "v.",
      "frequency_rank": 1200,
      "senses": [{"definition": "放弃", "example": "They abandon it.", "example_translation": "他们放弃它。"}]
    }
  ]
}
''';

void main() {
  late VocabularyDatabase db;
  late VocabularyController controller;

  setUp(() async {
    db = VocabularyDatabase(NativeDatabase.memory());
    controller = VocabularyController(
      db: db,
      clock: FixedClock(DateTime(2026, 11, 21, 9)),
      seedLoader: () async => _seed,
    );
  });

  tearDown(() async {
    controller.dispose();
  });

  test('initializes settings, seed, decks and today summary', () async {
    await controller.init();
    expect(controller.error, isNull);
    expect(controller.loading, isFalse);
    expect(controller.decks.single.name, '测试词书');
    expect(controller.today, isNotNull);
    expect(controller.today!.dailyNewGoal, 10);
    expect(controller.selectedDeckId, 'deck:builtin');
  });

  test('selectDeck updates the selection', () async {
    await controller.init();
    await controller.selectDeck('deck:builtin');
    expect(controller.selectedDeckId, 'deck:builtin');
  });

  test('reports an error instead of throwing when init fails', () async {
    final badDb = VocabularyDatabase(NativeDatabase.memory());
    final bad = VocabularyController(
      db: badDb,
      clock: FixedClock(DateTime(2026, 11, 21, 9)),
      seedLoader: () async => 'not json',
    );
    addTearDown(bad.dispose);
    await bad.init();
    expect(bad.error, isNotNull);
    expect(bad.loading, isFalse);
  });
}
```

- [ ] **Step 2: 运行测试确认失败**

```bash
flutter test test/vocabulary/vocabulary_controller_test.dart -r expanded
```

预期：FAIL。

- [ ] **Step 3: 实现 FSRS 探针**

创建 `lib/vocabulary/domain/scheduler/fsrs_scheduler.dart`：

```dart
import 'package:fsrs_dart/fsrs_dart.dart';

/// 唯一直接接触 fsrs_dart FFI 的地方。
/// 阶段 A 只提供启动探针；阶段 C 在这里扩展评分与预览。
class FsrsScheduler {
  FsrsScheduler({double desiredRetention = 0.90})
    : _fsrs = Fsrs(
        desiredRetention: desiredRetention,
        learningSteps: const [Duration(minutes: 10)],
        relearningSteps: const [Duration(minutes: 10)],
        enableShortTerm: true,
        enableFuzz: false,
      );

  final Fsrs _fsrs;

  void probe() {
    final now = DateTime.utc(2026, 1, 1);
    final card = _fsrs.createEmptyCard(now: now);
    final result = _fsrs.next(card, FsrsRating.good, now: now);
    if (!result.card.due.isAfter(now)) {
      throw StateError('FSRS probe failed: due did not advance');
    }
  }

  void close() {
    _fsrs.close();
  }
}
```

注意：`FsrsScheduler` 位于 `domain/`，但依赖 `fsrs_dart`，而全局约束说领域层是纯 Dart。`fsrs_dart` 是纯 Dart API（底层 FFI），不依赖 Flutter；这是允许的例外。若严格执行“领域层零第三方依赖”，把该文件移到 `data/scheduler/`，并在阶段 C 通过接口注入。本计划保留在 `domain/scheduler/`，因为它不依赖 UI/DB。

- [ ] **Step 4: 实现 Controller**

创建 `lib/vocabulary/application/vocabulary_controller.dart`：

```dart
import 'package:flutter/foundation.dart';

import '../data/database.dart';
import '../data/repositories/settings_repository.dart';
import '../data/repositories/word_repository.dart';
import '../data/seed/builtin_seeder.dart';
import '../domain/clock.dart';
import '../domain/local_date.dart';
import '../domain/models.dart';
import '../domain/read_models.dart';
import '../domain/scheduler/fsrs_scheduler.dart';

class VocabularyController extends ChangeNotifier {
  VocabularyController({
    required VocabularyDatabase db,
    required Clock clock,
    required Future<String> Function() seedLoader,
    FsrsScheduler? scheduler,
  }) : _db = db,
       _clock = clock,
       _seedLoader = seedLoader,
       _scheduler = scheduler;

  final VocabularyDatabase _db;
  final Clock _clock;
  final Future<String> Function() _seedLoader;
  FsrsScheduler? _scheduler;

  bool loading = true;
  String? error;
  TodaySummary? today;
  List<Deck> decks = const [];
  VocabularySettings settings = const VocabularySettings.defaults();
  String? selectedDeckId;

  bool _initialized = false;
  bool _disposed = false;

  Clock get clock => _clock;

  Future<List<WordListItem>> listWords(
    String deckId, {
    String query = '',
    CurriculumState? stateFilter,
    String? partOfSpeech,
  }) {
    return WordRepository(_db).listWords(
      deckId,
      query: query,
      stateFilter: stateFilter,
      partOfSpeech: partOfSpeech,
    );
  }

  Future<DeckCounts> deckCounts(String deckId) {
    return WordRepository(_db).deckCounts(deckId);
  }

  Future<WordDetail?> wordDetail(String wordId) {
    return WordRepository(_db).getWordDetail(wordId);
  }

  Future<void> init() async {
    loading = true;
    error = null;
    _notify();
    try {
      final settingsRepo = SettingsRepository(_db);
      settings = await settingsRepo.load();
      final seedJson = await _seedLoader();
      await BuiltinSeeder(_db).seedFromJson(seedJson);
      final scheduler = _scheduler ?? FsrsScheduler();
      _scheduler = scheduler;
      scheduler.probe();

      final wordRepo = WordRepository(_db);
      decks = await wordRepo.listDecks();
      selectedDeckId = decks.isEmpty ? null : decks.first.id;
      today = await wordRepo.todaySummary(
        today: LocalDate.today(_clock),
        dailyNewGoal: settings.dailyNewGoal,
      );
      _initialized = true;
    } catch (err, stack) {
      error = '单词数据加载失败：$err';
      debugPrint('VocabularyController.init: $err\n$stack');
    } finally {
      loading = false;
      _notify();
    }
  }

  Future<void> selectDeck(String id) async {
    if (selectedDeckId == id) return;
    selectedDeckId = id;
    _notify();
  }

  Future<void> refreshToday() async {
    if (!_initialized) return;
    try {
      today = await WordRepository(_db).todaySummary(
        today: LocalDate.today(_clock),
        dailyNewGoal: settings.dailyNewGoal,
      );
      _notify();
    } catch (err) {
      error = '今日进度刷新失败：$err';
      _notify();
    }
  }

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _scheduler?.close();
    _db.close();
    super.dispose();
  }
}
```

- [ ] **Step 5: 运行测试确认通过**

```bash
flutter test test/vocabulary/vocabulary_controller_test.dart -r expanded
```

预期：PASS。若 `Fsrs` 在测试 runner 中无法加载原生库，请回到 Task 1 的诊断结果；不要绕过探针。

- [ ] **Step 6: Checkpoint**

```bash
flutter analyze lib/vocabulary/application lib/vocabulary/domain test/vocabulary/vocabulary_controller_test.dart
```

---

### Task 10: Provider、Shell、Sidebar 接入

**Files:**
- Modify: `lib/main.dart`
- Modify: `lib/screens/shell_screen.dart`
- Modify: `lib/widgets/sidebar.dart`
- Modify: `lib/screens/simple_views.dart`（删除旧 `VocabularyView`，保留 `PracticeView`）
- Modify: `test/shell_test.dart`

**Interfaces:**
- Consumes: `VocabularyController`、`VocabularyView`（Task 11 创建）。Task 10 与 Task 11 必须作为同一个编译单元执行：先落地 Task 11 的三个界面文件，再做本任务的 Provider/Shell/Sidebar 接入；不要交付占位页。
- Produces: 应用根部同时提供 `AppState` 与 `VocabularyController`；侧边栏单词背诵不再显示「即将上线」。

- [ ] **Step 1: 更新 main.dart**

把 `ChangeNotifierProvider(create: (_) => AppState(config)..init(), child: MaterialApp(...))` 替换为：

```dart
return MultiProvider(
  providers: [
    ChangeNotifierProvider(
      create: (_) => AppState(config)..init(),
    ),
    ChangeNotifierProvider(
      create: (_) => VocabularyController(
        db: VocabularyDatabase.open(),
        clock: const SystemClock(),
        seedLoader: () => rootBundle.loadString(
          'assets/vocabulary/builtin_words.json',
        ),
      )..init(),
    ),
  ],
  child: MaterialApp(
    title: 'BiliSub Studio',
    debugShowCheckedModeBanner: false,
    theme: buildAppTheme(),
    home: _StartupHost(customChrome: customChrome),
  ),
);
```

在 `main.dart` 顶部补 import（`provider` 已在文件中导入，不要重复添加）：

```dart
import 'package:flutter/services.dart' show rootBundle;

import 'vocabulary/application/vocabulary_controller.dart';
import 'vocabulary/data/database.dart';
import 'vocabulary/domain/clock.dart';
```

`MultiProvider` 来自 `package:provider/provider.dart`。

- [ ] **Step 2: 更新 ShellScreen**

在 `lib/screens/shell_screen.dart` 顶部改为：

```dart
import '../vocabulary/presentation/vocabulary_view.dart';
```

删除 `import 'simple_views.dart';`，并把 `AppView.vocabulary` 分支改为：

```dart
AppView.vocabulary => const VocabularyView(),
```

`PracticeView` 仍需从 `simple_views.dart` 导入，因此保留 `import 'simple_views.dart' show PracticeView;`。

- [ ] **Step 3: 删除旧占位 VocabularyView**

在 `lib/screens/simple_views.dart` 中删除 `class VocabularyView` 整个类，保留 `PracticeView` 和 `_ModulePlaceholder`。确保没有其他文件引用旧 `VocabularyView`：

```bash
grep -R "VocabularyView" lib test
```

预期只剩新路径 `lib/vocabulary/presentation/vocabulary_view.dart` 与 `shell_screen.dart`。

- [ ] **Step 4: 更新 Sidebar**

在 `lib/widgets/sidebar.dart` 的单词背诵 `_NavTile` 中删除：

```dart
trailing: const _SoonBadge(),
```

题目练习保留 `_SoonBadge`。

- [ ] **Step 5: 更新 shell_test**

`test/shell_test.dart` 的 `_app(AppState state)` 需要额外提供 `VocabularyController`。为让现有测试不依赖真实磁盘，使用内存库 + 内联种子。先在文件顶部补 import：

```dart
import 'package:bilisub_studio/vocabulary/application/vocabulary_controller.dart';
import 'package:bilisub_studio/vocabulary/data/database.dart';
import 'package:bilisub_studio/vocabulary/domain/clock.dart';
import 'package:drift/native.dart';
```

然后定义测试种子并把 `_app` 替换为：

```dart
const _testSeed = '''
{
  "version": 1,
  "name": "测试词书",
  "description": "test",
  "license": "original",
  "words": [
    {
      "lemma": "abandon",
      "pronunciation": "/əˈbændən/",
      "part_of_speech": "v.",
      "frequency_rank": 1200,
      "senses": [{"definition": "放弃", "example": "They abandon it.", "example_translation": "他们放弃它。"}]
    }
  ]
}
''';

Widget _app(AppState state, {VocabularyController? vocabulary}) {
  final controller =
      vocabulary ??
      VocabularyController(
        db: VocabularyDatabase(NativeDatabase.memory()),
        clock: FixedClock(DateTime(2026, 11, 21, 9)),
        seedLoader: () async => _testSeed,
      );
  if (vocabulary == null) addTearDown(controller.dispose);
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AppState>.value(value: state),
      ChangeNotifierProvider<VocabularyController>.value(value: controller),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: const ShellScreen(),
        ),
      ),
    ),
  );
}
```

`VocabularyController.dispose()` 会关闭它持有的数据库，因此测试里不要再单独 `db.close()`，避免重复关闭。默认创建的控制器刻意不 `init()`，这样不访问单词页的旧测试不会在 teardown 时与后台初始化竞态；需要断言单词页的测试自行初始化并传入。

添加测试：

```dart
testWidgets('vocabulary nav no longer shows coming-soon badge', (tester) async {
  final state = _stateWithDemoData();
  final vocabulary = VocabularyController(
    db: VocabularyDatabase(NativeDatabase.memory()),
    clock: FixedClock(DateTime(2026, 11, 21, 9)),
    seedLoader: () async => _testSeed,
  );
  await vocabulary.init();
  addTearDown(vocabulary.dispose);
  await tester.pumpWidget(_app(state, vocabulary: vocabulary));
  await tester.pumpAndSettle();

  final vocabularyTile = find.byKey(const ValueKey('nav-vocabulary'));
  expect(
    find.descendant(of: vocabularyTile, matching: find.text('即将上线')),
    findsNothing,
  );

  await tester.tap(vocabularyTile);
  await tester.pumpAndSettle();
  expect(find.text('今日任务'), findsWidgets);
});
```

题目练习仍显示「即将上线」，因此不要使用全局 `find.text('即将上线')` 断言。

- [ ] **Step 6: 运行定向测试**

```bash
flutter test test/shell_test.dart -r expanded
```

预期：PASS。若因 `VocabularyView` 尚不存在而编译失败，先完成 Task 11 的最小版本；本任务与 Task 11 可以合并执行，但计划顺序保持。

- [ ] **Step 7: Checkpoint**

```bash
flutter analyze lib/main.dart lib/screens/shell_screen.dart lib/widgets/sidebar.dart lib/screens/simple_views.dart test/shell_test.dart
```

---

### Task 11: VocabularyView、今日与词库界面

**Files:**
- Create: `lib/vocabulary/presentation/vocabulary_view.dart`
- Create: `lib/vocabulary/presentation/today_view.dart`
- Create: `lib/vocabulary/presentation/wordbook_view.dart`
- Test: `test/vocabulary/vocabulary_view_test.dart`

**Interfaces:**
- Consumes: `VocabularyController`（通过 `context.watch` / `context.read`）。
- Produces: 可运行的单词页，含「今日 / 词库」两个工作区；阶段 A 不提供学习/复习按钮，避免死按钮。

- [ ] **Step 1: 写失败 Widget 测试**

创建 `test/vocabulary/vocabulary_view_test.dart`：

```dart
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/vocabulary/application/vocabulary_controller.dart';
import 'package:bilisub_studio/vocabulary/data/database.dart';
import 'package:bilisub_studio/vocabulary/domain/clock.dart';
import 'package:bilisub_studio/vocabulary/presentation/vocabulary_view.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

const _seed = '''
{
  "version": 1,
  "name": "测试词书",
  "description": "test",
  "license": "original",
  "words": [
    {
      "lemma": "abandon",
      "pronunciation": "/əˈbændən/",
      "part_of_speech": "v.",
      "frequency_rank": 1200,
      "senses": [{"definition": "放弃", "example": "They abandon it.", "example_translation": "他们放弃它。"}]
    },
    {
      "lemma": "ability",
      "pronunciation": "/əˈbɪləti/",
      "part_of_speech": "n.",
      "frequency_rank": 700,
      "senses": [{"definition": "能力", "example": "She has ability.", "example_translation": "她有能力。"}]
    }
  ]
}
''';

Future<VocabularyController> _controller() async {
  final db = VocabularyDatabase(NativeDatabase.memory());
  final controller = VocabularyController(
    db: db,
    clock: FixedClock(DateTime(2026, 11, 21, 9)),
    seedLoader: () async => _seed,
  );
  await controller.init();
  return controller;
}

Widget _app(VocabularyController controller) {
  return ChangeNotifierProvider<VocabularyController>.value(
    value: controller,
    child: MaterialApp(
      theme: buildAppTheme(),
      home: const Scaffold(body: VocabularyView()),
    ),
  );
}

void main() {
  testWidgets('shows today summary and deck word counts', (tester) async {
    final controller = await _controller();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    expect(find.text('今日任务'), findsWidgets);
    expect(find.text('今日新词'), findsWidgets);
    expect(find.text('0 / 10'), findsOneWidget);
    expect(find.text('测试词书'), findsWidgets);
  });

  testWidgets('switches to wordbook and searches words', (tester) async {
    final controller = await _controller();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('词库'));
    await tester.pumpAndSettle();
    expect(find.text('abandon'), findsWidgets);
    expect(find.text('ability'), findsWidgets);

    await tester.enterText(
      find.byKey(const ValueKey('vocabulary-search-field')),
      'aban',
    );
    await tester.pumpAndSettle();
    expect(find.text('abandon'), findsWidgets);
    expect(find.text('ability'), findsNothing);
  });

  testWidgets('shows word detail when a word is tapped', (tester) async {
    final controller = await _controller();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('词库'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('abandon').first);
    await tester.pumpAndSettle();

    expect(find.text('放弃'), findsWidgets);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('/əˈbændən/'),
      ),
      findsOneWidget,
    );
  });
}
```

- [ ] **Step 2: 运行测试确认失败**

```bash
flutter test test/vocabulary/vocabulary_view_test.dart -r expanded
```

预期：FAIL，找不到 `VocabularyView`。

- [ ] **Step 3: 实现 VocabularyView**

创建 `lib/vocabulary/presentation/vocabulary_view.dart`：

```dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme.dart';
import '../application/vocabulary_controller.dart';
import 'today_view.dart';
import 'wordbook_view.dart';

class VocabularyView extends StatefulWidget {
  const VocabularyView({super.key});

  @override
  State<VocabularyView> createState() => _VocabularyViewState();
}

class _VocabularyViewState extends State<VocabularyView> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<VocabularyController>();
    return Column(
      children: [
        _VocabularyHeader(
          tab: _tab,
          onTabChanged: (value) => setState(() => _tab = value),
        ),
        Expanded(
          child: controller.loading
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
              : controller.error != null
              ? _ErrorState(
                  message: controller.error!,
                  onRetry: controller.init,
                )
              : _tab == 0
              ? TodayView(
                  onOpenWordbook: () => setState(() => _tab = 1),
                )
              : const WordbookView(),
        ),
      ],
    );
  }
}

class _VocabularyHeader extends StatelessWidget {
  const _VocabularyHeader({required this.tab, required this.onTabChanged});

  final int tab;
  final ValueChanged<int> onTabChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: Row(
        children: [
          const SizedBox(width: 22),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: const Color(0xFFF9F9EF),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.style_outlined, size: 14, color: AppColors.inkSoft),
                SizedBox(width: 7),
                Text(
                  '单词背诵 · 本地词库',
                  style: TextStyle(fontSize: 12, color: AppColors.inkSoft),
                ),
              ],
            ),
          ),
          const Spacer(),
          _TabButton(
            label: '今日',
            selected: tab == 0,
            onTap: () => onTabChanged(0),
          ),
          const SizedBox(width: 4),
          _TabButton(
            label: '词库',
            selected: tab == 1,
            onTap: () => onTabChanged(1),
          ),
          const SizedBox(width: 22),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: selected ? AppColors.ink : AppColors.muted,
        backgroundColor: selected ? AppColors.navActive : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        minimumSize: const Size(0, 32),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
      child: Text(label),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline,
                size: 34,
                color: AppColors.danger,
              ),
              const SizedBox(height: 12),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.7,
                  color: AppColors.inkSoft,
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () => onRetry(),
                child: const Text('重试'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
```

- [ ] **Step 4: 实现 TodayView**

创建 `lib/vocabulary/presentation/today_view.dart`：

```dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme.dart';
import '../application/vocabulary_controller.dart';

class TodayView extends StatelessWidget {
  const TodayView({super.key, required this.onOpenWordbook});

  final VoidCallback onOpenWordbook;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<VocabularyController>();
    final today = controller.today;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(32, 12, 32, 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '今日任务',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w500,
                  color: AppColors.ink,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                '先把词库跑起来。学习与复习会话将在下一阶段接入。',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.7,
                  color: AppColors.muted,
                ),
              ),
              if (controller.decks.isNotEmpty) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Text(
                      '当前词书',
                      style: TextStyle(fontSize: 11, color: AppColors.muted),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      controller.decks
                          .firstWhere(
                            (deck) => deck.id == controller.selectedDeckId,
                            orElse: () => controller.decks.first,
                          )
                          .name,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.inkSoft,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 18),
              LayoutBuilder(
                builder: (context, constraints) {
                  final cards = [
                    _MetricCard(
                      icon: Icons.auto_awesome_outlined,
                      label: '今日新词',
                      value: '${today?.introducedToday ?? 0} / '
                          '${today?.dailyNewGoal ?? 10}',
                      caption: '按首次引入计数',
                      accent: AppColors.greenDeep,
                    ),
                    _MetricCard(
                      icon: Icons.school_outlined,
                      label: '已学词',
                      value: '${today?.learnedCount ?? 0}',
                      caption: '完成基础学习',
                      accent: AppColors.greenDeep,
                    ),
                    _MetricCard(
                      icon: Icons.workspace_premium_outlined,
                      label: '已掌握',
                      value: '${today?.masteredCount ?? 0}',
                      caption: '用户确认',
                      accent: AppColors.greenDeep,
                    ),
                  ];
                  if (constraints.maxWidth < 720) {
                    return Column(
                      children: [
                        for (final card in cards) ...[
                          card,
                          const SizedBox(height: 10),
                        ],
                      ],
                    );
                  }
                  return Row(
                    children: [
                      for (var i = 0; i < cards.length; i++) ...[
                        Expanded(child: cards[i]),
                        if (i != cards.length - 1) const SizedBox(width: 12),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
                decoration: BoxDecoration(
                  color: AppColors.panelTint,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.cardBorder),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.menu_book_outlined,
                      size: 22,
                      color: AppColors.greenDeep,
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '先看看词书',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.ink,
                            ),
                          ),
                          SizedBox(height: 3),
                          Text(
                            '浏览内置词书，按词性或学习状态筛选。',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton(
                      onPressed: onOpenWordbook,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.accent,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 34),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        textStyle: const TextStyle(fontSize: 12),
                      ),
                      child: const Text('打开词库'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.caption,
    required this.accent,
  });

  final IconData icon;
  final String label;
  final String value;
  final String caption;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 15, 18, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: accent),
              const SizedBox(width: 7),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            caption,
            style: const TextStyle(fontSize: 10.5, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}
```

- [ ] **Step 5: 实现 WordbookView**

创建 `lib/vocabulary/presentation/wordbook_view.dart`。为避免单文件过大，阶段 A 把词条详情放在列表右侧或对话框；这里用 `showDialog` 展示详情，窄窗口不需要额外分支：

```dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme.dart';
import '../application/vocabulary_controller.dart';
import '../domain/local_date.dart';
import '../domain/models.dart';
import '../domain/read_models.dart';

class WordbookView extends StatefulWidget {
  const WordbookView({super.key});

  @override
  State<WordbookView> createState() => _WordbookViewState();
}

class _WordbookViewState extends State<WordbookView> {
  final TextEditingController _search = TextEditingController();
  CurriculumState? _stateFilter;
  String? _posFilter;
  List<WordListItem> _words = const [];
  DeckCounts? _counts;
  bool _loading = true;
  String? _error;
  String? _loadedDeckId;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final deckId = context.watch<VocabularyController>().selectedDeckId;
    if (deckId != _loadedDeckId) {
      _loadedDeckId = deckId;
      _reload();
    }
  }

  Future<void> _reload() async {
    final deckId = _loadedDeckId;
    if (deckId == null) {
      setState(() {
        _words = const [];
        _counts = null;
        _loading = false;
      });
      return;
    }
    final controller = context.read<VocabularyController>();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final words = await controller.listWords(
        deckId,
        query: _search.text,
        stateFilter: _stateFilter,
        partOfSpeech: _posFilter,
      );
      final counts = await controller.deckCounts(deckId);
      if (!mounted) return;
      setState(() {
        _words = words;
        _counts = counts;
        _loading = false;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _error = '$err';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<VocabularyController>();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 4, 32, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final deck in controller.decks)
                          ChoiceChip(
                            label: Text(deck.name),
                            selected: controller.selectedDeckId == deck.id,
                            onSelected: (_) => controller.selectDeck(deck.id),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 240,
                    height: 34,
                    child: TextField(
                      key: const ValueKey('vocabulary-search-field'),
                      controller: _search,
                      onChanged: (_) => _reload(),
                      style: const TextStyle(fontSize: 12, color: AppColors.ink),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: '搜索词形或释义',
                        hintStyle: const TextStyle(
                          fontSize: 12,
                          color: AppColors.muted,
                        ),
                        prefixIcon: const Icon(
                          Icons.search,
                          size: 15,
                          color: AppColors.muted,
                        ),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(
                            color: AppColors.border,
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(
                            color: AppColors.border,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _FilterChip(
                    label: '全部状态',
                    selected: _stateFilter == null,
                    onTap: () {
                      setState(() => _stateFilter = null);
                      _reload();
                    },
                  ),
                  for (final state in [
                    CurriculumState.unseen,
                    CurriculumState.learning,
                    CurriculumState.learned,
                    CurriculumState.mastered,
                  ])
                    _FilterChip(
                      label: _stateLabel(state),
                      selected: _stateFilter == state,
                      onTap: () {
                        setState(() => _stateFilter = state);
                        _reload();
                      },
                    ),
                  const SizedBox(width: 10),
                  _FilterChip(
                    label: '全部词性',
                    selected: _posFilter == null,
                    onTap: () {
                      setState(() => _posFilter = null);
                      _reload();
                    },
                  ),
                  for (final pos in ['n.', 'v.', 'adj.', 'adv.'])
                    _FilterChip(
                      label: pos,
                      selected: _posFilter == pos,
                      onTap: () {
                        setState(() => _posFilter = pos);
                        _reload();
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: AppColors.cardBorder),
        if (_counts != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 8, 32, 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '共 ${_counts!.total} 词 · 未学 ${_counts!.unseen} · '
                '学习中 ${_counts!.learning} · 已学 ${_counts!.learned}',
                style: const TextStyle(fontSize: 10.5, color: AppColors.muted),
              ),
            ),
          ),
        Expanded(
          child: _loading
              ? const Center(
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : _error != null
              ? Center(
                  child: Text(
                    '词库读取失败：$_error',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.danger,
                    ),
                  ),
                )
              : _words.isEmpty
              ? const Center(
                  child: Text(
                    '没有匹配的词',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                )
              : Scrollbar(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(32, 4, 32, 24),
                    itemCount: _words.length,
                    separatorBuilder: (_, __) => const Divider(
                      height: 1,
                      color: AppColors.cardBorder,
                    ),
                    itemBuilder: (context, index) {
                      final word = _words[index];
                      return _WordRow(
                        word: word,
                        onTap: () => _showDetail(word),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Future<void> _showDetail(WordListItem item) async {
    final controller = context.read<VocabularyController>();
    final detail = await controller.wordDetail(item.id);
    if (!mounted || detail == null) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Flexible(
              child: Text(
                detail.word.lemma,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              detail.word.partOfSpeech,
              style: const TextStyle(fontSize: 11, color: AppColors.muted),
            ),
          ],
        ),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (detail.word.pronunciation != null)
                  Text(
                    detail.word.pronunciation!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                    ),
                  ),
                const SizedBox(height: 12),
                for (final sense in detail.senses) ...[
                  Text(
                    sense.definition,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.6,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                  if (sense.example != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      sense.example!,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.7,
                        color: AppColors.inkSoft,
                      ),
                    ),
                  ],
                  if (sense.exampleTranslation != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      sense.exampleTranslation!,
                      style: const TextStyle(
                        fontSize: 11.5,
                        height: 1.7,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                ],
                if (detail.progress != null)
                  Text(
                    '状态：${_stateLabel(detail.progress!.curriculumState)}'
                    '${detail.progress!.dueDate == null ? '' : ' · 下次 ${_dueLabel(detail.progress!.dueDate!)}'}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.muted,
                    ),
                  ),
                if (detail.family.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final family in detail.family)
                        Chip(
                          label: Text(
                            family.lemma,
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: AppColors.inkSoft,
                            ),
                          ),
                          backgroundColor: AppColors.greenSoft,
                          side: BorderSide.none,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  String _stateLabel(CurriculumState state) {
    return switch (state) {
      CurriculumState.unseen => '未学',
      CurriculumState.learning => '学习中',
      CurriculumState.learned => '已学',
      CurriculumState.relearning => '重学中',
      CurriculumState.suspended => '已暂停',
      CurriculumState.known => '标熟',
      CurriculumState.mastered => '已掌握',
    };
  }

  String _dueLabel(LocalDate due) {
    final today = LocalDate.today(context.read<VocabularyController>().clock);
    if (due == today) return '今天';
    if (due == today.addDays(1)) return '明天';
    if (due.isBefore(today)) return '已逾期';
    final days = DateTime(due.year, due.month, due.day)
        .difference(DateTime(today.year, today.month, today.day))
        .inDays;
    return '$days 天后';
  }
}

class _WordRow extends StatelessWidget {
  const _WordRow({required this.word, required this.onTap});

  final WordListItem word;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      hoverColor: AppColors.hover,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Row(
          children: [
            SizedBox(
              width: 170,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    word.lemma,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                  if (word.pronunciation != null)
                    Text(
                      word.pronunciation!,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.muted,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                word.primaryDefinition ?? '缺少释义',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.inkSoft,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              word.partOfSpeech,
              style: const TextStyle(fontSize: 10.5, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(7),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? AppColors.navActive : Colors.white,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            color: selected ? AppColors.ink : AppColors.muted,
          ),
        ),
      ),
    );
  }
}
```

WordbookView 只通过 `VocabularyController.listWords` / `deckCounts` / `wordDetail` 查询，不直接依赖 Drift；这三个方法和 `clock` getter 已在 Task 9 的 Controller 中定义，不需要额外补丁。

- [ ] **Step 6: 运行 Widget 测试**

```bash
flutter test test/vocabulary/vocabulary_view_test.dart -r expanded
```

预期：PASS。若 `ChoiceChip`/`Chip` 在 `material_ui` 中不可用，改用现有 `_FilterChip` 样式或 `Container + InkWell`。

- [ ] **Step 7: Checkpoint**

```bash
flutter analyze lib/vocabulary/presentation test/vocabulary/vocabulary_view_test.dart
```

---

### Task 12: 设置预览、全量检查与打包部署

**Files:**
- Modify: `lib/screens/settings_view.dart`
- Modify: `test/shell_test.dart`（如需）
- No new files.

**Interfaces:**
- Consumes: `VocabularyController`、`VocabularySettings`。
- Produces: 设置中心「单词背诵」显示当前每日新词目标与词数概览（只读，避免空控件）；阶段 A 打包版可验收。

- [ ] **Step 1: 更新设置页的单词背诵区块**

在 `lib/screens/settings_view.dart` 顶部补：

```dart
import 'package:provider/provider.dart';

import '../vocabulary/application/vocabulary_controller.dart';
```

把 `_SettingsSection.vocabulary` 的 `soon: true` 删除，并把描述改为：

```dart
vocabulary(
  Icons.style_outlined,
  '单词背诵',
  '本地词库与学习节奏；学习/复习设置会随功能逐步开放。',
),
```

把 `_vocabularyBody()` 替换为读取控制器的只读预览：

```dart
Widget _vocabularyBody(AppState app) {
  final vocabulary = context.watch<VocabularyController>();
  final settings = vocabulary.settings;
  final today = vocabulary.today;
  return SettingsCard(
    icon: Icons.style_outlined,
    title: '背诵节奏',
    description: '当前为阶段 A 预览；学习与复习设置会在后续阶段开放。',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '每日新词目标',
                style: _captionStyle.copyWith(color: AppColors.inkSoft),
              ),
            ),
            Text(
              '${settings.dailyNewGoal} 个',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '今日已引入 ${today?.introducedToday ?? 0} 个；'
          '词库共 ${vocabulary.decks.length} 本词书。',
          style: _captionStyle,
        ),
        const SizedBox(height: 10),
        const Text(
          '目标回忆率、复习批次、分钟预算与拼写题会在阶段 C/D 接入。',
          style: _captionStyle,
        ),
      ],
    ),
  );
}
```

把 `_sectionContent` 中的调用改为 `_vocabularyBody(app)`。

- [ ] **Step 2: 运行设置/壳层测试**

```bash
flutter test test/shell_test.dart -r expanded
```

预期：PASS。若设置页测试找不到 `VocabularyController`，确保 `_app` 的 `MultiProvider` 已包含它。

- [ ] **Step 3: 全量静态检查**

```bash
flutter analyze
```

预期：0 errors；允许既有的 info/warning，但新增代码不得引入 warning。若有新增 warning，先修掉再继续。

- [ ] **Step 4: 全量测试**

```bash
flutter test -r expanded
```

预期：全部 PASS。若存储测试因 `sqlite3.dll` 失败，确认 `test/support/sqlite3.dll` 存在且 `test/flutter_test_config.dart` 生效；重新运行 `tool/prepare_test_sqlite.sh`。

- [ ] **Step 5: 构建 Windows release**

```bash
flutter build windows --release
```

预期：成功。检查：

```bash
grep -i "fsrs" build/windows/x64/runner/Release/native_assets.json || true
find build/windows/x64/runner/Release -maxdepth 2 -iname "*fsrs*" -o -iname "sqlite3.dll"
```

- [ ] **Step 6: 部署到打包目录**

先确认 `BiliSub Studio` 没有在运行（关闭它），然后：

```bash
cp -r build/windows/x64/runner/Release/. "D:/English-learn/BiliSub Studio/"
```

保留 APPDATA 中的用户数据；不要删除 `D:\English-learn\BiliSub Studio\data` 之外的任何用户文件。启动：

```bash
"D:/English-learn/BiliSub Studio/bilisub_studio.exe"
```

- [ ] **Step 7: 打包版验收**

在应用中：

1. 侧边栏进入「单词背诵」，确认不再显示「即将上线」。
2. 今日页显示「今日新词 0 / 10」、已学 0、已掌握 0。
3. 切到「词库」，确认内置词书出现至少 14 个词。
4. 搜索 `aban`，确认只剩 `abandon`；搜索 `能力`，确认能找到 `ability`。
5. 点击 `abandon`，确认弹出音标、释义、例句和翻译。
6. 返回听力精听，确认原有页面和播放不受影响。
7. 关闭并重启应用，确认词库仍在且不重复（种子幂等）。

记录实际结果。若原生 FSRS 探针失败，单词页会显示错误而不是崩溃；此时回到 Task 1 的诊断，不要宣布阶段 A 完成。

- [ ] **Step 8: Checkpoint**

```bash
flutter analyze
flutter test -r expanded
```

记录最终输出与打包验收结果。阶段 A 完成；学习闭环（阶段 B）另写实施计划。

---

## Self-Review

**Spec coverage（阶段 0 + A 部分）：**

- FSRS-6 固定引擎、Windows 原生库验证 → Task 1、Task 9。
- 时钟注入、本地日历日 → Task 2。
- 课程状态、四连对、跨天规则 → Task 3、Task 4。
- SQLite/Drift、表、迁移骨架、备份策略（备份在阶段 D 接入迁移升级时实现） → Task 5。
- 设置默认值 → Task 3、Task 6；阶段 A 只读展示 → Task 12。
- 内置词库种子、跨词书共用进度基础 → Task 8。
- 今日工作区与词库浏览 → Task 11。
- Provider/Shell/Sidebar 接入 → Task 10。
- 打包部署与验收 → Task 12。
- 学习/复习闭环、导入导出、统计、完整词库 → 后续计划（阶段 B/C/D），不在本计划内。

**Placeholder scan:** 本计划没有 TBD/TODO；阶段 A 明确不实现的学习按钮、统计页、导入入口均不放入界面，避免空壳。阶段 A 的种子是 14 词子集，最终 120 词在阶段 D 扩展，已在 Spec 与计划中说明。

**Type consistency:** `WordProgress`、`CurriculumState`、`LocalDate`、`VocabularySettings`、`TodaySummary`、`VocabularyController` 的字段和签名在任务间保持一致。Drift 生成类使用 `@DataClassName` 避免与领域类重名。`WordbookView` 通过 Controller 查询，不直接依赖数据库。

**Known follow-ups（阶段 B 前必须处理）：**

- `todaySummary` 的今日引入按 UTC 文本前缀计数，只适用于阶段 A 的种子；阶段 B 写入 `first_introduced_at` 时必须改为显式本地日期字段或传入 `today` 计算，并补测试。
- 阶段 A 的设置页是只读预览；阶段 D 接入完整控件时必须保持“不重置已有 due date”的约束。
- 阶段 A 的种子关系只处理排在前面的家族词；阶段 D 扩展 120 词时改为两遍写入。