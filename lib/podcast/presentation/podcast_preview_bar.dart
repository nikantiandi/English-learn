import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme.dart';
import '../../utils.dart';
import '../podcast_controller.dart';

class PodcastPreviewBar extends StatelessWidget {
  const PodcastPreviewBar({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PodcastController>();
    final episode = controller.previewEpisode;
    if (episode == null) return const SizedBox.shrink();

    final durationMs = controller.previewDuration.inMilliseconds;
    final hasError = controller.previewError != null;

    return Container(
      key: const ValueKey('podcast-preview-bar'),
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.panelTint,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _IconCircleButton(
                key: const ValueKey('podcast-preview-toggle'),
                tooltip: hasError
                    ? '重试试听'
                    : (controller.previewPlaying ? '暂停试听' : '继续试听'),
                icon: controller.previewBuffering
                    ? null
                    : (hasError
                          ? Icons.refresh_rounded
                          : (controller.previewPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded)),
                loading: controller.previewBuffering,
                onTap: hasError
                    ? controller.retryPreview
                    : () => controller.togglePreview(episode),
              ),
              const SizedBox(width: 6),
              IconButton(
                tooltip: '快退 10 秒',
                onPressed: (hasError || controller.previewBuffering)
                    ? null
                    : () => controller.skipPreviewBy(
                          const Duration(seconds: -10),
                        ),
                icon: const Icon(Icons.replay_10, size: 17),
                color: AppColors.inkSoft,
                constraints: const BoxConstraints.tightFor(
                  width: 30,
                  height: 30,
                ),
                padding: EdgeInsets.zero,
              ),
              IconButton(
                tooltip: '快进 10 秒',
                onPressed: (hasError || controller.previewBuffering)
                    ? null
                    : () => controller.skipPreviewBy(
                          const Duration(seconds: 10),
                        ),
                icon: const Icon(Icons.forward_10, size: 17),
                color: AppColors.inkSoft,
                constraints: const BoxConstraints.tightFor(
                  width: 30,
                  height: 30,
                ),
                padding: EdgeInsets.zero,
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      episode.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      controller.previewError ?? episode.showTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: controller.previewError != null
                            ? AppColors.danger
                            : AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              if (hasError)
                TextButton(
                  key: const ValueKey('podcast-preview-retry'),
                  onPressed: controller.retryPreview,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    minimumSize: const Size(0, 28),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    textStyle: const TextStyle(fontSize: 11),
                  ),
                  child: const Text('重试'),
                ),
              const SizedBox(width: 12),
              Expanded(
                flex: 5,
                child: ValueListenableBuilder<Duration>(
                  valueListenable: controller.previewPositionNotifier,
                  builder: (context, position, _) {
                    final positionMs = position.inMilliseconds;
                    final sliderMax = durationMs > 0
                        ? durationMs.toDouble()
                        : 1.0;
                    final sliderValue = durationMs > 0
                        ? positionMs.clamp(0, durationMs).toDouble()
                        : 0.0;
                    return Row(
                      children: [
                        Text(
                          formatClock(position),
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.inkSoft,
                          ),
                        ),
                        Expanded(
                          child: Slider(
                            value: sliderValue,
                            min: 0,
                            max: sliderMax,
                            onChanged:
                                (!hasError &&
                                    !controller.previewBuffering &&
                                    durationMs > 0)
                                ? (val) => controller.seekPreview(
                                    Duration(milliseconds: val.round()),
                                  )
                                : null,
                          ),
                        ),
                        Text(
                          formatClock(controller.previewDuration),
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                key: const ValueKey('podcast-preview-close'),
                tooltip: '关闭试听',
                onPressed: controller.stopPreview,
                icon: const Icon(Icons.close, size: 16),
                color: AppColors.muted,
                constraints: const BoxConstraints.tightFor(
                  width: 30,
                  height: 30,
                ),
                padding: EdgeInsets.zero,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _IconCircleButton extends StatelessWidget {
  const _IconCircleButton({
    super.key,
    required this.tooltip,
    required this.onTap,
    this.icon,
    this.loading = false,
  });

  final String tooltip;
  final VoidCallback onTap;
  final IconData? icon;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.accent,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 32,
            height: 32,
            child: Center(
              child: loading
                  ? SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.8,
                        color: AppColors.onAccent,
                      ),
                    )
                  : Icon(icon, size: 18, color: AppColors.onAccent),
            ),
          ),
        ),
      ),
    );
  }
}
