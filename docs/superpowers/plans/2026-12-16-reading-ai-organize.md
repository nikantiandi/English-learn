# 文本阅读导入「用 AI 整理该文章」优化 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Upgrade the reading import "Organize with AI" feature with sanitization & 3-tier validation, streaming + cancellation + SSE truncation guard, model availability preflight, 3 organization modes, collapsible confirmation settings, paragraph-level diff comparison, and unified paste entry confirmation.

**Architecture:** Pure-Dart domain models (`article_organization.dart`, `article_organization_diff.dart`) own modes, sanitization, tiered validation, and LCS+word-overlap paragraph diffing. `OpenAiPracticeAiService` gains `AiCancelToken`, SSE `finish_reason == 'length'` rejection, and local `checkAvailability()`, surfaced through `ReadingAiService`, `ReadingAiCoordinator` (`organize-v2` mode/manual-scoped cache), and `ReadingController`. `ArticleImportPreviewDialog` delegates confirmation UI and diff rendering to two focused widgets under `lib/reading/presentation/widgets/`, keeping dialog state concise and testable.

**Tech Stack:** Flutter / Dart 3, Drift (existing `reading_settings` & `reading_ai_cache` tables, zero schema migration), `provider`, `flutter_test` + `NativeDatabase.memory()`.

