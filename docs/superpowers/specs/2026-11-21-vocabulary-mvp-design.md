# 单词背诵完整 MVP · 设计文档

- 日期：2026-11-21
- 状态：待用户复审
- 参考：`C:\Users\weixi\Documents\Codex\2026-11-21\zhe\outputs\英语单词学习软件-可执行工程书.md`
- 目标应用：`D:\English-learn\app`（Flutter Windows，本地优先，无账号、无云同步）

## 1. 范围

在现有 English-learn / BiliSub Studio 中把「单词背诵」从占位页改造成完整可用的本地学习模块。独立于听力精听，不读取精听数据，也不改动听力流程。

第一版交付工程书的阶段 A–D：

1. 词库与今日工作区
2. 新词学习闭环（多轮交错、四连对）
3. FSRS-6 到期复习闭环
4. 导入导出、统计、设置、无障碍与打包交付

阶段 E（账号、云端、多设备同步）不做。

### 1.1 明确不做

- 账号、云同步、社交、排行榜、付费。
- 语音识别、AI 生成释义、抓取第三方词库。
- 听音选义：内置词库没有音频，第一版不提供，不在设置中放空开关。
- 每日系统通知提醒：需要系统授权与额外插件，第一版不提供，不在设置中放空开关。
- 移动端布局：本应用当前仅 Windows；内部内容在窗口最小尺寸下不裁切即可，不承诺 360dp 手机布局。
- 复制参考应用的品牌、图标、文案、词库、例句或私有实现。

### 1.2 已知产品取舍

- 工程书 1.2 与 ADR-006 对四连对的节奏存在冲突。本方案按 ADR-006 落地：每次新词学习会话最多 3 次计分提取，第 4 次通常来自之后到期的复习；若当日已累计 4 次正确，仍需等下一次跨天正确事件才完成。至少跨两个本地日历日。用户已确认此选择。
- 单词学习连续天数与现有「今日打卡」相互独立；单词学习不自动写入听力打卡日历。

## 2. 架构决策

### ADR-V1：领域逻辑与 UI/DB 分离

`domain/` 只使用纯 Dart，不依赖 Flutter、Drift、Provider。状态机、排期适配、题目生成、每日负荷、导入校验都可在单元测试中确定性运行。

### ADR-V2：独立 VocabularyController

现有 `AppState` 已有 700 多行且负责听力。新增 `VocabularyController extends ChangeNotifier`，通过 Provider 与 `AppState` 并列提供。`AppState` 只保留 `AppView.vocabulary` 导航，不承载单词业务字段。

### ADR-V3：SQLite + Drift 保存学习数据

学习进度、事件、会话、词库、设置写入 `%APPDATA%\English-learn\vocabulary.sqlite`。听力偏好继续使用现有 `preferences.json`。数据库迁移版本化；升级前自动复制备份，迁移失败不覆盖旧库。

### ADR-V4：固定 FSRS-6 官方引擎

使用 `fsrs_dart 0.2.0`（MIT，官方 Rust `fsrs-rs` 经 FFI，Windows x64 预编译 DLL 已确认存在）。使用其默认 21 参数，关闭 fuzz，`enableShortTerm: true`，学习步骤默认 10 分钟，复习步骤默认 10 分钟。应用只负责本地日历日、课程状态、会话与每日负荷，不硬编码间隔，不覆盖引擎 due date。

`VocabularyController` 持有当前目标回忆率对应的一个 `Fsrs` 实例；设置变更时创建新实例并关闭旧实例，避免并发 FFI 状态；控制器销毁时关闭实例。

`fsrs_dart` 较新（0.2.0）且依赖 native assets。阶段 0 先做依赖冒烟、Windows release 构建与运行时加载验证；若本机无法加载原生库，回退为纯 Dart FSRS-6 适配（官方默认参数 + 官方测试向量），并在实施前更新本设计。回退不会静默发生，也不会降级为非 FSRS 算法。

### ADR-V5：进度以词条为单位，不以词书为单位

同一词加入多本词书仍只有一份 `word_progress`。删除词书只删除词书与关联，不删除词条、进度、事件。

### ADR-V6：四连对与 FSRS 解耦

FSRS 决定下一次到期时间；应用层的 `consecutive_correct` 只决定课程状态与展示，不延迟、不覆盖、不重置 FSRS 的 due date。

### ADR-V7：时钟与随机数可注入

领域逻辑不直接读 `DateTime.now()`，统一通过 `Clock`。题目选项顺序、干扰项排序使用确定性种子；测试不依赖墙上时间、系统随机数或网络。

## 3. 依赖

| 依赖 | 用途 | 版本策略 |
|---|---|---|
| `fsrs_dart` | FSRS-6 调度 | 固定 `0.2.0`，不使用 `^` |
| `drift` | SQLite ORM/迁移/事务 | 实施时选择与 Flutter 3.50 兼容的稳定版，写入 `pubspec.lock` |
| `sqlite3_flutter_libs` | Windows 打包 SQLite 原生库 | 与 Drift 配套，锁定 |
| `drift_dev` + `build_runner` | Drift 代码生成 | dev 依赖，锁定 |
| `uuid` | 幂等 `event_id` | 锁定 |
| `csv` | CSV 导入解析 | 锁定 |
| `file_selector` | 导入/导出文件选择 | 项目已有 |

