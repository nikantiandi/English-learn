import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/overlay_guard_service.dart';
import '../theme.dart';

/// 检测到游戏加加等第三方游戏覆层注入时展示的一次性顶部引导条。
class OverlayWarningBanner extends StatefulWidget {
  const OverlayWarningBanner({
    super.key,
    required this.overlays,
    required this.onDismiss,
    this.onCopyExecutable,
  });

  final List<DetectedGameOverlay> overlays;
  final VoidCallback onDismiss;
  final Future<void> Function(String executableName)? onCopyExecutable;

  @override
  State<OverlayWarningBanner> createState() => _OverlayWarningBannerState();
}

class _OverlayWarningBannerState extends State<OverlayWarningBanner> {
  bool _copied = false;
  Timer? _resetTimer;

  Future<void> _copyExecutableName() async {
    try {
      if (widget.onCopyExecutable != null) {
        await widget.onCopyExecutable!(OverlayGuardService.executableName);
      } else {
        await Clipboard.setData(
          const ClipboardData(text: OverlayGuardService.executableName),
        );
      }
    } catch (_) {
      return;
    }
    if (!mounted) return;
    setState(() => _copied = true);
    _resetTimer?.cancel();
    _resetTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) {
        setState(() => _copied = false);
      }
    });
  }

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final names = OverlayGuardService.formatOverlayNames(widget.overlays);
    return Container(
      key: const Key('overlay-warning-banner'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.highlight,
        border: Border(
          bottom: BorderSide(color: AppColors.highlightBorder),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.warning_amber_rounded,
            size: 18,
            color: AppColors.starActive,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '检测到「$names」正在接管本软件画面，可能导致明显卡顿。建议在对应软件的黑名单/排除列表中忽略 ${OverlayGuardService.executableName} 并关闭对其加速。',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: AppColors.ink,
              ),
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton.icon(
            key: const Key('overlay-warning-copy-button'),
            onPressed: _copyExecutableName,
            icon: Icon(
              _copied ? Icons.check_rounded : Icons.copy_rounded,
              size: 14,
            ),
            label: Text(_copied ? '已复制' : '复制进程名'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.ink,
              backgroundColor: AppColors.panel,
              side: BorderSide(color: AppColors.highlightBorder),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: const Size(0, 30),
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            key: const Key('overlay-warning-dismiss-button'),
            onPressed: widget.onDismiss,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.inkSoft,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: const Size(0, 30),
              textStyle: const TextStyle(fontSize: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }
}
