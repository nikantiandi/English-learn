import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme.dart';
import '../../utils.dart';
import '../../widgets/ui_primitives.dart';
import '../podcast_controller.dart';
import '../podcast_models.dart';

class PodcastPreviewBar extends StatelessWidget {
  const PodcastPreviewBar({super.key, this.onClipFromPreview});

  final void Function(PodcastEpisode episode, Duration position)?
  onClipFromPreview;

  static const _previewSpeeds = <double>[0.75, 1.0, 1.25, 1.5];

  String _speedLabel(double speed) {
    if (speed == 1.0) return '1.0×';
    final text = speed.toStringAsFixed(2);
    return '${text.endsWith('0') ? text.substring(0, text.length - 1) : text}×';
  }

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

    final speedButton = PopupMenuButton<double>(
      key: const ValueKey('podcast-preview-speed'),
      tooltip: '试听倍速',
      position: PopupMenuPosition.over,
      onSelected: controller.setPreviewRate,
      itemBuilder: (context) => [
        for (final speed in _previewSpeeds)
          PopupMenuItem<double>(
            value: speed,
            height: 32,
            child: Row(
              children: [
                if ((speed - controller.previewRate).abs() < 0.01)
                  Icon(Icons.check, size: 13, color: context.palette.greenDeep)
                else
                  const SizedBox(width: 13),
                const SizedBox(width: 6),
                Text(
                  _speedLabel(speed),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
      ],
      child: AppDropdownTrigger(
        label: _speedLabel(controller.previewRate),
        compact: true,
        active: (controller.previewRate - 1.0).abs() > 0.01,
        semanticLabel: '试听倍速 ${_speedLabel(controller.previewRate)}',
      ),
    );

    final effectiveVolume = controller.previewMuted
        ? 0.0
        : controller.previewVolume;
    final muteButton = AppIconButton(
      key: const ValueKey('podcast-preview-mute'),
      tooltip: controller.previewMuted
          ? '取消静音'
          : '静音 (${effectiveVolume.round()}%)',
      semanticLabel: controller.previewMuted ? '取消静音' : '静音',
      icon: effectiveVolume <= 0.1
          ? Icons.volume_off_rounded
          : Icons.volume_up_rounded,
      size: 32,
      iconSize: 16,
      iconColor: context.palette.inkSoft,
      onPressed: controller.togglePreviewMute,
    );

    final clipButton = onClipFromPreview == null
        ? const SizedBox.shrink()
        : AppButton(
            key: const ValueKey('podcast-preview-clip'),
            label: '从此处剪辑',
            icon: Icons.content_cut_rounded,
            variant: AppButtonVariant.secondary,
            size: AppButtonSize.compact,
            foregroundColor: context.palette.greenDeep,
            onPressed: () =>
                onClipFromPreview!(episode, controller.previewPosition),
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
          final compact = constraints.maxWidth < 860;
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
                    const SizedBox(width: 6),
                    speedButton,
                    muteButton,
                    if (onClipFromPreview != null) ...[
                      const SizedBox(width: 4),
                      clipButton,
                    ],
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
              const SizedBox(width: 10),
              Expanded(flex: 4, child: sliderRow),
              const SizedBox(width: 8),
              speedButton,
              const SizedBox(width: 2),
              muteButton,
              if (onClipFromPreview != null) ...[
                const SizedBox(width: 6),
                clipButton,
              ],
              const SizedBox(width: 4),
              closeButton,
            ],
          );
        },
      ),
    );
  }
}
