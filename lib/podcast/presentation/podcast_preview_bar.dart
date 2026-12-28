import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme.dart';
import '../../utils.dart';
import '../../widgets/ui_primitives.dart';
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
    final toggleTooltip = hasError
        ? '重试试听'
        : (controller.previewPlaying ? '暂停试听' : '继续试听');

    final playToggle = AppIconButton(
      key: const ValueKey('podcast-preview-toggle'),
      tooltip: toggleTooltip,
      semanticLabel: toggleTooltip,
      icon: hasError
          ? Icons.refresh_rounded
          : (controller.previewPlaying
                ? Icons.pause_rounded
                : Icons.play_arrow_rounded),
      size: 36,
      iconSize: 18,
      active: controller.previewPlaying || !hasError,
      bordered: true,
      loading: controller.previewBuffering,
      onPressed: controller.previewBuffering
          ? null
          : (hasError
                ? controller.retryPreview
                : () => controller.togglePreview(episode)),
    );

    final replayButton = AppIconButton(
      tooltip: '快退 10 秒',
      semanticLabel: '快退 10 秒',
      icon: Icons.replay_10,
      size: 34,
      iconSize: 17,
      onPressed: (hasError || controller.previewBuffering)
          ? null
          : () => controller.skipPreviewBy(const Duration(seconds: -10)),
    );

    final forwardButton = AppIconButton(
      tooltip: '快进 10 秒',
      semanticLabel: '快进 10 秒',
      icon: Icons.forward_10,
      size: 34,
      iconSize: 17,
      onPressed: (hasError || controller.previewBuffering)
          ? null
          : () => controller.skipPreviewBy(const Duration(seconds: 10)),
    );

    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          episode.title,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: context.palette.ink,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 1),
        Text(
          controller.previewError ?? episode.showTitle,
          style: TextStyle(
            fontSize: 12,
            color: controller.previewError != null
                ? context.palette.danger
                : context.palette.muted,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );

    final retryButton = hasError
        ? Padding(
            padding: const EdgeInsets.only(left: 8),
            child: AppButton(
              key: const ValueKey('podcast-preview-retry'),
              label: '重试',
              variant: AppButtonVariant.ghost,
              size: AppButtonSize.compact,
              foregroundColor: context.palette.danger,
              onPressed: controller.retryPreview,
            ),
          )
        : const SizedBox.shrink();

    final closeButton = AppIconButton(
      key: const ValueKey('podcast-preview-close'),
      tooltip: '关闭试听',
      semanticLabel: '关闭试听',
      icon: Icons.close,
      size: 34,
      iconSize: 16,
      iconColor: context.palette.muted,
      onPressed: controller.stopPreview,
    );

    final sliderRow = ValueListenableBuilder<Duration>(
      valueListenable: controller.previewPositionNotifier,
      builder: (context, position, _) {
        final positionMs = position.inMilliseconds;
        final sliderMax = durationMs > 0 ? durationMs.toDouble() : 1.0;
        final sliderValue = durationMs > 0
            ? positionMs.clamp(0, durationMs).toDouble()
            : 0.0;
        return Row(
          children: [
            Text(
              formatClock(position),
              style: TextStyle(
                fontSize: 12,
                color: context.palette.inkSoft,
                fontFeatures: const [FontFeature.tabularFigures()],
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
                fontSize: 12,
                color: context.palette.muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        );
      },
    );

    return Container(
      key: const ValueKey('podcast-preview-bar'),
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
      decoration: BoxDecoration(
        color: context.palette.panelTint,
        border: Border(top: BorderSide(color: context.palette.border)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 700;
          if (compact) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    playToggle,
                    const SizedBox(width: 4),
                    replayButton,
                    forwardButton,
                    const SizedBox(width: 8),
                    Expanded(child: titleBlock),
                    retryButton,
                    const SizedBox(width: 4),
                    closeButton,
                  ],
                ),
                const SizedBox(height: 4),
                sliderRow,
              ],
            );
          }

          return Row(
            children: [
              playToggle,
              const SizedBox(width: 4),
              replayButton,
              forwardButton,
              const SizedBox(width: 10),
              Expanded(flex: 3, child: titleBlock),
              retryButton,
              const SizedBox(width: 12),
              Expanded(flex: 5, child: sliderRow),
              const SizedBox(width: 6),
              closeButton,
            ],
          );
        },
      ),
    );
  }
}
