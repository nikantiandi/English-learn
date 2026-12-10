# 依赖说明

## 运行时

- Flutter 3.50 / Dart 3.14
- Windows 10 / 11 x64
- BiliSub Python 后端：`.venv\Scripts\python.exe` 与 `main.py`
- SQLite：由 `sqlite3` 包的 Native Assets 自动打包，无需 `sqlite3_flutter_libs`

## 安全相关

- `flutter_secure_storage`：Windows 安全凭据存储
- `win32` / `ffi`：Windows 原子文件替换、`ShellExecuteW` 安全打开文件与 WinINET 系统代理读取
- `crypto`：更新安装包 SHA-256 校验
- `pub_semver`：更新版本比较

## 维护策略

- 直接依赖保持当前兼容版本。
- Dependabot 每周检查 Pub、GitHub Actions 与 Python 后端（`/backend`）依赖。
- 升级后至少执行：

```bash
flutter pub get
flutter analyze
flutter test
flutter build windows --release
```

- 涉及数据库升级必须额外运行迁移测试与备份恢复测试。
