# English-learn 安卓原生 App 与多用户云端同步设计文档

**日期**：2026-12-24  
**状态**：待用户确认  
**目标仓库**：`d:\English-learn\app`  
**目标服务器**：阿里云 ECS（`47.93.63.138:8765`，Ubuntu 26.04，2 vCPU / 2 GiB RAM + 2 GiB Swap，40 GiB ESSD，5 Mbps 按使用流量计费，无 GPU）

---

## 1. 意图与背景（Intent & Why）

用户在 Windows 电脑上已有一套成熟的英语学习桌面端（BiliSub Studio / English-learn，含精听、精读、生词本、考研刷题）以及刚部署成功的个人阿里云 FastAPI 服务。  
此前 v1 方案仅提供了基于单一随机密钥（Token）的手机网页版复习页面，与用户的核心期望存在偏差：

- 用户平时使用**安卓手机**，希望安装一个**真正的原生安卓 App（`.apk`）**，而不是每次打开浏览器粘贴一长串密钥。
- 用户希望使用**账号 + 密码登录**，并且具备**注册页面**——既满足个人长期使用，也适合作为大学作品展示，让老师或同学自行注册账号体验。
- 手机端聚焦**听力**与**阅读**两大高频移动场景（含生词本与双向同步），**暂不在手机端实现刷卷子（考研练习）**。

---

## 2. 目标、非目标与反目标

### 目标（Goals）
1. **多用户账号体系**：云端支持注册、账号密码登录、修改密码、退出登录，并严格隔离各用户数据与存储配额；新注册账号默认自动获得 **1 篇精选英文示例阅读文章 + 1 段公共只读示例精听音频**（不占个人配额），注册完即可开箱体验。
2. **原生安卓客户端（`app/mobile/`）**：
   - 使用账号 + 密码登录/注册，内置默认服务器地址（`http://47.93.63.138:8765`，可手动修改）。
   - **听力模块**：浏览云端同步的精听剧集与公共示例音频；支持**本地音频缓存**（播一次后离线复用，避免重复消耗按流量计费的带宽）；支持**真正的安卓息屏/后台播放与锁屏通知栏控制**（播放/暂停/上句/下句与音频焦点中断处理）；支持双语/纯英/盲听切换、点击字幕跳转、单句循环、倍速、收藏难句、点词查词入生词本，进度自动同步。
   - **阅读模块**：浏览与电脑端互通的阅读文章；支持在手机端**粘贴英文文本**或**粘贴文章网址**直接导入新文章；内置离线词典实现毫秒级点词查词、收藏生词、段落/句子高亮与笔记、字号与护眼主题调节，进度与笔记双向同步。
   - **生词本与个人中心**：统一管理听力与阅读收藏的生词（支持卡片遮罩复习），支持手动/自动双向同步及音频缓存清理。
3. **电脑端无缝衔接**：Windows 桌面端同步升级为同一套**账号 + 密码登录**，阅读文章、生词、标注及听力进度支持**电脑与手机双向合并同步**（不再因全量覆盖而丢失手机端新增数据），同时保留桌面端独有的全量备份（含考研做题记录）与“推送手机”功能。

### 非目标（Non-Goals）
- **不做手机端刷卷子 / 考研练习**（`practice` 题库、作答、错题本暂不上安卓端，保留在桌面端和全量备份中）。
- **不做 iOS（iPhone）打包**（当前仅面向 Android `.apk`，构建环境为本机 Windows + Android SDK 36）。
- **不在云端或手机端跑本地 Whisper 语音转写 / 海外视频抓取**：音频制作与字幕转写仍由电脑端完成，再推送到云端。
- **不在手机端直接配置第三方大模型 API Key**（手机端只消费电脑端已同步的阅读 AI 缓存；离线词典负责查词）。
- **暂不引入独立数据库进程（PostgreSQL/MySQL/Redis）**：坚持单进程 FastAPI + SQLite，确保 2C2G 服务器内存占用维持在 ~80–120 MB 内。