Flutter/Dart：Flutter 3.50.0 / Dart 3.14.0（当前环境）。

## 4. 代码结构

```text
lib/vocabulary/
  domain/
    clock.dart                 Clock/SystemClock/FixedClock
    local_date.dart            LocalDate、日期格式化
    models.dart                Word/Sense/Deck/WordProgress/...
    curriculum.dart            课程状态机、四连对、跨天规则
    scheduler/
      scheduler_adapter.dart   三档映射、FSRS 适配、due 转换
      fsrs_scheduler.dart      fsrs_dart 封装（唯一接触 FFI 的地方）
    session/
      learning_session.dart    学习队列、轮次、计分规则
      review_session.dart      复习队列、单次评分、撤销记录
      question_factory.dart    释义选择/延迟回忆/终测/拼写
      daily_load.dart          分钟预算与新词上限
    mastery.dart               掌握建议、标熟/暂停/重学规则
    import/
      wordbook_importer.dart   校验、去重、合并
  data/
    database.dart              Drift 数据库与迁移
    tables.dart                表定义
    repositories/
      word_repository.dart
      progress_repository.dart
      session_repository.dart
      settings_repository.dart
    seed/builtin_seeder.dart
    export_service.dart
  application/
    vocabulary_controller.dart
    vocabulary_settings.dart
  presentation/
    vocabulary_view.dart       今日 / 词库 / 统计
    today_view.dart
    wordbook_view.dart
    word_detail_panel.dart
    session_view.dart
    summary_view.dart
    import_dialog.dart
    widgets/
```

现有 `ShellScreen` 的 `AppView.vocabulary` 指向新的 `VocabularyView`。侧边栏移除单词背诵的「即将上线」徽标，题目练习仍保留。

`BiliSubApp` 使用 `MultiProvider` 同时提供 `AppState` 与 `VocabularyController`。控制器异步初始化，不阻塞启动页；初始化期间单词页显示加载态。

## 5. 数据模型

所有时间戳为 ISO-8601 UTC 文本；本地日历日为 `yyyy-MM-dd` 文本。

### 5.1 words

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` | TEXT PK | 稳定 ID；内置词为 `builtin:<normalized_lemma>` |
| `lemma` | TEXT | 原形 |
| `normalized_lemma` | TEXT UNIQUE | 小写、去首尾空格、压缩空白 |
| `pronunciation` | TEXT NULL | IPA，可为空 |
| `part_of_speech` | TEXT | `n.` / `v.` / `adj.` / `adv.` / `other` |
| `frequency_rank` | INTEGER NULL | 近似常见度，仅用于干扰项排序 |
| `source_id` | TEXT | `builtin-original` 或导入来源 |
| `content_license` | TEXT | `original` / `user-provided` |
| `created_at` | TEXT | UTC |

### 5.2 senses

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` | TEXT PK | |
| `word_id` | TEXT FK | 级联删除 |
| `language` | TEXT | 默认 `zh` |
| `definition` | TEXT | 必填；无释义的词不得进入测验 |
| `example` | TEXT NULL | 原创例句 |
| `example_translation` | TEXT NULL | 例句翻译 |
| `sense_rank` | INTEGER | 1 为主释义 |

### 5.3 word_relations

`from_word_id`、`to_word_id`、`relation_type`（`family` / `derivative` / `confusable` / `synonym`）、`confidence` REAL。主键三列联合。MVP 主要使用 `family`，缺省不阻塞。

### 5.4 decks / deck_words

`decks`：`id`、`name`、`description`、`is_builtin`、`source_id`、`license`、`created_at`。

`deck_words`：`deck_id`、`word_id`、`position`，主键 `(deck_id, word_id)`，索引 `(deck_id, position)`。

### 5.5 word_progress

主键 `(user_id, word_id)`，单机 `user_id = 'local'`。

