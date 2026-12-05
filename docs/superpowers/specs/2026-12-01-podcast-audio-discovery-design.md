# 听力精听内置音频发现与分集选择设计方案

- **日期**：2026-12-01
- **状态**：已确认
- **涉及项目**：
  - Python 后端管线：`D:\BiliSub`
  - Flutter 桌面端：`D:\English-learn\app`

---

## 1. 背景与目标（Intent & Why）

尽管上一轮已为「听力精听」补齐了多平台链接识别、代理与 Cookie 配置及本地文件导入，但用户在实际获取英语听力素材时依然痛点明显：
1. **外部视频平台抓取阻力大**：Windows 新版 Chrome/Edge 的 Cookie 加密保护迫使用户手动导出 `cookies.txt`，YouTube 仍会频繁轮换失效并触发人机校验，抖音网页端反爬（HTTP 403）导致链接经常无法直接提取。
2. **外部网页零散且不统一**：用户想找一篇合适的英文听力，需要在浏览器里辗转不同网站、忍受广告与各异的排版，再复制链接切回软件，流程割裂。
3. **多集链接缺乏前置选集体验**：粘贴多集视频（如 B 站多 P 合集）或播客频道链接时，容易直接默认生成第 1 集，缺少在正式转写前明确挑选“生成第几集”的交互。

本次升级的目标是：
- 在「听力精听」内直接提供一个**统一、清爽的内置音频发现与挑选界面**，后台拉取公开稳定的外部英文音频源（播客 RSS、iTunes 公开目录、BBC / VOA / TED / NPR 等），将原本复杂、不统一的外部网页整理成一致的「挑节目 → 看简介/时长 → 在线试听 → 一键生成精听」体验，**免 Cookie、免反爬、不走 `yt-dlp`**；
- 在正式开始转写生成前，对**包含多集的来源**增加统一的「选择生成第几集」步骤；如果来源**只有 1 集**则不再询问，直接进入原有 5 步本地生成流程。

---

## 2. 方案对比与选型（Approaches）

讨论阶段先评估了音频获取的大方向（内置公开音频库、浏览器伴侣插件、Windows 系统声音内录、手机局域网快传），用户选定了**内置公开音频库**；随后针对「软件内访问外部链接并整理成统一挑选界面」评估了 3 种落地路线：

### 方式一：统一「播客 / RSS 音频馆」+ 全网搜索 + 外部链接自动整理（已选定）
- **做法**：内置分类精选英文播客目录，接入免费的 Apple/iTunes Podcast Search 公开接口实现全网英文播客搜索，同时支持粘贴任意 RSS 链接或 Apple Podcasts 网页链接自动解析成统一的单集列表，支持收藏订阅、在线试听与纯音频直链下载。
- **取舍**：免 Cookie、零反爬、界面 100% 干净统一、不随网页改版失效，下载跳过 `yt-dlp` 直接走 HTTP 音频直链；覆盖所有提供公开播客/RSS 音频直链的外部来源，但不负责爬取无 RSS 的强反爬视频站（抖音/YouTube 继续由「链接 / 本地导入」兜底）。

### 方式二：方式一 + 少数非 RSS 英语网站的专用网页适配器（暂不采用）
- **做法**：在方式一基础上，针对没有标准 RSS 的特定英语网站编写专用 HTML 解析器抓取音频和文稿。
- **取舍**：可多覆盖少量非播客网页，但每个站点解析器都会随对方改版而坏掉，维护成本高；保留未来按需扩展空间，本期不做。

### 方式三：软件内置 WebView 浏览器 + 底部音频嗅探条（暂不采用）
- **做法**：在桌面端嵌入 Windows WebView2 浏览外部网站，底部悬浮捕获媒体流。
- **取舍**：用户看到的依然是原本复杂、不统一的外部网页，违背“整理成统一挑选界面”的初衷，且原生 WebView2 会增加包体并给现有的自定义无边框窗口缩放/渲染带来 HWND 叠层风险。

