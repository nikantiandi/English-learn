# English-learn 桌面端优化实施计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Status:** Tasks 1–14 已全部完成并推送（仅 Task 12 Step 1 无障碍桥接复测按约定等待 Flutter 升级至高于 `3.50.0` 后执行）。

**Goal:** 系统性地提升 `English-learn` Windows 桌面端的稳定性、启动与运行时流畅度、原生桌面交互体验及长期可维护性（暂不包含云端同步 HTTPS 改造）。

**Architecture:** 分 4 个独立阶段推进：先完成低风险的原生壳/打包/SQLite/多屏窗口边界修复（Phase 1），再将重 I/O 与 Zip 编解码移出 UI 主 Isolate 并优化启动时序（Phase 2），随后完善 `Ctrl+K`、快捷键避让、关闭守卫、动态标题与后台托盘/通知体验（Phase 3），最后推进基于既有 `AppPalette` 的主题迁移与超大文件拆分（Phase 4）。每个任务均可独立验证与回滚。

**Tech Stack:** Flutter (Windows Desktop), Dart 3.14, `win32`/`ffi`, `window_manager`, Drift/SQLite (`WAL`), `archive`, C++ Win32 Runner (`sapi.lib`), Inno Setup 6.

**Scope Note:** 用户已明确排除「云端同步默认走明文 HTTP」相关改造（待后续拥有域名时再接入 HTTPS），本计划不包含该项。

## Global Constraints

- 全部改动位于 `d:\English-learn\app`，保持现有 `flutter_lints` 与测试约定；完成前需在具备 Flutter 工具链的环境运行 `flutter analyze` 及受影响测试。
- 不引入破坏用户本地数据（`%APPDATA%\English-learn`）的变更；涉及 JSON 状态文件与备份回滚时优先使用 `atomicReplaceFile`。
- 遵循项目 `AGENTS.md`：单次任务完成且验证通过、无敏感文件后再按原子主题提交并推送。
- 不破坏现有单实例保护（`EnglishLearnStudioSingleInstanceMutex`）与 `app/backend` ↔ `D:\BiliSub` 同步一致性。

## Review Focus

- **副屏拔除/缩放变化**：保存的窗口坐标在副屏断开或 DPI 从 150% 变为 100% 后，重启必须回退到主屏可见工作区，不能卡在屏幕外。
- **输入框与中文 IME**：在搜索框、文章备注、AI 提问框或拼音候选态下按 `Ctrl+B`、`Ctrl+1..4` 或 `Ctrl+K` 时，不应误切页面或中断打字（`Ctrl+K` 可按桌面习惯保留或避开 IME composing）。
- **大备份与并发数据库**：启动 20 秒后的自动备份执行时，UI 不能出现明显卡顿；同时进行阅读保存与备份/同步读取时，不应触发 `database is locked`。
- **命令面板大数据量**：当剧集/文章/生词超过 60/40 条时，较早创建的条目仍必须能通过 `Ctrl+K` 搜索到并正确跳转。
- **无 D 盘 / 嵌入式 Python / 跨平台单测**：新机器无 `D:` 盘或使用内置嵌入式 Python 目录时应能正确提示或探测；`PipelineService._terminateProcess` 在非 Windows 测试环境下不应误调 `taskkill`。

---

## Phase 1：P0 稳定性、打包与原生层修复

### Task 1: 安装器脚本补全 UTF-8 BOM 与编码检查 — DONE (`0d42188`)

**Files:**
- Modify: `installer/english-learn.iss`
- Modify: `backend/tests/test_packaging_and_config.py`（或新增轻量校验测试）

**Interfaces:**
- Produces: `installer/english-learn.iss` 以 UTF-8 BOM（`EF BB BF`）编码保存。

- [x] **Step 1: 为安装器编码添加断言测试**
  读取 `installer/english-learn.iss` 前 3 字节，断言等于 `b"\xef\xbb\xbf"`，防止后续编辑丢失 BOM 导致中文 Windows 下 Inno Setup 向导乱码。