**Spec:** [2026-12-16-reading-ai-organize-design.md](file:///d:/English-learn/app/docs/superpowers/specs/2026-12-16-reading-ai-organize-design.md)

## Global Constraints

- Pure Dart / Flutter only; add zero dependencies to `pubspec.yaml` and zero database schema migrations.
- Auto-organize budget stays unchanged: `sourceType == ReadingSourceType.web`, `settings.autoOrganizeWeb == true`, non-duplicate, `<= 1,500` words and `<= 10,000` chars, `listBased || looksFragmented`.
- Manual-organize hard cap stays unchanged: `<= 3,000` words and `<= 20,000` chars.
- Any fabricated/added number not present in the original text is always `rejected` (never downgraded to `needsReview`).
- Cancelled requests (`AiCancelledException`) and `rejected` results must never write to AI cache or overwrite UI state after dialog dismissal.
- Error strings from `OpenAiPracticeAiService` must continue passing through `_redactKey`.
- Headless direct import (`importPreview` with `content == null`) only adopts `passed` auto-organization results and falls back to original on `needsReview`/`rejected`.

## Review Focus

1. **Markdown fence stripping vs stray internal fences**: `sanitizeOrganizedDraft` must strip a single outer ```` ``` ... ``` ```` wrapper while preserving normal inline backticks, and any residual ```` ``` ```` inside the body must still evaluate as `rejected` (tested in Task 1).
2. **Simultaneous removed + added numbers (e.g. `10:32` → `12:12`)**: Must evaluate as `rejected` (highest priority), not `needsReview` (tested in Task 1).
3. **SSE streaming `finish_reason: "length"` truncation and mid-stream cancellation**: Truncated SSE must throw `PracticeAiException` when `rejectTruncated: true`; `cancelToken.cancel()` must throw `AiCancelledException`, halt `onPartial`, and skip cache write (tested in Tasks 2 & 3).
4. **Re-organizing while viewing/editing「AI 整理稿」**: Clicking「重新用 AI 整理」from「AI 整理稿」must always send the checked `_original` draft (never re-feed `_organized`), and `compactAiOrganizeConfirm` must persist in `ReadingSettings` (tested in Tasks 1 & 4).
5. **Auto-organize `needsReview` inside `ArticleImportPreviewDialog` vs headless `importPreview`**: In dialog, keeps draft + renders amber banner on all 3 tabs + defaults to `原始文稿` so immediate `导入并阅读` imports original unless user switches to `AI 整理稿` or `变更对比`; headless `importPreview` discards `needsReview` (tested in Tasks 3, 4 & 5).

---

### Task 1: Domain Models, Sanitization, Tiered Validation, Diff & Settings

**Files:**
- Modify: `lib/reading/domain/article_organization.dart:1-83`
- Create: `lib/reading/domain/article_organization_diff.dart`
- Modify: `lib/reading/domain/models.dart:384-473`
- Create: `test/reading/article_organization_test.dart`

**Interfaces:**
- Consumes: `ArticleImportPreview`, `ReadingSettings`, `ReadingSourceType` (`lib/reading/domain/models.dart`); `normalizeReadingText`, `splitReadingParagraphs`, `countEnglishWords` (`lib/reading/domain/text_utils.dart`).
- Produces:
  - `enum ArticleOrganizationMode { standard, fragmented, layoutOnly }` with `.code`, `.label`, `.description`
  - `ArticleOrganizationMode defaultOrganizationMode(ArticleImportPreview preview)`
  - `enum OrganizationValidationStatus { passed, needsReview, rejected }`
  - `class OrganizationValidationResult` (`status`, `reasons`, `addedNumbers`, `removedNumbers`, `inputWordCount`, `outputWordCount`, `retainedInputRatio`, `retainedOutputRatio`)
  - `class ArticleOrganizationOutcome` (`content`, `unchanged`, `mode`, `validation`, `fromCache`)
  - `class ArticleOrganizationException extends FormatException` (`validation`)
  - `String sanitizeOrganizedDraft(String raw)`
  - `OrganizationValidationResult evaluateOrganizedDraft(String original, String draft, {ArticleOrganizationMode mode = ArticleOrganizationMode.standard})`
  - `bool preservesArticle(String original, String draft)` (backwards-compatible wrapper returning `evaluateOrganizedDraft(original, draft).status == OrganizationValidationStatus.passed`)
  - `enum OrganizationDiffKind { unchanged, removed, modified, added }`
  - `class OrganizationDiffBlock` & `class OrganizationDiffSummary`
  - `OrganizationDiffSummary buildOrganizationDiff(String original, String organized)`
  - `ReadingSettings.compactAiOrganizeConfirm` (default `false`, persisted as `'compact_ai_organize_confirm'`)

- [ ] **Step 1: Write failing unit tests in `test/reading/article_organization_test.dart`**

Write tests covering:
- `sanitizeOrganizedDraft`:
  - strips outer ```` ```text\n...\n``` ```` and ```` ```\n...\n``` ````
  - strips single-line preamble (`Here is the organized article:\n\n...`, `以下是整理后的英文正文：\n\n...`)
  - preserves inline backticks (`Use \`npm\` here.`)
  - leaves internal stray ```` ``` ```` untouched so validation rejects it
- `evaluateOrganizedDraft`:
  - clean rewrite preserving words/numbers → `passed`, `reasons.isEmpty`
  - removes noise numbers (`12 comments`, `Page 3 of 8`, list `1.` `2.`) with no added numbers → `needsReview`, `removedNumbers` contains removed items, `addedNumbers.isEmpty`, non-empty Chinese reason
  - simultaneous removed + added number (`10:32` → `12:12`) → `rejected`, `addedNumbers` contains `'12:12'`
  - empty string, residual ```` ``` ````, Chinese translation (`>= 20` CJK chars & `>= 15%` ratio when original `< 5%`), severe truncation (`retainedInputRatio < 0.45`), heavy fabrication (`retainedOutputRatio < 0.55`) → `rejected`
  - `retainedInputRatio` in `[0.45, 0.75)` or `retainedOutputRatio` in `[0.55, 0.75)` → `needsReview`
  - `mode: ArticleOrganizationMode.layoutOnly` with `retainedInputRatio == 0.82` → `needsReview` (stricter `< 0.88` threshold)
  - `preservesArticle(original, draft)` returns `true` iff `status == passed`
- `defaultOrganizationMode`:
  - `ReadingSourceType.pdf` → `layoutOnly`
  - `listBased: true` or fragmented web text → `fragmented`
  - intact web/txt/paste → `standard`
- `buildOrganizationDiff`:
  - identical paragraphs → `unchanged`, counts match
  - dropped noise paragraph → `removed` with original index
  - 2–3 short fragmented paragraphs merged into 1 paragraph → `modified` with `originalIndices` and `organizedIndices`
  - unrelated extra paragraph in organized output → `added`
  - summary counts (`originalParagraphCount`, `organizedParagraphCount`, `removedParagraphCount`, `modifiedBlockCount`, `addedParagraphCount`, word counts) match