**选型结论**：用户已确认采用**方式一**；生成机制维持**单任务顺序执行**（其他生成过程不变），并在正式生成前增加**多集选集确认（单集不询问）**。

---

## 3. 目标、非目标与红线（Goals / Non-Goals / Anti-Goals）

### Goals
1. **统一音频发现与单集挑选界面**：「听力精听」页提供「发现音频」（默认打开）与「链接 / 本地导入」双 Tab。发现页展示分类精选节目与「我的订阅」，点击任意节目进入统一的单集列表（标题、日期、时长、简介、在线试听、一键生成精听）。
2. **全网搜索与外部链接自动整理**：搜索框同时支持：
   - 英文关键词搜索全网播客（iTunes Podcast Search API，免 API Key）；
   - 直接粘贴 RSS / Atom 订阅链接或 Apple Podcasts 网页链接（`podcasts.apple.com/.../id<数字>`），自动解析并整理进同一套单集挑选界面，支持一键订阅/取消订阅；
   - 直接粘贴单个音频直链（`.mp3` / `.m4a` 等），因只有 1 集，直接进入生成不额外询问。
3. **在线试听与已生成去重**：
   - 单集列表支持点击「试听」，在页面底部浮出轻量试听条（播放/暂停、进度条、快退/快进 10 秒、关闭），直接复用项目已有 `media_kit`；
   - 本地 `output/` 中已生成过的单集（通过 `meta.json` 中的来源 URL 或 `guid` 匹配），按钮自动显示「已生成 · 去精听」，点击直达 `StudyScreen`，避免重复下载与转写。
4. **纯音频直链快速下载管线**：播客单集点击「生成精听」后，通过 `D:\BiliSub` 新增的直链下载路径直接流式下载音频（跳过 `yt-dlp` 与 Cookie），自动按 `<播客名>/<单集名>` 归类并无缝接入现有的 Whisper 转写 → 切句 → 翻译 → 渲染流程。
5. **正式生成前多集选择（单集不询问）**：
   - 在「链接 / 本地导入」粘贴网络链接点击「开始生成」时（且用户未在手动分 P 框中显式指定集数）：先快速探测分集列表；**若仅 1 集**（普通单集视频、单音频直链、本地文件），**不弹出询问，直接进入原有 5 步生成**；**若有多集**（如 B 站多 P 视频、播客 RSS 链接、多集播放列表），弹出「选择要生成的分集」弹窗（显示第 N 集、标题、时长、筛选框），用户选定后再正式启动生成。
   - 在「发现音频」中打开/导入外部链接时，若解析出的单集列表只有 1 集，同样跳过选集直接进入生成；若多于 1 集，进入统一单集挑选界面供用户选择。
6. **网络与代理配置零重复**：所有 RSS 拉取、iTunes 搜索、分集探测与直链下载统一复用 `D:\BiliSub\config.json` 中的 `download` 代理设置（`system` / `custom` / `none` 及国内直连规则），无需用户重新配置。

### Non-Goals
- 不做多集后台排队批量生成（用户已明确保持单任务生成流程不变）。
- 不做抖音/YouTube 网页剥壳浏览或绕过付费墙/DRM。
- 不做全量音频本地离线缓存管理（仅在用户点「生成精听」时下载音频落盘至 `output/`；「试听」走流式在线播放）。
- 不在 `pubspec.yaml` 中引入新的重型依赖（XML 解析与带代理网络请求放在 `D:\BiliSub` Python 层，复用其已安装的 `requests` + 标准库 `xml.etree.ElementTree`）。