- [x] **Step 2: 运行测试确认当前失败**
  Run: `pytest backend/tests/test_packaging_and_config.py -v`（当前文件头为 `23 64 65`，应失败）。
- [x] **Step 3: 将 `installer/english-learn.iss` 转为 UTF-8 with BOM**
  保持内容与换行风格不变，仅添加 `EF BB BF` 文件头。
- [x] **Step 4: 重新运行测试并验证**
  Run: `pytest backend/tests/test_packaging_and_config.py -v`
  Expected: PASS。
- [x] **Step 5: Commit**
  `git commit -m "fix(installer): save english-learn.iss with UTF-8 BOM"`

---

### Task 2: 多屏断开后的窗口边界可见性校验 — DONE (`f5f5d47`, `5054695`)

**Files:**
- Modify: `lib/services/window_bounds_service.dart`
- Modify: `lib/main.dart`
- Test: `test/window_bounds_service_test.dart`

**Interfaces:**
- Produces:
  - `bool isWindowBoundsVisible(WindowBounds bounds, List<Rect> workAreas, {double minVisibleWidth = 120, double minVisibleHeight = 48})`（纯 Dart 函数，便于跨平台单测）
  - `WindowBounds? clampOrNullForMonitors(WindowBounds bounds, List<Rect> workAreas)`
  - `List<Rect> queryConnectedMonitorWorkAreas()`（Windows 上通过 `package:win32` `EnumDisplayMonitors` + `GetMonitorInfo` 获取各显示器工作区 `rcWork`，非 Windows 或异常时返回空列表表示跳过校验）

- [x] **Step 1: 在 `test/window_bounds_service_test.dart` 新增多屏用例**
  覆盖：窗口完全在主屏内保留、副屏断开后坐标越界返回 `null`、窗口仅露出一角不足 `120x48` 视为不可见、负坐标副屏（主屏左侧）存在时正常保留、空 `workAreas` 回退不误拦截。
- [x] **Step 2: 运行测试确认失败**
  Run: `flutter test test/window_bounds_service_test.dart`
- [x] **Step 3: 实现可见性校验与 Win32 显示器枚举**
  在 `lib/main.dart` 的 `_setupWindow(WindowBounds? initialBounds)` 中调用 `clampOrNullForMonitors`；返回 `null` 时不设置 `window.bounds`，沿用系统/原生默认居中位置。
- [x] **Step 4: 运行测试验证通过**
  Run: `flutter test test/window_bounds_service_test.dart`
  Expected: PASS。
- [x] **Step 5: Commit**
  `git commit -m "fix(desktop): validate restored window bounds against connected monitors"`

---

### Task 3: Windows 原生 Runner 稳定性与跨平台进程终止守卫 — DONE (`e60ce0d`, `5054695`, `b8528cc`)

**Files:**
- Modify: `windows/runner/main.cpp`
- Modify: `windows/runner/flutter_window.cpp`
- Modify: `windows/runner/sapi_pronouncer.cpp`
- Modify: `lib/services/pipeline_service.dart`
- Test: `test/pipeline_service_test.dart`

**Interfaces:**
- `LogNativeCrash` 使用 `StringCchPrintfW` / `StringCchPrintfA`（引入 `<strsafe.h>`），输出包含 ISO 风格 UTC/本地时间戳、异常码、异常地址及所属模块名与偏移（`GetModuleHandleExW` + `GetModuleFileNameW`）。
- `FlutterWindow::MessageHandler` 中 `WM_FONTCHANGE` 先检查 `flutter_controller_ && flutter_controller_->engine()`。
- `SapiPronouncer::SelectEnglishVoice` 仅在成功选定并调用 `voice_->SetVoice(chosen)` 返回 `SUCCEEDED(hr)` 后才更新 `selected_lcid_`；`EnsureVoice` 初始化失败时允许下次按需重试或保留清晰状态。
- `PipelineService._terminateProcess` 与 `cancelSync()` 一致，仅在 `Platform.isWindows` 时调用 `taskkill`。

