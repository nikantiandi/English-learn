# 架构与数据安全

## 仓库多端布局

- `lib/`、`windows/`：Windows 桌面端工作台（Flutter）
- `packages/english_learn_shared/`：跨端共享纯 Dart 包（SM-2 生词复习算法与 120 条每日金句）
- `mobile/`：Android 配套移动端应用（Flutter），与桌面端共享 `english_learn_shared` 并通过 `cloud/` 同步
- `cloud/`：FastAPI 多端云同步服务端与 Web 复习站（SQLite LWW 合并、备份配额管理、`allow_register` 默认 `False`）
- `backend/`：BiliSub Python 后端真源，使用 `tool/sync_backend.py` 与 `D:\BiliSub` 保持字节级一致

## 桌面端模块边界

应用按功能垂直拆分，UI 层尽量只负责渲染和事件转发：

- `lib/screens`：页面级组合与导航
- `lib/widgets`：跨页面复用组件；精听组件位于 `lib/widgets/study`，设置组件位于 `lib/widgets/settings`
- `lib/services`：配置、安全存储、原子文件、后端诊断、托盘与通知、备份、日志、更新等基础设施
- `lib/state`：全局应用状态与任务编排
- `lib/*/application`：功能级 Controller
- `lib/*/data`：数据库、Repository 与导入导出
- `lib/*/domain`：纯业务规则与模型

### 主题系统

- `lib/theme.dart` 定义 4 套 `AppThemeStyle`（经典原色、松纸亮色、石墨暗色、暖碳羊皮）及不可变 `AppPalette` `ThemeExtension`（含值相等性及派生语义色 `onDanger`、`onStarActive`、`dialogBarrier`、`savedWordUnderline`）。
- 全部桌面端组件通过 `context.palette`（`AppPaletteContext` 扩展）与 `AppTypography.*For(palette)` 订阅 `Theme`，切换主题时按依赖精准刷新，无需全树强刷。
- `AppColors` 仅保留为非 Widget 上下文（如 `ErrorWidget.builder`）与历史测试兼容层。

### 精听页

`lib/screens/study_screen.dart` 仅保留布局组合与外部操作入口，核心状态与交互已拆分为 4 个内部 mixin（`lib/screens/study/`）及独立 UI 组件（`lib/widgets/study/`）：

- `lib/screens/study/study_episode_loader_mixin.dart`：分集与句子加载、播放器初始化、监听计时与进度落盘
- `lib/screens/study/study_playback_mixin.dart`：逐句播放状态机、单句循环、难句筛选、盲听揭晓与从头重听
- `lib/screens/study/study_word_lookup_mixin.dart`：悬停/点击实时查词浮层与收藏至统一积累本
- `lib/screens/study/study_shortcuts_mixin.dart`：输入框/滑块焦点避让与精听快捷键分发
- `lib/widgets/study/{study_header,study_toolbar,study_player_dock,study_widgets}.dart`：顶部信息栏、工具栏、播放器控制条与句子行组件

### 全局状态

`lib/state/app_state.dart` 保留导航、偏好、设置和生命周期协调，其余领域按单向依赖拆分为 3 个 mixin：

- `lib/state/app_state_check_in_mixin.dart`：多来源打卡记录、持久化串行链与自动打卡同步
- `lib/state/app_state_library_mixin.dart`：听力库扫描、分集/系列重命名与删除、自定义排序、精听进度与本地转写历史
- `lib/state/app_state_task_pipeline_mixin.dart`：BiliSub 任务流水线执行、日志节流通知、任务历史与完成广播

### 阅读数据层

`lib/reading/data/reading_repository.dart` 保留数据库连接与行映射器，其余按表域拆分为 5 个 mixin：

- `reading_articles_mixin.dart`：文章 CRUD、摘要/回收站、批量整理、正文改写段落重映射、阅读进度与每日统计
- `reading_annotations_mixin.dart`：高亮、笔记与书签标注管理
- `reading_vocabulary_mixin.dart`：统一积累本生词 CRUD 与旧版 `vocabulary.sqlite` 只读迁移
- `reading_cache_and_feeds_mixin.dart`：AI 缓存、30 天 TTL 查词缓存、自定义订阅源与阅读设置
- `reading_backup_and_sync_mixin.dart`：全量 JSON 备份导入导出与单事务 LWW 云同步增量合并

