# Changelog

## 1.2.0 (2026-12-27)

### 桌面端稳定性、性能与原生体验

- 安装器脚本 `installer/english-learn.iss` 补全 UTF-8 BOM 并增加编码断言测试，避免中文向导乱码。
- 多屏断开或 DPI 缩放变化后校验恢复窗口坐标，防止窗口落在屏幕外；本地阅读/练习 SQLite 启用 `PRAGMA busy_timeout = 5000`。
- 加固 Windows 原生 Runner 崩溃日志（`StringCchPrintf`）、`WM_FONTCHANGE` 空指针守卫、SAPI 语音选定缓存与非 Windows 下 `taskkill` 守卫。
- 启动阶段并行加载配置、偏好与窗口边界，移除提前 `show()` 防白屏/闪窗，并在首帧后分阶段延迟初始化非首屏服务。
- 备份压缩/校验与诊断日志打包移入后台 Isolate，自动备份与恢复回滚改用 `atomicReplaceFile`；更新下载支持 `Range` 断点续传与进度节流。
- `Ctrl+K` 命令面板改为全量检索、查询缓存、支持直达考研真题并补全常用动作；全局快捷键避让文本框与 IME 组字；动态更新窗口标题。
- 扩展窗口关闭守卫以覆盖云同步/备份及异步保存 flush；支持内置/嵌入式 Python 目录探测；新增系统托盘最小化、任务完成通知与原生 `IDropTarget` 拖拽悬停遮罩。

### 移动端（Android）与跨端云同步

- 新增 Android 原生客户端（`mobile/`），支持精听播放、逐句字幕同步、深度阅读、生词本、离线词典、SM-2 复习卡片、个人资料编辑与后台自动同步。
- 新增自托管 FastAPI 云端同步服务（`cloud/`）与配套 Web 端，支持增量 `server_seq` 游标同步、显式取消标星/取消读完 LWW 合并、SM-2 `vocabReviews` 双向云同步与全量加密备份。
- 新增会话管理与账号注销接口（`GET /api/auth/sessions`、`DELETE /api/auth/sessions/*`、`DELETE /api/auth/account`）以及 90 天旧墓碑自动清理与用户存储配额估算。
- 移动端精听音频缓存增加 512 MiB LRU 淘汰与孤儿 `.part` 清理；文本导入改为流式 2 MB 上限防 OOM；JSON API 复用持久 Keep-Alive 连接池；睡眠定时倒计时改为 `ValueListenable` 局部重绘。
- 移动端 SQLite 升级至 v6，为 `ai_cache` 增加 `article_id` 索引消除全表扫描。

### 桌面端学习功能与体验

- 新增生词 Anki / CSV / Markdown 导出、SM-2 间隔重复闪卡、英音/美音发音切换、AI 调用自动重试与 Token 用量统计（并纳入备份）。
- 重构个人中心与一体化学习用量统计面板，支持编辑头像/昵称/签名与后台自动云同步。
- 精简设置页与侧栏布局；播客订阅列表改为缓存优先（2h TTL）并支持 ETag 304 与流式解析；新增本地导入与转写记录标记。
- 抽取纯 Dart 共享包 `packages/english_learn_shared`，统一桌面端与移动端的每日金句（`daily_quotes.dart`）与 SM-2 复习模型/算法（`vocab_review.dart`）。
- 拆分 `settings_view.dart` 与 `hero_banner.dart` 为独立 part 文件，将 `overview_view.dart` / `main.dart` 的 `catch (_) {}` 收窄为 `on ProviderNotFoundException {}`，并移除未使用的 `cupertino_icons` 依赖。

### 安全、可靠性与后端管线

- 云端：将 `scrypt` 密码校验移出全局锁、补全多语句事务异常 `rollback()`、启用 SQLite WAL、`busy_timeout=5000` 与按用户细粒度锁；大文件上传改为 64 KiB 分块流式落盘与 SHA-256 校验；新增按账号维度登录限流；修复批量同步 N+1 与 >400 条 `stale_ids` 参数分块查询。
- 桌面端与后端：加固重定向与 SSRF 校验（含 yt-dlp 播放列表/SOCKS 路径）、阻止 Zip 符号链接与 URL userinfo 注入、增强音频与 CUDA DLL 原子落盘、合并重复 `ffprobe` 调用、流式分块 base64 生成手机包、支持 `Retry-After` 与有限递归拆批翻译，并抽出 `core/av_compat.py` 消除 `align` → `transcribe` 循环依赖。
- Android：拆分 debug 与 release `network_security_config.xml`，release 仅保留必要服务器例外；增强会话过期本地自动清理。
- CI / 发布：新增 Cloud `pytest`、`compileall`、`node --check static/app.js` 与 `tool/sync_backend.py` 同步脚本，修复 Windows 发布包内置自包含 Python 后端步骤并固定 Python 测试依赖版本区间，Dependabot 覆盖 `/cloud`。

## 1.1.0

### 数据安全

- 修复词库 v1 → v2 升级时清空用户数据的破坏性迁移。
- 词库升级前自动备份，保留最近 5 份。
- JSON 状态文件改为原子写入，支持 `.bak` 恢复与损坏文件隔离。
- API Key 与代理凭据迁移到 Windows 安全存储。
- 配置文件写入串行化，避免并发覆盖。

### AI 模型接入

- 「设置 → AI 模型」内可直接粘贴、更换和清除 API Key，无需再进入二级弹窗。
- 新增连接测试与模型列表读取：一键验证密钥、地址和模型名，并从服务端选择可用模型。
- 新增智谱 GLM、Kimi、通义千问、OpenRouter、硅基流动等服务预设，模型名可实时获取。

### 阅读体验

- 文本阅读改为像素级滚动，右侧定位条随正文连续移动，拖动定位条可直接定位到任意位置。
- 修复滑到文末时定位条突然跳到最底部、正文位置回弹的问题；底部留白也计入滚动进度。

### 部署与更新

- 新增 Windows CI、Inno Setup 安装包与代码签名支持。
- 新增后端路径配置、环境诊断与可选内置后端打包。
- 新增手动检查更新、SHA-256 校验与安装包启动。

### 架构与性能

- 拆分精听页、设置页与侧栏 UI 组件。
- 阅读数据按文章、生词、标注、订阅源按需刷新。
- 文章汇总查询改为单次 SQL 关联查询，减少全表读取。
- 修复阅读数据库关闭、进度保存重试与最终活动统计问题。

### 依赖

- 升级 Flutter 依赖至当前兼容版本。
- 移除 EOL 的 `sqlite3_flutter_libs`，改由 `sqlite3` Native Assets 打包 SQLite。
- 增加 Dependabot 自动依赖更新（覆盖 Pub、GitHub Actions 与 Python 后端）。