- [x] **Step 1: 在 `test/pipeline_service_test.dart` 补充跨平台终止守卫用例**（如适用），确认逻辑分支清晰。
- [x] **Step 2: 修改 `main.cpp`、`flutter_window.cpp`、`sapi_pronouncer.cpp`**
  - 替换 `wsprintfW` / `wsprintfA` 为有边界检查的 `StringCchPrintfW` / `StringCchPrintfA`；
  - `WM_FONTCHANGE` 判空 `flutter_controller_`；
  - 修复 `SapiPronouncer::SelectEnglishVoice` 提前写入 `selected_lcid_` 的缺陷，并在 `HandleMethodCall` 记录/评估将首次 `CoCreateInstance(CLSID_SpVoice)` 延后或异步化避免冷启动阻塞 UI 线程（注意：COM `COINIT_APARTMENTTHREADED` 线程亲和性，如需后台线程须在独立线程创建并初始化 `COINIT_MULTITHREADED`）。
- [x] **Step 3: 补齐 `pipeline_service.dart` 的 `Platform.isWindows` 检查**
- [x] **Step 4: 在 Windows 构建机编译验证**
  Run: `flutter build windows --debug` 与 `flutter test test/pipeline_service_test.dart`
  Expected: 原生 Runner 无新增警告/错误，测试 PASS。
- [x] **Step 5: Commit**
  `git commit -m "fix(windows): harden crash log, font change guard, SAPI voice selection, and taskkill check"`

---

### Task 4: 本地 SQLite 增加 `busy_timeout` — DONE (`e106149`)

**Files:**
- Modify: `lib/reading/data/database.dart`
- Modify: `lib/practice/data/database.dart`
- Test: `test/reading/reading_database_migration_test.dart`

**Interfaces:**
- 在两个数据库的 `beforeOpen` 中（仅 `filePath != null` 时与 `PRAGMA journal_mode = WAL` 并列）执行 `PRAGMA busy_timeout = 5000`。

- [x] **Step 1: 添加测试断言 `beforeOpen` 后 `PRAGMA busy_timeout` 返回 `5000`**
- [x] **Step 2: 运行测试确认失败**
  Run: `flutter test test/reading/reading_database_migration_test.dart`
- [x] **Step 3: 在 `ReadingDatabase` 与 `PracticeDatabase` 的 `beforeOpen` 增加 `PRAGMA busy_timeout = 5000`**
- [x] **Step 4: 运行测试验证通过**
  Run: `flutter test test/reading/reading_database_migration_test.dart`
- [x] **Step 5: Commit**
  `git commit -m "fix(db): configure SQLite busy_timeout=5000 for desktop databases"`

---

## Phase 2：P1 性能与流畅度优化

### Task 5: 启动链路去串行与防闪窗 — DONE (`073f8be`, `14c1efa`)

**Files:**
- Modify: `lib/main.dart`
- Modify: `windows/runner/flutter_window.cpp`（如需确认首帧 `Show()` 时序）
- Test: `test/shell_test.dart`

**Interfaces:**
- `main()` 中将互不依赖的 `AppConfig.load()`、`PreferencesService().load()`、`WindowBoundsService().load()` 改为 `Future.wait` 并行读取。
- `_setupWindow()` 不在 `runApp()` 之前提前调用 `window.show()` / `window.focus()`，仅在 `customChrome` 初始化尺寸/标题栏样式后，由 `flutter_window.cpp` 的 `SetNextFrameCallback` 在首帧绘制完成时显示（并保留兜底定时器或确认 `window_manager` 行为不会让窗口永不显示，必须在 Windows 真机实测！）。
- 非首屏关键服务（`OfflineDictionary.warmUp()`、`PodcastController.init()`、`PracticeController.init()`、`AccountSyncController.init()`）在首帧渲染回调后分阶段触发，优先让 `AppState.init()` 与首页 `OverviewView` 无竞争完成首屏。

