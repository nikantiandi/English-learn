import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;

import 'app_paths.dart';
import 'json_state_file.dart';
import 'update_service.dart';

/// 应用级更新状态控制器。
///
/// 托管手动与低频静默检查更新、以及安装包下载/启动生命周期，避免在设置页切换标签
/// 或关闭弹窗时静默中止安装程序启动或泄漏后台下载任务。
class UpdateController extends ChangeNotifier {
  UpdateController({
    required this._service,
    this._ownsService = true,
    this._versionLoader,
    DateTime Function()? clock,
    String? stateFilePath,
    bool? persistState,
    this.silentCheckInterval = const Duration(hours: 24),
    this.silentErrorCooldown = const Duration(hours: 2),
  }) : _clock = clock ?? DateTime.now,
       _stateFile = _resolveStateFile(
         stateFilePath: stateFilePath,
         persistState: persistState,
       );

  static JsonStateFile? _resolveStateFile({
    String? stateFilePath,
    bool? persistState,
  }) {
    if (stateFilePath != null && stateFilePath.trim().isNotEmpty) {
      return JsonStateFile(stateFilePath.trim());
    }
    final shouldPersist =
        persistState ?? !Platform.environment.containsKey('FLUTTER_TEST');
    if (!shouldPersist) return null;
    return JsonStateFile(
      p.join(AppPaths.resolveDataDirectory(), 'update_state.json'),
    );
  }

  final UpdateService _service;
  final bool _ownsService;
  final Future<String> Function()? _versionLoader;
  final DateTime Function() _clock;
  final JsonStateFile? _stateFile;
  final Duration silentCheckInterval;
  final Duration silentErrorCooldown;

  String currentVersion = '读取中…';
  bool versionLoaded = false;
  bool checking = false;
  bool downloading = false;
  double? downloadProgress;
  String? message;
  bool messageIsError = false;
  UpdateInfo? availableUpdate;
  DateTime? lastCheckedAt;
  DateTime? _lastSilentErrorAt;
  bool _stateLoaded = false;
  bool _disposed = false;
  Future<void> Function()? _beforeLaunchInstaller;
  Future<void> Function()? _onLaunchInstallerFailed;
  VoidCallback? _onAfterLaunchInstaller;

  bool get hasAvailableUpdate => availableUpdate != null;

  /// 由应用壳层挂载统一的升级前清理（终止子进程、刷盘、释放单实例锁）与退出回调，
  /// 确保即使设置弹窗关闭或从任意入口触发升级，也能优雅退出且避免 Inno Setup AppMutex 弹窗。
  void setInstallerLifecycleHandlers({
    Future<void> Function()? beforeLaunchInstaller,
    Future<void> Function()? onLaunchInstallerFailed,
    VoidCallback? onAfterLaunchInstaller,
  }) {
    _beforeLaunchInstaller = beforeLaunchInstaller;
    _onLaunchInstallerFailed = onLaunchInstallerFailed;
    _onAfterLaunchInstaller = onAfterLaunchInstaller;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _ensureStateLoaded() async {
    if (_stateLoaded) return;
    _stateLoaded = true;
    final stateFile = _stateFile;
    if (stateFile == null) return;
    try {
      final decoded = await stateFile.read();
      if (decoded is! Map || _disposed) return;
      final checkedRaw = decoded['lastCheckedAt'];
      if (checkedRaw is String && checkedRaw.trim().isNotEmpty) {
        lastCheckedAt = DateTime.tryParse(checkedRaw.trim())?.toUtc();
      }
      final errorRaw = decoded['lastSilentErrorAt'];
      if (errorRaw is String && errorRaw.trim().isNotEmpty) {
        _lastSilentErrorAt = DateTime.tryParse(errorRaw.trim())?.toUtc();
      }
    } catch (_) {
      // 状态文件损坏或不可读时按未检查处理，不影响更新流程。
    }
  }

  Future<void> _persistState() async {
    final stateFile = _stateFile;
    if (stateFile == null) return;
    try {
      await stateFile.write({
        if (lastCheckedAt != null)
          'lastCheckedAt': lastCheckedAt!.toUtc().toIso8601String(),
        if (_lastSilentErrorAt != null)
          'lastSilentErrorAt': _lastSilentErrorAt!.toUtc().toIso8601String(),
      });
    } catch (_) {
      // 忽略持久化失败，仅影响冷却期记忆。
    }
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

  /// 低频静默检查更新（默认每 24 小时最多检查一次）。
  ///
  /// 静默模式下不会弹出错误提示或覆盖状态文案；若发现新版本，仅更新 [availableUpdate]
  /// 供侧栏与设置页展示温和红点提醒。
  Future<UpdateInfo?> checkForUpdateSilently({bool enabled = true}) async {
    if (!enabled || checking || downloading || _disposed) {
      return availableUpdate;
    }
    await _ensureStateLoaded();
    if (_disposed) return availableUpdate;

    final now = _clock().toUtc();
    final lastChecked = lastCheckedAt;
    if (lastChecked != null &&
        now.difference(lastChecked) < silentCheckInterval) {
      return availableUpdate;
    }
    final lastErr = _lastSilentErrorAt;
    if (lastErr != null && now.difference(lastErr) < silentErrorCooldown) {
      return availableUpdate;
    }

    if (!versionLoaded) {
      await loadVersion();
      if (_disposed || !versionLoaded) return availableUpdate;
    }

    checking = true;
    try {
      final update = await _service.checkForUpdate(currentVersion);
      if (_disposed) return null;
      lastCheckedAt = _clock().toUtc();
      _lastSilentErrorAt = null;
      availableUpdate = update;
      await _persistState();
      return update;
    } catch (_) {
      if (!_disposed) {
        _lastSilentErrorAt = _clock().toUtc();
        await _persistState();
      }
      return availableUpdate;
    } finally {
      checking = false;
      _notify();
    }
  }

  /// 手动检查是否有可用更新。返回 [UpdateInfo] 时由 UI 弹窗确认，否则更新提示状态并返回 null。
  Future<UpdateInfo?> checkForUpdate() async {
    if (checking || downloading || _disposed) return null;
    await _ensureStateLoaded();
    if (_disposed) return null;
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
      lastCheckedAt = _clock().toUtc();
      _lastSilentErrorAt = null;
      availableUpdate = update;
      await _persistState();
      if (update == null) {
        message = '当前已是最新版本。';
        messageIsError = false;
      } else {
        message = '发现新版本 v${update.version}，可点击更新。';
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
      message = '安装包已校验，正在准备退出并启动安装程序…';
      _notify();
      final beforeLaunch = _beforeLaunchInstaller;
      if (beforeLaunch != null) {
        await beforeLaunch();
      }
      try {
        await _service.launchInstaller(installer);
      } catch (_) {
        final onFailed = _onLaunchInstallerFailed;
        if (onFailed != null) {
          await onFailed();
        }
        rethrow;
      }
      if (_disposed) return;
      availableUpdate = null;
      message = '安装程序已启动，应用即将关闭以完成升级…';
      _notify();
      final exitHandler = onAfterLaunchInstaller ?? _onAfterLaunchInstaller;
      if (exitHandler != null) {
        exitHandler();
      } else if (!Platform.environment.containsKey('FLUTTER_TEST')) {
        Timer(const Duration(milliseconds: 250), () => exit(0));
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