### 反目标（Anti-Goals）
- **不能破坏现有 Windows 桌面版构建与本地数据**：不向现有桌面端引入 Android 编译耦合，不丢失用户已有本地数据。
- **不能因双向同步或账号切换导致数据互相覆盖或串号泄露**：手机端新增的文章/生词不得在电脑端同步或恢复备份时被静默抹掉；同一设备切换账号不得把 A 账号的数据混入 B 账号。
- **不能无限制消耗按流量计费的带宽与 40 GiB 磁盘**：手机端重复播放同一音频不得重复拉流；开放注册必须有防刷限流、人数上限、单用户配额与全局磁盘水位保护。

---

## 3. 运行与构建约束

- **本机构建环境**：Windows 11，Flutter 3.50.0，Android SDK 36.0.0（`flutter doctor` 已全部通过）。
- **云端环境**：Ubuntu 26.04.1 LTS，Python 3.14.4，systemd 托管于 `/opt/english-learn-cloud`。Python 依赖坚持纯 Python / 成熟预编译轮子，避免在 Python 3.14 上触发 C 扩展编译（密码哈希使用标准库 `hashlib.scrypt`，数据库使用标准库 `sqlite3`）。
- **网络与安全**：
  - 当前以公网 IP + HTTP（`http://47.93.63.138:8765`）运行；Android 需显式允许明文 HTTP（`usesCleartextTraffic="true"`），同时客户端不硬编码协议以便后续无缝切 HTTPS。
  - 所有密码仅存储随机盐 + `scrypt` 哈希，会话 Token 在服务端仅存 SHA-256 哈希，客户端保存在系统安全存储（Android Keystore / Windows Credential Manager）。
- **安卓 Release 持久签名（工程默认决策）**：
  - 在 Git 仓库之外（`d:\English-learn\android-keystore\english-learn-release.jks`）生成固定的 Release 签名证书，通过 `.gitignore` 忽略的 `app/mobile/android/key.properties` 接入 Gradle `signingConfigs`，确保后续发新版 `.apk` 时可直接覆盖升级安装，无需卸载、不丢本地数据库与音频缓存（同步提醒用户妥善备份 keystore 文件）。

---

## 4. 架构方案对比与选型（Approaches）

在正式设计前对比了三种方案，最终由用户选定 **方案 1**：

| 方案 | 核心思路 | 权衡与取舍 |
|------|----------|------------|
| **方案 1（已选定）**：独立 Flutter 安卓子工程（`app/mobile/`）+ 云端多用户 SQLite 增量同步 | 新建纯移动端 Flutter 工程 `d:\English-learn\app\mobile`，无 Windows 依赖；升级 `app/cloud` 为 SQLite 多用户 + 条目级合并同步；桌面端适配账号登录与合并同步 | **优点**：原生安卓触控手感、离线词典毫秒查词、本地音频缓存极省流量、后台锁屏播音稳定、APK 轻小、零风险影响桌面版；双向合并真正不丢数据。<br>**代价**：移动端 UI 独立维护一套。 |
| 方案 2：在现有桌面工程直接开启 Android 目标 | 在 `d:\English-learn\app` 增加 `android/` 并用条件编译屏蔽 `win32`/`window_manager`/`media_kit_libs_windows_audio` | 桌面端与 Windows 强耦合、改动风险高，会把考研真题资源打进 APK 导致包臃肿，且大屏页面在手机上仍需重写。 |
| 方案 3：WebView 套壳 App | 补全网页端后用薄安卓外壳打包 | 离线查词和本地音频缓存弱，反复听音频持续烧流量，划词与后台锁屏播音体验不如原生 App。 |

---

## 5. 详细设计

### 5.1 云端后端升级（`d:\English-learn\app\cloud\`）

#### 5.1.1 数据存储（单文件 SQLite + 用户独立文件目录 + 公共示例目录）
使用标准库 `sqlite3`（开启 `PRAGMA journal_mode=WAL` 与 `PRAGMA foreign_keys=ON`）存放于 `${DATA_DIR}/cloud.db`，大文件按用户隔离存放于 `${DATA_DIR}/users/<user_id>/`，公共只读示例音频独立存放于 `${DATA_DIR}/shared_demo/`（由 `install.sh` 从仓库 `cloud/demo/` 同步，仅存一份）：