- [x] **Step 1: 在 `lib/main.dart` 改用并行启动加载并拆分首屏后延迟初始化钩子**
- [x] **Step 2: 移除 `_setupWindow()` 内与 `SetNextFrameCallback` 冲突的提前 `show()`，并在 Windows 实机验证冷启动无白屏、无闪烁且窗口必现**
  注：若 `window.titleBarStyle = TitleBarStyle.hidden` 依赖可见窗口句柄，改为在首帧回调后执行 `window.focus()`。
- [x] **Step 3: 运行测试**
  Run: `flutter test test/shell_test.dart`
- [x] **Step 4: Commit**
  `git commit -m "perf(startup): parallelize config loading, avoid premature show, and defer non-critical init"`

---

### Task 6: 备份与诊断包移出 UI 主 Isolate 并改为原子回滚 — DONE (`7cbf6b5`, `5054695`)

**Files:**
- Modify: `lib/services/app_backup_service.dart`
- Modify: `lib/services/app_logger.dart`
- Test: `test/app_backup_service_test.dart`
- Test: `test/app_logger_test.dart`

**Interfaces:**
- `AppBackupService`:
  - 将 `ZipEncoder().encode` 封装为顶层函数，通过 `Isolate.run` 在后台 Isolate 执行压缩。
  - 将 `ZipDecoder().decodeBytes(bytes, verify: true)` 与 manifest/条目大小校验封装为顶层函数，通过 `Isolate.run` 执行。
  - `runAutoBackupIfDue` 与恢复失败回滚逻辑复用 `atomicReplaceFile`，避免直接覆盖写导致半损文件。
- `AppLogger`:
  - `exportDiagnosticBundle` 中的日志文件读取、脱敏与 `ZipEncoder().encode` 移入 `Isolate.run`。
  - 评估普通 `AppLogger.log`：保留崩溃级/重要错误可立即落盘，或引入短时队列避免异常风暴下在 UI 线程高频 `writeAsStringSync(..., flush: true)`。

- [x] **Step 1: 补齐测试覆盖大文件/损坏 zip 校验与原子回滚**
  在 `test/app_backup_service_test.dart` 与 `test/app_logger_test.dart` 确认既有断言与新增回滚场景完整。
- [x] **Step 2: 抽取顶层可跨 Isolate 传递的编解码函数，接入 `Isolate.run` 与 `atomicReplaceFile`**
  确保不将 `Archive`/`File` 等不可发送对象跨越 Isolate 边界，仅传纯 `Uint8List` / `String` / `Map`。
- [x] **Step 3: 运行测试验证通过**
  Run: `flutter test test/app_backup_service_test.dart test/app_logger_test.dart`
- [x] **Step 4: Commit**
  `git commit -m "perf(io): offload zip backup and diagnostics bundling to background isolate"`

---

### Task 7: 更新下载服务增加断点续传与服务层进度节流 — DONE (`b45ac76`, `74fb166`, `14c1efa`)

**Files:**
- Modify: `lib/services/update_service.dart`
- Test: `test/update_service_test.dart`

**Interfaces:**
- `UpdateService.downloadInstaller` 保留现有签名，新增可选参数 `Duration progressInterval = const Duration(milliseconds: 100)`（最后一次 100% 必定回调）。
- 当 `.part` 文件已存在且服务器支持 `Range: bytes=<offset>-` 返回 `206 Partial Content` 时续传并重新计算完整文件 SHA-256；返回 `200 OK` 时自动回退为从头覆盖写入（保证兼容性）。

- [x] **Step 1: 在 `test/update_service_test.dart` 新增进度节流与 `206` 续传 / `200` 回退测试**
- [x] **Step 2: 运行测试确认失败**
  Run: `flutter test test/update_service_test.dart`
