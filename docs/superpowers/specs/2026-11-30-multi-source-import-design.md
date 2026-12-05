# 听力精听多来源导入与网络设置设计方案

- **日期**：2026-11-30
- **状态**：待确认
- **涉及项目**：
  - Python 后端管线：`D:\BiliSub`
  - Flutter 桌面端：`D:\English-learn\app`

---

## 1. 背景与目标（Intent & Why）

当前软件的“听力精听”模块虽然底层使用 `yt-dlp`，但输入引导、链接规范化、分P处理、目录归类与报错文案都强绑定 B 站，且缺少代理与 Cookie 配置入口，本地音视频导入按钮也只是占位。

用户高频精听来源涵盖 **抖音、YouTube、B 站**，同时希望支持 **主流媒体与新闻报道视频链接**（如 BBC、CNN、Reuters、NPR、NYTimes、Guardian、DW、Al Jazeera、TED、X/Twitter、微博、小红书等）以及 **本地音频/视频文件直接导入**；其中访问 YouTube 需要代理，抖音和部分外站需要 Cookie。

本次升级的目标是把“听力精听”的导入入口改造成稳定、低摩擦的**通用音视频导入体系**，让用户粘贴任意分享文案/链接或选择本地文件即可走完提取音频 → Whisper 转写 → 切句 → 翻译 → 精听全流程。

---

## 2. 方案对比与选型（Approaches）

在讨论阶段评估了两种方案：

### 方案 A：`yt-dlp` + `ffmpeg` 深度增强（已选定）
- **做法**：基于现有的轻量 Python 管线（`D:\BiliSub` 内置 `yt-dlp 2026.10.26`，系统已装 `ffmpeg`/`ffprobe`），补齐链接抽取与规范化（含抖音短链与 `modal_id`）、代理与浏览器/`cookies.txt` 配置、本地音视频提取音频入库、按平台/频道自动归类，以及中文排错提示。
- **取舍**：体积小、速度快、维护成本低，覆盖抖音、YouTube、B 站、绝大多数国际主流新闻站及本地音视频；缺点是极少数重度 JS 动态加载且 `yt-dlp` 未适配的冷门新闻页无法自动嗅探视频流。

### 方案 B：方案 A + Playwright 无头浏览器嗅探兜底（暂不采用）
- **做法**：在方案 A 基础上额外引入 Playwright + Chromium，当 `yt-dlp` 无法解析网页时启动无头浏览器嗅探 `.m3u8`/`.mp4` 流。
- **取舍**：对冷门新闻网站自定义播放器兼容性略高，但需要引入数百 MB 浏览器内核、抓取变慢、遇到滑块验证码/Cloudflare 仍无法自动通过，维护复杂度显著提高。

**选型结论**：用户已确认**先按方案 A 推进**。架构上保留可扩展的来源抽象，未来如确有冷门站点刚需，可在不破坏现有流程的前提下叠加兜底解析器。

---

## 3. 目标、非目标与红线（Goals / Non-Goals / Anti-Goals）

### Goals
1. **智能链接识别与规范化**：支持直接粘贴含中文说明的分享文案（抖音、B 站、小红书等），自动提取 URL；自动展开 `v.douyin.com` / `b23.tv` 短链并将抖音 `modal_id` / `iesdouyin.com/share/video/<id>` 规范为 `https://www.douyin.com/video/<id>`。
2. **代理与 Cookie 全流程生效**：在设置页提供图形化配置并持久化到 `D:\BiliSub\config.json`，同时作用于 `[1/5]` 元信息解析（`probe`）和 `[2/5]` 音频下载（`download_audio`）。
   - 代理支持「不使用 / 跟随系统 / 自定义代理」三种模式，默认启用「国内站点直连」避免挂海外代理时抖音/B 站被风控。
   - Cookie 支持「不使用 / 从浏览器读取（Edge、Chrome、Firefox、Brave）/ 导入 `cookies.txt` 文件」，解决 Windows 下新版 Chrome/Edge App-Bound Cookie 加密导致读取失败的兜底问题。