- `users` 表：
  - `id` (TEXT PK, UUID)
  - `username` (TEXT UNIQUE COLLATE NOCASE, 3–32 位字母/数字/下划线/连字符)
  - `display_name` (TEXT)
  - `password_hash` (TEXT, 格式 `scrypt$<salt_b64>$<hash_b64>`)
  - `role` (TEXT, `user` / `admin`)
  - `storage_quota_bytes` (INTEGER；普通用户默认 `300 MB`，管理员默认 `5 GiB`)
  - `max_backups` (INTEGER；普通用户默认 `3`，管理员默认 `10`)
  - `created_at` (TEXT ISO-8601 UTC)
- `sessions` 表：
  - `token_hash` (TEXT PK, SHA-256 hex)
  - `user_id` (TEXT FK -> `users.id` ON DELETE CASCADE)
  - `device_name` (TEXT)
  - `created_at` (TEXT), `expires_at` (TEXT, 默认 30 天), `last_seen_at` (TEXT), `revoked_at` (TEXT NULL)
- `user_articles` 表（与桌面端 `ReadingArticles` 字段对齐）：
  - 主键 `(user_id, id)`
  - 字段：`title`, `content`, `source_type` (`manual` / `url` / `rss` / `file` / `sample`), `source_name`, `author`, `published_at`, `summary`, `site_name`, `word_count`, `difficulty`, `folder`, `tags`, `created_at`, `updated_at`, `deleted_at`
- `user_reading_progress` 表（与 `ReadingProgressRows` 对齐）：
  - 主键 `(user_id, article_id)`
  - 字段：`paragraph_index`, `percent`, `updated_at`, `completed_at`
- `user_annotations` 表（与 `ReadingAnnotations` 对齐）：
  - 主键 `(user_id, id)`
  - 字段：`article_id`, `paragraph_index`, `kind`, `selected_text`, `note`, `meaning`, `color`, `start_offset`, `end_offset`, `created_at`, `updated_at`, `deleted_at`
- `user_saved_words` 表（与 `ReadingSavedWords` 对齐）：
  - 主键 `(user_id, id)`
  - 字段：`article_id`, `source_type` (`reading` / `listening`), `source_id`, `source_title`, `word_id`, `lemma`, `definition`, `pronunciation`, `context_meaning`, `note`, `sentence`, `sentence_translation`, `paragraph_index`, `created_at`, `updated_at`, `deleted_at`
- `user_ai_cache` 表（只读下发给手机端展示电脑端已有解析）：
  - 主键 `(user_id, key)`；字段：`kind`, `content`, `created_at`
- `user_episodes` 表：
  - 主键 `(user_id, episode_id)`
  - 字段：`series`, `title`, `duration`, `sentence_count`, `audio_filename`, `audio_size_bytes`, `audio_sha256`, `pushed_at`, `updated_at`, `deleted_at`
  - 磁盘路径：`${DATA_DIR}/users/<user_id>/episodes/<episode_id>/`（含 `meta.json`、`subtitles.json`、`audio.<ext>`）
- `user_listening_progress` 表（与 `EpisodeProgress` 对齐，同时支持个人剧集与公共示例剧集 ID）：
  - 主键 `(user_id, episode_id)`
  - 字段：`position_ms`, `duration_ms`, `active_sentence_index`, `total_sentences`, `max_reached_index`, `starred_indices_json`, `listened_seconds`, `completed`, `last_studied_at`, `updated_at`
- 用户全量备份目录：`${DATA_DIR}/users/<user_id>/backups/`（原子写入，上传前先按 `max_backups` 与配额裁剪旧历史备份再校验配额）。

