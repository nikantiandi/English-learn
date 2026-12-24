import 'package:material_ui/material_ui.dart';

import '../state/mobile_app_state.dart';

String _formatDownloadSize(int bytes) {
  if (bytes <= 0) return '未知大小';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// Checks if the device is on a cellular network before starting uncached audio
/// downloads. Returns `true` if the download may proceed, `false` if cancelled.
Future<bool> confirmCellularDownloadIfNeeded(
  BuildContext context,
  MobileAppState state, {
  required int totalBytes,
  required String description,
}) async {
  if (state.cellularDownloadsApprovedThisSession) return true;
  final onCellular = await state.isOnCellularNetwork();
  if (!onCellular || !context.mounted) return true;

  final sizeLabel = _formatDownloadSize(totalBytes);
  final decision = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('移动数据下载提醒'),
      content: Text(
        '当前正在使用移动数据网络。$description（约 $sizeLabel），缓存完成后后续离线播放零流量，是否继续下载？',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, 'cancel'),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, 'session'),
          child: const Text('本次不再提示'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, 'once'),
          child: const Text('继续下载'),
        ),
      ],
    ),
  );
  if (decision == 'session') {
    state.approveCellularDownloadsForSession();
    return true;
  }
  return decision == 'once';
}
