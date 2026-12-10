# Windows 发布与更新

## 版本

版本号统一在 `pubspec.yaml` 中维护，例如 `1.1.0+2`。发布 tag 使用 `v1.1.0`。

Inno Setup 脚本默认版本与 pubspec 保持一致；CI 会通过 `/DMyAppVersion=<version>` 覆盖，避免手动不同步。

## CI 流程

- 日常验证：`.github/workflows/ci.yml`（监听 `push` 到 `main`/`master` 与 `pull_request`），运行 `flutter analyze`、`flutter test`、`tool/test_extract_kaoyan_exams.py` 与 `backend/tests`
- 发布构建：`.github/workflows/windows-release.yml`（监听 `v*` tag 与手动 `workflow_dispatch`）

执行步骤：

1. `flutter pub get`
2. `flutter analyze`
3. `flutter test`
4. Python 真题提取与 BiliSub 后端单元测试
5. 解析目标版本 `APP_VERSION`
6. `flutter build windows --release --build-name=$env:APP_VERSION`
7. 安装 Inno Setup 6
8. 可选代码签名
9. 生成安装包
10. 从 `CHANGELOG.md` 提取对应版本说明并生成 `update-manifest.json`
11. 上传 Artifact
12. tag 发布时创建 GitHub Release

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
  "version": "1.1.0",
  "downloadUrl": "https://github.com/<owner>/<repo>/releases/download/v1.1.0/English-learn-setup-1.1.0.exe",
  "sha256": "<installer sha256>",
  "notes": "English-learn 1.1.0"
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