#### 5.1.2 认证、注册示例初始化、配额保护与旧数据迁移
- **注册（`POST /api/auth/register`）**：
  - 入参：`username`, `password`（6–128 位）, `displayName`（可选）, `inviteCode`（可选）, `deviceName`（可选）。
  - **新账号默认示例内容（用户确认）**：
    - 注册事务内自动向该用户的 `user_articles` 写入 **1 篇精选英文示例文章**（取自仓库内置示例 `science-sleep` 或同级精选短文，`source_type="sample"`，用户可自由阅读、查词、标注或删除）。
    - **1 段公共只读示例精听音频**（`episode_id="demo-welcome"`，带清晰英语朗读音频与精准双语时间戳字幕，随仓库 `cloud/demo/demo-welcome/` 打包部署到 `${DATA_DIR}/shared_demo/`）：所有登录用户在 `GET /api/episodes` 中自动可见（带 `isDemo: true` 标记），**不计入任何用户的存储配额**，禁止通过 `DELETE /api/episodes/demo-welcome` 物理删除，但每个用户的播放进度与难句星标仍独立存在自己的 `user_listening_progress` 表中。
  - **开放注册与磁盘防刷保护（工程默认决策）**：
    - `ENGLISH_LEARN_CLOUD_ALLOW_REGISTER=true`（默认开放注册）。
    - `ENGLISH_LEARN_CLOUD_INVITE_CODE=`（默认空=无需邀请码；需要限制时填入即可）。
    - `ENGLISH_LEARN_CLOUD_MAX_USERS=50`（默认最多 50 个注册账号，防止开放注册被脚本刷爆）。
    - `ENGLISH_LEARN_CLOUD_MIN_FREE_DISK_MB=3072`（系统盘可用空间低于 3 GiB 时拒绝新备份/新音频上传）。
    - `ENGLISH_LEARN_CLOUD_ADMIN_USERS=`（逗号分隔管理员用户名，默认配额 `5 GiB`、保留 `10` 份滚动备份；普通用户默认配额 `300 MB`、保留 `3` 份滚动备份，全量备份计入配额并在写入前自动裁剪旧历史备份以腾出空间）。
    - 限流：同 IP 每小时最多 10 次注册尝试；登录每 5 分钟最多 10 次失败 -> `429`。
  - 返回：`{ user, accessToken, expiresAt }`，同时设置浏览器 `HttpOnly` Cookie。
- **登录（`POST /api/auth/login`）**、**退出（`POST /api/auth/logout`）**、**当前用户（`GET /api/auth/me`）**、**修改密码（`POST /api/auth/change-password`）**（改密后吊销该用户其他设备会话，重新签发当前会话）。
- **公开健康检查（`GET /api/health`）**：返回 `{ status: "ok", version: "2.0.0", allowRegister: bool, inviteCodeRequired: bool }`。
- **旧版 v1 数据迁移（工程默认决策）**：
  - 升级到 v2 后**立即停用**单一随机 Token 匿名登录，且**严禁**开放注册的第一个账号自动认领旧目录数据（防止公网被抢占）。
  - 提供独立管理员 CLI 脚本 `cloud/deploy/migrate_v1.py --username <目标账号> [--grant-admin]`：用户先正常注册自己的账号，若需要把旧版 `${DATA_DIR}/backups/` 与 `${DATA_DIR}/episodes/` 迁入名下，在 Workbench 终端显式运行该脚本即可安全迁移并自动将该账号设为管理员配额。
  - 网页版前端（`cloud/static/`）同步改为账号密码登录/注册页面，继续作为备用 Web 入口保留。

#### 5.1.3 双向合并同步协议（核心防覆盖设计）
- **`POST /api/sync/reading`**（移动端与桌面端共用）：
  - 请求体：`{ since, articles, progress, annotations, savedWords, aiCache }`。
  - 服务端合并规则（事务内原子执行）：
    - `articles` / `annotations` / `savedWords`：按 `(user_id, id)` 比较 `updated_at`（ISO-8601 UTC），采用 **Last-Write-Wins（LWW）**；软删除通过 `deleted_at` 传递墓碑，避免已删条目被旧端复活。
    - `progress`：按 `(user_id, article_id)` 比较 `updated_at` 保留较新记录；若任一方 `completed_at != null` 则保留已完成时间。
    - `aiCache`：按 `(user_id, key)` 合并写入（保留较新）。
  - 响应体：返回该用户在 `since` 之后（或 `since=null` 时全量）发生变化的规范记录集合 + `serverTime`。