- [x] **Step 3: 在 `lib/services/update_service.dart` 实现节流与可选 `Range` 续传**
  注：`UpdateController` 已有 2% UI 通知节流及启动后 600ms 退出逻辑，无需重复改动。
- [x] **Step 4: 运行测试验证通过**
  Run: `flutter test test/update_service_test.dart`
- [x] **Step 5: Commit**
  `git commit -m "perf(updater): throttle progress callbacks and support Range resume"`

---

## Phase 3：P2 Windows 桌面原生体验完善

### Task 8: `Ctrl+K` 命令面板全量搜索、缓存与动作补全 — DONE (`f894884`, `b8528cc`)

**Files:**
- Modify: `lib/widgets/command_palette_dialog.dart`
- Modify: `lib/practice/application/practice_controller.dart`（如需新增按 `paperId` 选中/打开试卷的轻量入口）
- Test: `test/command_palette_test.dart`

**Interfaces:**
- `CommandPaletteItem` 新增预计算字段 `late final String searchText = '$group $title ${subtitle ?? ''} $keywords'.toLowerCase();`（或在构造时缓存）。
- `buildCommandPaletteItems(BuildContext context)`:
  - 移除过滤前的 `.take(60)` / `.take(40)` 截断，全量进入过滤，仅在展示时截取前 50 条。
  - 修复真题条目 `onSelect`：切换至真题页并定位/打开对应 `paperId`（而非仅 `app.openPractice`）。
  - 补充高频桌面动作：`导入本地音视频`、`导入阅读文章`、`打开生词本`、`开始生词闪卡`、`立即全量备份`、`导出诊断日志`、`检查更新`、`切换主题`。
- `_CommandPaletteDialogState` 缓存 `_filteredItems`，仅在查询词变化时重算，避免 hover 和方向键移动时重复扫描过滤。

- [x] **Step 1: 在 `test/command_palette_test.dart` 新增超 60 篇剧集/文章搜索、真题直达跳转与过滤缓存测试**
- [x] **Step 2: 运行测试确认失败**
  Run: `flutter test test/command_palette_test.dart`
- [x] **Step 3: 修改 `command_palette_dialog.dart`（及 `practice_controller.dart` 对应跳转入口）**
- [x] **Step 4: 运行测试验证通过**
  Run: `flutter test test/command_palette_test.dart`
- [x] **Step 5: Commit**
  `git commit -m "feat(palette): index all items, cache filtering, fix paper jump, and add quick actions"`

---

### Task 9: 全局快捷键避让文本框/IME 与动态窗口标题 — DONE (`527f9f8`, `b8528cc`)

**Files:**
- Modify: `lib/screens/shell_screen.dart`
- Modify: `lib/widgets/app_caption.dart`
- Test: `test/shell_test.dart`

**Interfaces:**
- 提取纯函数 `bool shouldHandleShellShortcut(LogicalKeyboardKey key, {required bool isEditingText, required bool isComposing})`：
  - 若 `isComposing` 为 `true`（IME 组字中），忽略全部全局单修饰键快捷键；
  - 若 `isEditingText` 为 `true`（焦点位于 `EditableText` 内），放行 `Ctrl+B`、`Ctrl+1..4` 等可能与编辑冲突的键，仅保留 `Ctrl+K`（或明确不冲突的 `Ctrl+,`）。
- 动态窗口标题：通过 `Selector<AppState, ...>` / `ReadingController` 为 `AppCaption` 和 `window.title` 提供上下文标题，例如：`English-learn · <剧集名>`、`English-learn · 深度阅读`、`English-learn · 考研真题`。

- [x] **Step 1: 在 `test/shell_test.dart` 新增焦点在 `TextField` 内按 `Ctrl+B` / `Ctrl+1` 不误触发切换、以及动态标题渲染测试**
- [x] **Step 2: 运行测试确认失败**
  Run: `flutter test test/shell_test.dart`
- [x] **Step 3: 更新 `shell_screen.dart` 与 `app_caption.dart`**
- [x] **Step 4: 运行测试验证通过**
  Run: `flutter test test/shell_test.dart`