| 字段 | 类型 | 说明 |
|---|---|---|
| `curriculum_state` | TEXT | `unseen/learning/learned/relearning/suspended/known/mastered` |
| `consecutive_correct` | INTEGER 0..4 | 当前连续正确 |
| `streak_day_keys` | TEXT | JSON 数组，当前连续正确涉及的本地日期，最多 4 个去重日期 |
| `base_learning_complete_at` | TEXT NULL | 首次达到基础学习完成 |
| `first_introduced_at` | TEXT NULL | 首次引入 |
| `last_reviewed_at` | TEXT NULL | 最近评分 UTC |
| `due_at` | TEXT NULL | 引擎 due（UTC）；学习步骤按精确时刻入队 |
| `due_date` | TEXT NULL | 本地日历日；长期复习按日期入队 |
| `interval_days` | INTEGER | 最近一次调度的整天间隔，学习步骤为 0 |
| `fsrs_stability` | REAL NULL | |
| `fsrs_difficulty` | REAL NULL | |
| `fsrs_state` | TEXT | `new/learning/review/relearning`；首次引入时为 `new` |
| `fsrs_step` | INTEGER | 学习/重学步骤索引 |
| `fsrs_reps` | INTEGER | 引擎 reps |
| `fsrs_lapses` | INTEGER | 引擎 lapses |
| `review_count` | INTEGER | 仅 review/relearning 状态的评分次数 |
| `lapse_count` | INTEGER | 与引擎 lapses 同步 |
| `last_rating` | TEXT NULL | `again/hard/good` |
| `elapsed_days_at_review` | REAL NULL | 引擎日志的 elapsedDays |
| `desired_retention` | REAL | 最近一次评分使用的目标回忆率 |
| `fsrs_model_version` | TEXT | `fsrs-6` |
| `fsrs_parameters_id` | TEXT | `fsrs-6-default-21w` |
| `fsrs_package_version` | TEXT | `0.2.0` |
| `mastered_at` | TEXT NULL | |
| `suspended_at` | TEXT NULL | |
| `updated_at` | TEXT | |

索引：`(user_id, due_date, curriculum_state)`、`(user_id, curriculum_state)`、`(user_id, last_reviewed_at)`。

`streak_day_keys` 是工程书字段之外的实现补充，用于 ADR-006 的跨天判定。

进度行在首次引入或用户操作时创建；没有进度行的词视为 `unseen`。词库查询使用左连接，不要求为每个词预建进度行。

### 5.6 study_events

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` | TEXT PK | 幂等 `event_id` |
| `user_id` | TEXT | |
| `word_id` | TEXT | |
| `session_id` | TEXT NULL | |
| `event_type` | TEXT | `introduced/learn_answer/review_answer/mark_known/undo_mark_known/suspend/resume/restart/undo_restart/mastered/undo_mastered/undo_review/import/export/settings_change` |
| `question_type` | TEXT NULL | `meaning_choice/delayed_recall/final_test/word_to_meaning/meaning_choice_review/spelling` |
| `was_correct` | INTEGER NULL | |
| `rating` | TEXT NULL | `again/hard/good` |
| `hint_used` | INTEGER | 默认 0 |
| `response_ms` | INTEGER NULL | |
| `fsrs_model_version` | TEXT NULL | |
| `fsrs_parameters_id` | TEXT NULL | |
| `created_at` | TEXT | |
| `voided_at` | TEXT NULL | 撤销时标记，不删除 |
| `payload_json` | TEXT NULL | 选项、所选答案、评分前进度快照、FSRS 日志、被撤销事件 ID |

索引：`(user_id, word_id, created_at)`、`(session_id, created_at)`。

`import`、`export`、`settings_change` 等非词事件允许 `word_id` 为空字符串；词级事件必须带 `word_id`。

### 5.7 study_sessions

`id`、`kind`（`learn/review`）、`deck_id`、`started_at`、`finished_at`、`status`（`active/completed/abandoned`）、`target_count`、`batch_size`、`queue_json`、`cursor`、`summary_json`、`updated_at`。

### 5.8 settings / imports

`settings(key, value, updated_at)`。键与默认值见第 10 节。

`imports(id, deck_id, file_name, format, imported_at, word_count, skipped_count, warnings_json)`，用于导入审计。

### 5.9 迁移

Drift `schemaVersion = 1`。首次创建表、写入默认设置、导入内置词库。未来升级前把数据库复制为 `vocabulary.backup-<yyyyMMddHHmmss>.sqlite`；迁移失败保留备份，禁止覆盖旧库，界面显示备份路径与错误。

## 6. 时间与到期规则

- `Clock` 提供 `nowUtc()` 与 `nowLocal()`。生产使用 `SystemClock`，测试使用 `FixedClock`。
- FSRS 只接收 UTC `DateTime`。`due_at` 保存引擎返回的 UTC 时刻。
- `due_date = LocalDate.fromDateTime(due_at.toLocal())`，保存 `yyyy-MM-dd`。日期判定不使用 `timestamp + 86400 * n`。
- 学习/重学步骤按 `due_at <= nowUtc` 入队，避免提前复习；`fsrs_state = new` 的待续/重学新卡不进入复习队列，由学习会话处理。
- 长期复习（`fsrs_state == review`）按 `due_date <= 本地今天` 入队；同一天内可以完成。
- 迟到复习把真实 `nowUtc` 传给引擎，引擎按 `card.lastReview` 计算实际 elapsed；应用不补齐中间复习，不改写旧 due date。
- 到期日展示支持「今天 / 明天 / N 天后 / 已逾期 N 天」；学习步骤展示「N 分钟后」。跨午夜时界面按现有 `StatsCard` 的模式定时刷新。

## 7. 课程状态与四连对

### 7.1 状态

```text
UNSEEN -> LEARNING -> LEARNED -> MASTERED（用户确认，可撤销）
              ^          |
              +-- RELEARNING