- `ReadingSettings.compactAiOrganizeConfirm`:
  - defaults to `false`, round-trips `true`/`false` through `toValues()` / `fromValues()` and `copyWith()`

- [ ] **Step 2: Run tests to verify failure**

Run: `flutter test test/reading/article_organization_test.dart`
Expected: FAIL with undefined symbols (`ArticleOrganizationMode`, `evaluateOrganizedDraft`, `buildOrganizationDiff`, `compactAiOrganizeConfirm`).

- [ ] **Step 3: Implement domain models, sanitization & tiered validation in `lib/reading/domain/article_organization.dart`**

Implement the exact signatures listed in `Interfaces` above using the spec's exact thresholds:
- `sanitizeOrganizedDraft`: `normalizeReadingText`, strip matching outer fenced block `^```[a-zA-Z0-9_-]*\n([\s\S]*?)\n```$`, strip known single-line AI preamble before blank line (`Here is ...:`, `Organized article:`, `以下是整理后的...：`) when remainder is non-empty.
- `evaluateOrganizedDraft`:
  - Hard `rejected`: empty; contains ```` ``` ````; `addedNumbers.isNotEmpty`; `draftCjkCount >= 20 && draftCjkRatio >= 0.15 && origCjkRatio < 0.05`; `inputWordCount == 0 || retainedInputRatio < 0.45 || retainedOutputRatio < 0.55`.
  - Soft `needsReview`: `removedNumbers.isNotEmpty`; `retainedInputRatio < 0.75`; `retainedOutputRatio < 0.75`; `mode == ArticleOrganizationMode.layoutOnly && (retainedInputRatio < 0.88 || retainedOutputRatio < 0.88)`.
  - Otherwise `passed`.
- Export `looksFragmentedText(String text)` (or keep `_looksFragmented` backing `defaultOrganizationMode` and `planImport`).

- [ ] **Step 4: Implement `lib/reading/domain/article_organization_diff.dart` and update `ReadingSettings` in `lib/reading/domain/models.dart`**

- In `article_organization_diff.dart`, implement `buildOrganizationDiff(String original, String organized)` using paragraph-level LCS on normalized keys (`unchanged` anchors), then split unmatched gaps by word overlap (`< 0.35` on original → `removed`, `< 0.25` on organized → `added`, remainder → `modified`).
- In `lib/reading/domain/models.dart`, add `this.compactAiOrganizeConfirm = false` to `ReadingSettings`, `copyWith`, `toValues()` (`'compact_ai_organize_confirm'`), and `fromValues()`.

- [ ] **Step 5: Run tests to verify pass**

Run: `flutter test test/reading/article_organization_test.dart`
Expected: PASS (all cases green).

- [ ] **Step 6: Commit**

```powershell
git -C d:\English-learn\app add lib/reading/domain/article_organization.dart lib/reading/domain/article_organization_diff.dart lib/reading/domain/models.dart test/reading/article_organization_test.dart
git -C d:\English-learn\app commit -m "feat(reading): add AI organization modes, tiered validation, and paragraph diff"
```

---

### Task 2: Transport Cancellation, SSE Truncation Guard, Availability Check & Mode-Aware Prompts

**Files:**
- Modify: `lib/practice/services/practice_ai_service.dart:11-25, 130-155, 498-705`
- Modify: `lib/reading/services/reading_ai_service.dart:1-48`
- Modify: `test/practice/practice_ai_service_test.dart`
- Modify (test fake signatures only): `test/reading/reader_highlight_and_word_save_test.dart`, `test/reading/article_import_preview_dialog_test.dart`, `test/reading/reading_controller_test.dart`, `test/reading/reading_view_test.dart`

**Interfaces:**
- Consumes: `ArticleOrganizationMode` (Task 1), `ReadingSourceType` (`lib/reading/domain/models.dart`).
- Produces:
  - `class AiCancelledException implements Exception`
  - `class AiCancelToken` (`bool get isCancelled`, `void cancel()`, `void Function() addListener(void Function() listener)`)
  - `class ReadingAiAvailability` (`bool available`, `String? modelName`, `String? issue`)
  - `OpenAiPracticeAiService.checkAvailability() -> Future<({bool available, String? modelName, String? issue})>` (or returns `ReadingAiAvailability` / provider check helper)
  - `OpenAiPracticeAiService.completeText({..., AiCancelToken? cancelToken, bool? rejectTruncated})`
  - `ReadingAiService.checkAvailability() -> Future<ReadingAiAvailability>`
  - `ReadingAiService.organizeArticle(String text, {ArticleOrganizationMode mode = ArticleOrganizationMode.standard, ReadingSourceType sourceType = ReadingSourceType.web, bool manual = false, void Function(String partial)? onPartial, AiCancelToken? cancelToken}) -> Future<String>`

- [ ] **Step 1: Write failing tests in `test/practice/practice_ai_service_test.dart`**

Add tests asserting:
1. `completeText` with `onPartial` + `maxTokens` throws `PracticeAiException` containing `'达到上限'` when SSE stream emits `"finish_reason": "length"`.
2. `completeText` with `cancelToken`:
   - pre-cancelled token throws `AiCancelledException` immediately without hitting the server;
   - calling `cancelToken.cancel()` mid-stream (after first SSE chunk arrives) throws `AiCancelledException` and stops further `onPartial` callbacks.
3. `OpenAiReadingAiService.checkAvailability()`:
   - returns `available: true, modelName: 'mock-chat', issue: null` when provider + API key are valid;
   - returns `available: false, issue: contains('API Key')` when non-local provider has empty API key;
   - returns `available: false, issue: contains('尚未配置')` when config has no providers.
4. `OpenAiReadingAiService.organizeArticle(...)`:
   - sends `stream: true` when `onPartial != null`, streams partial text, and uses mode-specific system prompt (`layoutOnly` mentions 连字符/硬换行, `fragmented` mentions 快讯/脉络, `manual: true` relaxes `UNCHANGED` wording) and `sourceType` label in prompt, with `max_tokens` clamped to `[512, 6000]`.

- [ ] **Step 2: Run test to verify failure**

Run: `flutter test test/practice/practice_ai_service_test.dart`
Expected: FAIL with missing `AiCancelToken`, `AiCancelledException`, `checkAvailability`, and `organizeArticle` named params.

- [ ] **Step 3: Implement cancellation, SSE truncation check, and availability check in `lib/practice/services/practice_ai_service.dart`**

- Define `AiCancelledException` and `AiCancelToken` (idempotent `cancel()`, listener registration returning disposer).
- Add `Future<({bool available, String? modelName, String? issue})> checkProviderAvailability()` wrapping `_loadActiveProvider(requireApiKey: true)` (catches `PracticeAiException` and returns `available: false, issue: e.message`).
- Thread `AiCancelToken? cancelToken` and `bool? rejectTruncated` (defaults to `maxTokens != null`) through `completeText` → `_chatCompletion` → `_consumeSseStream` / `_parseSseText` / `_handleSseLine`:
  - Check `cancelToken?.isCancelled` before opening request, after response headers, and before/after each SSE line; attach cancel listener to force-close per-request `requestClient` (or `req.abort()` when using shared `_client` where applicable) and rethrow `AiCancelledException` untouched in `catch` blocks.
  - In `_handleSseLine`, if `rejectTruncated && first['finish_reason'] == 'length'`, throw `PracticeAiException('AI 输出达到上限，未返回完整正文。')`.

- [ ] **Step 4: Implement `ReadingAiAvailability` and mode-aware `organizeArticle` in `lib/reading/services/reading_ai_service.dart` and update test fakes**

- Add `ReadingAiAvailability` and `checkAvailability()` to `ReadingAiService` & `OpenAiReadingAiService`.
- Update `OpenAiReadingAiService.organizeArticle` with mode-specific prompts (`standard` / `fragmented` / `layoutOnly`), `sourceType.label` context, `manual` vs auto `UNCHANGED` wording, `onPartial`, `cancelToken`, and `maxTokens: (text.length * 0.45 + 256).ceil().clamp(512, 6000)`.
- Update the 5 `implements ReadingAiService` fakes in `test/reading/` to match the new interface signatures (adding `checkAvailability() async => const ReadingAiAvailability(available: true, modelName: 'test-model')` and optional named params on `organizeArticle`).

- [ ] **Step 5: Run tests to verify pass**

Run: `flutter test test/practice/practice_ai_service_test.dart`
Expected: PASS.

- [ ] **Step 6: Commit**

```powershell
git -C d:\English-learn\app add lib/practice/services/practice_ai_service.dart lib/reading/services/reading_ai_service.dart test/practice/practice_ai_service_test.dart test/reading/reader_highlight_and_word_save_test.dart test/reading/article_import_preview_dialog_test.dart test/reading/reading_controller_test.dart test/reading/reading_view_test.dart
git -C d:\English-learn\app commit -m "feat(reading): support AI organize streaming, cancellation, truncation guard, and modes"
```

---

### Task 3: Coordinator & Controller — `organize-v2` Caching, Detailed Outcomes & Safe Headless Fallback

**Files:**
- Modify: `lib/reading/application/reading_ai_coordinator.dart:43-81`
- Modify: `lib/reading/application/reading_controller.dart:725-770`
- Modify: `test/reading/reading_controller_test.dart`

**Interfaces:**
- Consumes: `ArticleOrganizationMode`, `ArticleOrganizationOutcome`, `ArticleOrganizationException`, `OrganizationValidationStatus`, `sanitizeOrganizedDraft`, `evaluateOrganizedDraft`, `defaultOrganizationMode` (Task 1); `AiCancelToken`, `AiCancelledException`, `ReadingAiAvailability`, `ReadingAiService.organizeArticle` / `checkAvailability` (Task 2).
- Produces:
  - `ReadingAiCoordinator.checkAvailability() -> Future<ReadingAiAvailability>`
  - `ReadingAiCoordinator.organizeArticleDetailed(String text, {ArticleOrganizationMode mode = ArticleOrganizationMode.standard, ReadingSourceType sourceType = ReadingSourceType.web, bool manual = false, bool forceRefresh = false, void Function(String partial)? onPartial, AiCancelToken? cancelToken}) -> Future<ArticleOrganizationOutcome>`
  - `ReadingController.checkAiAvailability() -> Future<ReadingAiAvailability>`
  - `ReadingController.organizeImportDetailed(ArticleImportPreview preview, {ArticleOrganizationMode? mode, bool manual = false, bool forceRefresh = false, void Function(String partial)? onPartial, AiCancelToken? cancelToken}) -> Future<ArticleOrganizationOutcome>`
  - `ReadingController.organizeImport(...)` (preserved signature, delegates to `organizeImportDetailed`, falls back to `preview.content` when `!manual && status != passed`)

- [ ] **Step 1: Write failing unit tests in `test/reading/reading_controller_test.dart`**

Add tests in the AI organization group asserting:
1. `organizeImportDetailed`:
   - strips outer ```` ``` ```` fences from model response and returns `passed`;
   - returns `OrganizationValidationStatus.needsReview` (with `removedNumbers` & reasons) when noise numbers are removed, does **not** write cache (second call invokes AI again);
   - throws `ArticleOrganizationException` (which `is FormatException`) with diagnostic `validation.reasons` on added number (`10:32` → `12:12`) or severe truncation, and does not cache;
   - caches `passed` and `UNCHANGED` under `organize-v2` scoped by `mode` and `manual/auto`: an auto `UNCHANGED` cache hit does not block a manual call on the same text, and switching `mode` invokes AI with the new mode;
   - forwards `onPartial` and propagates `AiCancelledException` without caching.
