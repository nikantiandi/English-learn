import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/overlay_guard_service.dart';
import '../theme.dart';
import 'ui_primitives.dart';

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
    final messageText = Text(
      '检测到「$names」正在接管本软件画面，可能导致明显卡顿。建议在对应软件的黑名单/排除列表中忽略 ${OverlayGuardService.executableName} 并关闭对其加速。',
      style: TextStyle(fontSize: 13, height: 1.45, color: context.palette.ink),
    );
    final actionsWrap = Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        AppButton(
          key: const Key('overlay-warning-copy-button'),
          onPressed: _copyExecutableName,
          icon: _copied ? Icons.check_rounded : Icons.copy_rounded,
          label: _copied ? '已复制' : '复制进程名',
          variant: AppButtonVariant.secondary,
          size: AppButtonSize.compact,
          foregroundColor: context.palette.ink,
          backgroundColor: context.palette.panel,
          borderColor: context.palette.highlightBorder,
        ),
        AppButton(
          key: const Key('overlay-warning-dismiss-button'),
          onPressed: widget.onDismiss,
          label: '知道了',
          variant: AppButtonVariant.ghost,
          size: AppButtonSize.compact,
          foregroundColor: context.palette.inkSoft,
        ),
      ],
    );

    return Container(
      key: const Key('overlay-warning-banner'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: context.palette.highlight,
        border: Border(
          bottom: BorderSide(color: context.palette.highlightBorder),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 720;
          if (narrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Icon(
                        Icons.warning_amber_rounded,
                        size: 18,
                        color: context.palette.starActive,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: messageText),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Padding(
                  padding: const EdgeInsets.only(left: 28),
                  child: actionsWrap,
                ),
              ],
            );
          }

          return Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                size: 18,
                color: context.palette.starActive,
              ),
              const SizedBox(width: 10),
              Expanded(child: messageText),
              const SizedBox(width: AppSpacing.md),
              actionsWrap,
            ],
          );
        },
      ),
    );
  }
}
