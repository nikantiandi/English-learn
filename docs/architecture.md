# 架构与数据安全

## 模块边界

应用按功能垂直拆分，UI 层尽量只负责渲染和事件转发：

- `lib/screens`：页面级组合与导航
- `lib/widgets`：跨页面复用组件；精听组件位于 `lib/widgets/study`，设置组件位于 `lib/widgets/settings`
- `lib/services`：配置、安全存储、原子文件、后端诊断、更新等基础设施
- `lib/state`：全局应用状态与任务编排
- `lib/*/application`：功能级 Controller
- `lib/*/data`：数据库、Repository 与导入导出
- `lib/*/domain`：纯业务规则与模型

### 精听页

`study_screen.dart` 保留播放、进度、查词和会话状态；以下 UI 职责已拆出：

- `study_header.dart`：标题、进度摘要与文章操作
- `study_toolbar.dart`：模式、倍速与显示开关
- `study_player_dock.dart`：播放按钮、进度条与切句控制
- `study_widgets.dart`：句子行、行操作、提示与返回顶部等叶子组件

### 设置与侧栏

- `settings_view.dart` 负责页面布局与区块组合
- `widgets/settings/network_download_controls.dart` 管理代理与 Cookie 编辑状态
- `widgets/settings/settings_common.dart` 提供设置页通用控件
- `sidebar.dart` 负责侧栏状态、分组、排序与菜单动作
- `sidebar_widgets.dart` 提供侧栏叶子组件与重命名对话框

## 配置与凭据

- 客户端主配置文件位于 `%APPDATA%\English-learn\config.json`（可通过 `ENGLISH_LEARN_CONFIG_PATH` 覆盖），首次启动时若不存在会自动从旧版 `<BiliSub>\config.json` 迁移或初始化默认配置，与 BiliSub 后端目录解耦。
- `AppPaths` 统一解析用户数据目录与关键路径，避免各服务各自回退到当前工作目录。
- `ConfigRepository` 是 `config.json` 的唯一写入入口，所有修改串行执行。
- Windows 下通过 `MoveFileExW` 原子替换配置，避免崩溃时留下半截 JSON。
- API Key 与代理凭据保存在 `flutter_secure_storage`，配置文件只保留脱敏地址和 `has_key` / `has_proxy_auth` 标记。
- Python 子进程通过 `ENGLISH_LEARN_CONFIG_PATH`、`DEEPSEEK_API_KEY`、`ENGLISH_LEARN_PROXY_URL` 接收配置路径与凭据，不写回后端目录磁盘。

## JSON 状态文件

`JsonStateFile` 为偏好、精听进度、打卡、任务历史、播客订阅与缓存提供统一持久化：

1. 写临时文件并 `flush`
2. 将上一份有效文件复制为 `.bak`
3. 原子替换主文件
4. 主文件损坏时从 `.bak` 恢复
5. 无法恢复的损坏文件隔离为 `.corrupt-<时间>`，默认保留 3 份

## SQLite

- 阅读与统一积累本（`reading.sqlite`）、考研练习（`practice.sqlite`）分别使用独立数据库。
- 档案页支持将两个 SQLite 库与 JSON 状态文件一键导出/恢复为 `.zip` 全量备份。
- 迁移测试覆盖旧版本数据保留与结构升级。

## 后端诊断

`BackendService` 检查：

- BiliSub 根目录
- `.venv\Scripts\python.exe`
- `main.py`
- `config.json`
- 输出目录
- Python 版本与可启动性

后端路径优先级：环境变量 > `backend_path.txt` > `D:\BiliSub`。