2. `importPreview` (headless, `content == null`) and `organizeImport(..., manual: false)` conservatively fall back to `preview.content` when auto-organization returns `needsReview`.
3. `checkAiAvailability()` returns `available: false` when `readingAiService` is null, and delegates to `service.checkAvailability()` otherwise.

- [ ] **Step 2: Run test to verify failure**

Run: `flutter test test/reading/reading_controller_test.dart`
Expected: FAIL with missing `organizeImportDetailed` and `checkAiAvailability`.

- [ ] **Step 3: Implement coordinator & controller methods**

- In `ReadingAiCoordinator`:
  - `checkAvailability()` returns `ReadingAiAvailability(available: false, issue: '当前未连接 AI 服务，暂无法发起整理。')` if `_service == null`, else `_service.checkAvailability()`.
  - `organizeArticleDetailed(...)`:
    - Cache `kind = 'organize-v2'`, `cacheKey = '${mode.code}|${manual ? 'manual' : 'auto'}|$textHash'`.
    - When `onPartial == null && cancelToken == null` (non-streaming/auto), coalesce via `_draftsInFlight` keyed by `forceRefresh ? '$cacheKey:refresh' : cacheKey`; when streaming or cancellable, check cache first (unless `forceRefresh`) then execute directly so cancelling one request cannot affect another waiter.
    - Sanitize raw reply via `sanitizeOrganizedDraft`; check `unchanged = draft == 'UNCHANGED' || draft == text`.
    - When `!unchanged`, evaluate via `evaluateOrganizedDraft(text, draft, mode: mode)`:
      - `rejected` → throw `ArticleOrganizationException(validation.reasons.join('；'), validation: validation)`.
      - `passed` → cache `draft`, return outcome.
      - `needsReview` → do **not** cache, return outcome.
    - When `unchanged` → cache `'UNCHANGED'`, return `passed` outcome with `unchanged: true, content: text`.