任何非删除状态 -> SUSPENDED / KNOWN（可恢复）
```

`REVIEW_DUE` 不是永久状态；到期由 due 派生。`LEARNED` 仍继续 FSRS 复习。

### 7.2 哪些事件计分

学习会话：

| 阶段 | 计分正确 | 计分错误 |
|---|---|---|
| 释义选择 | 未看提示且选对 | 选错 |
| 延迟回忆 | 未看提示、选「想起」 | 选「没想起」 |
| 无提示终测 | 选「认识」 | 选「不认识」 |
| 词卡/例句/查看释义 | 不计分 | 不计分 |

复习会话：

| 评级 | 计分 |
|---|---|
| 认识（Good） | 未用提示则连续正确 +1 |
| 模糊（Hard） | 未用提示则连续正确 +1 |
| 不认识（Again） | 清零 |
| 用过提示后选「认识」 | 不可选 |
| 用过提示后选「模糊」 | 不增加、不清零 |
| 用过提示后选「不认识」 | 清零 |

### 7.3 计数与完成

- `consecutive_correct` 范围 0..4。正确计分事件加 1，最多到 4；错误计分事件清零并清空 `streak_day_keys`。
- 正确计分事件把本地今天加入 `streak_day_keys`（去重，最多 4 个日期）。
- 完成条件：`consecutive_correct >= 4` **且** `streak_day_keys` 至少包含 2 个不同本地日期。满足时 `curriculum_state = learned`，若 `base_learning_complete_at` 为空则写入当前时间。
- 每次新词学习会话对同一词最多提供 3 个计分阶段。因此第 4 次正确通常来自后续到期复习；若出现了 4 次都在同一天的情况，下一次跨天正确事件才触发完成。
- 即使 `consecutive_correct` 已达到 4，后续正确计分事件仍会把新的本地日期加入 `streak_day_keys` 并重新检查完成条件；计数本身保持 4。
- 看提示后答对不增加、不清零；看提示后答错仍按错误处理。
- 答错后不立即重考；该词剩余的计划阶段继续在其他词之间交错完成。

### 7.4 状态转换补充

- 首次展示词卡前写入 `introduced` 事件并设置 `first_introduced_at`、`curriculum_state = learning`、`fsrs_state = new`、`fsrs_step = 0`、`due_at = now`、`due_date = 今天`；仅当 `first_introduced_at` 为空时写入，重复进入不重复计数。
- `learned` 的词在复习中评 Again：清零，`curriculum_state = relearning`。
- 标熟 / 暂停：写入对应事件，设置 `known` / `suspended`，保存转换前状态快照；撤销时恢复。
- 重学：二次确认，设置 `curriculum_state = relearning`、`fsrs_state = new`、`due_at = now`、`due_date = 今天`，重置 FSRS 为新卡、清零连续计数、清空 `base_learning_complete_at`；保留 `first_introduced_at` 与全部事件历史。重学词进入下一次学习会话的「待续池」，不计入今日新引入；撤销恢复快照。
- 已引入但从未评分的词（例如放弃会话）：保留 `curriculum_state = learning`、`fsrs_state = new`，进入下一次学习会话的「待续池」，不计入今日新引入；下次会话重新生成最多 3 个计分阶段。已完成至少一次评分的词由 FSRS 到期复习接手，不再进入学习待续池。
- 掌握：仅用户确认后进入 `mastered`，不再入队；撤销恢复前一状态，之后按原 due 重新入队。
- 撤销词级操作时，原操作事件标记 `voided_at`，并写入对应的 `undo_*` 事件；统计与掌握建议忽略已作废事件。

## 8. 学习会话

### 8.1 学习词选择

一次学习会话有两个池子：

1. **待续池（不计入新词）**：按顺序纳入
   - `curriculum_state = relearning` 且 `fsrs_state = new` 的用户重学词；
   - `curriculum_state = learning`、`fsrs_state = new` 且 `last_reviewed_at` 为空的已引入、从未评分词（含放弃会话后留下的词）。
2. **新词池（计入今日新词）**：当前词书按 `position` 顺序的 `curriculum_state = unseen` 且至少有一条释义的词。

规则：

- 待续池优先占位，按 `due_at` 升序（空值按 `first_introduced_at` 升序），最多纳入一个学习小结批量；剩余留在下一组。
- 新词池数量 = `max(0, min(今日新词目标 - 今日已引入, 每日预算允许的新词数, 学习小结批量 - 待续池数量))`。
- 同一词族最多连续引入 2 个；超过时跳过该词，优先选其他词族，找不到再允许。缺词族信息不阻塞。
- 今日已引入按 `first_introduced_at` 的本地日期统计；进入词卡即计入，不按完成四连对统计。
- 今日新词全部引入后显示「今日新词已完成」；待续池为空且预算不足时显示原因和可调整项。

### 8.2 队列

每个学习词（新词或待续词）最多 3 个计分阶段，按轮次交错：

1. 第 1 轮：词卡（不计分）+ 释义选择（计分）
2. 第 2 轮：延迟回忆（计分）；学习拼写题开启时改为看义拼写（计分）
3. 第 3 轮：无提示终测（计分）

规则：

- 同一词的连续两个计分队列项不直接相邻（词卡与释义选择除外，它们属于首次呈现）。若会话只有 1 个新词且没有可插入的已学词回顾，允许两个计分阶段相邻，但中间必须经过完整的反馈与「继续」步骤。
- 释义选择无法构造至少 1 个可信干扰项时，跳过该阶段，该词只剩 2 个计分阶段。
- 延迟回忆没有例句时只显示词形和「想起 / 没想起」。
- 本次会话学习词少于 2 个时，可在轮次间插入 1 道不计分的已学词快速回顾；没有已学词则跳过。
- 队列、当前游标和计分状态写入 `study_sessions`；退出后可继续，重启后仍可恢复。

### 8.3 题目

- 释义选择：4 个选项为默认；干扰项优先同词性、频率接近，再取同词族/形近；无法构造 3 个可信干扰项时降级为 2–3 项；正确项唯一，选项按 `sessionId + wordId + phase` 派生的确定性种子打乱。
- 词卡阶段查看释义会把紧随其后的释义选择标记为 `hint_used`；延迟回忆和终测重新判断提示状态。
- 延迟回忆：显示词形和例句，翻译默认隐藏；用户可选「想起」「没想起」，也可先「查看释义」。
- 学习拼写题（设置开启时替代延迟回忆）：显示中文释义，用户输入词形；提交后揭示词形与例句；提示规则与延迟回忆相同。
- 终测：只显示词形和「认识 / 不认识」，不显示释义、例句、选项；作答后才揭示释义与例句。
- 所有阶段记录 `question_type`、`was_correct`、`hint_used`、`response_ms`、`payload_json`（选项与所选答案）。

### 8.4 学习小结

显示每个词：本次计分结果、当前连续次数、是否完成基础学习、下一次到期（若 FSRS 已产生；未产生时显示「尚未排期」）。若未完成，明确显示「还需 N 次正确」和下一次复习日期（按实际 due date 显示「明天 / N 天后」），或「还需跨天 1 次」；不承诺固定的「明天」。提供「返回今日」「再来一组」「开始复习」入口。

## 9. 复习会话与 FSRS

### 9.1 队列

- 条件：`curriculum_state` 不在 `suspended/known/mastered`，`fsrs_state` 为 `learning/review/relearning`（不含 `new` 或空），且满足第 6 节的到期规则。待续池中的新卡由学习会话处理，不进入复习队列。
- 排序：逾期优先，`due_date` 最早在前；同日按 `fsrs_stability` 升序，再按 `word_id` 稳定排序。
- 数量 = `min(到期数, 复习小结批量)`；未进入本批的到期词保持逾期，显示剩余数量。
- 每个词在一次复习会话只出现一次、只评分一次。

### 9.2 题型

- 默认：看词回忆义，显示答案后自评三档。
- 设置开启「释义选词」时，按确定性轮换使用四选一；选择后再揭示并自评。
- 设置开启「复习拼写题」时，按确定性轮换要求输入词形；提交后揭示并自评。
- 已启用的题型按 `sessionId` 种子循环分配；默认题型始终可用，非默认题型不连续超过 2 个词。
- 选择/拼写题答对不自动登记 Good；仍由用户确认「认识 / 模糊 / 不认识」。使用提示后「认识」不可选。选择题/拼写题已判定错误时，本次只能选「不认识」。
- 看义回忆词形与拼写使用同一题型，不重复实现。

### 9.3 评分映射

| 用户选择 | 引擎评级 | 连续正确 |
|---|---|---|
| 认识 | Good | 未用提示 +1 |
| 模糊 | Hard | 未用提示 +1 |
| 不认识 | Again | 清零 |

- 评分前调用 `fsrs.repeat(card, now)` 获取三档预计间隔，显示在按钮上。
- 评分调用 `fsrs.next(card, rating, now)`；使用返回的 card 与 log 更新进度。
- `review_count` 仅在评分前 `card.state` 为 `review` 或 `relearning` 时 +1。
- `lapse_count` 与返回 card 的 `lapses` 同步。
- `due_at`、`due_date`、`interval_days` 取引擎结果；应用不自行计算长期间隔。
- 目标回忆率取当前设置值，写入本次进度；不批量重排已有 due date。

### 9.4 撤销

- 只允许撤销当前会话的最后一次复习评分。
- 评分前保存完整进度快照、会话游标和 FSRS card JSON 到事件 `payload_json`。
- 撤销事务：把该评分事件标记 `voided_at`；从快照恢复进度；游标回退；写入 `undo_review` 事件引用被撤销事件。
- 会话已结束也可撤销最后一条评分，并重新打开该题。
- 学习阶段的作答不支持撤销。

### 9.5 掌握建议

满足以下条件时显示可关闭的建议，不自动改变状态：

```text
review_count >= 6
AND interval_days >= 90
AND 最近 6 次未作废的复习评分中没有 Again
```

用户确认后进入 `mastered`，同时写入事件和快照；撤销恢复。

## 10. 每日负荷与设置

### 10.1 设置项

| 键 | 默认值 | 允许值 | 生效时机 |
|---|---:|---|---|
| `daily_new_goal` | 10 | 5 / 10 / 15 / 20 | 下一次会话 |
| `learn_batch_size` | 10 | 5 / 10 / 15 / 20 | 下一次会话 |
| `review_batch_size` | 20 | 10 / 15 / 20 / 40 / 100 | 下一次会话 |
| `desired_retention` | 0.90 | 0.85 / 0.90 / 0.95 | 之后的评分 |
| `daily_minute_budget` | 15 | 5–60，步长 5 | 下一次会话 |
| `learn_spelling_enabled` | false | true / false | 下一次学习 |
| `review_spelling_enabled` | false | true / false | 下一次复习 |
| `review_meaning_choice_enabled` | false | true / false | 下一次复习 |
| `auto_master_suggestion` | true | true / false | 立即 |

设置变更不重置任何进度或 due date。95% 目标在界面上提示「复习量会明显增加」。目标回忆率调整不批量重排。

### 10.2 分钟预算

- `due_minutes = 到期数 × 最近 7 日复习作答耗时中位数`；不足 3 条历史时按每题 45 秒。
- `new_word_minutes = 最近 7 日每个新词首次学习会话总耗时中位数`；不足 3 条历史时按 90 秒。只统计首次引入的新词，不含待续词。
- `today_new_limit = min(max(0, user_goal - 已引入), max(0, floor((budget - due_minutes) / new_word_minutes)))`。
- 到期量已超预算时新词上限为 0，提示调整预算或先清到期队列；不缩短 FSRS 间隔、不改 due date。
- 耗时取 `study_events.response_ms`；新词首次学习会话按 `session_id` 汇总同一词的作答时间。

## 11. 词库、内容与导入导出

### 11.1 内置词库

- 约 120 个常见词，分布至少覆盖 35 名词、35 动词、35 形容词、15 副词，保证干扰项生成。
- 每词含 lemma、IPA、词性、1 条中文释义、1 条原创英文例句与中文翻译；约 15 组词族关系。
- 内容全部原创，标记 `source_id = builtin-original`、`content_license = original`；不复制第三方词库或例句。
- 种子 JSON 位于 `assets/vocabulary/builtin_words.json`，随应用打包。
- 首次启动写入数据库；用 `settings.builtin_seed_version` 控制版本。升级种子时只新增/更新内容，不覆盖用户进度。
- 内置词书不可删除。

### 11.2 导入格式

JSON：

```json
{
  "name": "我的词书",
  "description": "可选",
  "license": "user-provided",
  "words": [
    {
      "lemma": "abandon",
      "pronunciation": "/əˈbændən/",
      "part_of_speech": "v.",
      "frequency_rank": 1200,
      "family": ["abandonment"],
      "senses": [
        {
          "definition": "放弃；抛弃",
          "example": "They had to abandon the plan.",
          "example_translation": "他们不得不放弃这个计划。"
        }
      ]
    }
  ]
}
```

CSV（UTF-8，首个非空行为表头）：

```text
lemma,pronunciation,part_of_speech,definition,example,example_translation,frequency_rank,family
abandon,/əˈbændən/,v.,放弃；抛弃,They had to abandon the plan.,他们不得不放弃这个计划。,1200,abandonment
```

规则：

- 必填 `lemma`、`part_of_speech`、`definition`；缺任一的行跳过并计入警告。
- 同一文件中相同 normalized lemma 的多行合并为多个释义；完全相同释义去重。
- 与数据库已有词合并：复用词条与进度，追加新释义，加入新词书；不重置进度。
- `family` 为逗号分隔的 lemma；仅当关系词存在时建立关系，否则警告。
- 文件限制 20,000 行；超过直接拒绝并提示拆分。
- 仅支持 UTF-8（可带 BOM）；其他编码提示用户另存为 UTF-8。
- CSV 没有词书级 `license` 字段，导入时使用 `user-provided`。
- 导入前显示预览：词书名、新词数、已有词数、跳过行数、警告。确认后单事务提交；取消或失败不留下部分数据。
- 导入词书可删除；删除只移除词书与关联，词条、进度、事件保留。

### 11.3 导出

- 词库页或统计页提供「导出学习数据」。
- 通过 `file_selector` 选择保存位置，建议文件名 `english-learn-vocabulary-<yyyyMMdd>.json`。
- 导出内容：`schema_version`、`exported_at`、decks、words、senses、word_relations、word_progress、study_events、settings。
- UTF-8 写入并 flush；成功显示路径，失败显示错误。
- 第一版不做恢复导入；提供「打开数据目录」以便手动备份 SQLite 文件。

## 12. 界面

### 12.1 今日

- 顶部沿用 `TopStrip(icon: Icons.style_outlined, label: '单词背诵 · 本地词库')`。为 `TopStrip` 增加可选的 `actions` 参数（现有调用不受影响），右侧放「导入词书」入口；若不想改共享组件，则使用同风格的模块内头部。
- 今日任务卡：
  - 今日新词：已引入 / 目标；主按钮「开始学习 / 继续学习 / 新词已完成」。
  - 今日复习：到期数；主按钮「开始复习 / 暂无到期」；无到期时显示最近到期日。
  - 活跃会话恢复提示。
- 次级指标：连续学习天数、已掌握数、近 7 日正确率。
- 快捷入口：词库、统计。

### 12.2 词库

- 词书选择器（内置 + 导入）、搜索框（按词形或释义）、状态筛选、词性筛选。
- 单词列表显示词形、音标、主释义、状态徽标、到期日。
- 点击词条打开详情面板：完整释义、例句与翻译、词族、连续次数、复习次数、下一次到期。
- 操作：标熟、暂停、重学、标为已掌握、撤销最近的词级操作（通过事件快照；复习评分在复习小结撤销）。
- 删除导入词书：二次确认，说明不会删除学习历史。

### 12.3 学习与复习

- 内容区最大宽度约 640，居中卡片；顶部显示「新词 3/10 · 本轮 2/3」或「复习 4/20」。
- 选项为大号可点击卡片，键盘 1–4 选择；空格揭示；复习三档用 1/2/3；复习中 Ctrl+Z 撤销最近一次评分；Esc 退出并保存会话。
- 正确/错误同时使用图标和文字，不只依赖颜色。
- 复习揭示后显示三档按钮及预计间隔；使用提示后或自动判定错误时「认识」禁用并说明原因。
- 每道题提交时防重复点击；失败可重试，事件 ID 不变。
- 小结显示每个词的结果、连续次数、下一次到期；复习小结额外显示三档分布、每个词的下一次到期和剩余到期数；提供返回/继续；复习小结额外提供「撤销最后一条评分」。

### 12.4 统计与设置

- 统计：近 7 日复习次数、正确率、Again 率、平均响应、逾期数；用现有样式画简单柱状条，不引入图表库。
- 正确率 = 近 7 日复习评分中 Good + Hard 的比例；Again 率 = Again / 全部复习评分。学习题正确率只在学习小结展示，不混入复习正确率。
- 学习连续天数 = 截至今天或昨天连续存在 `learn_answer` / `review_answer` 事件的本地日期数；不写入听力打卡。
- 设置中心「单词背诵」从「即将上线」改为可用：第 10.1 节控件，使用现有 `SettingsCard` 与胶囊选择样式。

### 12.5 布局与无障碍

- 使用 `LayoutBuilder`、`SingleChildScrollView` 与 `Wrap`；窄窗口下今日两列改单列、词库详情改为对话框/底部面板。
- 固定窗口最小 1024×680 下内容不裁切；动态字体增大时可滚动，不依赖固定高度。
- 关键按钮/选项带 `Semantics` 标签或可见文字；焦点顺序合理；键盘可完成全部答题与评分。

## 13. 错误处理与边界

- 数据库打开失败：单词页显示错误、重试、打开数据目录；应用其他模块不受影响。
- 迁移失败：保留旧库与备份，显示备份路径和错误。
- 导入失败：单事务回滚，显示行号/原因；不留下半份词书。
- 答题提交失败：保留当前题，提示重试；同一 `event_id` 重试不会重复计分。
- 作答中杀进程：会话游标已持久化，下次可继续；事件与进度同事务，不会只写一半。
- 恢复会话时校验队列词仍存在且未被标熟/暂停/掌握；不满足的项跳过并在小结中说明。
- 已有活跃会话时再次开始：提示「继续上次 / 放弃并开始新的」；放弃学习会话时，未完成的学习词进入待续池，不计入今日新引入。
- 词条缺释义：保留在词库并显示「缺少释义」，不进入测验队列。
- 词书删除：不删除进度与事件；活跃会话若属于该词书则标记放弃。
- 系统日期跳变：不删除事件；到期按本地日期重新判定；迟到按真实 elapsed 计算。
- 无到期/无新词/无统计：提供完整空状态与下一步入口。
- 导出失败：显示错误，不截断已有文件（先写临时文件再替换）。
- 日志写入 `AppLogger`，不包含敏感信息。

## 14. 测试与验收

### 14.1 领域单测

- 四连对：加/清零/上限 4；看提示不加不清；跨两个日期才完成；4 次同日不完成、下一次跨天完成。
- 学习会话：每词最多 3 次计分；交错顺序；词族最多连续 2；干扰项唯一；无干扰项降级；终测无释义/选项。
- 学习池：重学词与未完成学习词进入待续池且不增加今日新引入；放弃会话后仍可继续；待续新卡不进入复习队列。
- 复习：三档映射；提示禁用「认识」；选择/拼写判错只能 Again；每次会话每词只评分一次；Again 清零；Hard/Good 未用提示加连续。
- 到期：学习步骤按时刻、长期复习按本地日期；逾期用实际 elapsed；跨午夜不偏一天。
- 每日负荷：冷启动估计、历史中位数、预算耗尽新词为 0、不修改 due date。
- 掌握建议条件；标熟/暂停/重学的状态与撤销恢复。

### 14.2 调度适配测试

- 固定时钟、固定 card 状态、固定 rating 连续调用输出稳定。
- `fsrs_dart 0.2.0` 固定序列生成 golden 值（阶段 0 记录并入库）；Good/Hard/Again 的关系与 due 前进符合引擎。
- 目标回忆率只影响之后的评分；不出现应用层硬编码间隔。
- 学习步骤毕业、Again 进入重学；回滚恢复 card 状态。

### 14.3 存储测试

- Drift 内存库：事务失败不半写；重复 `event_id` 不重复计分；撤销恢复；同一词两本词书共用进度；删除词书保留进度；导入去重与合并；迁移备份。
- 若测试环境需要，配置 `sqlite3` 动态库查找路径；测试不依赖用户 APPDATA。

### 14.4 Widget / 集成测试

- 今日卡、学习流程、终测、复习三档、提示禁用、撤销、总结、导入预览、设置控件。
- 活跃会话冲突提示、放弃学习会话后待续池、重学词不计新词。
- 新词 3 次正确 → 模拟推进到引擎返回的 due date → 复习正确 → LEARNED；重启后进度仍在。
- 同一词两本词书；重复提交；撤销后队列与间隔恢复；无到期空状态；数据库错误页。
- 键盘操作与语义标签至少覆盖核心答题路径。

### 14.5 验收对照

对应工程书第 12 节：

1. 首次启动可选词书并开始学习，重启后进度存在。
2. 4 次有效连续正确 + 至少 2 个本地日期才进入已学；错答清零。
3. 终测不显示释义/例句/选项；四连对不篡改 FSRS due date。
4. FSRS 固定版本；相同状态 + 实际间隔 + 评分输出确定。
5. Again 进入重学；Hard/Good 间隔由引擎给出，应用不覆盖。
6. due date 不早于今天；跨午夜/夏令时测试；迟到按实际 elapsed。
7. 同词多词书一份进度；删除词书保留历史。
8. 重复提交不重复计分；小结与今日统计一致。
9. 窄窗口与动态字体不裁切；关键控件有可访问名称；颜色不是唯一信号。
10. 空/加载/离线/数据库错误/无复习均有状态。
11. 核心领域测试不依赖网络、系统随机数或墙上时间。

## 15. 实施阶段

### 阶段 0：技术验证

- 添加 `fsrs_dart 0.2.0`、Drift、`sqlite3_flutter_libs`、代码生成依赖。
- 实现最小 `FsrsScheduler` 冒烟测试与固定时钟 golden 记录。
- 运行 `flutter test`，构建 Windows release，启动应用验证原生库加载。
- 验证失败则按 ADR-V4 回退并更新设计后再继续。

### 阶段 A：骨架与词库

- Drift 表、迁移、仓储、默认设置、内置词库种子。
- `VocabularyController` 初始化、今日工作区、词库浏览/搜索/详情。
- 空状态、错误状态、侧边栏入口更新。

### 阶段 B：学习闭环

- 学习队列、题目工厂、四连对状态机、提示与计分、会话持久化、学习小结。
- 相关领域/存储/Widget 测试。

### 阶段 C：复习闭环

- 到期查询、FSRS 适配、三档评分、间隔预览、撤销、掌握建议、标熟/暂停/重学。
- 调度/撤销/状态测试。

### 阶段 D：内容与质量

- 120 词内置词库内容、JSON/CSV 导入、导出、统计、设置、无障碍与窄窗口。
- 完整验收、`flutter analyze`、`flutter test`、Windows release 构建、部署到 `D:\English-learn\BiliSub Studio` 并重启验证。

每个阶段结束都可运行、可测试；不一次性生成不可运行的全量代码。

## 16. 风险与应对

| 风险 | 应对 |
|---|---|
| `fsrs_dart` 新、原生库加载失败 | 阶段 0 验证；失败按 ADR-V4 回退纯 Dart FSRS-6 并更新设计 |
| Drift 代码生成/原生 DLL 打包 | 固定版本、在阶段 0 验证 release 包；测试配置 sqlite3 路径 |
| 内置 120 词内容工作量大 | 按词性分布分批编写，先保证干扰项与词族数据完整；全部原创 |
| 四连对跨天导致体验偏慢 | 今日卡显示「还需 N 次/跨天」；小结核对到期日，避免用户误以为丢进度 |
| 全量 MVP 范围大 | 按阶段 A–D 交付，每阶段可运行；不做阶段 E |
| 桌面窄窗口与动态字体 | LayoutBuilder + 滚动 + 流式布局；Widget 测试覆盖最小窗口 |

## 17. 交付检查

- 所有变更文件摘要、架构说明、运行方式。
- `flutter analyze` 与 `flutter test` 实际结果；无法运行的检查明确列出。
- `flutter build windows --release` 成功，部署到 `D:\English-learn\BiliSub Studio`，重启打包版验证：
  - 数据库位置与迁移
  - 内置词库可浏览
  - 学习 3 次计分 + 后续到期复习完成 LEARNED
  - 复习三档、提示禁用、撤销
  - 导入预览与导入
  - 导出 JSON
  - 原生 FSRS 库加载成功
- 已知限制：无音频/听音题、无系统提醒、无云同步、无手机布局。
