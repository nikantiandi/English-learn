import 'dart:ffi';
import 'dart:io';
import 'dart:ui' show Rect;

import 'package:ffi/ffi.dart' show calloc;
import 'package:path/path.dart' as p;
import 'package:win32/win32.dart';

import 'app_paths.dart';
import 'json_state_file.dart';

/// 判断 [bounds] 在 [workAreas] 中是否至少有一个显示器能看到足够大的区域。
///
/// 当 [workAreas] 为空（例如非 Windows 平台或显示器枚举失败）时返回 `true`，避免误丢弃用户偏好。
bool isWindowBoundsVisible(
  WindowBounds bounds,
  List<Rect> workAreas, {
  double minVisibleWidth = 120,
  double minVisibleHeight = 48,
}) {
  if (workAreas.isEmpty) return true;
  final rect = bounds.toRect();
  for (final area in workAreas) {
    final overlap = rect.intersect(area);
    if (overlap.width >= minVisibleWidth && overlap.height >= minVisibleHeight) {
      return true;
    }
  }
  return false;
}

/// 若 [bounds] 仍在任一已连接显示器可见工作区内则返回原值，否则返回 `null` 以回退默认居中。
WindowBounds? clampOrNullForMonitors(
  WindowBounds bounds,
  List<Rect> workAreas,
) {
  return isWindowBoundsVisible(bounds, workAreas) ? bounds : null;
}

/// 将物理像素显示器工作区折算为逻辑工作区。
///
/// 使用系统 DPI 折算左上角原点以避免跨缩放副屏坐标重叠，并使用当前显示器 DPI 折算宽高。
Rect normalizeMonitorWorkArea({
  required double left,
  required double top,
  required double right,
  required double bottom,
  required double monitorScale,
  required double systemScale,
}) {
  final originScale = systemScale > 0 ? systemScale : 1.0;
  final sizeScale = monitorScale > 0 ? monitorScale : 1.0;
  return Rect.fromLTWH(
    left / originScale,
    top / originScale,
    (right - left) / sizeScale,
    (bottom - top) / sizeScale,
  );
}

/// 在 Windows 上通过 `EnumDisplayMonitors` + `GetMonitorInfo` 获取各显示器工作区（逻辑像素）。
///
/// 非 Windows 平台或调用失败时返回空列表，上层据此跳过多屏越界拦截。
List<Rect> queryConnectedMonitorWorkAreas() {
  if (!Platform.isWindows) return const [];
  final workAreas = <Rect>[];
  final systemDpi = GetDpiForSystem();
  final systemScale = systemDpi > 0 ? systemDpi / 96.0 : 1.0;
  final callback = NativeCallable<MONITORENUMPROC>.isolateLocal((
    Pointer hMonitor,
    Pointer hdcMonitor,
    Pointer<RECT> lprcMonitor,
    int dwData,
  ) {
    final info = calloc<MONITORINFO>();
    final dpiX = calloc<Uint32>();
    final dpiY = calloc<Uint32>();
    try {
      info.ref.cbSize = sizeOf<MONITORINFO>();
      final handle = HMONITOR(hMonitor);
      if (GetMonitorInfo(handle, info)) {
        final rc = info.ref.rcWork;
        var monitorScale = 1.0;
        try {
          GetDpiForMonitor(handle, MDT_EFFECTIVE_DPI, dpiX, dpiY);
          if (dpiX.value > 0) {
            monitorScale = dpiX.value / 96.0;
          }
        } catch (_) {
          monitorScale = systemScale;
        }
        workAreas.add(
          normalizeMonitorWorkArea(
            left: rc.left.toDouble(),
            top: rc.top.toDouble(),
            right: rc.right.toDouble(),
            bottom: rc.bottom.toDouble(),
            monitorScale: monitorScale,
            systemScale: systemScale,
          ),
        );
      }
    } finally {
      calloc.free(dpiY);
      calloc.free(dpiX);
      calloc.free(info);
    }
    return TRUE;
  }, exceptionalReturn: 0);
  try {
    EnumDisplayMonitors(null, null, callback.nativeFunction, LPARAM(0));
  } catch (_) {
    return const [];
  } finally {
    callback.close();
  }
  return workAreas;
}

/// 持久化的桌面窗口几何信息与最大化状态。
class WindowBounds {
  const WindowBounds({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.maximized = false,
  });

  static const double minWidth = 1024;
  static const double minHeight = 680;
  static const double maxDimension = 10000;
  static const double minCoord = -4000;
  static const double maxCoord = 12000;

  final double x;
  final double y;
  final double width;
  final double height;
  final bool maximized;

  Rect toRect() => Rect.fromLTWH(x, y, width, height);

  Map<String, Object> toJson() => {
    'x': x,
    'y': y,
    'width': width,
    'height': height,
    'maximized': maximized,
  };

  /// 从 JSON 还原窗口几何信息；字段非法或明显越界时返回 null（回退系统默认布局）。
  static WindowBounds? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final x = _asFiniteDouble(raw['x']);
    final y = _asFiniteDouble(raw['y']);
    final width = _asFiniteDouble(raw['width']);
    final height = _asFiniteDouble(raw['height']);
    if (x == null || y == null || width == null || height == null) {
      return null;
    }
    if (width < minWidth ||
        height < minHeight ||
        width > maxDimension ||
        height > maxDimension) {
      return null;
    }
    if (x < minCoord || x > maxCoord || y < minCoord || y > maxCoord) {
      return null;
    }
    return WindowBounds(
      x: x,
      y: y,
      width: width,
      height: height,
      maximized: raw['maximized'] == true,
    );
  }

  /// 基于当前窗口矩形构造合法的 [WindowBounds]，尺寸不足或非法时返回 null。
  static WindowBounds? fromRect(Rect rect, {bool maximized = false}) {
    return fromJson({
      'x': rect.left,
      'y': rect.top,
      'width': rect.width,
      'height': rect.height,
      'maximized': maximized,
    });
  }

  WindowBounds copyWith({
    double? x,
    double? y,
    double? width,
    double? height,
    bool? maximized,
  }) {
    return WindowBounds(
      x: x ?? this.x,
      y: y ?? this.y,
      width: width ?? this.width,
      height: height ?? this.height,
      maximized: maximized ?? this.maximized,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is WindowBounds &&
        other.x == x &&
        other.y == y &&
        other.width == width &&
        other.height == height &&
        other.maximized == maximized;
  }

  @override
  int get hashCode => Object.hash(x, y, width, height, maximized);

  static double? _asFiniteDouble(Object? value) {
    if (value is! num) return null;
    final parsed = value.toDouble();
    if (parsed.isNaN || parsed.isInfinite) return null;
    return parsed;
  }
}

/// 将桌面端窗口尺寸、位置和最大化状态原子保存到 `%APPDATA%\English-learn\window_bounds.json`。
class WindowBoundsService {
  WindowBoundsService({this.baseDir});

  final String? baseDir;

  static const _fileName = 'window_bounds.json';

  String get _directory => AppPaths.resolveDataDirectory(override: baseDir);

  String get filePath => p.join(_directory, _fileName);

  late final JsonStateFile _state = JsonStateFile(filePath);

  Future<WindowBounds?> load() async {
    final decoded = await _state.read();
    return WindowBounds.fromJson(decoded);
  }

  Future<void> save(WindowBounds bounds) async {
    await _state.write(bounds.toJson());
  }
}