- In `ReadingController`:
  - Expose `checkAiAvailability()` and `organizeImportDetailed(...)`:
    - Auto (`!manual`): if `plan != ImportPlan.automatic`, return immediate `unchanged: true, passed` outcome without calling AI; otherwise use `mode ?? ArticleOrganizationMode.fragmented`.
    - Manual (`manual`): if `plan == ImportPlan.overLimit`, return immediate `unchanged: true, passed` outcome without calling AI; otherwise use `mode ?? defaultOrganizationMode(preview)`.
  - Update `organizeImport(...)` to call `organizeImportDetailed(...)`: return `outcome.content` unless `!manual && outcome.validation.status != OrganizationValidationStatus.passed`, in which case return `preview.content`.

- [ ] **Step 4: Run tests to verify pass**

Run: `flutter test test/reading/reading_controller_test.dart`
Expected: PASS (both existing and new tests).

- [ ] **Step 5: Commit**

```powershell
git -C d:\English-learn\app add lib/reading/application/reading_ai_coordinator.dart lib/reading/application/reading_controller.dart test/reading/reading_controller_test.dart
git -C d:\English-learn\app commit -m "feat(reading): add mode-scoped organize-v2 cache and detailed outcomes"
```

---

### Task 4: Confirmation Dialog, Streaming + Cancel, Diff View & Auto/Manual Review Flow

