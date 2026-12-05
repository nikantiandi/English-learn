# 题目练习（考研英语历年真题）· 设计文档

- 日期：2026-12-01
- 状态：待用户复审
- 目标应用：`D:\English-learn\app`（Flutter Windows 桌面端，本地优先，无账号、无云同步）
- 真题来源目录：`D:\5E\历年考研英语真题`

---

## 1. 背景、意图与范围

将现有 `PracticeView` 占位页（[simple_views.dart](file:///d:/English-learn/app/lib/screens/simple_views.dart)）以及侧边栏、设置页中的「即将上线」入口，升级为面向考研英语备考的本地真题刷题与复盘模块，直接以用户整理在 `D:\5E\历年考研英语真题` 的历年真题与答案解析为数据源。

### 1.1 核心能力（用户已确认）

1. **双练习模式**：
   - **套卷模式**：按年份完整作答 100 分全卷（完形 + 阅读 Text 1–4 + 新题型 + 翻译 + 小作文 + 大作文），支持倒计时/正计时、自动保存草稿与断点续做、答题卡跳转、疑问标记、统一交卷。
   - **专项/选题模式**：按科目（英语一 / 英语二）、题型（6 种题型）、年份、做题状态自由挑选单个大题（Unit）练习，并支持从「错题本」一键发起错题重练。
2. **全卷结构覆盖**：
   - 客观题（1–45 题，共 60 分）自动判分并实时统计正确率。
   - 主观题（翻译 + 小作文 + 大作文，共 40 分；含大作文漫画/图表 PNG 配图）提供完整作答编辑区、实时英文词数 / 中文字数统计、手动估分，并支持通过一键打开对应年份「逐年解析 PDF」原件与按需「AI 批改」完成参考对照。
3. **本地为主 + 按需 AI 辅助**：
   - 默认完全离线可用：客观题自动判分、支持一键调用系统默认 PDF 阅读器打开对应年份的「原版真题 PDF」与「逐年解析 PDF」、主观题支持手动估分（首版不在 JSON 中内置 OCR 转录的译文/范文正文，离线参考对照以原版逐年解析 PDF 为准（设计决策））。
   - 提供手动点击触发的「AI 讲题」与「AI 批改翻译/作文」能力，复用 `D:\BiliSub\config.json` 中用户已配置的 AI 服务；生成结果持久化缓存到本机 SQLite，同一题或同一份作答不重复调用。

### 1.2 首批题库范围（设计决策）

- 首版题库范围锁定为 **2010–2026 年考研英语一（17 套）+ 考研英语二（17 套），合计 34 套**现行标准题型真题，保证英语一与英语二年份严格对齐。
- 2005–2009 年英语一（当时为统考英语）保留架构与脚本扩展位，不纳入首版 34 套中；1998–2004 年早期真题因无新题型、翻译与作文分值结构不同，不纳入交互题库（仍可由用户直接阅读原 PDF）。

### 1.3 明确不做（Non-Goals）

- 账号体系、云同步、排行榜、联网抓取或在线下载题库。
- 原占位页描述的“基于精听分集出题”不再保留，由考研英语真题练习取代。
- 不在 Flutter App 内嵌入 PDF 渲染器或运行期 OCR 引擎（查看原件统一调用系统默认 PDF 阅读器）。
- 不做移动端尺寸适配（保持 Windows 桌面端最小窗口 `1024×680` 下无裁切、舒适可操作）。

### 1.4 反目标（Anti-Goals）

- 打开题目或切换题型时阻塞 UI 主线程。
- 窗口关闭、切页或异常退出导致已选答案、翻译或作文输入丢失。
- 未经用户点击静默发起 AI API 请求消耗额度。
- 污染现有听力主状态 `AppState` 或单词库 `vocabulary.sqlite`。

---

## 2. 实现方案对比（Approaches）

针对如何把 `D:\5E\历年考研英语真题` 里的 PDF 转化为可交互刷题模块，共评估了三种路径：

| 方案 | 核心做法 | 优点 | 代价与局限 | 结论 |
|---|---|---|---|---|
| **方案 A：离线 Python 提取并质检成结构化题库包，App 本地直接读取 + 关联原版 PDF** | 用本机 Python（PyMuPDF）离线将 34 套真题抽取为结构化 JSON + 大作文 PNG，过自动化质检门禁后随 App 打包；运行期零 Python 依赖，同时按年份关联原卷/解析 PDF | 原生文字排版与字号调节；复盘与专项可点词查词并加入单词本；专项按单篇精准切分；AI 讲题直接拿干净文本；运行期秒开、打包 exe 即用 | 预处理脚本需适配多套历年 PDF 版式；少数 OCR 年份的生僻错字需依赖质检门禁与「打开原卷 PDF」兜底 | **已选（用户确认）** |
| **方案 B：左侧原卷 PDF 逐页渲染 + 右侧电子答题卡** | 不拆文本，App 内把 PDF 页面渲染为图片翻看，右侧放 1–45 答题卡与主观题输入框 | 100% 还原原卷排版、零 OCR 错字 | 无法调字号、无法点词查词加生词本；专项按单篇阅读切分时跨页切图体验生硬；AI 讲题仍需另行提取文本 | 放弃 |
| **方案 C：App 运行期扫描真题目录，动态调用本机 Python 解析入库** | App 不内置结构化题库，运行期由 Flutter 启动 Python 实时解析目录并写入 SQLite | 仓库不存题库 JSON，放入新年份 PDF 可点“重扫”入库 | 强依赖用户运行环境里的 Python 与依赖库；首次导入耗时久；OCR 瑕疵难以在入库前人工核验修正 | 放弃 |

---

## 3. 真题数据现状与离线提取质检管线

### 3.1 `D:\5E\历年考研英语真题` 实测现状

对现有 108 份 PDF 的自动化扫描确认了以下事实：

1. **纯电子文本 PDF（文字干净）**：
   - `英语一/2023–2026年考研英语一真题.pdf`
   - `英语二/2023–2026年考研英语二真题.pdf`
   - `英语一/手译版/2010—2019年历年考研英语一真题集.pdf`、`2020考研英语（一)真题手译.pdf`
   - `英语一答案/答案速查（2010-2026）.pdf`、`英语二答案/答案速查（2010-2026）.pdf`
2. **带 OCR 文字层的扫描 PDF**：
   - `英语一/2021–2022年考研英语一真题.pdf`
   - `英语二/2010–2022年考研英语二真题.pdf`
   - 以上文件均有可用文字层，但存在偶发 OCR 错字、黏连（如 `Text4`、`PartB`、`5 1.`）或完形空号断行问题。
3. **逐年解析 PDF**：
   - 2010–2025 年多数逐年解析为纯扫描图片（0 字符或仅几十字符页眉），仅少数年份含文本层（英一 2019/2023/2024，英二 2010/2012/2024）。
   - **已知缺口**：**英语二 2023 年**、**英语一 2026 年**与**英语二 2026 年**均无逐年解析 PDF 原件，仅有 `答案速查` 中的客观题答案。
4. **大作文配图**：
   - 英语一多为内嵌漫画位图，英语二多为统计图表/表格（部分年份如 2025/2026 由 PDF 矢量线条与文字绘制，无内嵌位图对象）。

### 3.2 离线提取与清洗管线

- **脚本位置**：`app/tool/extract_kaoyan_exams.py`（支持 `--source` 参数指定真题根目录，默认 `D:\5E\历年考研英语真题`，可重复执行；后续新增 2027 年真题时可直接复跑更新）。
- **多源择优抽取策略**：
  - **英语一 2010–2020**：优先从纯电子版 `英语一/手译版/` 抽取正文与题目文本，从单年真题 PDF 仅补充各节 `Directions` 与大作文 Part B 配图。
  - **英语一/二 2023–2026**：直接从单年真题 PDF 提取全文与配图。
  - **英语一 2021–2022、英语二 2010–2022**：从单年真题 PDF 的 OCR 文字层提取，并执行统一清洗规则（跨行连字符还原、黏连标题拆分、完形空号正则规范化、去除页眉页脚页码）。
  - **大作文配图与视觉文本导出**：统一采用 PyMuPDF 对 Part B 题干区域下方至页尾（或嵌入图片外接框并集）按 **2× DPI（144+ DPI）** 渲染裁切为 PNG，同时兼容位图漫画与矢量表格/柱状图/饼图；对于图表内含可提取文字（如英语二表格/图注、2025/2026 矢量图表标签）的年份，脚本同步提取到可选字段 `visualContext` 中，并允许在 `kaoyan_overrides` 补充描述（不作为强制质检项）。
  - **客观题标准答案**：统一从 `英语一答案/答案速查（2010-2026）.pdf` 与 `英语二答案/答案速查（2010-2026）.pdf` 解析 1–45 题标准答案并逐题对齐。
  - **人工补丁机制**：支持 `app/tool/kaoyan_overrides/<exam>_<year>.json` 局部覆盖补丁文件，用于在质检发现个别 OCR 坏字或版式特例时进行确定性修复，不改动原始 PDF，保证脚本可无损重跑。

### 3.3 输出产物与打包方式

提取脚本生成以下产物（Flutter `pubspec.yaml` 中仅将 `assets/practice/kaoyan/` 纳入应用资源）：

1. `app/assets/practice/kaoyan/manifest.json`：34 套试卷元数据索引，包含：
   - `paperId`（如 `english1_2024`、`english2_2025`）
   - `examType`（`english1` / `english2`）、`year`（`2010..2026`）、`title`
   - 各 Unit 的题数与满分摘要
   - 原卷 PDF 相对路径（如 `英语一/2024年考研英语一真题.pdf`）与解析 PDF 相对路径（缺省年份为 `null`，含已知多版解析如 2024 优先匹配详版或提供候选列表）
   - `sourceQuality`（`digital` / `hand_trans` / `ocr_cleaned`）与 `qualityNote`
2. `app/assets/practice/kaoyan/papers/<exam>_<year>.json`：单套卷独立 JSON，进入具体练习或复盘时按需异步读取解析，避免启动期一次性反序列化 34 套全卷。
3. `app/assets/practice/kaoyan/images/<exam>_<year>_writing_b.png`：大作文配图（如有图画/图表；如 2024 年前文字情景题等极少数无图年份标记 `imagePath: null`）。
4. `app/tool/kaoyan_extraction_report.json`：提取与质检报告（不打入 Flutter assets），逐套记录抽取来源、OCR 清洗告警、缺失项与校验结果。

### 3.4 强制质检门禁

每次运行提取脚本必须对每套试卷执行硬校验，任一项不通过则标记为失败并输出精确题号定位，阻断不完整试卷写入正式输出：

- 完形填空：精确包含 1–20 题，正文中包含 `[1]`..`[20]`（或等价空位占位符），每题 4 个非空选项 A–D，均匹配标准答案 `A/B/C/D`。
- 阅读 Part A：精确包含 Text 1–4 共 4 篇，每篇正文非空，精确包含对应 5 道题（21–25、26–30、31–35、36–40），每题题干与 4 个选项 A–D 非空，均匹配标准答案 `A/B/C/D`。
- 新题型 Part B：精确包含 41–45 共 5 题，明确标出 `subtype`，包含 7 个选项池条目 `A`–`G`（或特定年份有效字母集合）且 41–45 答案均落入有效选项集合。
- 翻译：英语一精确包含 46–50 共 5 句划线/标注句及完整上下文；英语二包含 46 题完整英文短文。
- 写作：英语一包含 51（Part A）与 52（Part B），英语二包含 47（Part A）与 48（Part B）；Part B 要求配图时对应 PNG 文件存在、尺寸合理且非全白空图。

---

## 4. 架构决策（ADRs）

沿用现有 `lib/vocabulary/` 的分层约定与工程规范：

- **ADR-P1（纯 Dart 领域层）**：`lib/practice/domain/` 仅使用纯 Dart，不依赖 Flutter、Drift、Provider。9-Unit 模型、分值计算、Attempt 状态机、错题入库/消除规则、试卷 JSON 解析、时间抽象（同构 `Clock` 接口，不直接调用 `DateTime.now()`）全部可在纯单元测试中确定性验证。
- **ADR-P2（独立 `PracticeController`）**：新增 `PracticeController extends ChangeNotifier`，在 [main.dart](file:///d:/English-learn/app/lib/main.dart) 的 `MultiProvider` 中与 `AppState`、`VocabularyController` 并列注入。`AppState` 仅保留 `AppView.practice` 导航状态，不承载真题、作答或错题字段。
- **ADR-P3（独立 SQLite 数据库）**：练习会话、作答草稿、交卷得分、错题本、AI 解析缓存与练习设置保存在 `%APPDATA%\English-learn\practice.sqlite`（使用 Drift + `NativeDatabase.createInBackground`、`PRAGMA foreign_keys = ON` 与版本化迁移），与 `vocabulary.sqlite` 及听力 `preferences.json` 完全隔离。
- **ADR-P4（9-Unit 统一建模）**：每套真题固定拆分为 9 个 `PracticeUnit`，统一支撑三种进入方式：
  1. `cloze`（完形 1–20）
  2. `reading_1`、`reading_2`、`reading_3`、`reading_4`（阅读 Text 1–4）
  3. `part_b`（新题型 41–45）
  4. `translation`（翻译）
  5. `writing_a`（小作文）
  6. `writing_b`（大作文）
  - **套卷模式** = 同一试卷全部 9 个 Unit 组成一次 Attempt。
  - **专项模式** = 任意单个 Unit 组成一次 Attempt。
  - **错题重练** = 用户筛选出的错题按所属 Unit 分组串联组成一次 Attempt（只展示并作答有错题的题目与对应原文）。
- **ADR-P5（零新增第三方网络库，安全复用现有 AI 配置）**：AI 请求服务使用 `dart:io` 的 `HttpClient`（与现有 [word_lookup_service.dart](file:///d:/English-learn/app/lib/services/word_lookup_service.dart) 一致）调用 OpenAI 兼容 `POST /chat/completions` 接口，直接从 `AppConfig.configFile`（`D:\BiliSub\config.json`）读取当前激活 provider 的 `base_url`、`model`、`api_key`（兼容 `ai_models.providers` 与旧 `deepseek` 字段）。严格遵循既有安全边界：`api_key` 仅在 AI 请求服务内存中使用，绝不传递至 UI 模型、不写入日志、不存入 `practice.sqlite`。
- **ADR-P6（查词能力直接复用）**：练习复盘页与（可选开启的）专项模式中，英文段落与题干直接复用现有 [study_word_popover.dart](file:///d:/English-learn/app/lib/widgets/study_word_popover.dart) 的 `InteractiveSentenceText`、`StudyWordPopover` 与 [word_lookup_service.dart](file:///d:/English-learn/app/lib/services/word_lookup_service.dart)，实现点击文章单词即查词并一键加入 `VocabularyController` 单词本，不重复实现词典检索。

---

## 5. 领域模型、题型结构与判分规则

### 5.1 试卷与分值规范

| 板块 | 英语一题号与分值 | 英语二分值与题号 | 判分方式 |
|---|---|---|---|
| Use of English（完形） | 1–20（0.5 × 20 = 10 分） | 1–20（0.5 × 20 = 10 分） | 自动判分 |
| Reading Part A（阅读理解） | 21–40（2 × 20 = 40 分） | 21–40（2 × 20 = 40 分） | 自动判分 |
| Reading Part B（新题型） | 41–45（2 × 5 = 10 分） | 41–45（2 × 5 = 10 分） | 自动判分 |
| Translation（翻译） | 46–50（2 × 5 = 10 分） | 46（1 × 15 = 15 分） | 手动估分 / AI 建议分 |
| Writing Part A（小作文） | 51（10 分） | 47（10 分） | 手动估分 / AI 建议分 |
| Writing Part B（大作文） | 52（20 分） | 48（15 分） | 手动估分 / AI 建议分 |
| **合计** | **100 分（客观 60 + 主观 40）** | **100 分（客观 60 + 主观 40）** | — |

### 5.2 新题型 Part B 统一数据结构

历年考研英语一/二 Part B 包含四种考查形式，在领域模型中统一用 `PartBData` 表示：

- `subtype` 枚举：
  - `gapFilling`（七选五选句填空，如英一常见形式）
  - `paragraphOrdering`（段落排序，给出若干固定锚点段落与 41–45 顺序槽位）
  - `headingMatching`（小标题 / 论据匹配，如英一/英二小标题题）
  - `informationMatching`（多项对应，如英二左人物/观点对应右描述）
- 字段结构：
  - `instructions`: `String`（原卷题目要求）
  - `passage`: `List<PassageParagraph>?`（七选五/小标题题带空位或小标题槽位的文章；空位统一标记为 `[[41]]`..`[[45]]`）
  - `sequenceSlots`: `List<SequenceSlot>?`（仅排序题使用，有序列表，每项为固定段落 `{label: 'A', text: '...'}` 或待填槽 `{questionNumber: 41}`）
  - `optionPool`: `List<OptionItem>`（`A`–`G` 7 个备选段落或标题）
  - `questions`: `List<ObjectiveQuestion>`（41–45 共 5 题，每题包含 `questionNumber`、`prompt`、`correctOption`）

### 5.3 主观题数据结构

- **英语一翻译（`translation`）**：包含完整背景短文段落与 5 个待译句子 `items`（46–50，每题有 `questionNumber`、`sentenceText`、`maxScore: 2.0`），作答区按 46–50 拆成 5 个独立输入框，分别计字数、分别支持单独估分与 AI 批改（也支持整体一键批改）。
- **英语二翻译（`translation`）**：包含整段待译英文 `passageText` 与单个作答框（`questionNumber: 46`、`maxScore: 15.0`）。
- **大小作文（`writing_a` / `writing_b`）**：包含 `questionNumber`、`directions`、`promptText`（如书信内容、图画/图表说明）、`wordTargetMin`/`wordTargetMax`（小作文 100 左右，英一大作文 160–200，英二大作文 150 左右）、`imageAssetPath`（Part B 可选 PNG 资源路径）、`visualContext`（可选字符串，存放 PDF 内可提取的图表文字/表格数据或人工补丁中的图画简述）、`maxScore`。主观题不内置离线译文/范文全文，参考对照由「打开逐年解析 PDF」与「AI 批改」共同承担（设计决策）。

### 5.4 Attempt 生命周期、计时与自动保存

1. **状态流转**：`AttemptStatus.inProgress` → `AttemptStatus.submitted`（提交后不可直接改客观题答案，但可在复盘中更新主观题估分与错题笔记）。同一试卷或同一 Unit 支持反复多刷，每次新建一条独立 Attempt，不覆盖历史记录。
2. **默认计时策略（设计决策）**：
   - 套卷模式默认倒计时 **180 分钟**（支持切换为正计时或无计时模式）。
   - 专项模式默认 **正计时**（方便按单篇阅读统计真实耗时）。
   - 切换离开做题页或最小化/退出时自动暂停计时并写入 `elapsedSeconds`；再次点击「继续草稿」时从断点恢复计时与全部答案。
   - 倒计时归零时弹出非破坏性提醒对话框，提供「立即交卷」与「继续补完（转为超时正计时）」两个选项，**绝不强行丢弃用户尚未提交的作答内容**。
3. **即时自动保存**：
   - 客观题点击选项或标记疑问（`isFlagged`）后立即异步落盘至 `attempt_answers`。
   - 主观题输入采用 **800ms 防抖** 自动保存，切 Unit、点击返回或触发交卷前立即 flush 未落盘草稿。
4. **交卷与错题本联动**：
   - **错题重练模式下未做完处理（设计决策）**：支持中途保存；交卷时仅对实际已作答的客观题更新错题状态，未作答的错题保持 `active` 不变，避免误判。
   - 常规套卷 / 专项模式交卷时：遍历该 Attempt 包含的所有客观题，自动判定 `isCorrect` 并计算 `objectiveScore`。
   - **错题写入规则**：
     - 凡客观题未选或选错：若 `wrong_book_entries` 中尚无该 `questionKey`，插入新记录（`wrongCount = 1`、`status = 'active'`）；若已存在（包括此前标为 `mastered` 的题目），`wrongCount += 1`、`lastWrongAnswer` 更新为本次错误选项、`lastWrongAt` 更新为当前时间，状态置回 `'active'`、`masteredAt = null`。
     - 在 **错题重练模式** 中交卷且某错题答对：自动将对应 `wrong_book_entries.status` 置为 `'mastered'` 并记录 `masteredAt`。用户也可在错题本或复盘页手动切换「标为已掌握 / 移回待攻克」。

---

## 6. 数据库设计（`practice.sqlite`）

数据库文件位于 `%APPDATA%\English-learn\practice.sqlite`，首版 `schemaVersion = 1`，所有 `questionKey` 统一采用规范格式 `<paperId>:<questionNumber>`（例如 `english1_2024:21`、`english2_2025:46`、`english1_2024:52`）。

### 6.1 表结构清单

1. **`practice_attempts`**（练习会话主表）
   - `id` (`INTEGER PRIMARY KEY AUTOINCREMENT`)
   - `mode` (`TEXT`: `fullPaper` / `singleUnit` / `wrongRetry`)
   - `paperId` (`TEXT`: 套卷与专项为对应试卷 ID，错题重练模式为 `'wrong_retry'`，具体题归属见 `attempt_answers`（设计决策）)
   - `unitId` (`TEXT NULL`: 专项模式填写如 `reading_1`，其余为 `NULL`)
   - `status` (`TEXT`: `inProgress` / `submitted`)
   - `timerMode` (`TEXT`: `countdown` / `stopwatch` / `none`)
   - `timeLimitSeconds` (`INTEGER NULL`)
   - `elapsedSeconds` (`INTEGER DEFAULT 0`)
   - `objectiveScore` (`REAL NULL`)、`objectiveMaxScore` (`REAL DEFAULT 0`)
   - `subjectiveScore` (`REAL NULL`)、`subjectiveMaxScore` (`REAL DEFAULT 0`)
   - `totalObjectiveCount` (`INTEGER DEFAULT 0`)、`correctObjectiveCount` (`INTEGER DEFAULT 0`)
   - `startedAt` (`INTEGER` Unix ms UTC)、`updatedAt` (`INTEGER`)、`submittedAt` (`INTEGER NULL`)

2. **`attempt_answers`**（逐题作答表）
   - `attemptId` (`INTEGER NOT NULL REFERENCES practice_attempts(id) ON DELETE CASCADE`)
   - `questionKey` (`TEXT NOT NULL`)
   - `unitId` (`TEXT NOT NULL`)
   - `answerText` (`TEXT NOT NULL DEFAULT ''`)（客观题存 `'A'`..`'G'`，主观题存作答正文）
   - `isFlagged` (`INTEGER NOT NULL DEFAULT 0`)
   - `isCorrect` (`INTEGER NULL`: 0/1，未判或主观题为 `NULL`)
   - `awardedScore` (`REAL NULL`)
   - `scoreSource` (`TEXT NULL`: `auto` / `self` / `ai`)
   - `updatedAt` (`INTEGER NOT NULL`)
   - 主键：`PRIMARY KEY (attemptId, questionKey)`

3. **`wrong_book_entries`**（错题本表）
   - `questionKey` (`TEXT PRIMARY KEY`)
   - `paperId` (`TEXT NOT NULL`)、`unitId` (`TEXT NOT NULL`)
   - `examType` (`TEXT NOT NULL`)、`year` (`INTEGER NOT NULL`)
   - `sectionKind` (`TEXT NOT NULL`: `cloze` / `reading` / `partB`)
   - `questionNumber` (`INTEGER NOT NULL`)
   - `wrongCount` (`INTEGER NOT NULL DEFAULT 1`)
   - `lastWrongAnswer` (`TEXT NOT NULL DEFAULT ''`)
   - `lastWrongAt` (`INTEGER NOT NULL`)
   - `status` (`TEXT NOT NULL DEFAULT 'active'`: `active` / `mastered`)
   - `masteredAt` (`INTEGER NULL`)
   - `userNote` (`TEXT NOT NULL DEFAULT ''`)

4. **`ai_explanations`**（AI 讲题与批改缓存表）
   - `cacheKey` (`TEXT PRIMARY KEY`)
     - 客观题讲题键：`explain:<questionKey>:<modelName>`
     - 主观题批改键：`grade:<questionKey>:<sha256Hex(normalizedAnswer)>:<modelName>`（使用纯 Dart SHA-256 计算作答正文摘要，避免新增依赖（设计决策））
   - `kind` (`TEXT NOT NULL`: `objectiveExplain` / `subjectiveGrade`)
   - `questionKey` (`TEXT NOT NULL`)
   - `modelName` (`TEXT NOT NULL`)
   - `contentMarkdown` (`TEXT NOT NULL`)
   - `suggestedScore` (`REAL NULL`)
   - `createdAt` (`INTEGER NOT NULL`)

5. **`practice_settings`**（练习设置键值表）
   - `key` (`TEXT PRIMARY KEY`)、`value` (`TEXT NOT NULL`)
   - 默认键与初始值（设计决策）：
     - `source_pdf_dir`: `D:\5E\历年考研英语真题`
     - `default_exam_type`: `english1`
     - `default_timer_mode`: `countdown`
     - `reading_font_size`: `15.0`
     - `lookup_in_unit_mode`: `false`（专项练习默认关闭查词，可随时切换开启）
     - `lookup_in_review_mode`: `true`（复盘模式默认开启查词）

### 6.2 关键索引

- `idx_attempts_status_updated ON practice_attempts(status, updatedAt)`
- `idx_attempts_paper_status ON practice_attempts(paperId, status)`
- `idx_wrong_book_filter ON wrong_book_entries(status, examType, sectionKind, lastWrongAt)`
- `idx_ai_question ON ai_explanations(questionKey)`

---

## 7. AI 辅助讲题与主观题批改设计

### 7.1 调用策略与缓存

- **显式触发**：仅当用户在复盘页点击某题的「AI 讲题」或「AI 批改」，才发起网络请求；优先查询 `ai_explanations`，命中缓存即瞬时渲染，并提供「重新生成」按钮供用户显式刷新（覆盖旧缓存）。
- **并发与超时**：单一 `PracticeAiService` 复用 `HttpClient`，请求超时设为 **60 秒**；界面按 `questionKey` 维护加载状态，支持同时查看不同题目的结果且防止同一题重复连点。

### 7.2 Prompt 契约与输出降级

1. **客观题讲题（`objectiveExplain`）**：
   - 输入上下文：科目与年份、题型、完整原文段落（或对应上下句与上下文）、题干、选项列表、标准答案、用户所选答案。
   - 期望输出（Markdown）：① 核心考点与定位句；② 为什么选标准答案；③ 其余干扰项逐项排除（如用户选错，重点说明误区）；④ 高频词汇与长难句拆解。
2. **主观题批改（`subjectiveGrade`）**：
   - 输入上下文：题型（翻译 / 小作文 / 大作文）、题目要求与背景材料、可选 `visualContext`（若该大作文包含图表文字/图画简述）、词数建议区间、满分分值（2 / 10 / 15 / 20）、用户作答正文。
   - **纯文本兼容策略（设计决策）**：因 `D:\BiliSub\config.json` 默认模型（如 `deepseek-chat`）及常见 OpenAI 兼容文本模型不支持多模态 `image_url`，首版 `PracticeAiService` 统一发送纯文本请求（不直接上传 PNG 图像）。若 `visualContext` 存在则随 Prompt 一并传入以核对数据/主题扣题；若 `visualContext` 为空（如纯漫画年份未附文字描述），Prompt 明确指示模型勿编造图画细节、聚焦语言表达、篇章结构、审题指令与逻辑展开进行批改，并在界面提示“当前以文本指令批改（未附原图视觉识别），如需对照原图立意可点击打开逐年解析 PDF”。
   - 期望输出（要求模型返回严格 JSON，包含：`suggested_score` 数值、`summary` 总体评价、`strengths` 亮点列表、`issues` 逐句问题与修改建议列表、`polished_version` 润色参考译文/范文）。
   - **降级处理**：若第三方模型未返回合法 JSON，自动将完整返回内容作为 `contentMarkdown` 展示并置 `suggestedScore = null`，保证批改意见不丢失；若存在有效 `suggestedScore`（裁剪到 `0..maxScore` 并按 `0.5` 步进取整），界面展示「采纳建议分（X.X / 满分）」按钮，点击后写入 `attempt_answers`（`scoreSource = 'ai'`）并重算总分。

### 7.3 异常与未配置引导

- 读取 `D:\BiliSub\config.json` 失败、未配置有效 `api_key` 或接口返回 4xx/5xx/超时时，在当前题目卡片内显示清晰的中文错误原因与「重试」按钮；若原因为未配置模型或 Key，额外提供「前往模型设置」按钮，复用现有 [app_state.dart](file:///d:/English-learn/app/lib/state/app_state.dart) 的 `openSettings` / `openAiProviderEditor` 跳转流程。

---

## 8. 页面结构、交互与现有模块集成

视觉风格严格延续现有应用（淡黄绿底 `#F2F1DB`、白面板 `#FFFFFF`、边框 `#E4E2CA`、墨绿主色 `#1F2819` / `#4E6534`、圆角卡片）。

### 8.1 信息架构与页面草图

```text
+-------------------------------------------------------------------------+
| TopStrip: 题目练习 · 考研真题                  [ 套卷 | 专项 | 错题本 | 记录 ] |
+-------------------------------------------------------------------------+
| [待续做草稿卡片] 2024 英语一 · 套卷模考 · 已作答 28/48 · 用时 42:15  [继续作答] |
+-------------------------------------------------------------------------+
| 科目切换: [ 英语一 (17套) ] [ 英语二 (17套) ]    [筛选: 全部 / 未做 / 已完成]  |
| +-----------------------------------+ +-------------------------------+ |
| | 2026 考研英语一真题   [已交卷 46/60] | | 2025 考研英语一真题    [未作答] | |
| | 完形10 · 阅读40 · 新题型10 · 主观40 | | 含原卷 PDF + 逐年解析 PDF      | |
| | [再刷一次]  [查看上次复盘] [原卷]    | | [开始模考]   [查看原卷]        | |
| +-----------------------------------+ +-------------------------------+ |
+-------------------------------------------------------------------------+
```

**做题页 / 复盘页双栏工作区草图：**

```text
+-------------------------------------------------------------------------+
| [< 返回] 2024 英语一 · Reading Text 2 | [Unit切换: 完形 R1 R2 R3 R4 ...] |
|         [倒计时 02:17:45 ⏸] [字号 A-/A/A+] [查词: 关] [答题卡] [交卷]    |
+------------------------------------+------------------------------------+
| 左栏：阅读材料 / 题干原文（独立滚动）    | 右栏：作答区 / 复盘区（独立滚动）        |
|                                    |                                    |
| Text 2                             | [26] According to the first two... |
| Parenting tips obtained from...    |  (A) sharing childcare among...    |
|                                    |  (B) ...        (C) ...   (D) ...  |
| （完形文中内联可点击 [1]..[20] 空位；  |  [标记疑问]                          |
|  英一翻译高亮 (46)..(50) 划线句；     |                                    |
|  大作文展示漫画/图表 PNG + 点击放大）  | 复盘态额外显示：对错标记 / 标准答案 /   |
| （复盘态默认开启点击英文词查词浮层）     | 错因笔记 / [AI 讲题] / [AI 批改]      |
+------------------------------------+------------------------------------+
```

### 8.2 四大核心视图详情

1. **工作台首页（`PracticeView`）**，顶部栏切换 4 个子标签页：
   - **套卷**：展示未完成草稿置顶续做卡、英语一/二切换、2010–2026 年份倒序卡片网格（显示最近/最高客观分、总分、未掌握错题数、一键开始模考 / 继续 / 查看上次报告 / 打开原卷 PDF）。
   - **专项**：科目 + 题型（完形填空 / 阅读 Text 1–4 / 新题型 / 翻译 / 小作文 / 大作文）+ 年份 + 状态（未做 / 已做）组合筛选，卡片列表展示对应 Unit（如 `2024 英一 · Reading Text 2 · 5 题`），点击即练单个大题。
   - **错题本**：按科目、题型、状态（待攻克 / 已掌握）筛选；列表展示错题题干摘要、所属年份与板块、错题次数、个人错因笔记预览；顶部提供「一键重练当前筛选错题（共 N 题）」，单行支持展开查看原题/标为已掌握。
   - **记录**：展示历次已提交与进行中的作答记录（套卷、专项、错题重练），顶部展示按题型（完形、阅读、新题型）汇总的历史正确率进度条，点击已提交记录可直接重新进入复盘页。
2. **做题页（`PracticeSessionView`）**：
   - 顶部工具栏：返回（自动保存并暂停计时）、标题、套卷模式 9-Unit 快捷切换条、计时器胶囊（倒计时/正计时 + 暂停/继续）、字号档位（小 14 / 中 15.5 / 大 17）、查词开关（套卷模考默认关闭且标明“模考模式”；专项模式遵循设置并可随时切换）、答题卡抽屉按钮（显示 1–45 + 主观题状态与疑问标记，点击直接跳转）、交卷按钮（交卷前若有未作答题目给出温和确认提示）。
   - 交互细节：
     - 完形填空：左侧文章中的 `[1]`..`[20]` 为可点击交互标签，已选时直接内联回显所选单词（如 `[1] against`），点击空位右侧自动滚动定位到对应题号，选完自动焦点推进到下一空（可关闭或用左右键切换）。
     - 新题型：右侧选项区额外显示 `A`–`G` 的使用状态标记（如标灰提示已选给某题），减少反复核对字母误选。
     - 翻译与写作：右侧输入框底部实时显示英文词数（按空白分词统计）或中文字数，作文题展示要求词数区间提示；大作文配图支持点击弹出大图预览对话框。
     - 键盘快捷键：当焦点不在文本输入框中时，支持 `1–4` / `A–D` 快选当前高亮客观题、`↑` / `↓` 切题、`F` 标记疑问。
3. **复盘页（`PracticeReviewView`）**：
   - 顶部总览卡：客观实得分（如 `48.0 / 60`）、主观估分/AI 分（如 `26.5 / 40`）、总分、用时、3 类客观题正确率胶囊，以及「打开原卷 PDF」「打开逐年解析 PDF」（缺解析年份置灰并提示「该年份暂无逐年解析 PDF，可使用 AI 讲题」）、**「再刷一次」**快捷按钮。
   - 题号筛选条：`全部` / `只看错题` / `只看标记题`。
   - 原文区默认开启查词浮层（与听力精听一致，支持一键加入单词本）。
   - 主观题复盘区：支持 `0.5` 分步进的手动估分微调器，以及「AI 批改」按钮与结构化批改结果卡片（含「采纳建议分」）。
4. **原件 PDF 打开策略（设计决策）**：
   - 依据 `practice_settings` 中的 `source_pdf_dir`（默认 `D:\5E\历年考研英语真题`）拼接 `manifest.json` 里的相对路径；若文件存在则调用 `Process.start('cmd', ['/c', 'start', '', windowsPath])`（或等价系统默认打开方式）交由系统默认 PDF 阅读器打开；若目录移动或文件缺失，弹出友好提示并提供「前往练习设置重新指定真题目录」入口。

### 8.3 现有文件集成清单

| 文件 | 改动说明 |
|---|---|
| [main.dart](file:///d:/English-learn/app/lib/main.dart) | 在 `MultiProvider` 中新增 `PracticeController`（挂载 `PracticeDatabase.open()` 与 `SystemClock()` 并初始化），与 `VocabularyController` 并列 |
| [shell_screen.dart](file:///d:/English-learn/app/lib/screens/shell_screen.dart) | `AppView.practice` 路由切换到 `lib/practice/presentation/practice_view.dart` 中的新 `PracticeView` |
| [simple_views.dart](file:///d:/English-learn/app/lib/screens/simple_views.dart) | 移除旧的占位 `PracticeView` 与 `_ModulePlaceholder`（若不再被其他文件引用则清理文件） |
| [sidebar.dart](file:///d:/English-learn/app/lib/widgets/sidebar.dart) | 移除「题目练习」导航项上的 `trailing: const _SoonBadge()`（及未使用的 `_SoonBadge`） |
| [settings_view.dart](file:///d:/English-learn/app/lib/screens/settings_view.dart) | 移除 `_SettingsSection.practice` 的 `soon: true`，更新描述文案，并在 `_practiceBody` 中实现真实设置面板：真题原件目录选择与校验、默认科目/计时模式/阅读字号、专项查词默认开关、清空本地 AI 解析缓存 |
| [pubspec.yaml](file:///d:/English-learn/app/pubspec.yaml) | 在 `flutter.assets` 下注册 `assets/practice/kaoyan/manifest.json`、`assets/practice/kaoyan/papers/` 与 `assets/practice/kaoyan/images/` |

---

## 9. 代码目录结构与实现边界

### 9.1 规划目录结构

```text
app/
  tool/
    extract_kaoyan_exams.py            # 离线提取、清洗、配图导出与质检门禁脚本
    kaoyan_overrides/                  # 可选的局部 OCR 人工补丁 JSON
    kaoyan_extraction_report.json      # 质检输出报告
  assets/practice/kaoyan/
    manifest.json
    papers/*.json
    images/*.png
  lib/practice/
    domain/
      clock.dart                       # 时间抽象接口（复用或独立声明，避免耦合 vocabulary）
      models.dart                      # ExamPaper / PracticeUnit / Attempt / WrongEntry / AiResult
      scoring.dart                     # 分值表、客观题自动判分、主观题估分汇总
      attempt_state.dart               # Attempt 生命周期与错题联动纯逻辑
    data/
      database.dart                    # PracticeDatabase (Drift) + 迁移 + 索引
      database.g.dart                  # build_runner 生成代码
      tables.dart                      # 5 张表定义
      kaoyan_asset_repository.dart     # 读取 manifest.json 与单套卷 JSON
      practice_repository.dart         # Attempt / Answer / WrongBook / Settings / AI 缓存读写
    services/
      practice_ai_service.dart         # 读取 D:\BiliSub\config.json 并调用 OpenAI 兼容接口
      pdf_launcher_service.dart        # 原卷 / 解析 PDF 存在性校验与系统打开
    application/
      practice_controller.dart         # 状态管理、计时器、防抖保存、交卷、AI 调用协调
    presentation/
      practice_view.dart               # 工作台主入口（套卷 / 专项 / 错题本 / 记录）
      paper_list_tab.dart              # 套卷列表与续做卡片
      unit_picker_tab.dart             # 专项选题筛选与 Unit 卡片
      wrong_book_tab.dart              # 错题本列表、筛选与重练入口
      history_tab.dart                 # 历史作答记录与题型正确率概览
      practice_session_view.dart       # 双栏做题页（含完形内联空位、计时器、答题卡、交卷）
      practice_review_view.dart        # 复盘页（总分卡、错题筛选、原文查词、AI 讲题/批改）
      widgets/                         # 答题卡抽屉、配图放大弹窗、AI 卡片等局部组件
  test/practice/
    domain_scoring_test.dart
    attempt_state_test.dart
    kaoyan_json_parse_test.dart
    practice_repository_test.dart
    practice_ai_service_test.dart
    practice_view_test.dart
```

### 9.2 留给实现阶段的决策

以下实现细节由执行实施计划的开发者自行合理拍板，无需再次确认：

- Flutter Widget 的具体拆分粒度、自定义控制器或局部动画过渡时长。
- Python 提取脚本内部解析各年份 PDF 的具体正则表达式与 OCR 清洗规则细则（只要满足 3.4 节强制质检门禁即可）。
- AI 讲题与作文批改的系统 Prompt 具体措辞微调。
- Drift 表字段转换器（Enum/JSON 列映射）与生成的 `.g.dart` 实现细节。
- 列表中卡片分栏断点（如 2 列 / 3 列响应宽度）与细微留白间距。
