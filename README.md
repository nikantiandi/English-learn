# English-learn

Windows 桌面英语精听与阅读工作台（配套 Android 复习端与 FastAPI 多端云同步服务端），使用 Flutter + Python 构建。桌面端负责本地音视频精听、深度阅读、统一积累本、考研真题练习、播客管理与多端云同步；下载、转写与翻译流水线由仓库内 `backend/` 目录的 BiliSub Python 后端完成。

## 功能

- 本地音频精听：逐句播放、单句循环、盲听分层揭晓、快捷键、断点恢复、难句收藏、实时查词
- 深度阅读与导入：网页、RSS、TXT、Markdown、EPUB、PDF，支持导入前 AI 整理与原文差异对比
- 统一积累本：汇集精听、阅读、考研练习中的收藏生词、短语好句与段落笔记，支持离线词典查词、SM-2 生词闪卡与 Markdown 导出
- 考研练习：真题练习、计时、批改、错题本与 AI 讲解
- 播客：精选源、RSS 订阅、在线试听与生成精听
- 桌面原生体验：4 套基于 `AppPalette` `ThemeExtension` 的实时主题、`Ctrl+K` 全局命令面板、原生 `IDropTarget` 文件拖拽悬停引导、多屏窗口边界校验、后台任务托盘最小化与完成 Toast 通知
- 本地优先与多端同步：学习数据默认保存在当前 Windows 用户目录，支持后台 Isolate 一键 `.zip` 全量备份与原子恢复，并可对接自建 `cloud/` 服务同步到 `mobile/` 手机端与 Web 复习站

## 仓库结构

| 目录 | 说明 |
| --- | --- |
| `lib/`、`windows/` | Windows 桌面主应用（Flutter 3.50 / Dart 3.14） |
| `mobile/` | Android 移动端配套复习应用（Flutter） |
| `packages/english_learn_shared/` | 桌面端与移动端共享纯 Dart 包（SM-2 生词复习算法、120 条每日金句） |
| `backend/` | BiliSub Python 下载/转写/翻译后端真源（通过 `tool/sync_backend.py` 与 `D:\BiliSub` 双向校验同步） |
| `cloud/` | FastAPI 多端云同步与 Web 复习站后端（默认 `allow_register=False`） |
| `tool/` | 运维、签名、发布清单、真题提取与同步脚本；历史离线词典 `v1 → v7` 迁移脚本归档于 `tool/dict_migrations/` |

## 导入前整理新闻

「发现文章」和「链接 / 本地导入」共用 **AI 自动整理网页** 开关，默认开启。点击导入后先在本机判断，只有疑似滚动快讯、采访、转录或列表稿的网页才会自动把正文发给已配置的 AI。关闭开关后仍可在预览中手动整理。粘贴正文和本地文件只在主动选择整理时发送。

- 超过 1,500 词或 10,000 字符不自动调用；超过 3,000 词或 20,000 字符需先拆分。不会自动分批或重试。
- 已导入的网页不自动重复整理。相同正文的成功结果保存在本机阅读 AI 缓存，切换稿件不产生请求。取消预览不能撤销已发出的请求。
- 在预览中对照原稿、编辑正文，确认后只导入当前选中的版本。AI 可能出错，请核对引语和事实；整理失败或检测到原文变化过大时保留原稿。

## 运行要求

- Windows 10 / 11 x64
- BiliSub 后端及其 Python 环境（优先 `.venv\Scripts\python.exe`，其次嵌入式 `python\python.exe`）
- 首次转写需要下载 Whisper 模型，可能占用数 GB 磁盘

后端目录探测优先级为：

1. 环境变量 `ENGLISH_LEARN_BILISUB_ROOT`
2. `%APPDATA%\English-learn\backend_path.txt`（安装器或「设置 → 运行环境」写入）
3. `D:\BiliSub`
4. `<应用安装目录>\backend`
5. `%LOCALAPPDATA%\BiliSub`

## 安装

1. 从 GitHub Releases 下载 `English-learn-setup-<version>.exe`
2. 运行安装器并选择 BiliSub 后端目录
3. 启动 English-learn，在「设置 → 运行环境」检查 Python 环境
4. 在「设置 → AI 模型」选择服务预设，直接粘贴 API Key，点「测试连接」确认后可用「获取模型」选择模型，再配置下载网络

「运行环境」诊断会检查后端目录、`.venv\Scripts\python.exe` 或 `python\python.exe`、`main.py`、`config.json` 和输出目录，并给出修复建议。更换后端路径后需重启应用。

安装器也支持内置后端：将完整后端放到 `installer\backend`，CI 检测到 `main.py` 后会将其打包到应用目录的 `backend` 文件夹，并自动写入后端路径。

API Key 在「设置 → AI 模型」中直接粘贴或更换，带认证的代理地址也保存在 Windows 安全存储中，不会以明文写入 `config.json`，保存后也不再回显。非本机 AI 服务必须使用 HTTPS。

## 数据位置

默认目录：`%APPDATA%\English-learn`

- `reading.sqlite`：文章、阅读进度、标注、统一积累本生词、AI 缓存（SQLite WAL + `busy_timeout=5000`）
- `practice.sqlite`：练习记录、错题、AI 讲解（SQLite WAL + `busy_timeout=5000`）
- `listening_progress.json`：精听断点与统计
- `check_ins.json`：打卡记录

JSON 状态文件使用原子替换写入，并保留一份 `.bak`。主文件损坏时优先从备份恢复；无法恢复的损坏文件会隔离为 `.corrupt-<时间>`，最多保留 3 份，避免静默覆盖用户数据。

## 开发与测试

要求 Flutter 3.50 / Dart 3.14、Python 3.13。

```bash
# 桌面端
flutter pub get
flutter analyze
flutter test
flutter run -d windows

# 共享 Dart 包
cd packages/english_learn_shared && dart pub get && dart analyze && dart test

# Android 移动端
cd mobile && flutter pub get && flutter analyze && flutter test

# BiliSub 后端与真题工具测试
python -m unittest discover -s tool -p "test_*.py" -v
python -m unittest discover -s backend/tests -p "test_*.py" -v
python tool/sync_backend.py --check

# 云端同步服务端测试
pytest cloud/tests -v
```

## 构建 Windows Release

```bash
flutter build windows --release
```

产物位于 `build\windows\x64\runner\Release`。

安装包需要 Inno Setup 6（注意 `installer\english-learn.iss` 必须保持 UTF-8 with BOM 编码）：

```powershell
& "C:\Program Files (x86)\Inno Setup 6\ISCC.exe" installer\english-learn.iss
```

产物位于 `dist\`。

## 自动更新

「设置 → 常规 → 关于」提供手动检查更新。更新服务会：

1. 从 GitHub Releases 下载 `update-manifest.json`
2. 比较语义版本
3. 支持断点续传（`Range`）下载安装包并校验 SHA-256
4. 由用户确认后启动安装器

发布流程与签名配置见 [docs/release.md](docs/release.md)，模块边界与持久化设计见 [docs/architecture.md](docs/architecture.md)，依赖维护说明见 [docs/dependencies.md](docs/dependencies.md)。

## 安全说明

- 不要在 Git 中提交 `config.json`、证书或 API Key
- CI 签名证书通过 GitHub Secrets 注入
- 代理凭据在传给 Python 子进程时使用环境变量，不写回磁盘配置
- `cloud/` 服务默认关闭开放注册（`CloudSettings.allow_register = False`），需显式开启或配置邀请码