**Files:**
- Create: `lib/reading/presentation/widgets/article_organize_confirm_dialog.dart`
- Create: `lib/reading/presentation/widgets/article_organization_diff_view.dart`
- Modify: `lib/reading/presentation/article_import_preview_dialog.dart:51-792`
- Modify: `test/reading/article_import_preview_dialog_test.dart`

**Interfaces:**
- Consumes: `ArticleOrganizationMode`, `defaultOrganizationMode`, `ArticleOrganizationOutcome`, `ArticleOrganizationException`, `OrganizationValidationStatus`, `OrganizationDiffSummary`, `OrganizationDiffBlock`, `OrganizationDiffKind`, `buildOrganizationDiff` (Task 1); `AiCancelToken`, `AiCancelledException`, `PracticeAiException`, `ReadingAiAvailability` (Task 2); `ReadingController.checkAiAvailability`, `organizeImportDetailed`, `updateSettings` (Task 3).
- Produces:
  - `showArticleOrganizeConfirmDialog(...) -> Future<({ArticleOrganizationMode mode, bool compactConfirm})?>`
  - `ArticleOrganizationDiffView({required OrganizationDiffSummary summary})`
  - Updated `showArticleImportPreviewDialog(...)` supporting:
    - Confirm dialog with model pill (`ValueKey('reading-import-ai-model')`), 3 mode selectors (`ValueKey('reading-import-ai-mode-${mode.code}')`), availability preflight warning, collapsible rules + persisted `compactAiOrganizeConfirm` checkbox (`ValueKey('reading-import-ai-compact-toggle')`).
    - Streaming progress text (`已接收约 N / M 词`) + cancel button (`ValueKey('reading-import-ai-cancel')`) + automatic cancel in `dispose()`.
    - 3-way view selector (`原始文稿`, `AI 整理稿`, `变更对比`) + summary metrics (`段落 A → B · 词数 X → Y`) + validation badge (`校验通过` / `请复核`).
    - Amber `needsReview` banner visible on all 3 views; auto `needsReview` keeps draft & stays on `原始文稿`, manual `needsReview` switches to `AI 整理稿`; `导入并阅读` imports `AI 整理稿` when on `AI 整理稿` or `变更对比`, and imports `原始文稿` when on `原始文稿`.
    - Re-clicking「重新用 AI 整理」always sends checked `_original` draft (never re-feeds `_organized`).
    - Real error message passthrough (`PracticeAiException.message`, `ArticleOrganizationException.validation.reasons`, neutral cancel notice).

