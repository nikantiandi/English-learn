# Windows 发布与更新

## 版本

版本号统一在 `pubspec.yaml` 中维护，例如 `1.2.0+3`。发布 tag 使用 `v1.2.0`。

Inno Setup 脚本（`installer/english-learn.iss`，必须保留 UTF-8 BOM 头 `EF BB BF`）默认版本与 `pubspec.yaml` 保持一致；CI 会通过 `/DMyAppVersion=<version>` 覆盖，避免手动不同步。

## CI 流程

- 共享验证工作流：`.github/workflows/verify.yml`（可复用 `workflow_call`），并行运行 5 个验证任务：
  1. `shared-tests`（`ubuntu-latest`）：`packages/english_learn_shared` 的 `dart analyze` 与 `dart test`
  2. `desktop-tests`（`windows-latest`）：桌面端 `flutter analyze`、`flutter test` 与 `tool/test_extract_kaoyan_exams.py`
  3. `mobile-tests`（`ubuntu-latest`）：`mobile/` 的 `flutter analyze` 与 `flutter test`
  4. `backend-tests`（`windows-latest`）：`backend/tests` 单元测试
  5. `cloud-tests`（`ubuntu-latest`）：`cloud/tests` 的 `pytest`
- 日常验证：`.github/workflows/ci.yml`（监听 `push` 到 `main`/`master` 与 `pull_request`），直接调用 `verify.yml`
- 发布构建：`.github/workflows/windows-release.yml`（监听 `v*` tag 与手动 `workflow_dispatch`），先等待 `verify.yml` 全部通过再执行打包发布：
  1. 解析目标版本 `APP_VERSION`
  2. `flutter build windows --release --build-name=$env:APP_VERSION`
  3. 安装 Inno Setup 6
  4. 可选代码签名
  5. 生成安装包
  6. 从 `CHANGELOG.md` 提取对应版本说明并生成 `update-manifest.json`
  7. 上传 Artifact
  8. tag 发布时创建 GitHub Release

## 代码签名 Secrets

在仓库 Settings → Secrets and variables → Actions 中配置：

- `WINDOWS_CERTIFICATE_BASE64`：PFX 证书的 Base64
- `WINDOWS_CERTIFICATE_PASSWORD`：证书密码

未配置时 CI 仍会构建，但不会签名。正式分发前应配置有效证书，并对 EXE 与安装包进行签名。

本地签名：

```powershell
.\tool\sign_windows.ps1 `
  -Path .\build\windows\x64\runner\Release\bilisub_studio.exe `
  -CertificatePath .\certificate.pfx `
  -CertificatePassword $env:WINDOWS_CERTIFICATE_PASSWORD
```

不要把证书文件提交到仓库。

## 更新清单

CI 会生成：

```json
{
  "version": "1.2.0",
  "downloadUrl": "https://github.com/<owner>/<repo>/releases/download/v1.2.0/English-learn-setup-1.2.0.exe",
  "sha256": "<installer sha256>",
  "notes": "English-learn 1.2.0"
}
```

应用读取：

```text
https://github.com/<owner>/<repo>/releases/latest/download/update-manifest.json
```

如果仓库迁移，需要同步修改 `lib/services/update_service.dart` 中的默认清单地址。

## 本地安装包验证

```powershell
flutter build windows --release
& "C:\Program Files (x86)\Inno Setup 6\ISCC.exe" installer\english-learn.iss
```

检查：

- 安装器能创建开始菜单和可选桌面快捷方式
- 后端路径写入 `%APPDATA%\English-learn\backend_path.txt`
- 升级安装不会删除 `%APPDATA%\English-learn` 下的学习数据
- 卸载不会删除用户学习数据