3. **本地音视频直接导入**：前端 `+` 按钮正式可用（同时支持直接在输入框粘贴本地文件路径），后端通过 `ffmpeg`/`ffprobe` 读取时长并准备轻量音频，复用原有转写、切句、翻译、HTML/SRT/手机版生成链路。
4. **合理的跨平台素材归类**：保留 B 站多P目录结构；非 B 站网络视频按「平台·频道/作者 → 视频标题」归类；本地文件归入 `本地导入/<文件名>`。
5. **清晰可操作的中文报错**：对缺代理、代理连不上、缺 Cookie/抖音风控/YouTube 人机校验、Windows 浏览器 Cookie 解密失败、DRM 加密、不支持的链接给出明确排错提示，并在失败面板提供一键跳转网络设置的按钮。
6. **界面去 B 站化**：更新首页引导、输入框占位文案、帮助弹窗；“第 X 集”仅在识别到 B 站链接时显示；任务步骤条针对本地导入将“下载”显示为“提取”。

### Non-Goals
- 不绕过 DRM 版权加密或付费墙视频（明确提示改用本地文件导入）。
- 不引入 Playwright/Chromium 无头浏览器。
- 不做多文件批量队列或播放列表整单批量下载（保持单次单集任务模型，`noplaylist: True`）。
- 不新增原生拖拽依赖包（如 `desktop_drop`）；本地导入通过现有的 `file_selector`（`+` 按钮）与输入框粘贴路径完成。

### Anti-Goals（绝对不能破坏的底线）
- **不能破坏现有素材库与配置兼容性**：已有 `D:\BiliSub\output` 下的目录结构、`config.json` 中的 `ai_models` / `whisper` / `deepseek` / `paths` / 旧版 `cookies_from_browser` 字段以及 `python main.py <url>` 命令行用法必须保持向后兼容。
- **不能把大体积视频直接拷进输出目录或塞进手机版 HTML**：本地视频或抖音/新闻下载出的 MP4/MKV 必须提取纯音轨为 `audio.m4a`，不得把原始视频原样存入精听目录。
- **不能让本地导入走网络/代理逻辑**：本地文件路径必须完全离线进入提取与转写。
- **不能在日志或 UI 中泄露代理账号密码或 Cookie 内容**。

---

## 4. 约束条件（Constraints）

- **运行环境**：Windows 桌面端；Python 环境位于 `D:\BiliSub\.venv\Scripts\python.exe`（已装 `yt-dlp 2026.10.26`、`faster-whisper`、`av`）；系统 `PATH` 已装 `ffmpeg` / `ffprobe`。
- **前后端通信协议**：Flutter 通过 `PipelineService` 启动子进程 `python.exe -u main.py ... --no-open`，通过 stdout 的 `[1/5]` ~ `[5/5]` 前缀驱动步骤进度条，通过退出码与 `[失败]` 行或 stderr 末尾提取失败信息。本次改动沿用这一通信协议，保持 `[1/5]` ~ `[5/5]` 编号不变；同时调整 `PipelineService` 的失败摘要提取优先级——优先取 stdout 中最后一条 `[失败] ` 行，再回退到 stderr 末尾，避免 `yt-dlp` 的英文 stderr 覆盖后端翻译好的中文排错提示。
- **配置共享文件**：`D:\BiliSub\config.json` 同时被 Flutter（AI 模型设置、新增的下载与网络设置）与 Python 管线读写。写入必须读全量 JSON 后仅更新自身管理的键并原子落盘，避免覆盖对方配置。

---

## 5. 详细设计

### 5.1 配置文件结构（`D:\BiliSub\config.json`）

新增 `download` 节点，并与顶层旧字段 `cookies_from_browser` 双向兼容：

```json
{
  "cookies_from_browser": "",
  "download": {
    "proxy_mode": "system",
    "proxy_url": "",
    "bypass_cn_direct": true,
    "cookie_mode": "none",
    "cookie_browser": "edge",
    "cookie_file": ""
  }
}
```

字段语义：
- `proxy_mode`：`"none"` | `"system"` | `"custom"`，默认 `"system"`（缺失时回退 `"system"`，让本机已开系统代理的用户开箱即用）。
- `proxy_url`：当 `proxy_mode == "custom"` 时生效，支持 `http://`、`https://`、`socks5://`、`socks5h://`（如 `http://127.0.0.1:7890`）。
- `bypass_cn_direct`：`bool`，默认 `true`。当目标链接域名属于国内直连列表时，强制不使用代理。
- `cookie_mode`：`"none"` | `"browser"` | `"file"`，默认 `"none"`。
- `cookie_browser`：`"edge"` | `"chrome"` | `"firefox"` | `"brave"`，默认 `"edge"`。
- `cookie_file`：Netscape 格式 `cookies.txt` 的本地绝对路径。