### 设置与侧栏

- `settings_view.dart` 负责页面布局与区块组合
- `widgets/settings/network_download_controls.dart` 管理代理与 Cookie 编辑状态
- `widgets/settings/settings_common.dart` 提供设置页通用控件与 `settingsCaptionStyleOf(context)`
- `sidebar.dart` 负责侧栏状态、分组、排序与菜单动作
- `sidebar_widgets.dart` 提供侧栏叶子组件与重命名对话框

## Windows 原生壳与交互

- **首帧显示与多屏边界**：`main()` 并行加载配置、偏好与窗口边界，经 `clampOrNullForMonitors`（`EnumDisplayMonitors`）过滤失效副屏坐标；窗口在原生 `SetNextFrameCallback` 首帧光栅化完成后显示，避免白屏闪烁。
- **拖拽悬停引导**：原生 Runner 注册 `IDropTarget` 与 `WM_DROPFILES`，向 Flutter 推送悬停进入/离开事件，在 `ShellScreen` 顶部呈现半透明导入引导遮罩。
- **后台托盘与通知**：`AppTrayService` 支持在后台任务运行时关闭窗口最小化到系统托盘，任务完成/失败时触发 Windows Toast 通知并在退出时同步终止子进程树。
- **关闭守卫与快捷键避让**：关闭窗口前汇总流水线任务、云同步/备份与待落盘数据状态；全局快捷键自动避让输入框焦点与中文 IME composing 态。

## 配置与凭据

- 客户端主配置文件位于 `%APPDATA%\English-learn\config.json`（可通过 `ENGLISH_LEARN_CONFIG_PATH` 覆盖），首次启动时若不存在会自动从旧版 `<BiliSub>\config.json` 迁移或初始化默认配置，与 BiliSub 后端目录解耦。
- `AppPaths` 统一解析用户数据目录与关键路径，避免各服务各自回退到当前工作目录。
- `ConfigRepository` 是 `config.json` 的唯一写入入口，所有修改串行执行。
- Windows 下通过 `MoveFileExW` 原子替换配置，避免崩溃时留下半截 JSON。
- API Key 与代理凭据保存在 `flutter_secure_storage`，配置文件只保留脱敏地址和 `has_key` / `has_proxy_auth` 标记。
- Python 子进程通过 `ENGLISH_LEARN_CONFIG_PATH`、`DEEPSEEK_API_KEY`、`ENGLISH_LEARN_PROXY_URL` 接收配置路径与凭据，不写回后端目录磁盘。

## JSON 状态文件与后台 I/O

`JsonStateFile` 为偏好、精听进度、打卡、任务历史、播客订阅与缓存提供统一持久化：

1. 写临时文件并 `flush`
2. 将上一份有效文件复制为 `.bak`
3. 原子替换主文件
4. 主文件损坏时从 `.bak` 恢复
5. 无法恢复的损坏文件隔离为 `.corrupt-<时间>`，默认保留 3 份

`AppBackupService`（全量 `.zip` 导出/恢复与自动备份）和 `AppLogger.exportDiagnosticBundle` 的压缩/解压均通过 `Isolate.run` 移至后台 Isolate 执行，并使用 `atomicReplaceFile` 保障写盘与失败回滚安全。

## SQLite

- 阅读与统一积累本（`reading.sqlite`）、考研练习（`practice.sqlite`）分别使用独立数据库，打开时统一启用 `PRAGMA journal_mode = WAL` 与 `PRAGMA busy_timeout = 5000`。
- 档案页支持将两个 SQLite 库与 JSON 状态文件一键导出/恢复为 `.zip` 全量备份。
- 迁移测试覆盖旧版本数据保留与结构升级。

## 后端探测与诊断

`BackendService` 与 `AppConfig` 检查：

- BiliSub 根目录（优先级：`ENGLISH_LEARN_BILISUB_ROOT` > `backend_path.txt` > `D:\BiliSub` > `<exeDir>\backend` > `%LOCALAPPDATA%\BiliSub`）
- Python 可执行文件（优先级：`.venv\Scripts\python.exe` > 嵌入式 `python\python.exe`）
- `main.py`
- `config.json`
- 输出目录
- Python 版本与可启动性