### Anti-Goals（绝对不能破坏的底线）
- **不能破坏现有「链接 / 本地导入」与 `D:\BiliSub` CLI 兼容性**：旧的 `python main.py <url> [-p N]` 用法、`[1/5]`~`[5/5]` 日志协议、`output/<系列>/<单集>` 目录结构和现有本地精听库完全兼容。
- **不能在 Flutter 层读取或暴露代理账号密码**：代理凭据仍仅保存在 `D:\BiliSub\config.json`，网络拉取与下载统一由 Python 后端执行并做日志脱敏。
- **不能让封面图加载失败或试听失败阻断主流程**：封面图加载失败优雅回退为本地主题色占位块；试听失败仅在试听条提示，不影响点击「生成精听」。
- **试听与精听页不能同时出声**：离开「发现音频」页、进入 `StudyScreen` 或启动生成任务时，自动停止并释放试听播放器。

---

## 4. 约束条件（Constraints）

- **运行环境**：Windows 桌面端；Flutter 3 / Dart 3.14（已有 `media_kit: ^1.2.6`、`provider`、`path`、`file_selector`）；Python 环境 `D:\BiliSub\.venv\Scripts\python.exe`（已装 `requests`、`urllib3`、`certifi`、`yt-dlp 2026.11.23`、`faster-whisper`、`av`）；系统 `PATH` 已装 `ffmpeg` / `ffprobe`。
- **前后端职责划分**：
  - **Python 后端（`D:\BiliSub`）** 负责所有需要复用 `config.json` 代理策略的外部网络请求与解析：iTunes 播客搜索、RSS/Atom Feed 解析、Apple Podcasts 链接反查、多集探测（`--list-episodes`），以及直链音频下载与完整 5 步精听生成。
  - **Flutter 前端（`D:\English-learn\app`）** 负责界面呈现、本地订阅持久化（`%APPDATA%\English-learn\podcast_subscriptions.json`，与 `preferences.json` 同目录）、会话内 Feed 内存缓存（避免反复拉取）、在线试听控制（`media_kit`）及已生成剧集匹配。
- **数据契约**：Python 新增的发现/探测子命令统一向 stdout 输出单行 UTF-8 JSON（失败时返回非 0 退出码并在 stdout 输出 `[失败] 中文原因` 或 JSON `{"ok": false, "error": "..."}`），与现有 `PipelineService` 协议风格一致。

---

## 5. 详细设计

### 5.1 预置精选目录（内置在 Flutter 静态配置中）

首版内置 **11 个** RSS 公开稳定、口碑高、覆盖不同难度与时长的经典英文节目（按 4 个分类组织）：

| 分类 | 节目名 | 来源 | 难度 / 时长标签 | RSS Feed URL |
|------|--------|------|------------------|--------------|
| 英语学习 | 6 Minute English | BBC | 初中级 · 6 分钟 | `https://podcasts.files.bbci.co.uk/p02pc9tn.rss` |
| 英语学习 | The English We Speak | BBC | 初中级 · 3 分钟 | `https://podcasts.files.bbci.co.uk/p02pc9zn.rss` |
| 英语学习 | Learning English for Work | BBC | 中级 · 5 分钟 | `https://podcasts.files.bbci.co.uk/p02pc9v6.rss` |
| 英语学习 | VOA Learning English Broadcast | VOA | 初中级 · 慢速 | `https://learningenglish.voanews.com/podcast/?zoneId=1689` |
| 日常对话 | All Ears English Podcast | All Ears English | 中级 · 美音日常 | `https://feeds.megaphone.fm/allearsenglish` |
| 日常对话 | Culips Everyday English | Culips | 初中级 · 实用对话 | `https://culips.com/feed/podcast/` |
| 每日新闻 | NPR Up First | NPR | 中高级 · 12 分钟 | `https://feeds.npr.org/510318/podcast.xml` |
| 每日新闻 | Global News Podcast | BBC | 中高级 · 30 分钟 | `https://podcasts.files.bbci.co.uk/p02nq0gn.rss` |
| 每日新闻 | CNN 5 Things | CNN | 中级 · 5 分钟 | `https://feeds.megaphone.fm/WMHY2007701094` |
| 科技人文 | TED Talks Daily | TED | 中高级 · 10~20 分钟 | `https://feeds.feedburner.com/TEDTalks_audio` |
| 科技人文 | Planet Money | NPR | 中高级 · 商业故事 | `https://feeds.npr.org/510289/podcast.xml` |