- [ ] **Step 1: Write failing widget tests in `test/reading/article_import_preview_dialog_test.dart`**

Keep/adapt existing 3 tests and add widget tests for:
1. Confirmation dialog shows active model name (`test-model`), pre-selects `仅修排版` for PDF previews, blocks confirm when `checkAvailability()` returns `available: false` (e.g. missing API key) with exact issue text, and persists `compactAiOrganizeConfirm` when toggled.
2. Streaming & cancellation: controlled `ReadingAiService` emits partial chunk (`onPartial`) → UI displays live received word count and「取消整理」button; tapping「取消整理」cancels token, exits busy state, shows `'已取消 AI 整理，已保留原文。'`, and allows importing original.
3. Auto-organize `needsReview` vs manual `needsReview`:
   - Auto (`ImportPlan.automatic`, `manual: false`) returning draft that removes a timestamp number → keeps draft, shows amber review banner + 3 tabs, **stays on `原始文稿` by default**; tapping「导入并阅读」without switching imports original.
   - Switching to「变更对比」shows removed/modified diff blocks and tapping「导入并阅读」imports the AI draft.
   - Manual organize returning `needsReview` → switches to `AI 整理稿` with amber review banner visible.
4. Re-organize baseline: after getting an AI draft (`_useAi == true`), clicking「重新用 AI 整理」and confirming sends the original checked text (not the previous AI draft) to `ReadingAiService.organizeArticle`.
5. Error passthrough: `PracticeAiException('AI 请求超时（60 秒）…')` and `ArticleOrganizationException` (`10:32` → `12:12`) render their specific Chinese error messages in the preview dialog instead of a generic message.

- [ ] **Step 2: Run tests to verify failure**

Run: `flutter test test/reading/article_import_preview_dialog_test.dart`
Expected: FAIL.

- [ ] **Step 3: Create `lib/reading/presentation/widgets/article_organize_confirm_dialog.dart` and `lib/reading/presentation/widgets/article_organization_diff_view.dart`**

- `article_organize_confirm_dialog.dart`:
  - Renders header with active model badge (resolved via `availabilityFuture` using `FutureBuilder` / `initState` load so the dialog opens immediately without blocking).
  - Renders 3 mode radio cards (`standard` / `fragmented` / `layoutOnly`) pre-selected via `initialMode`.
  - Renders context summary box: base text (`原始文稿` word/char count, excluded paragraphs, editing save notice, re-run from original notice when `hasExistingDraft`, long-article warning, cache bypass notice when `willRefresh`).
  - Renders collapsible 4-item rules section controlled by `compactConfirm` initial state + checkbox「下次默认收起详细说明」.
  - Disables confirm button (`ValueKey('reading-import-ai-organize-confirm')`) when `!canOrganize` (empty, over limit, or `!availability.available`).
- `article_organization_diff_view.dart`:
  - Renders summary metrics (`段落 A → B · 词数 X → Y（±Z%）`, removed noise count / modified count).
  - Renders `ListView.builder` over `summary.blocks`:
    - `unchanged`: calm muted compact row (`未改动 · 第 N 段`)
    - `removed`: soft red/highlight card with strikethrough (`已移除 · 原第 N 段`)
    - `modified`: green-tinted card showing `原稿第 X–Y 段` stacked above `整理后第 Z 段` (`已合并 / 调整`)
    - `added`: amber-tinted card (`新增内容 · 整理后第 N 段`)

- [ ] **Step 4: Update `lib/reading/presentation/article_import_preview_dialog.dart`**

