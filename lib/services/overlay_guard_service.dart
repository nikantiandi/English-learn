import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 检测到已注入当前进程的游戏覆层/加速工具信息。
@immutable
class DetectedGameOverlay {
  const DetectedGameOverlay({
    required this.id,
    required this.name,
    required this.module,
  });

  final String id;
  final String name;
  final String module;

  static DetectedGameOverlay? fromMap(Object? raw) {
    if (raw is! Map<Object?, Object?>) return null;
    final id = raw['id']?.toString().trim() ?? '';
    final name = raw['name']?.toString().trim() ?? '';
    final module = raw['module']?.toString().trim() ?? '';
    if (id.isEmpty || name.isEmpty) return null;
    return DetectedGameOverlay(id: id, name: name, module: module);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is DetectedGameOverlay &&
            other.id == id &&
            other.name == name &&
            other.module == module;
  }

  @override
  int get hashCode => Object.hash(id, name, module);
}

/// 通过 Windows 原生诊断通道只读检测是否被游戏加加、RTSS 等覆层注入。
class OverlayGuardService {
  OverlayGuardService({
    MethodChannel? channel,
    bool? enabled,
  }) : _channel = channel ?? defaultChannel,
       enabled =
           enabled ??
           (Platform.isWindows &&
               !Platform.environment.containsKey('FLUTTER_TEST'));

  static const MethodChannel defaultChannel = MethodChannel(
    'bilisub_studio/runtime_diagnostics',
  );

  static const String executableName = 'bilisub_studio.exe';

  final MethodChannel _channel;
  final bool enabled;

  Future<List<DetectedGameOverlay>> detectInjectedOverlays() async {
    if (!enabled) return const <DetectedGameOverlay>[];
    try {
      final raw = await _channel.invokeMethod<List<Object?>>(
        'detectGameOverlays',
      );
      if (raw == null || raw.isEmpty) {
        return const <DetectedGameOverlay>[];
      }
      final seen = <String>{};
      final overlays = <DetectedGameOverlay>[];
      for (final item in raw) {
        final parsed = DetectedGameOverlay.fromMap(item);
        if (parsed != null && seen.add(parsed.id)) {
          overlays.add(parsed);
        }
      }
      return overlays;
    } on MissingPluginException {
      return const <DetectedGameOverlay>[];
    } on PlatformException {
      return const <DetectedGameOverlay>[];
    } catch (_) {
      return const <DetectedGameOverlay>[];
    }
  }

  static String formatOverlayNames(List<DetectedGameOverlay> overlays) {
    return overlays.map((overlay) => overlay.name).join('、');
  }
}