**向后兼容规则**：
- 读取时：若 `download` 不存在但顶层 `cookies_from_browser` 非空，自动视为 `cookie_mode = "browser"`、`cookie_browser = cookies_from_browser`。
- 写入时：Flutter 保存 `download` 时，同步把顶层 `cookies_from_browser` 设为 `cookie_mode == "browser" ? cookie_browser : ""`。

---

### 5.2 后端管线设计（`D:\BiliSub`）

#### A. 输入识别与链接规范化（`core/fetch.py`）
新增统一入口 `resolve_source(raw: str, page: int | None = None, download_cfg: dict | None = None)`：

1. **本地文件检测（最高优先级）**：
   - 去除首尾空白及 Windows「复制文件地址」自带的成对双引号/单引号。
   - 若 `Path(cleaned).is_file()` 为真，判定为本地文件来源（`kind = "local"`, `path = Path(cleaned).resolve()`）。
   - 若看起来像本地路径（如 `C:\...`、`D:/...`、`\\...`）但文件不存在，直接抛出明确错误「找不到本地文件：...」，不再交给 `yt-dlp`。
2. **分享文案 URL 提取**：
   - 使用正则从整段粘贴文案（如抖音口令、B 站分享文本）中提取首个 `https?://` 链接，并剔除尾部误粘的中文标点或括号（`，。！？；、）】》"'`）。
   - 若无 `http(s)` 链接但包含裸 B 站 BV 号（`BV[0-9A-Za-z]{10}`），沿用旧逻辑补全为 B 站链接。
3. **短链展开与平台规范化**：
   - **B 站**：匹配 `BV[0-9A-Za-z]{10}` → `https://www.bilibili.com/video/{bvid}?p={p}`；若是 `b23.tv` 短链，发 HEAD/GET 跟踪重定向（受代理/国内直连规则控制，超时 15s）拿到最终 URL，再走 BV 号规范化。
   - **抖音**：
     - 若是 `v.douyin.com` 短链，跟随重定向获取真实地址。
     - 从最终地址或原始地址中按以下顺序提取数字视频 ID（通常 15~20 位数字）：
       1. `/video/(\d+)`
       2. `/share/video/(\d+)` 或 `/note/(\d+)`
       3. 查询参数 `modal_id=(\d+)` 或 `vid=(\d+)`
     - 提取成功后统一改写为 `https://www.douyin.com/video/{video_id}`，以匹配 `yt-dlp` 的 `DouyinIE._VALID_URL`。
   - **其他站点（YouTube、BBC、CNN、NPR、Reuters、TED、X 等）**：保持原 URL 不做破坏性改写。

#### B. 代理与 Cookie 策略（`core/fetch.py`）
新增统一的 `build_ydl_opts(url, download_cfg, *, for_download=False, out_dir=None)`，供 `probe()` 和 `download_audio()` 共用：

- **国内直连域名集合**（支持主域及任意子域）：
  `bilibili.com`, `b23.tv`, `douyin.com`, `iesdouyin.com`, `xiaohongshu.com`, `xhslink.com`, `weibo.com`, `weibo.cn`, `ixigua.com`, `toutiao.com`, `youku.com`, `iqiyi.com`, `qq.com`, `163.com`, `acfun.cn`, `cctv.com`, `cntv.cn`, `thepaper.cn`, `guancha.cn`, `xinhuanet.com`, `people.com.cn`。
- **代理决策**：
  - `proxy_mode == "none"`，或（`bypass_cn_direct == True` 且目标域名命中上述国内集合）：设置 `opts["proxy"] = ""`（显式禁用环境与系统代理，走直连）。
  - `proxy_mode == "custom"` 且 `proxy_url` 非空：设置 `opts["proxy"] = proxy_url`。
  - `proxy_mode == "system"`：不强制覆盖 `proxy`（或通过 `urllib.request.getproxies()` 解析 Windows 系统代理后传入，避免子进程环境变量未带系统代理时失效）。
- **Cookie 决策**：
  - `cookie_mode == "browser"` 且 `cookie_browser` 非空：设置 `opts["cookiesfrombrowser"] = (cookie_browser,)`。
  - `cookie_mode == "file"` 且 `cookie_file` 非空：先检查文件存在性（不存在则报清晰中文错），再设置 `opts["cookiefile"] = cookie_file`。
  - `cookie_mode == "none"`：不设置 Cookie。
- **ffmpeg 联动**：
  - 自动探测 `shutil.which("ffmpeg")`，若存在则传入 `opts["ffmpeg_location"]`，确保 HLS/DASH 音视频流能够正常合并与提取。
