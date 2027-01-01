import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// 判断关闭窗口时是否应改为最小化到系统托盘。
bool shouldMinimizeToTrayOnClose({
  required bool settingEnabled,
  required bool hasRunningTask,
  required bool isTraySupported,
}) {
  return settingEnabled && hasRunningTask && isTraySupported;
}

/// 判断后台任务结束时是否需要弹出系统通知。
bool shouldSendTaskNotification({
  required bool isWindowVisible,
  required bool isWindowMinimized,
  required bool isWindowFocused,
}) {
  return !isWindowVisible || isWindowMinimized || !isWindowFocused;
}

/// Windows 原生系统托盘与任务完成通知服务（`Shell_NotifyIconW` 通道）。
class DesktopTrayService {
  DesktopTrayService({
    MethodChannel? channel,
    bool? supportedOverride,
  }) : _channel = channel ?? defaultChannel,
       _supportedOverride = supportedOverride { // ignore: prefer_initializing_formals
    if (isSupported) {
      _channel.setMethodCallHandler(_handleCall);
    }
  }

  static const MethodChannel defaultChannel = MethodChannel(
    'bilisub_studio/desktop_tray',
  );

  static final DesktopTrayService instance = DesktopTrayService();

  final MethodChannel _channel;
  final bool? _supportedOverride;

  final StreamController<void> _restoreController =
      StreamController<void>.broadcast();
  final StreamController<void> _notificationClickController =
      StreamController<void>.broadcast();
  final StreamController<void> _exitController =
      StreamController<void>.broadcast();

  bool get isSupported => _supportedOverride ?? Platform.isWindows;

  Stream<void> get onRestoreRequested => _restoreController.stream;
  Stream<void> get onNotificationClicked => _notificationClickController.stream;
  Stream<void> get onExitRequested => _exitController.stream;

  Future<Object?> _handleCall(MethodCall call) async {
    switch (call.method) {
      case 'onRestoreRequested':
        _restoreController.add(null);
      case 'onNotificationClicked':
        _notificationClickController.add(null);
      case 'onExitRequested':
        _exitController.add(null);
    }
    return null;
  }

  Future<bool> showIcon({String tooltip = 'English-learn'}) async {
    if (!isSupported) return false;
    try {
      final result = await _channel.invokeMethod<bool>('showIcon', {
        'tooltip': tooltip,
      });
      return result == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> hideIcon() async {
    if (!isSupported) return false;
    try {
      final result = await _channel.invokeMethod<bool>('hideIcon');
      return result == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> showNotification({
    required String title,
    required String body,
    bool isError = false,
  }) async {
    if (!isSupported) return false;
    try {
      final result = await _channel.invokeMethod<bool>('showNotification', {
        'title': title,
        'body': body,
        'isError': isError,
      });
      return result == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// 升级启动安装程序前释放原生单实例互斥锁，避免 Inno Setup 报「应用正在运行」。
  Future<bool> releaseSingleInstanceMutex() async {
    if (!isSupported) return false;
    try {
      final result = await _channel.invokeMethod<bool>(
        'releaseSingleInstanceMutex',
      );
      return result == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// 若安装程序启动失败，重新申请单实例互斥锁。
  Future<bool> reacquireSingleInstanceMutex() async {
    if (!isSupported) return false;
    try {
      final result = await _channel.invokeMethod<bool>(
        'reacquireSingleInstanceMutex',
      );
      return result == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  void dispose() {
    if (isSupported) {
      _channel.setMethodCallHandler(null);
    }
    _restoreController.close();
    _notificationClickController.close();
    _exitController.close();
  }
}