> **说明（我方决策）**：上述预置清单作为只读默认种子内置在代码中，首次打开「发现音频」立即可见，不需要额外等待远程目录接口；点击任一节目卡片时才实时拉取该节目的最新单集列表。若某个预置 RSS 未来上游变更，用户也可通过搜索框搜同名节目找到最新源并订阅。

---

### 5.2 Python 后端设计（`D:\BiliSub`）

#### A. 新增模块 `core/podcast.py`
统一封装播客搜索、外部链接解析、RSS/Atom 解析与安全直链下载，全部通过 `requests.Session` 并复用 `core/fetch.py` 中的 `resolve_proxy(url, download_cfg)`：

1. **HTTP 请求公共封装 `_http_get(url, download_cfg, *, timeout=20, stream=False)`**：
   - 使用合理桌面浏览器/播客客户端 `User-Agent`（如 `BiliSubStudio/1.0 (+podcast-client)`，必要时兼容常规 UA），开启 `allow_redirects=True`。
   - 代理映射与传输层（**我方决策：零新增 Python 依赖同时完整兼容 SOCKS5**）：
     - `resolve_proxy(url, cfg)` 返回 `""`（禁用代理/国内直连）或 `None`（直连）或 `http://`/`https://` 代理时，使用 `requests.Session`（`""` 时 `trust_env = False` 显式直连；HTTP 代理传 `proxies={"http": proxy, "https": proxy}`）。
     - 当 `resolve_proxy(url, cfg)` 返回 `socks5://` / `socks5h://` 代理时（因 `.venv` 未装 `PySocks`），自动改走 `D:\BiliSub\.venv` 内置 `yt_dlp.YoutubeDL({'proxy': proxy, 'quiet': True, 'no_warnings': True, 'socket_timeout': timeout}).urlopen(Request(url, headers=...))` 进行请求与分块流式读取（原生复用 `yt_dlp.socks`，无需改动 `.venv` 依赖）。
   - 错误统一经 `format_fetch_error()` 翻译为清晰中文（并脱敏代理凭据）。
2. **全网搜索 `search_podcasts(query: str, download_cfg: dict, limit: int = 20) -> list[dict]`**：
   - 请求 `https://itunes.apple.com/search?media=podcast&entity=podcast&limit={limit}&term={quote(query)}`（不锁区，优先匹配英文播客）。
   - 过滤掉缺少 `feedUrl` 的条目，返回规范化结构：`title`, `author`, `feed_url`, `artwork_url`, `genre`, `track_count`。
3. **外部链接识别与解析 `resolve_podcast_input(raw: str, download_cfg: dict) -> dict`**：
   - **Apple Podcasts 网页链接**（如 `https://podcasts.apple.com/.../id123456789`）：提取数字 `id` → 调用 `https://itunes.apple.com/lookup?id={id}` 拿到 `feedUrl` → 转交 `fetch_feed()`。
   - **单个纯音频直链**（URL 路径以 `.mp3`/`.m4a`/`.aac`/`.ogg`/`.opus`/`.wav`/`.flac` 结尾，或 `HEAD` 返回 `Content-Type: audio/*`）：返回 `kind = "single_audio"` 及单条 episode 结构（调用方据此直接开始生成，不再询问选集）。
   - **RSS / Atom 链接**：直接调用 `fetch_feed(url, download_cfg)`。
