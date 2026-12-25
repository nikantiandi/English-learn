import 'dart:async';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

/// 支持拖拽导入的本地音视频扩展名（不含点号，小写）。
const Set<String> kSupportedMediaDropExtensions = <String>{
  'mp3',
  'm4a',
  'aac',
  'wav',
  'flac',
  'ogg',
  'opus',
  'mp4',
  'mkv',
  'mov',
  'webm',
  'avi',
  'flv',
};

/// 判断本地路径是否为可导入精听的音视频文件。
bool isSupportedMediaDropPath(String path) {
  final ext = p.extension(path).toLowerCase();
  if (ext.length <= 1) return false;
  return kSupportedMediaDropExtensions.contains(ext.substring(1));
}

/// 监听 Windows 原生 `WM_DROPFILES` 拖放通道并广播音视频文件路径。
class FileDropService {
  FileDropService._() {
    _channel.setMethodCallHandler(_handleCall);
  }

  static final FileDropService instance = FileDropService._();

  static const MethodChannel _channel = MethodChannel(
    'bilisub_studio/file_drop',
  );

  final StreamController<String> _mediaController =
      StreamController<String>.broadcast();

  Stream<String> get onMediaFileDropped => _mediaController.stream;

  Future<Object?> _handleCall(MethodCall call) async {
    if (call.method == 'onFilesDropped' && call.arguments is List) {
      final raw = call.arguments as List;
      final paths = <String>[
        for (final item in raw)
          if (item is String && item.trim().isNotEmpty) item.trim(),
      ];
      injectDroppedFiles(paths);
    }
    return null;
  }

  /// 过滤出首个受支持的音视频路径并广播（也便于测试直接注入）。
  String? injectDroppedFiles(List<String> paths) {
    for (final path in paths) {
      if (isSupportedMediaDropPath(path)) {
        _mediaController.add(path);
        return path;
      }
    }
    return null;
  }
}
