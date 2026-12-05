# 题目练习（考研英语历年真题）Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the placeholder "题目练习" view with a full offline-first Kaoyan English (2010–2026, English 1 & English 2, 34 papers) full-paper & unit-practice module featuring automatic objective grading, subjective composition/translation workspaces, wrong-question book, word lookup integration, external PDF launching, and on-demand cached AI explanation/grading.

**Architecture:** An offline Python + PyMuPDF extraction & quality-gate script transforms `D:\5E\历年考研英语真题` into 34 verified JSON paper bundles + Part B PNG images under `app/assets/practice/kaoyan/`. The Flutter app follows a layered `lib/practice/{domain,data,services,application,presentation}` architecture mirroring `lib/vocabulary/`, backed by an isolated Drift SQLite database (`practice.sqlite`), an independent `PracticeController`, reused `InteractiveSentenceText` / `StudyWordPopover` word lookup, and a zero-dependency `HttpClient` AI service reading `D:\BiliSub\config.json`.

**Tech Stack:** Python 3.13 + `pymupdf` (`unittest`), Flutter / Dart 3 (`material_ui`, `provider`, `drift`, `sqlite3_flutter_libs`, `file_selector`, `path`, `flutter_test`, `build_runner`, `drift_dev`).

**Spec:** [2026-12-01-practice-kaoyan-design.md](file:///d:/English-learn/app/docs/superpowers/specs/2026-12-01-practice-kaoyan-design.md)

## Global Constraints

- Do not add new third-party Dart packages to `d:\English-learn\app\pubspec.yaml` (AI HTTP requests use `dart:io` `HttpClient`; SHA-256 hashing is implemented in pure Dart).
- Flutter/Dart CLI paths: `C:\Users\weixi\flutter\bin\flutter.bat` and `C:\Users\weixi\flutter\bin\dart.bat`; Python uses `python` with `pymupdf`.
- Keep all Flutter UI files importing `package:material_ui/material_ui.dart` and following `AppColors` theme tokens.
- Keep `%APPDATA%\English-learn\practice.sqlite` strictly isolated from `vocabulary.sqlite`, `preferences.json`, and `AppState` (except `AppView.practice` navigation).
- Never pass `api_key` from `D:\BiliSub\config.json` to UI models, logs, error strings, or SQLite.
- Never silently call AI APIs without explicit user click; persist AI results in `ai_explanations`.
- Maintain minimum desktop window comfort at `1024×680` with zero RenderFlex overflow.

## Review Focus

1. **OCR 缺失空号与多版式质检（Task 1）**：2010–2022 扫描 OCR 年份常出现 `Text4`/`PartB` 黏连、空号丢失或断行；`validate_paper` 门禁必须在缺失任意题号、选项或答案时阻断产出，并通过规则清洗 + `kaoyan_overrides/` 补丁确保 34/34 套全量过检。
2. **倒计时归零与切页中断不丢作答（Task 5 & Task 6）**：套卷 180 分钟倒计时归零只弹窗提醒（支持「立即交卷」或「继续补完」），绝不丢弃未交卷输入；切页或退出时立即 flush 800ms 防抖草稿并保存 `elapsedSeconds`。
3. **错题重练未答完仅更新已作答题（Task 2 & Task 5）**：错题重练交卷时，未作答的错题必须保持 `active` 且不增加 `wrongCount`，只有已作答且答对的错题才自动标为 `mastered`。
4. **纯文本 AI 降级与无 Key 安全报错（Task 4）**：当活跃模型返回非严格 JSON（如普通 Markdown）时，批改服务必须优雅降级展示文本并置 `suggestedScore = null`；无 Key 或 HTTP 500 时返回中文错误且绝不泄露 `api_key`。
5. **原件 PDF 缺失或目录移动降级提示（Task 4 & Task 6）**：当真题根目录移动、或遇到已知无逐年解析 PDF 的年份（英二 2023、英一 2026、英二 2026）时，界面禁用对应按钮或给出清晰提示与设置跳转，不抛未捕获异常。

## File Structure

- **Offline Pipeline (`d:\English-learn\app\tool`)**:
  - `tool/extract_kaoyan_exams.py` — Multi-source extractor, OCR cleaner, Part B cropper, answer matcher, quality gate.
  - `tool/test_extract_kaoyan_exams.py` — `unittest` suite for parser, validator, and overrides.
  - `tool/kaoyan_overrides/<exam>_<year>.json` — Deterministic manual patches for edge OCR artifacts if needed.
  - `tool/kaoyan_extraction_report.json` — Extraction audit report (excluded from Flutter assets).
- **Bundled Assets (`d:\English-learn\app\assets\practice\kaoyan`)**:
  - `manifest.json`, `papers/<exam>_<year>.json` (34 papers), `images/<exam>_<year>_writing_b.png`.
- **Practice Domain (`d:\English-learn\app\lib\practice\domain`)**:
  - `clock.dart`, `models.dart`, `scoring.dart`, `attempt_state.dart`.
- **Practice Data (`d:\English-learn\app\lib\practice\data`)**:
  - `tables.dart`, `database.dart`, `database.g.dart`, `kaoyan_asset_repository.dart`, `practice_repository.dart`.
- **Practice Services (`d:\English-learn\app\lib\practice\services`)**:
  - `practice_ai_service.dart`, `pdf_launcher_service.dart`.
- **Practice Application (`d:\English-learn\app\lib\practice\application`)**:
  - `practice_controller.dart`.
- **Practice Presentation (`d:\English-learn\app\lib\practice\presentation`)**:
  - `practice_view.dart`, `paper_list_tab.dart`, `unit_picker_tab.dart`, `wrong_book_tab.dart`, `history_tab.dart`, `practice_session_view.dart`, `practice_review_view.dart`, and `widgets/{practice_passage_pane.dart,practice_answer_sheet.dart,practice_ai_card.dart}`.
- **App Integration & Tests**:
  - Modify `pubspec.yaml`, `lib/main.dart`, `lib/screens/shell_screen.dart`, `lib/screens/simple_views.dart`, `lib/widgets/sidebar.dart`, `lib/screens/settings_view.dart`.
  - Tests in `test/practice/` and updated `test/shell_test.dart`, `test/settings_view_test.dart`.

---

### Task 1: Offline Python Extraction & Quality-Gate Pipeline
- [ ] **Step 1**: Write `tool/test_extract_kaoyan_exams.py` covering answer-key parsing, cloze blank normalization (`[[1]]..[[20]]`), Part B subtype detection, override merging, and `validate_paper` failure cases.
- [ ] **Step 2**: Run `python -m unittest discover -s d:\English-learn\app\tool -p "test_*.py" -v` and confirm failure before implementation.
- [ ] **Step 3**: Implement `tool/extract_kaoyan_exams.py` supporting multi-source selection (`手译版` for English 1 2010–2020, digital PDFs for 2023–2026, cleaned OCR for English 1 2021–2022 & English 2 2010–2022), 2× DPI Part B image cropping + `visualContext` extraction, answer-key matching, overrides, and strict quality gate.
- [ ] **Step 4**: Run extraction on `D:\5E\历年考研英语真题`, inspect any failing years, add minimal `kaoyan_overrides/` where OCR is damaged, and re-run until `passed: 34, failed: 0`.
- [ ] **Step 5**: Register `assets/practice/kaoyan/` paths in `pubspec.yaml` and verify all Python tests pass.

### Task 2: Pure Dart Domain Layer
- [ ] **Step 1**: Write `test/practice/domain_scoring_test.dart`, `test/practice/attempt_state_test.dart`, and `test/practice/kaoyan_json_parse_test.dart` (testing NIST SHA-256 vectors, 0.5-point rounding, word/char counters, wrong-book delta rules including unattempted wrong-retry preservation, and parsing all 34 generated JSON files).
- [ ] **Step 2**: Run tests to confirm failure.
- [ ] **Step 3**: Implement `lib/practice/domain/clock.dart`, `models.dart`, `scoring.dart`, and `attempt_state.dart`.
- [ ] **Step 4**: Run `flutter test test/practice/domain_scoring_test.dart test/practice/attempt_state_test.dart test/practice/kaoyan_json_parse_test.dart` and verify PASS.

### Task 3: Drift Database & Repositories
- [ ] **Step 1**: Write `lib/practice/data/tables.dart` and `database.dart` (`PracticeAttempts`, `AttemptAnswers`, `WrongBookEntries`, `AiExplanations`, `PracticeSettingsRows`, 4 indexes, `schemaVersion = 1`, `PRAGMA foreign_keys = ON`).
- [ ] **Step 2**: Run `dart run build_runner build --delete-conflicting-outputs` to generate `database.g.dart`.
- [ ] **Step 3**: Write failing `test/practice/practice_repository_test.dart` using `NativeDatabase.memory()`.
- [ ] **Step 4**: Implement `kaoyan_asset_repository.dart` and `practice_repository.dart`.
- [ ] **Step 5**: Run `flutter test test/practice/practice_repository_test.dart` and verify PASS.

### Task 4: AI Grading/Explanation & PDF Launcher Services
- [ ] **Step 1**: Write `test/practice/practice_ai_service_test.dart` using loopback `HttpServer` (covering objective explain, subjective JSON grading + 0.5 rounding, non-JSON fallback, missing key `isConfigMissing=true`, HTTP 500 key redaction, legacy `deepseek` config fallback).
- [ ] **Step 2**: Implement `lib/practice/services/practice_ai_service.dart` and `pdf_launcher_service.dart`.
- [ ] **Step 3**: Run `flutter test test/practice/practice_ai_service_test.dart` and verify PASS.

### Task 5: PracticeController Application Layer
- [ ] **Step 1**: Write `test/practice/practice_controller_test.dart` (full paper / single unit / wrong retry flows, 800ms debounced subjective autosave + flush on exit, countdown timeout preserving answers, AI cache hit & refresh, score adoption).
- [ ] **Step 2**: Implement `lib/practice/application/practice_controller.dart`.
- [ ] **Step 3**: Run `flutter test test/practice/practice_controller_test.dart` and verify PASS.

### Task 6: Practice Presentation UI
- [ ] **Step 1**: Build `PracticeView` 4-tab workspace (`paper_list_tab.dart`, `unit_picker_tab.dart`, `wrong_book_tab.dart`, `history_tab.dart`), `PracticeSessionView`, `PracticeReviewView`, and `widgets/{practice_passage_pane.dart,practice_answer_sheet.dart,practice_ai_card.dart}`.
- [ ] **Step 2**: Write `test/practice/practice_view_test.dart` testing workspace tabs, full-paper/unit flow, cloze inline slots, review filtering, AI card, word lookup popover integration, and layout at `1024×680` and `1280×800` with zero overflow.
- [ ] **Step 3**: Run `flutter test test/practice/practice_view_test.dart` and verify PASS.

### Task 7: App Integration, Settings & Full Regression Verification
- [ ] **Step 1**: Update `lib/main.dart`, `lib/screens/shell_screen.dart`, `lib/screens/simple_views.dart`, `lib/widgets/sidebar.dart`, and `lib/screens/settings_view.dart`.
- [ ] **Step 2**: Update `test/shell_test.dart` and `test/settings_view_test.dart` to provide `PracticeController` and assert live Practice module & Settings behavior.
- [ ] **Step 3**: Run `python -m unittest discover -s d:\English-learn\app\tool -p "test_*.py" -v`, `dart analyze`, and full `flutter test`, verifying 100% pass with zero issues.