- **`POST /api/sync/listening`**（听力进度双向合并）：
  - 请求体：`{ since, progress: [ { episodeId, positionMs, durationMs, activeSentenceIndex, totalSentences, maxReachedIndex, starredIndices, listenedSeconds, completed, lastStudiedAt, updatedAt } ] }`。
  - 合并规则：按 `updatedAt` 较新者更新播放位置，`maxReachedIndex` 与 `listenedSeconds` 取较大值，`completed` 取逻辑或，返回变更进度 + `serverTime`。
- **与桌面全量备份（`POST /api/backup`）的联动**：
  - 上传 `backup.zip` 时，先按用户 `max_backups` 与配额裁剪旧历史备份再校验磁盘与用户配额，保存该用户专属备份，同时将其中的 `reading.json` 与 `state/listening_progress.json` 以 **LWW 合并**到结构化表中（绝不清空手机端新增数据）。

#### 5.1.4 精听剧集接口（多用户隔离 + 公共示例 + 缓存友好）
- `GET /api/episodes`：返回当前用户未删除剧集 + 公共只读示例剧集（`isDemo: true`），附 `audioSha256`、`audioSizeBytes` 与最新进度摘要。
- `POST /api/episodes/{episode_id}`：上传个人剧集音频 + 字幕 + 元数据（禁止覆写 `demo-*` 保留前缀；校验单集上限、用户配额与全局磁盘水位；计算 `audioSha256`）。
- `GET /api/episodes/{episode_id}`：返回详情与完整字幕数组（支持用户个人剧集及公共 `demo-*` 剧集）。
- `GET /api/episodes/{episode_id}/audio`：支持 HTTP `Range`（`206`/`416`）与 `ETag`（基于 `audioSha256`），便于手机端整集下载缓存与断点续传。
- `DELETE /api/episodes/{episode_id}`：仅允许删除当前用户的个人剧集（尝试删除 `demo-*` 返回 `403`）。

---

### 5.2 安卓原生 App 设计（`d:\English-learn\app\mobile\`）

#### 5.2.1 工程结构、依赖与后台音频架构
- 独立 Flutter 工程位于 `d:\English-learn\app\mobile\`，仅启用 Android 平台（`applicationId: com.englishlearn.mobile`，应用名 `English Learn`），复用仓库品牌图标 `assets/brand/app_mark.png`。
- 离线词典资源：复用项目现成的 `offline_dict.sqlite.gz`（约 10.2 MB）作为 Flutter asset 打入 APK；首次启动在后台 Isolate 解压至应用私有目录，后续全部离线毫秒级查询。
- 核心依赖（全部原生支持 Android，零桌面依赖）：
  - `just_audio` + `audio_service` + `audio_session`（**支持真正的安卓息屏/切后台播放、锁屏与通知栏媒体控制（播放/暂停/上一句/下一句）、耳机线控与来电音频焦点中断**）
  - `sqflite` + `path_provider` + `path`（按用户隔离的本地数据库与音频缓存目录）
  - `flutter_secure_storage`（Android Keystore 存储 `accessToken`）
  - `html`（手机本地网页文章抓取与正文提取，复刻桌面端 `ArticleFetchService` 逻辑）
  - `provider`（状态管理）+ `uuid` + `crypto`
- **Android 后台播放配置要求（用户选定 2A）**：
  - `MainActivity` 继承 `AudioServiceActivity`（或使用 `AudioServiceFragmentActivity`）。
  - `AndroidManifest.xml` 声明 `INTERNET`、`WAKE_LOCK`、`FOREGROUND_SERVICE`、`FOREGROUND_SERVICE_MEDIA_PLAYBACK`、`POST_NOTIFICATIONS` 权限及 `AudioService` / `MediaButtonReceiver` 组件，并配置 `usesCleartextTraffic="true"`。
  - 全局单例 `ListeningAudioHandler`（继承 `BaseAudioHandler`）管理唯一 `AudioPlayer`，切换页面或锁屏不中断播放；点击通知栏「上一句 / 下一句」对应跳转到上/下一条字幕并同步更新当前句状态。
  - Android 13+ 首次播放时以友好方式请求通知权限，确保锁屏和通知栏媒体卡片正常显示。

#### 5.2.2 本地离线优先存储与多账号隔离（工程默认决策）
- **按用户隔离本地数据库**：每个登录用户使用独立数据库 `mobile_local_<userId>.db`；退出登录时仅清除当前登录态 Token，不破坏该用户本地数据库；切换其他账号登录时自动切换到对应 `mobile_local_<otherUserId>.db`，彻底杜绝多账号串号泄露与离线数据误删。
- **音频本地缓存策略**：
  - 缓存路径：`<appCacheDir>/episodes/<episodeId>_<sha256前8位>.<ext>`（内容寻址，同一音频不重复下载）。
  - 进入播放页时：若本地缓存文件已存在且校验匹配，直接离线播放（**零阿里云流量**）；否则流式下载到本地缓存文件并显示进度条后播放（同时提供「提前缓存」按钮）。
  - 「我的」页面展示已占缓存 MB 数，支持一键清理本地音频缓存（不删除云端剧集）。

#### 5.2.3 手机端阅读网址导入（工程默认决策：纯本地抓取）
- 在安卓 App 内直接发起 HTTP 请求并用 `package:html` 提取文章标题、作者、站点名与干净正文段落（复用桌面端 `ArticleFetchService` 思路）：
  - **走手机自身网络/VPN**：能正常抓取 BBC、Wikipedia、Medium 等海外英文网站（不受北京阿里云服务器网络限制）。
  - **零阿里云抓取流量**：抓完后经用户预览确认，再作为干净文本随阅读同步上传。
  - **零服务端 SSRF 攻击面**：后端无需暴露代抓任意 URL 的代理接口。

#### 5.2.4 界面与交互流（4 个主 Tab + 认证流）

```
[未登录]
  LoginScreen（账号 + 密码登录 | 折叠的服务器地址默认 http://47.93.63.138:8765）
     ↕ 切换
  RegisterScreen（账号、昵称、密码、确认密码；按 /api/health 返回决定是否展示邀请码）

