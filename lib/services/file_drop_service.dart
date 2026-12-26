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

/// 支持拖拽导入到深度阅读模块的文档扩展名（不含点号，小写）。
const Set<String> kSupportedDocumentDropExtensions = <String>{
  'txt',
  'md',
  'markdown',
  'epub',
  'pdf',
  'html',
  'htm',
};

/// 判断本地路径是否为可导入精听的音视频文件。
bool isSupportedMediaDropPath(String path) {
  final ext = p.extension(path).toLowerCase();
  if (ext.length <= 1) return false;
  return kSupportedMediaDropExtensions.contains(ext.substring(1));
}

/// 判断本地路径是否为可导入深度阅读的文档文件。
bool isSupportedDocumentDropPath(String path) {
  final ext = p.extension(path).toLowerCase();
  if (ext.length <= 1) return false;
  return kSupportedDocumentDropExtensions.contains(ext.substring(1));
}

/// 监听 Windows 原生 `WM_DROPFILES` 拖放通道并广播音视频/阅读文档路径。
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
  final StreamController<List<String>> _mediaBatchController =
      StreamController<List<String>>.broadcast();
  final StreamController<String> _documentController =
      StreamController<String>.broadcast();

  Stream<String> get onMediaFileDropped => _mediaController.stream;
  Stream<List<String>> get onMediaFilesDropped => _mediaBatchController.stream;
  Stream<String> get onDocumentFileDropped => _documentController.stream;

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

  /// 过滤受支持的音视频与文档路径并广播，返回首个被接收的路径（便于测试直接注入）。
  String? injectDroppedFiles(List<String> paths) {
    final mediaPaths = <String>[];
    final documentPaths = <String>[];
    String? firstAccepted;

    for (final raw in paths) {
      final path = raw.trim();
      if (path.isEmpty) continue;
      if (isSupportedMediaDropPath(path)) {
        mediaPaths.add(path);
        firstAccepted ??= path;
      } else if (isSupportedDocumentDropPath(path)) {
        documentPaths.add(path);
        firstAccepted ??= path;
      }
    }

    if (mediaPaths.isNotEmpty) {
      _mediaBatchController.add(List<String>.unmodifiable(mediaPaths));
      for (final path in mediaPaths) {
        _mediaController.add(path);
      }
    }
    for (final path in documentPaths) {
      _documentController.add(path);
    }
    return firstAccepted;
  }
}
