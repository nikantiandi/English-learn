import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'update_service.dart';

/// 应用级更新状态控制器。
///
/// 托管检查更新与安装包下载/启动生命周期，避免在设置页切换标签或关闭弹窗时
/// 静默中止安装程序启动或泄漏后台下载任务。
class UpdateController extends ChangeNotifier {
  UpdateController({
    required this._service,
    this._ownsService = true,
    this._versionLoader,
  });

  final UpdateService _service;
  final bool _ownsService;
  final Future<String> Function()? _versionLoader;

  String currentVersion = '读取中…';
  bool versionLoaded = false;
  bool checking = false;
  bool downloading = false;
  double? downloadProgress;
  String? message;
  bool messageIsError = false;
  bool _disposed = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> loadVersion() async {
    if (versionLoaded || _disposed) return;
    try {
      final version = _versionLoader != null
          ? await _versionLoader()
          : (await PackageInfo.fromPlatform()).version;
      if (_disposed) return;
      currentVersion = version;
      versionLoaded = true;
      _notify();
    } catch (_) {
      if (_disposed) return;
      currentVersion = '未知';
      versionLoaded = false;
      _notify();
    }
  }

  /// 检查是否有可用更新。返回 [UpdateInfo] 时由 UI 弹窗确认，否则更新提示状态并返回 null。
  Future<UpdateInfo?> checkForUpdate() async {
    if (checking || downloading || _disposed) return null;
    if (!versionLoaded) {
      await loadVersion();
      if (_disposed) return null;
      if (!versionLoaded) {
        message = '无法读取当前应用版本号，请稍后重试。';
        messageIsError = true;
        _notify();
        return null;
      }
    }
    checking = true;
    message = null;
    messageIsError = false;
    _notify();
    try {
      final update = await _service.checkForUpdate(currentVersion);
      if (_disposed) return null;
      if (update == null) {
        message = '当前已是最新版本。';
        messageIsError = false;
      }
      return update;
    } catch (error) {
      if (!_disposed) {
        message = '$error';
        messageIsError = true;
      }
      return null;
    } finally {
      checking = false;
      _notify();
    }
  }

  /// 下载、校验并启动安装包。即使触发页面的 Widget 已卸载，仍会继续完成安装启动。
  Future<void> downloadAndInstall(
    UpdateInfo update, {
    VoidCallback? onAfterLaunchInstaller,
  }) async {
    if (downloading || _disposed) return;
    downloading = true;
    downloadProgress = null;
    message = '正在下载并校验安装包…';
    messageIsError = false;
    _notify();
    try {
      final installer = await _service.downloadInstaller(
        update,
        onProgress: (received, total) {
          if (_disposed) return;
          final next = (total != null && total > 0)
              ? (received / total).clamp(0.0, 1.0)
              : null;
          if (next != null &&
              (downloadProgress == null ||
                  (next - downloadProgress!).abs() >= 0.02 ||
                  next >= 1.0)) {
            downloadProgress = next;
            _notify();
          }
        },
      );
      if (_disposed) return;
      downloadProgress = 1.0;
      message = '安装包已校验，正在启动安装程序…';
      _notify();
      await _service.launchInstaller(installer);
      if (_disposed) return;
      message = '安装程序已启动，应用即将关闭以完成升级…';
      _notify();
      if (onAfterLaunchInstaller != null) {
        onAfterLaunchInstaller();
      } else if (!Platform.environment.containsKey('FLUTTER_TEST')) {
        Timer(const Duration(milliseconds: 600), () => exit(0));
      }
    } catch (error) {
      if (!_disposed) {
        message = '$error';
        messageIsError = true;
      }
    } finally {
      downloading = false;
      downloadProgress = null;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    if (_ownsService) {
      _service.dispose();
    }
    super.dispose();
  }
}