4. **RSS / Atom 解析 `fetch_feed(feed_url: str, download_cfg: dict, limit: int = 80) -> dict`**：
   - 使用 Python 标准库 `xml.etree.ElementTree` 解析 RSS 2.0（`<channel>/<item>`）与 Atom（`<feed>/<entry>`），兼容 `http://www.itunes.com/dtds/podcast-1.0.dtd` 命名空间。
   - 提取节目信息：`title`, `author`, `description`（清洗 HTML 标签）, `artwork_url`, `feed_url`。
   - 提取单集列表（仅保留含有效音频 `<enclosure url="..." type="audio/...">` 或音频链接扩展名的条目，最多返回最新 `limit` 集，按发布时间倒序并附带序号 `index` 1..N）：
     - `index`（1-based 显示序号）
     - `guid`（`<guid>`，缺失时回退 `audio_url`）
     - `title`
     - `audio_url`
     - `published_at`（ISO `YYYY-MM-DD` 规范化日期，解析失败保留空串）
     - `duration_seconds`（解析 `HH:MM:SS` / `MM:SS` / 纯秒数，未知时为 `0`）
     - `summary`（清洗 HTML 标签并截断至 240 字符）
5. **纯音频直链流式下载 `download_direct_audio(audio_url, out_dir, meta, download_cfg)`**：
   - 先检查 `out_dir` 是否已有完备的 `audio.*` 且 `meta.json` 匹配（`url` 或 `guid` 一致），命中则直接复用跳过下载。
   - 流式下载至 `audio.<ext>.part`（根据 URL 扩展名与响应 `Content-Type` 映射扩展名，未知默认 `.mp3`），完成后原子重命名为 `audio.<ext>`；下载中途失败或取消自动清理 `.part` 临时文件。
   - 调用现有 `fetch._probe_media_streams()` 获取真实时长并校验包含音轨，调用 `fetch.ensure_audio_file()` 确保目录内为轻量纯音频，最后写入 `meta.json`（含 `source_type: "podcast"`, `platform: "播客"`, `series`, `title`, `duration`, `url`, `feed_url`, `guid`）。

#### B. 多集探测命令 `--list-episodes`（`core/fetch.py` + `core/podcast.py` + `main.py`）
在 `main.py` 中新增三个轻量只读子命令（均打印单行 UTF-8 JSON 到 stdout 并退出，不触发转写）：
- `python main.py --podcast-search "<query>"` → 搜索全网播客
- `python main.py --podcast-feed "<url>"` → 解析播客 RSS / Apple Podcasts 链接 / 单音频直链
- `python main.py --list-episodes "<url>"` → **正式生成前统一分集探测**

`list_episodes(raw_input, download_cfg)` 的解析顺序（设计为快速、不下载媒体，超时 20 秒）：
1. **本地文件**：返回 `kind: "local"`, `episodes: [1 条]`（单集，不询问）。
2. **RSS / Atom / Apple Podcasts / 纯音频直链**：先判定链接特征（如 `podcasts.apple.com`、`.rss`/`.xml`/`/feed` 或 `Content-Type` 为 XML/audio）；若为播客 Feed 返回其单集列表（`kind: "podcast"`），若为单音频直链返回 1 条（`kind: "direct_audio"`）。
3. **B 站链接**（含 `b23.tv` 展开后的 `BV...`）：
   - 请求公开分 P 列表接口 `https://api.bilibili.com/x/player/pagelist?bvid={bvid}`（受国内直连规则控制）或 `yt-dlp` 元信息：
   - 若 `len(pages) <= 1`：返回 `episodes` 长度 1；
   - 若 `len(pages) > 1`：返回所有分 P（`index: 1..N`, `title: part`, `duration_seconds`, `url: https://www.bilibili.com/video/{bvid}?p={i}`, `page: i`），并附带 `default_index`（若原 URL 带 `?p=k` 则为 `k`，否则 `1`）。
4. **其他网络链接**（YouTube 播放列表 / 常规视频等）：
   - 用 `yt-dlp` 以 `extract_flat: "in_playlist"`、`noplaylist: False` 仅当 URL 明显含播放列表参数（如 `list=`）时探测条目；普通单视频链接直接返回 `episodes` 长度 1（避免对普通单集额外增加一次完整 `yt-dlp` 探测耗时！）。
   - 若探测阶段报明确的代理/Cookie/网络错，直接返回 `{"ok": false, "error": "<中文错误>"}`；若站点不支持列表探测，返回 `{"ok": true, "episodes": []}` 交由前端直接走原有正式生成流程，绝不阻塞用户。