- [x] **Step 5: Commit**
  `git commit -m "feat(desktop): respect text focus/IME for shortcuts and update window title dynamically"`

---

### Task 10: 补全窗口关闭守卫 — DONE (`ad52ac8`, `b8528cc`)

**Files:**
- Modify: `lib/screens/shell_screen.dart`
- Test: `test/shell_test.dart`

**Interfaces:**
- 汇总关闭前阻塞状态（抽取 `_resolveCloseGuardReason()` 返回提示文案或 `null`）：
  1. `app.phase == TaskPhase.running`（音视频下载/转写/翻译进行中）
  2. `accountSync.busy`（云同步、上传或恢复备份进行中）
  3. 存在在途练习保存（如 `practice.hasActiveUnsavedAttempt` 或退出前触发一次 `await practice.flushPendingSaves()` / `await app.flushPendingUserDataSaves()`）
- 正常无任务但有异步保存时，先 `flush` 再允许关闭；有长任务/同步任务时弹窗展示准确原因文案。

- [x] **Step 1: 在 `test/shell_test.dart` 补充云同步/备份进行中触发关闭确认弹窗的测试**
- [x] **Step 2: 运行测试确认失败**
  Run: `flutter test test/shell_test.dart`
- [x] **Step 3: 更新 `_handleWindowCloseRequested` 与 `_confirmCloseWithReason`**
- [x] **Step 4: 运行测试验证通过**
  Run: `flutter test test/shell_test.dart`
- [x] **Step 5: Commit**
  `git commit -m "feat(desktop): extend close guard to cover cloud sync, backups, and pending saves"`

---

### Task 11: 后端路径兜底、系统托盘与任务完成通知 — DONE (`9ec3360`, `afe034a`)

**Files:**
- Modify: `lib/config.dart`
- Modify: `lib/services/backend_service.dart`
- Modify: `pubspec.yaml`（如确认引入 `tray_manager` / `local_notifier` 或采用 Win32 原生通知；引入前先做最小依赖评估）
- Modify: `lib/screens/shell_screen.dart`
- Test: `test/app_config_test.dart`

**Interfaces:**
- **后端探测**：`AppConfig` 除 `.venv\Scripts\python.exe` 外，按顺序探测嵌入式 Python（`python\python.exe`）与相对可执行目录（`<exeDir>\backend`）；当默认 `D:\BiliSub` 不存在时（如无 `D:` 盘机器），优先检查 `<exeDir>\backend` 或 `{localappdata}\BiliSub`。
- **系统托盘与通知**（可选拆为单独 PR）：
  - 在设置 → 常规新增开关「运行后台任务时关闭窗口最小化到托盘」；
  - 精听生成任务成功/失败且窗口处于非前台或最小化时，发送 Windows Toast 通知，点击可唤醒并打开对应剧集/任务日志。

- [x] **Step 1: 在 `test/app_config_test.dart` 新增嵌入式 `python\python.exe` 与 `<exeDir>\backend` 探测顺序测试**
- [x] **Step 2: 实现 `AppConfig` 与 `BackendService` 探测兜底并验证测试通过**
- [x] **Step 3:（独立子步骤）评估并接入托盘图标与任务完成 Toast，实机测试最小化到托盘、双击恢复与彻底退出时正确释放 `PipelineService.cancelSync()`**
- [x] **Step 4: Commit**
  拆分为两个原子提交：`feat(config): support bundled/embedded python layout discovery` 与 `feat(desktop): add system tray minimize and task completion notifications`。

---

### Task 12（进阶可选）: 拖拽悬停反馈与无障碍桥接复测 — 部分完成 (`5807d73` 已完成拖拽遮罩)

**Files:**
- Windows Runner: `windows/runner/flutter_window.cpp`、`windows/runner/flutter_window.h`（若实施）