- Replace `_useAi` bool with `enum _PreviewTab { original, organized, diff }` (`_tab`, initialized to `_PreviewTab.original`).
- Track `_lastMode`, `_lastValidation`, `_diffSummary`, `_streamedWords`, `_cancelToken`, `_activeMode`, `_lastOrganizeBasisText`.
- Always compute confirmation stats and manual organize input from `_original` (saving `_body.text` into `_original` first if editing original; exiting editor first if editing organized).
- Wire `onPartial` (throttled ~100ms or word-count change) and `AiCancelToken`; cancel token in「取消整理」button and `dispose()`.
- Implement exact auto vs manual `needsReview` tab selection and amber banner visible across all 3 tabs.
- When `_tab == _PreviewTab.diff`: hide edit/checkbox toggles, render `ArticleOrganizationDiffView`, and have `_content` return `_organized!.content` so `导入并阅读` imports the reviewed AI draft.
- Update `ReadingSettings.compactAiOrganizeConfirm` via `reading.updateSettings(...)` when changed in confirmation dialog.
- Surface `ArticleOrganizationException`, `PracticeAiException`, and `AiCancelledException` messages accurately.

- [ ] **Step 5: Run tests to verify pass**

Run: `flutter test test/reading/article_import_preview_dialog_test.dart`
Expected: PASS.

- [ ] **Step 6: Commit**

```powershell
git -C d:\English-learn\app add lib/reading/presentation/widgets/article_organize_confirm_dialog.dart lib/reading/presentation/widgets/article_organization_diff_view.dart lib/reading/presentation/article_import_preview_dialog.dart test/reading/article_import_preview_dialog_test.dart
git -C d:\English-learn\app commit -m "feat(reading): upgrade AI organize confirmation, streaming cancel, and diff view"
```

---

### Task 5: Unify Paste Entry in `ReadingComposer` & End-to-End Verification

**Files:**
- Modify: `lib/reading/presentation/reading_composer.dart:90-175, 285-305`
- Modify: `test/reading/reading_view_test.dart:590-725`

**Interfaces:**
- Consumes: `showArticleImportPreviewDialog` (Task 4).
- Produces: Unified paste preview entry (`预览与整理`) opening `ArticleImportPreviewDialog` without `manual: true` so pasted text never triggers an unconfirmed AI call.

- [ ] **Step 1: Update `test/reading/reading_view_test.dart` for unified paste preview flow**

Update the paste tests (lines 640–721):
- Tapping `'预览与整理'` opens `ArticleImportPreviewDialog` with `ai.organizeCalls == 0` (no unconfirmed AI spend).
- Tapping `ValueKey('reading-import-ai-organize')` → confirming `ValueKey('reading-import-ai-organize-confirm')` runs AI organization, shows `'AI 整理稿'` and `'变更对比'`, and still lets the user switch back to `'原始文稿'` before importing.
- Failure test verifies the specific error message from `PracticeAiException` is displayed after confirming and user can still import the original text.

- [ ] **Step 2: Run test to verify failure**

Run: `flutter test test/reading/reading_view_test.dart`
Expected: FAIL because `ReadingComposer` still renders `'AI 整理预览'` and auto-fires `manual: true`.

- [ ] **Step 3: Update `lib/reading/presentation/reading_composer.dart`**

- Rename parameter `organizePaste` → `previewPaste`, rename secondary button label `'AI 整理预览'` → `'预览与整理'`, update tooltip to `'打开导入预览，可编辑标题、剔除噪音段落并用 AI 整理'`, and call `showArticleImportPreviewDialog(context, preview, reading: reading)` without `manual: true`.
- Keep primary button `'开始导入'` fast-importing pasted text directly unchanged.

- [ ] **Step 4: Run full analysis and test suite**

Run:
1. `flutter analyze` (in `d:\English-learn\app`) — Expected: `No issues found!`
2. `flutter test test/reading test/practice/practice_ai_service_test.dart` (in `d:\English-learn\app`) — Expected: All tests pass.

- [ ] **Step 5: Commit & verify clean git status**

```powershell
git -C d:\English-learn\app add lib/reading/presentation/reading_composer.dart test/reading/reading_view_test.dart
git -C d:\English-learn\app commit -m "feat(reading): require confirmation before AI organizing pasted text"
git -C d:\English-learn\app status --short
```