#### C. `main.py` 生成参数扩展
保持现有参数完全兼容，新增可选参数供「发现音频」直链生成调用：
- `--direct-audio`：显式告知后端输入 URL 为纯音频直链，走 `download_direct_audio()`，完全跳过 `yt-dlp`。
- `--title TITLE`：指定单集显示标题与目录名（覆盖从 URL 文件名猜标题）。
- `--series SERIES`（已存在）：指定归类系列名（播客节目名），输出至 `output/<播客名>/<单集名>`。
- `--feed-url URL`、`--guid GUID`：写入 `meta.json`，用于前端「已生成 · 去精听」精准匹配。

步骤日志完全保持 `[1/5]` ~ `[5/5]` 格式不变：
- `[1/5] 读取播客单集信息 ...`
- `[2/5] 下载音频 ...`（带文件大小回显）
- `[3/5]` ~ `[5/5]` 与现有完全一致。

---

### 5.3 Flutter 前端设计（`D:\English-learn\app`）

#### A. 模型与持久化
1. **`lib/models.dart` 扩展**：
   - `Episode` 新增可选字段：`String? sourceUrl`, `String? sourceGuid`（`LibraryService._build()` 顺带轻量读取 `meta.json` 填充，文件不存在或格式异常时为 `null`，完全向后兼容）。
2. **新增 `lib/podcast/podcast_models.dart`**（不可变数据模型）：
   - `PodcastCategory`（`all`, `subscribed`, `learning`, `news`, `techCulture`, `daily`）
   - `PodcastShow`（`id`, `title`, `author`, `feedUrl`, `artworkUrl`, `category`, `levelTag`, `description`, `isCurated`）
   - `PodcastEpisode`（`index`, `guid`, `title`, `audioUrl`, `publishedAt`, `durationSeconds`, `summary`, `showTitle`, `feedUrl`）
   - `ProbeEpisodeItem`（`index`, `title`, `durationSeconds`, `url`, `page`, `audioUrl`, `series`, `guid`, `isDirectAudio`）
   - `ProbeEpisodesResult`（`showTitle`, `kind`, `defaultIndex`, `episodes`）
3. **新增 `lib/podcast/podcast_catalog.dart`**：
   - 存放 5.1 节的预置精选播客列表。
4. **新增 `lib/podcast/podcast_subscription_store.dart`**：
   - 读写 `%APPDATA%\English-learn\podcast_subscriptions.json`（风格与 `PreferencesService` 一致，支持构造注入 `baseDir` 便于测试），持久化用户收藏/订阅的 `PodcastShow` 列表。
5. **新增 `lib/podcast/podcast_service.dart`**：
   - 通过调用 `D:\BiliSub\.venv\Scripts\python.exe -u main.py --podcast-search / --podcast-feed / --list-episodes` 获取并反序列化 JSON；
   - 内置内存级 Feed 缓存（默认有效期 10 分钟，支持点击「刷新」强制重载）；
   - 提供清晰抽象接口便于单测注入假实现。
6. **新增 `lib/podcast/podcast_controller.dart`**（`ChangeNotifier`，通过 `MultiProvider` 注入或挂在 `AppState` 同级）：
   - 管理：当前选中分类、搜索词与搜索结果、已订阅列表、当前打开的节目与单集列表、加载/错误态、**在线试听播放器状态**（单个 `media_kit` `Player` 实例、当前试听单集、播放/暂停、进度、缓冲态、错误提示）。
   - 提供 `stopPreview()`：当页面切走、进入 `StudyScreen` 或启动生成任务时调用，保证不串音。
   - **在线试听代理处理（我方决策）**：当 `DownloadSettings.proxyMode == custom` 且无密码鉴权时，通过 `media_kit` 的 `NativePlayer.setProperty('http-proxy', proxyUrl)` 尝试透传代理；若流式试听仍超时或失败，在试听条展示温和提示「在线试听连接失败，可直接点「生成精听」下载到本地」，不打断主流程。