[已登录 - BottomNavigationBar 4 个 Tab]
  1. 听力 (ListeningTab)
     ├─ 剧集列表（系列标签、公共示例角标、时长、句数、进度条、已缓存角标、下拉刷新）
     ├─ 底部悬浮迷你播放条（切到阅读/生词 Tab 时仍可后台听音频并快速暂停或返回播放页）
     └─ ListeningPlayerScreen
          ├─ 顶部：标题、模式切换（双语 / 纯英 / 盲听）、仅看难句开关、删除个人剧集（示例剧集隐藏删除）
          ├─ 中部：同步高亮双语字幕列表（点击句子跳转、点击英文词查离线词典并收藏、右侧星标难句）
          └─ 底部控制条：进度条、上一句 / 播放暂停 / 下一句、单句循环开关、倍速选择
  2. 阅读 (ReadingTab)
     ├─ 文章列表（搜索框、来源筛选、阅读进度百分比、下拉刷新同步）
     ├─ 悬浮按钮「+ 导入文章」-> 底部弹窗（Tab1 粘贴英文文本 / Tab2 粘贴网址本地抓取并预览确认）
     └─ ArticleReaderScreen
          ├─ 顶部：标题、字号/主题（浅色/米黄护眼/深色）、AI 笔记抽屉（若有电脑同步的缓存）
          ├─ 正文：清晰分段排版，自动追踪阅读段落与进度
          │    ├─ 点击任意英文词 -> 底部查词弹层（离线词典：音标、考纲标签、释义、词形、例句 + 一键加入生词本）
          │    └─ 长按段落/句子 -> 高亮标注 & 记个人笔记
          └─ 底部：阅读进度条 +「标记已读」按钮
  3. 生词 (VocabTab)
     ├─ 搜索 + 来源筛选（全部 / 阅读 / 听力）
     ├─ 列表模式 / 闪卡复习模式（点击翻转显示释义与语境原句）
     └─ 支持编辑笔记与删除（软删除同步回云端）
  4. 我的 (ProfileTab)
     ├─ 用户头像卡片（昵称 / @username / 服务器地址）
     ├─ 学习概览（文章数、生词数、精听剧集数、已用云端配额）
     ├─ 「立即双向同步」按钮 + 上次同步时间
     ├─ 音频缓存管理（显示占用大小 + 清理缓存）
     └─ 修改密码 / 退出登录
