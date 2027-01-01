import 'dart:async';

import 'package:flutter/foundation.dart';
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

/// 拖拽悬停时的文件分类快照，用于驱动全局引导遮罩文案与图标。
@immutable
class FileDropHoverState {
  const FileDropHoverState({this.mediaCount = 0, this.documentCount = 0});

  final int mediaCount;
  final int documentCount;

  bool get hasSupportedFiles => mediaCount > 0 || documentCount > 0;

  String get label {
    if (mediaCount > 0 && documentCount > 0) {
      return '松开导入音视频与阅读文档';
    }
    if (mediaCount > 1) {
      return '松开导入 $mediaCount 个音视频文件';
    }
    if (mediaCount == 1) {
      return '松开导入音视频';
    }
    if (documentCount > 1) {
      return '松开导入 $documentCount 个阅读文档';
    }
    return '松开导入阅读文档';
  }

  String get hint {
    if (mediaCount > 0 && documentCount > 0) {
      return '音视频与阅读文档将分别载入对应工作台';
    }
    if (mediaCount > 0) {
      return '支持 mp3、m4a、wav、mp4、mkv 等常见格式';
    }
    return '支持 pdf、epub、md、txt、html 文档';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FileDropHoverState &&
          other.mediaCount == mediaCount &&
          other.documentCount == documentCount;

  @override
  int get hashCode => Object.hash(mediaCount, documentCount);
}

/// 根据待拖入路径分类统计受支持的音视频与文档数量；无受支持文件时返回 `null`。
FileDropHoverState? classifyDroppedPaths(List<String> paths) {
  var mediaCount = 0;
  var documentCount = 0;
  for (final raw in paths) {
    final path = raw.trim();
    if (path.isEmpty) continue;
    if (isSupportedMediaDropPath(path)) {
      mediaCount++;
    } else if (isSupportedDocumentDropPath(path)) {
      documentCount++;
    }
  }
  if (mediaCount == 0 && documentCount == 0) return null;
  return FileDropHoverState(
    mediaCount: mediaCount,
    documentCount: documentCount,
  );
}

/// 单次拖放操作分类后的受支持路径批次（便于混合拖放时统一路由）。
@immutable
class FileDropBatch {
  const FileDropBatch({
    this.mediaPaths = const <String>[],
    this.documentPaths = const <String>[],
  });

  final List<String> mediaPaths;
  final List<String> documentPaths;

  bool get hasMedia => mediaPaths.isNotEmpty;
  bool get hasDocuments => documentPaths.isNotEmpty;
  bool get isMixed => hasMedia && hasDocuments;
}

/// 监听 Windows 原生 `IDropTarget` / `WM_DROPFILES` 拖放通道并广播悬停状态与文件路径。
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
  final StreamController<List<String>> _documentBatchController =
      StreamController<List<String>>.broadcast();
  final StreamController<FileDropBatch> _batchController =
      StreamController<FileDropBatch>.broadcast();
  final StreamController<FileDropHoverState?> _hoverController =
      StreamController<FileDropHoverState?>.broadcast();
  FileDropHoverState? _hoverState;

  Stream<String> get onMediaFileDropped => _mediaController.stream;
  Stream<List<String>> get onMediaFilesDropped => _mediaBatchController.stream;
  Stream<String> get onDocumentFileDropped => _documentController.stream;
  Stream<List<String>> get onDocumentFilesDropped =>
      _documentBatchController.stream;
  Stream<FileDropBatch> get onBatchDropped => _batchController.stream;
  Stream<FileDropHoverState?> get onHoverStateChanged =>
      _hoverController.stream;
  FileDropHoverState? get currentHoverState => _hoverState;

  Future<Object?> _handleCall(MethodCall call) async {
    switch (call.method) {
      case 'onDragEnter':
        if (call.arguments is List) {
          injectDragEnter(_extractPaths(call.arguments as List));
        }
      case 'onDragLeave':
        injectDragLeave();
      case 'onFilesDropped':
        if (call.arguments is List) {
          injectDroppedFiles(_extractPaths(call.arguments as List));
        } else {
          injectDragLeave();
        }
    }
    return null;
  }

  static List<String> _extractPaths(List<dynamic> raw) => <String>[
    for (final item in raw)
      if (item is String && item.trim().isNotEmpty) item.trim(),
  ];

  void _setHoverState(FileDropHoverState? next) {
    if (_hoverState == next) return;
    _hoverState = next;
    _hoverController.add(next);
  }

  /// 更新拖入悬停预览状态（无受支持文件时不展示引导层）。
  void injectDragEnter(List<String> paths) {
    _setHoverState(classifyDroppedPaths(paths));
  }

  /// 清除拖入悬停引导状态。
  void injectDragLeave() {
    _setHoverState(null);
  }

  /// 过滤受支持的音视频与文档路径并广播，返回首个被接收的路径（便于测试直接注入）。
  String? injectDroppedFiles(List<String> paths) {
    _setHoverState(null);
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

    final unmodifiableMedia = List<String>.unmodifiable(mediaPaths);
    final unmodifiableDocuments = List<String>.unmodifiable(documentPaths);
    if (unmodifiableMedia.isNotEmpty || unmodifiableDocuments.isNotEmpty) {
      _batchController.add(
        FileDropBatch(
          mediaPaths: unmodifiableMedia,
          documentPaths: unmodifiableDocuments,
        ),
      );
    }
    if (unmodifiableMedia.isNotEmpty) {
      _mediaBatchController.add(unmodifiableMedia);
      for (final path in unmodifiableMedia) {
        _mediaController.add(path);
      }
    }
    if (unmodifiableDocuments.isNotEmpty) {
      _documentBatchController.add(unmodifiableDocuments);
      for (final path in unmodifiableDocuments) {
        _documentController.add(path);
      }
    }
    return firstAccepted;
  }
}