#### B. 界面改造
1. **「听力精听」页（`lib/screens/home_view.dart`）双 Tab 结构**：
   - 顶部复用「题目练习」同款轻量切换条：
     - **Tab 0：「发现音频」**（默认打开）
     - **Tab 1：「链接 / 本地导入」**（保留现有完整的 `HomeView` 引导 + `ComposerArea`）
   - 当 `AppState.phase != TaskPhase.idle`（正在生成、或刚生成完成/失败）时：
     - 如果是从「发现音频」点「生成精听」触发的，顶部或输入区直接平滑展示现有 `TaskPanel`（或在「发现音频」顶部以紧凑任务卡片/切回任务面板展示 5 步进度，完成后点「打开精听」直达学习页）。
     - **具体交互决策（我方决策）**：点击播客单集的「生成精听」后，自动展示清晰的 `TaskPanel` 进度视图（复用现有 5 步进度条 + 实时日志 + 停止/打开精听按钮），收起后无缝回到刚才浏览的播客单集页，零学习成本、不丢失浏览位置。
2. **「发现音频」主视图（`lib/podcast/presentation/podcast_discover_view.dart`）**：
   - **顶部搜索与外部链接栏**：输入框占位文案「搜索英文播客，或粘贴 RSS / Apple Podcasts 链接…」，右侧「搜索 / 解析」按钮（输入含 `http://` 或 `https://` 时按钮文案自动切换为「解析链接」）。
   - **分类筛选胶囊**：`全部` · `我的订阅` · `英语学习` · `每日新闻` · `科技人文` · `日常对话`（风格沿用 `AppColors` 浅米绿胶囊）。
   - **节目网格**：响应式 `LayoutBuilder` 网格（2~3 列自适应），每张卡片展示：圆角封面图（加载失败自动显示柔和主题色占位图）、节目名、来源/难度标签、1~2 行简介、右上/右下角「订阅 / 已订阅」轻按钮。
   - **搜索态**：输入关键词后展示全网播客搜索结果列表，点击任意卡片进入统一单集挑选页，并可直接点「订阅」收藏。
3. **统一单集挑选视图（`lib/podcast/presentation/podcast_episodes_view.dart`）**：
   - 顶部栏：`← 返回发现` + 节目封面/标题/作者/总集数 + 「订阅 / 已订阅」按钮 + 「刷新」按钮 + 单集关键词筛选框。
   - 单集列表：每行展示序号/日期、单集标题、时长标签、简介摘要（最多 2 行），右侧两个清晰按钮：
     - 「▶ 试听 / ⏸ 暂停」
     - 「✨ 生成精听」（若在 `AppState.episodes` 中匹配到已生成记录，显示绿色柔和按钮「已生成 · 去精听」，点击直接 `app.openEpisode(existing)`）
   - 底部试听条（`lib/podcast/presentation/podcast_preview_bar.dart`）：仅在试听激活时平滑滑出，含封面/标题、播放/暂停、-10s / +10s、可拖动进度条、时间显示、关闭按钮。