```

---

### 5.3 Windows 桌面端适配（`d:\English-learn\app\lib\`）

保持桌面端现有 UI 布局与所有本地功能不变，仅升级云端同步模块（`CloudSyncStore`、`CloudSyncService`、`CloudSyncCard`、`StudyScreen`）：
1. **账号 + 密码登录与注册**：
   - `CloudSyncCard` 升级为服务器地址 + **账号 + 密码登录**（并支持切换小表单直接注册新账号）；登录成功后展示当前账号（`@username`）与退出登录按钮。
   - `SecretStore` 仅保存登录签发的 `accessToken`，`cloud_sync.json` 保存 `serverUrl`、`userId`、`username`、`displayName`、`boundUserId`、`lastSyncAt`、`lastBackupAt`。
2. **账号归属保护（工程默认决策）**：
   - `cloud_sync.json` 记录上次与本地库同步的 `boundUserId`。若在桌面端切换登录为不同账号，执行双向同步或上传备份前弹窗提示用户确认（防止把原账号的本地书架/生词误并入他人账号）。
3. **新增「双向同步（阅读与听力）」按钮**：
   - 调用 `POST /api/sync/reading` 与 `POST /api/sync/listening`，将桌面端 `ReadingRepository` 的文章/进度/标注/生词/AI 缓存与 `ListeningProgressService` 的精听进度与云端合并，并把手机端新增文章、生词、标注与进度写回桌面端本地数据库。
4. **「从云端恢复全量备份」保护手机新增数据（工程默认决策）**：
   - 恢复 `backup.zip`（还原 `practice.json`、`check_ins.json` 与偏好设置）后，自动用空白游标拉取云端最新 SQLite 阅读与听力状态进行合并，确保不会回滚丢失备份之后手机端新增的文章/生词，也不会误生成删除墓碑。
5. 保留精听页右上角「推送手机」，直接推送到当前已登录账号的云端空间。

---

## 6. 留给实施者的自主决策空间（Left to the Builder）

以下细节可由实施者在实现与测试阶段自行决定，无需反复确认：
- `app/mobile/` 内部目录分层、Widget 拆分与动画过渡细节。
- SQLite 索引命名、HTTP 超时/重试退避参数、以及离线词典首次解压进度提示文案。
- 桌面端记录本地删除生词/标注墓碑的具体持久化方式（轻量 JSON 墓碑文件或 Drift 字段迁移）。
- 公共只读示例音频 `cloud/demo/demo-welcome/` 的文本内容与合成/录制方式（要求自然清晰英语朗读、时长 20–40 秒、带精准双语时间戳字幕）。
- 网页端 `cloud/static/` 适配账号密码登录/注册的最小改动形式。
- 单元测试、API 集成测试与 Widget 测试的文件组织方式（要求后端认证/隔离/配额/合并、移动端离线词典/网址抓取/本地库/同步逻辑及桌面端同步均有自动化测试覆盖）。

---

## 7. 交付与验收标准

1. **云端服务**：
   - pytest 覆盖注册、示例初始化、登录、限流、人数上限与配额、跨用户隔离、双向 LWW 合并、公共只读示例保护与音频 Range/ETag 下载，全部通过。
   - 推送后可在阿里云 ECS 一键运行 `install.sh` 平滑升级，内存占用保持轻量。
2. **安卓 App**：
   - `flutter analyze` 与单元测试/组件测试全部通过。
   - 使用持久 Release Keystore 在本机成功编译 `app-release.apk`，可直接传到用户安卓手机安装使用并支持后续原地升级。
   - 完整跑通：手机注册新号即见 1 篇示例文章 + 1 段示例精听音频 -> 息屏/后台播放 + 锁屏通知栏控制 -> 粘贴文本与网址本地抓取导入阅读 -> 离线点词查词收藏生词 -> 电脑端同一账号登录并双向同步互通。
3. **Windows 桌面端**：
   - 现有测试与新增同步测试全部通过，可重新构建并同步至 `BiliSub Studio`。