- **网络下载后的纯音频规范化**：
  - 下载完成后检查 `audio.*` 扩展名：若下载产物是视频容器（如 `.mp4`、`.mkv`、`.mov`、`.webm`、`.avi`、`.flv`——抖音和不少新闻站默认无独立纯音轨，会下载整段视频 MP4），调用 `ffmpeg` 提取纯音轨为 `audio.m4a` 并删除临时视频文件，确保精听目录小巧且 `手机版.html` 可控。若本身已是纯音频文件（`.m4a`、`.mp3`、`.aac`、`.opus`、`.ogg`、`.wav`、`.flac`），直接使用。

#### C. 本地音视频导入（`core/fetch.py` & `main.py`）
新增 `probe_local(file_path, series=None)` 与 `prepare_local_audio(file_path, out_dir, meta)`：

- **支持格式**：
  - 纯音频：`.mp3`, `.m4a`, `.aac`, `.wav`, `.flac`, `.ogg`, `.opus`（浏览器与 `media_kit` 均原生支持）。
  - 视频及其他音视频容器：`.mp4`, `.mkv`, `.mov`, `.webm`, `.avi`, `.flv`, `.m4v`, `.ts`, `.wma`, `.amr`（统一提取音轨）。
- **时长探测**：优先调用 `ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 <path>`；失败时回退使用 `av.open(str(path))` 读取时长。若文件不含任何音频流，抛出明确中文错误「该文件不包含音轨，无法用于听力精听」。
- **音频入库策略**：
  - 纯音频扩展名且不包含视频流：直接复制到 `out_dir/audio.<ext>`（极快、无损）。
  - 视频文件或其他非 Web 音频格式：通过 `ffmpeg -y -i <src> -vn -c:a aac -b:a 128k -movflags +faststart <out_dir>/audio.m4a` 提取轻量音轨。
- **复用缓存与防覆盖**：
  - `meta.json` 记录 `source_type: "local"`、`source_path`、`source_size`、`source_mtime`、`title`、`duration`。
  - 若目标目录 `out_dir` 已存在且 `meta.json` 中的 `source_path` + `source_size` + `source_mtime` 一致，复用已有 `audio.*`；若指向不同本地文件（同名但内容不同），在目录名后追加短编号（如 ` (2)`）避免误覆盖旧素材。

#### D. 跨平台目录归类（`out_dir_for`）
目录结构保持 `output/<系列名>/<单集名>` 两层，与现有 `LibraryService` 完全兼容：

| 来源 | 系列名（父目录） | 单集名（子目录） |
|------|------------------|------------------|
| B 站（含多P） | `core_title(main)`（完全沿用旧逻辑） | `part or main`（完全沿用旧逻辑） |
| YouTube / 抖音 / 小红书 / 微博 / X 等 UGC 平台 | 若有 `channel` 或 `uploader`：`{平台} · {作者/频道}`；否则 `{平台}` | `safe_name(core_title(title, 50), 60)` |
| BBC / CNN / Reuters / NPR / NYTimes / Guardian / DW / Al Jazeera / TED 等新闻与媒体站 | 优先 `{平台}`（如 `BBC`、`CNN`、`NPR`、`TED`）；若为未映射域名则取规范主机名 | `safe_name(core_title(title, 50), 60)` |
| 本地音视频导入 | `本地导入`（CLI 支持 `--series` 覆盖） | `safe_name(file_stem, 60)`（冲突时追加序号） |

#### E. 报错翻译层（`format_fetch_error`）与脱敏
在 `main.py` 捕获解析/下载/提取异常时，先将底层英文异常转为清晰的中文说明并附带原始错误摘要（输出前统一对任意 `scheme://user:pass@host` 做脱敏，替换为 `scheme://***@host`，绝不输出 Cookie 内容）：
- Chrome/Edge Windows Cookie 解密失败（`DPAPI` / `app-bound` / `Could not copy Chrome cookie` / `Failed to decrypt`）→ 提示改用 Firefox 或导入 `cookies.txt`。
- 抖音/YouTube 需要 Cookie 或登录校验（`Fresh cookies` / `s_v_web_id` / `Sign in to confirm` / `not a bot` / `login required`）→ 提示在「设置 → 下载与网络」配置浏览器 Cookie 或 `cookies.txt`。
- 代理连接失败（`ProxyError` / `Unable to connect to proxy`）→ 提示检查代理地址和本地代理软件是否开启。
- 网络超时/拒绝连接（`timed out` / `WinError 10060` / `getaddrinfo failed` / `ConnectionResetError`）→ 提示检查网络或开启代理。
- DRM 保护（`DRM`）→ 提示受版权加密无法直接抓取，请改用本地导入。
- 链接不支持（`Unsupported URL`）→ 提示暂不支持该页面，建议复制视频原链接或下载后本地导入。