- [ ] **Step 1: 无障碍桥接复测**（待 Flutter 升级至高于 3.50.0 后执行）
  在升级 Flutter 至高于 3.50.0 的版本后，设置 `BILISUB_STUDIO_ENABLE_ACCESSIBILITY=1` 并结合输入法/录屏/Narrator 进行压力测试；确认不再触发 `flutter_platform_node_delegate_windows.cc` 空指针崩溃后，再移除 `BlockAccessibilityProbe` 与 `WM_GETOBJECT` 屏蔽。
- [x] **Step 2: 拖拽悬停遮罩**
  如需增强视觉反馈，可在原生层补全轻量 `IDropTarget` 回调 `onDragEnter` / `onDragLeave`（或评估 `desktop_drop` 与现有 `WM_DROPFILES`、`DragToResizeArea` 的兼容性），在 `ShellScreen` 顶部叠放「松开导入音视频 / 阅读文档」半透明引导层。

---

## Phase 4：P3 架构与长期可维护性

### Task 13: 依托既有 `AppPalette` 移除 `_ThemeRepaintHost` 全树强刷 — DONE (`102cbb1`)

**Files:**
- Modify: `lib/theme.dart`（补充便捷扩展 `extension AppPaletteContext on BuildContext { AppPalette get palette => ... }`、派生色与 `AppTypography.*For(palette)`）
- Modify: 逐批替换 `lib/widgets/`、`lib/screens/`、`lib/podcast/`、`lib/reading/`、`lib/practice/` 中的静态 `AppColors.*`
- Modify: `lib/main.dart`（全部迁移完成后移除 `_ThemeRepaintHost`）
- Test: `test/theme_propagation_test.dart`

- [x] **Step 1: 在 `lib/theme.dart` 提供 `context.palette` 访问器，保留 `AppColors` 作为过渡兼容层**
- [x] **Step 2: 按目录分批迁移（`widgets/` → `screens/` → `podcast/` → `practice/` → `reading/` → `study_screen.dart`）**
- [x] **Step 3: 移除 `_ThemeRepaintHost` 的全树递归 `markNeedsBuild()`，验证切换 4 套主题（经典/松纸/石墨/暖碳）即时生效且无残留旧色**
- [x] **Step 4: Commit**
  `102cbb1` `refactor(theme): migrate AppColors statics to AppPalette ThemeExtension`

---

### Task 14: 超大文件渐进拆分 — DONE (`efabea6`, `36b4b5d`, `9916d14`)

**Files:**
- Refactor: `lib/screens/study_screen.dart` → 拆出 `lib/screens/study/{study_episode_loader_mixin,study_playback_mixin,study_word_lookup_mixin,study_shortcuts_mixin}.dart`（`9916d14`）
- Refactor: `lib/reading/data/reading_repository.dart` → 拆出 `reading_{articles,annotations,vocabulary,cache_and_feeds,backup_and_sync}_mixin.dart`（`efabea6`）
- Refactor: `lib/state/app_state.dart` → 拆出 `app_state_{check_in,library,task_pipeline}_mixin.dart`（`36b4b5d`）

**已完成（保持零行为变更与全量测试通过）：**
- [x] `reading_repository.dart`：按表域拆分为 5 个 mixin（文章/进度、标注、生词本、缓存与订阅源、备份与云同步）。
- [x] `app_state.dart`：按职责拆分为打卡、听力库与进度、任务流水线与日志 3 个 mixin。
- [x] `study_screen.dart`：按职责拆分为加载、播放状态机、实时查词与快捷键 4 个 mixin。

---

## 推荐执行顺序

1. **第一批（立即可做、风险极低、收益直接）**：Task 1 → Task 2 → Task 4 → Task 8
2. **第二批（显著提升桌面体感）**：Task 3 → Task 6 → Task 9 → Task 10 → Task 5
3. **第三批（体验增强）**：Task 7 → Task 11 → Task 12
4. **第四批（长期演进，穿插日常开发逐步推进）**：Task 13 → Task 14
