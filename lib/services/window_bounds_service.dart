import 'dart:ui' show Rect;

import 'package:path/path.dart' as p;

import 'app_paths.dart';
import 'json_state_file.dart';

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