4. **正式生成前「选择分集」弹窗（`lib/widgets/episode_picker_dialog.dart`）**：
   - 在「链接 / 本地导入」点击「开始生成」时触发：
     - **本地文件** → 始终只有 1 个文件，不探测，直接开始生成。
     - **B 站 `?p=k` 与分 P 框联动规则（我方决策）**：保留现有粘贴 `?p=k` 自动回填 `第 k 集` 的体验（兼容已有 `composer_test.dart`），并复用 `_ComposerState._lastAutoPage` 区分“自动回填”与“用户手动编辑”：
       - 若用户**手动修改过**分 P 框且非空（`currentPage.isNotEmpty && currentPage != _lastAutoPage`），视为用户已明确指定集数 → 跳过探测，直接生成该分集；
       - 若分 P 框为空，或仅为粘贴链接 `?p=k` 时自动回填的值（未手动修改）→ 触发轻量探测（显示「正在检测分集…」），调用 `PodcastService.listEpisodes(url)`：
     - **仅 1 集（或无多集列表）** → **不弹窗，直接开始正式生成**；
     - **多于 1 集** → 弹出「选择要生成的分集」对话框：
       - 顶部显示节目/合集标题 + 「共 N 集，请选择要生成哪一集」+ 快速筛选框（按集号或标题过滤）；
       - 列表每项为单选行：`第 N 集` 徽章 + 分集标题 + 时长（若已生成过则附带「已生成」标签）；默认选中 `defaultIndex`（例如原链接带 `?p=3` 则高亮第 3 集，否则第 1 集）；
       - 底部「取消」与「开始生成第 X 集」主按钮，确认后直接调用 `AppState.startTask(...)` 进入原有 5 步生成流程。
   - 在「发现音频」粘贴外部链接解析时，若返回 `single_audio` 或仅 1 集 Feed，同样跳过选集界面直接启动正式生成。

#### C. `AppState` & `PipelineService` 扩展
- `PipelineService.run(...)` 新增可选参数：`bool directAudio = false`, `String? title`, `String? series`, `String? feedUrl`, `String? guid`，按需拼装 `--direct-audio` / `--title` / `--series` / `--feed-url` / `--guid` 传递给 `main.py`。
- `AppState.startTask(...)` 同步支持上述可选参数，同时新增 `findGeneratedEpisode({String? sourceUrl, String? sourceGuid})` 供单集挑选页实时判断「已生成 · 去精听」。

---

## 6. 验证与测试范围（Verification）

1. **Python 单元测试（`D:\BiliSub\tests\test_podcast.py` & `test_fetch.py`）**：
   - RSS 2.0 与 Atom XML 解析（含 iTunes 命名空间时长 `HH:MM:SS`/`MM:SS`/秒数、HTML 摘要清洗、无音频 enclosure 过滤）。
   - Apple Podcasts 网页链接 ID 提取与 lookup 映射模拟。
   - `search_podcasts` JSON 过滤与代理透传验证。
   - `download_direct_audio` 端到端测试（本地 `http.server` 起临时 MP3 服务，验证流式下载、原子重命名、`meta.json` 写入 `guid`/`feed_url`/`source_type: "podcast"`、重复下载命中缓存、断流清理 `.part`）。
   - `list_episodes` 测试：本地文件返回 1 集、单集视频返回 1 集、B 站多 P 返回完整分集与 `default_index`、多集 RSS 返回全部单集、错误场景返回脱敏中文提示。
2. **Flutter 单元与组件测试（`D:\English-learn\app\test\`）**：
   - `podcast_subscription_store_test.dart`：订阅增删改查、持久化落盘、异常文件兜底。
   - `podcast_discover_view_test.dart`：默认打开「发现音频」、分类筛选、搜索切换、粘贴外部链接触发解析、封面失败优雅回退。
   - `podcast_episodes_view_test.dart`：单集列表渲染、已生成单集显示「已生成 · 去精听」并跳转、点击「生成精听」传入正确直链与元数据、单集源跳过选集直接生成。
   - `episode_picker_dialog_test.dart` & `composer_test.dart`：粘贴单集链接不弹窗直接生成；粘贴多集链接弹出分集选择框、筛选与选中第 N 集后启动生成；本地文件与手动分 P 不弹窗直接生成。
   - 运行 `flutter analyze`、`flutter test` 与 `pytest` 确保全部通过且零回归。

---

## 7. 留给实施阶段决定的细节（Left to the Builder）

- 卡片网格断点宽度、单集摘要行数截断长度与微动效时长。
- RSS 日期（RFC 2822 / ISO 8601 多种变体）的具体容错解析实现。
- 内存 Feed 缓存的淘汰上限与单集列表分页/懒渲染细节。
- 预置精选播客的默认图标颜色配色映射（保持与 `AppColors` 淡米绿体系协调）。