> **目录冲突处理（我方决策）**：网络视频目标目录若已存在但 `meta.json` 中的规范化 `url` 与当前不同（不同视频恰好同名），与本地导入一致在目录名后追加序号（如 ` (2)`）避免覆盖旧素材；`url` 相同时继续复用缓存。

#### F. 命令行兼容（`main.py`）
- 保持 `python main.py <source> [-p PAGE] [--skip-translate] [--phone] [--no-open] [--model MODEL]` 兼容，额外支持可选 `--series SERIES`。
- 步骤日志保持 `[1/5]` ~ `[5/5]` 格式：
  - 网络链接：`[1/5] 解析视频信息 ...` / `[2/5] 下载音频 ...`
  - 本地文件：`[1/5] 读取本地媒体信息 ...` / `[2/5] 提取音频 ...`

---

### 5.3 前端界面与状态设计（`D:\English-learn\app`）

#### A. 模型与配置持久化
- [models.dart](file:///d:/English-learn/app/lib/models.dart) 新增：
  - `enum ProxyMode { none, system, custom }`
  - `enum CookieMode { none, browser, file }`
  - `class DownloadSettings`（不可变值对象，含 `proxyMode`, `proxyUrl`, `hasProxyAuth`, `bypassCnDirect`, `cookieMode`, `cookieBrowser`, `cookieFile` 与 `copyWith`）。
- 新增 [download_settings_store.dart](file:///d:/English-learn/app/lib/services/download_settings_store.dart)：
  - 抽象接口 `DownloadSettingsStore` + 实现 `BiliSubDownloadSettingsStore(configPath: ...)`，风格与 `AiModelStore` 一致（便于测试注入假实现）。
  - **代理账号密码处理（我方决策，与 `AiModelStore` 保持一致）**：允许用户在自定义代理输入框中粘贴带凭据的地址（如 `http://user:pass@127.0.0.1:7890`），完整地址仅保存在 `config.json` 中；读取到界面模型 `DownloadSettings` 时剥离 `userInfo`，`proxyUrl` 仅回显 `scheme://host:port` 并置 `hasProxyAuth = true`。再次保存时，若用户输入了新凭据则覆盖；若未填凭据且 `scheme/host/port` 与原配置相同，则自动保留原凭据；若改换了主机或端口则清除旧凭据。
  - 校验规则：`proxyMode == custom` 时代理地址不能为空且协议须为 `http`/`https`/`socks5`/`socks5h`；`cookieMode == file` 时文件路径不能为空。
  - 写入 `D:\BiliSub\config.json` 时原子写回，仅更新 `download` 与 `cookies_from_browser`，完整保留其他字段。
- [app_state.dart](file:///d:/English-learn/app/lib/state/app_state.dart)：
  - 注入可选 `DownloadSettingsStore?`，初始化时与 AI 模型等并行加载 `downloadSettings`。
  - 新增 `saveDownloadSettings(DownloadSettings next)`。
  - 新增 `openNetworkSettings()`（打开 `SettingsView` 并定位到基础设置）。
  - `startTask` 扩展支持 `String source`（URL 或本地路径）、`bool isLocal`、`String? displayLabel`，并记录 `taskIsLocal` 供 `TaskPanel` 调整展示。

#### B. 输入区与首页改造（`composer.dart`、`home_view.dart`、`dialogs.dart`）
- **首页（`HomeView`）与帮助弹窗（`dialogs.dart`）**：去掉“仅限 B 站”的文案，明确展示支持「抖音、YouTube、B 站及主流新闻视频链接（支持直接粘贴分享文案），或点击 `+` 导入本地音视频」。
- **输入区（`_Composer`）**：
  - 点击左下角 `+` 按钮选中本地音视频文件后：
    - 不再只弹占位 SnackBar，而是进入“已选本地文件”状态：在输入区顶部/输入框内展示可清除的本地文件胶囊（图标 + 文件名 + 清除 `×` 按钮），同时清空文本框并激活「开始生成」。
    - 若用户随后在文本框输入链接，或点击胶囊 `×`，则切回链接模式。
  - 若用户在文本框直接粘贴本地文件路径（如 `D:\xxx.mp4` 或 `"D:\xxx.mp4"`），自动识别为本地路径，`开始生成` 直接提交。
  - **「第 X 集」分P框**：仅当未选择本地文件且文本包含 B 站特征（`bilibili.com`、`b23.tv`、`BV[0-9A-Za-z]{10}`）时显示；粘贴 YouTube、抖音、新闻链接或选择本地文件时自动隐藏，且不传递 `-p` 参数。
  - **网络状态快捷入口**：在输入区工具栏或设置提示中，允许用户快速感知或前往配置代理/Cookie（保持工具栏简洁，不增加视觉负担）。

#### C. 任务面板改造（`task_panel.dart`）
- 当 `app.taskIsLocal == true` 时，第 2 步标签显示为 `提取`（原 `下载`），标题旁显示 `本地文件` 徽章。
- 当任务失败且 `taskError` 包含 `代理` 或 `Cookie` 关键词时，底部操作区额外提供 `配置代理 / Cookie` 按钮，一键跳转 `SettingsView`。

#### D. 设置页「下载与网络」卡片（`settings_view.dart`）
在 `基础设置` 页签中新增 `SettingsCard`（图标 `Icons.public` / `Icons.language`，标题 `下载与网络`，位于 `AI 模型` 下方）：
1. **代理模式**（分段选择）：`不使用` · `跟随系统` · `自定义代理`
   - 选 `自定义代理` 时展示地址输入框（如 `http://127.0.0.1:7890`，支持粘贴带账号密码的代理地址；若 `hasProxyAuth == true` 则仅回显脱敏后的 `scheme://host:port` 并附注「已保存代理认证」）与 `保存` 按钮。
   - 选 `跟随系统` 或 `自定义代理` 时展示开关：**国内站点直连**（默认开启，说明：B 站、抖音、小红书等国内网站不走代理）。
2. **Cookie 设置**（分段选择）：`不使用` · `浏览器读取` · `cookies.txt`
   - 选 `浏览器读取` 时展示浏览器选择芯片：`Edge` · `Chrome` · `Firefox` · `Brave`，附注 Windows Chrome/Edge Cookie 加密兜底提示。
   - 选 `cookies.txt` 时展示当前文件路径（截断显示，带 Tooltip）+ `选择文件`按钮（`file_selector` 仅过滤 `.txt`）+ `清除`按钮。

---

## 6. 验证与测试范围（Verification）

1. **Python 单元测试（`D:\BiliSub\tests\test_fetch.py`）**：
   - 分享文案提取（抖音口令、B 站分享文案、带尾部标点的混合文本）。
   - URL 规范化（B 站 BV + `?p=`、抖音 `v.douyin.com` 重定向模拟、抖音 `modal_id` / `iesdouyin.com/share/video/`、YouTube、BBC/CNN）。
   - 代理与国内直连规则矩阵（`none` / `system` / `custom` × 国内域名 / YouTube / 新闻站）。
   - Cookie 选项同时注入 `probe` 与 `download_audio`，以及旧字段 `cookies_from_browser` 兼容回退。
   - 跨平台 `out_dir_for` 目录命名与重名防覆盖。
   - 使用 `ffmpeg` 生成真实临时测试音/视频，端到端验证本地文件导入（音频直接复制、视频提取为 `audio.m4a`、`ffprobe` 时长探测、`meta.json` 写入）。
   - 中文报错翻译覆盖全部 6 类典型异常。
2. **Flutter 单元与组件测试（`D:\English-learn\app\test\`）**：
   - `download_settings_store_test.dart`：默认加载、旧字段兼容、读写保留 `config.json` 其他字段、非法代理地址校验。
   - `composer_test.dart`：B 站链接显示分P框、YouTube/抖音链接隐藏分P框、本地文件选择与清除交互、本地路径粘贴识别。
   - `settings_view_test.dart`：切换代理模式、国内直连开关、Cookie 模式与浏览器选择持久化。
   - 运行 `flutter analyze` 与 `flutter test` 确保零回归。

---

## 7. 留给实施阶段决定的细节（Left to the Builder）

- 具体的 `settings_view.dart` 分段选择组件样式与已有 `_ModeSelector` 保持视觉一致即可。
- `ffmpeg` 提取音轨的码率（默认建议 AAC 128kbps，单声道或保持原声道）以及 `ffprobe` 调用超时设置。
- 平台显示名映射表的具体细化条目（保证常见主流媒体与新闻站可读即可，未列出站点自动优雅回退为主机名）。
- 测试文件组织方式与 mock 细节。
