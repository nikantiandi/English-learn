import 'package:material_ui/material_ui.dart';

import '../../theme.dart';
import '../../utils.dart';
import '../ui_primitives.dart';
import 'study_widgets.dart';

class StudyPlayerDock extends StatelessWidget {
  const StudyPlayerDock({
    super.key,
    required this.hasAudio,
    required this.playing,
    required this.ready,
    required this.position,
    required this.positionSeconds,
    required this.duration,
    required this.active,
    required this.total,
    this.volume = 100.0,
    this.muted = false,
    this.onVolumeChanged,
    this.onToggleMute,
    required this.onTogglePlay,
    required this.onSeekStart,
    required this.onPositionChanged,
    required this.onSeekEnd,
    required this.onPrevious,
    required this.onReplay,
    required this.onNext,
    required this.onCurrentSentence,
  });

  final bool hasAudio;
  final ValueNotifier<bool> playing;
  final ValueNotifier<bool> ready;
  final ValueNotifier<Duration> position;
  final ValueNotifier<int> positionSeconds;
  final ValueNotifier<Duration> duration;
  final ValueNotifier<int> active;
  final int total;
  final double volume;
  final bool muted;
  final ValueChanged<double>? onVolumeChanged;
  final VoidCallback? onToggleMute;
  final VoidCallback onTogglePlay;
  final VoidCallback onSeekStart;
  final ValueChanged<double> onPositionChanged;
  final ValueChanged<double> onSeekEnd;
  final VoidCallback onPrevious;
  final VoidCallback onReplay;
  final VoidCallback onNext;
  final VoidCallback onCurrentSentence;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('study-player-dock'),
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 4),
      padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
      decoration: BoxDecoration(
        color: context.palette.panel,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: context.palette.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 12,
            offset: Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        children: [
          _PlayPauseButton(
            hasAudio: hasAudio,
            playing: playing,
            onTogglePlay: onTogglePlay,
          ),
          const SizedBox(width: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 46),
            child: ValueListenableBuilder<int>(
              valueListenable: positionSeconds,
              builder: (context, seconds, _) => Text(
                formatClock(Duration(seconds: seconds)),
                textAlign: TextAlign.right,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: 12,
                  color: context.palette.inkSoft,
                  fontFamily: 'Consolas',
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(child: _progressSlider()),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 46),
            child: ValueListenableBuilder<Duration>(
              valueListenable: duration,
              builder: (context, duration, _) => Text(
                formatClock(duration),
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: 12,
                  color: context.palette.muted,
                  fontFamily: 'Consolas',
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Container(width: 1, height: 18, color: context.palette.cardBorder),
          const SizedBox(width: 10),
          StudyCompactStepButton(
            key: const ValueKey('study-prev-line'),
            icon: Icons.skip_previous_rounded,
            tooltip: '上一句 (↑)',
            enabled: total > 0,
            onTap: onPrevious,
          ),
          const SizedBox(width: 4),
          StudyCompactStepButton(
            key: const ValueKey('study-replay-line'),
            icon: Icons.replay_rounded,
            tooltip: '重听本句 (R)',
            enabled: total > 0,
            onTap: onReplay,
          ),
          const SizedBox(width: 4),
          StudyCompactStepButton(
            key: const ValueKey('study-next-line'),
            icon: Icons.skip_next_rounded,
            tooltip: '下一句 (↓)',
            enabled: total > 0,
            onTap: onNext,
          ),
          const SizedBox(width: 6),
          _SentenceCounterButton(
            active: active,
            total: total,
            onCurrentSentence: onCurrentSentence,
          ),
          if (onToggleMute != null || onVolumeChanged != null) ...[
            const SizedBox(width: 6),
            _VolumeControl(
              volume: volume,
              muted: muted,
              enabled: hasAudio,
              onToggleMute: onToggleMute,
              onVolumeChanged: onVolumeChanged,
            ),
          ],
        ],
      ),
    );
  }

  Widget _progressSlider() {
    return Semantics(
      label: '播放进度条',
      child: SizedBox(
        height: 32,
        child: ValueListenableBuilder<bool>(
          valueListenable: ready,
          builder: (context, ready, _) {
            return ValueListenableBuilder<Duration>(
              valueListenable: position,
              builder: (context, position, _) {
                return ValueListenableBuilder<Duration>(
                  valueListenable: duration,
                  builder: (_, duration, _) {
                    final maxMs = duration.inMilliseconds > 0
                        ? duration.inMilliseconds.toDouble()
                        : 1.0;
                    final value = position.inMilliseconds
                        .clamp(0, maxMs.round())
                        .toDouble();
                    return Slider(
                      min: 0,
                      max: maxMs,
                      value: value,
                      semanticFormatterCallback: (ms) =>
                          formatClock(Duration(milliseconds: ms.round())),
                      onChangeStart: ready ? (_) => onSeekStart() : null,
                      onChanged: ready ? onPositionChanged : null,
                      onChangeEnd: ready ? onSeekEnd : null,
                    );
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _PlayPauseButton extends StatefulWidget {
  const _PlayPauseButton({
    required this.hasAudio,
    required this.playing,
    required this.onTogglePlay,
  });

  final bool hasAudio;
  final ValueNotifier<bool> playing;
  final VoidCallback onTogglePlay;

  @override
  State<_PlayPauseButton> createState() => _PlayPauseButtonState();
}

class _PlayPauseButtonState extends State<_PlayPauseButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.hasAudio;
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    final Color bg;
    if (!enabled) {
      bg = context.palette.borderStrong.withValues(alpha: 0.55);
    } else if (_pressed) {
      bg = context.palette.accent.withValues(alpha: 0.88);
    } else if (_hovered) {
      bg = Color.lerp(
        context.palette.accent,
        context.palette.isDark ? Colors.white : context.palette.green,
        0.12,
      )!;
    } else {
      bg = context.palette.accent;
    }

    final fg = !enabled ? context.palette.muted : context.palette.onAccent;

    return ValueListenableBuilder<bool>(
      valueListenable: widget.playing,
      builder: (context, playing, _) {
        final label = !enabled
            ? '当前无音频'
            : playing
            ? '暂停 (空格)'
            : '播放 (空格)';
        return Semantics(
          button: true,
          enabled: enabled,
          label: label,
          child: Tooltip(
            message: label,
            child: TactilePress(
              enabled: enabled,
              pressedScale: 0.92,
              child: AnimatedContainer(
                duration: disableAnimations
                    ? Duration.zero
                    : const Duration(milliseconds: 120),
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: bg,
                  boxShadow: [
                    if (_focused && enabled)
                      BoxShadow(
                        color: context.palette.focusRing,
                        spreadRadius: 2.5,
                        blurRadius: 0,
                      ),
                    if (enabled)
                      BoxShadow(
                        color: context.palette.accent.withValues(alpha: 0.24),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    splashFactory: NoSplash.splashFactory,
                    hoverColor: Colors.transparent,
                    highlightColor: Colors.transparent,
                    canRequestFocus: enabled,
                    mouseCursor: enabled
                        ? SystemMouseCursors.click
                        : SystemMouseCursors.basic,
                    onHover: (h) {
                      if (_hovered != h) setState(() => _hovered = h);
                    },
                    onHighlightChanged: (p) {
                      if (_pressed != p) setState(() => _pressed = p);
                    },
                    onFocusChange: (f) {
                      if (_focused != f) setState(() => _focused = f);
                    },
                    onTap: enabled ? widget.onTogglePlay : null,
                    child: Center(
                      child: Icon(
                        playing ? Icons.pause : Icons.play_arrow,
                        size: 22,
                        color: fg,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _VolumeControl extends StatelessWidget {
  const _VolumeControl({
    required this.volume,
    required this.muted,
    required this.enabled,
    this.onToggleMute,
    this.onVolumeChanged,
  });

  final double volume;
  final bool muted;
  final bool enabled;
  final VoidCallback? onToggleMute;
  final ValueChanged<double>? onVolumeChanged;

  @override
  Widget build(BuildContext context) {
    final effective = muted ? 0.0 : volume.clamp(0.0, 100.0);
    final icon = effective <= 0.1
        ? Icons.volume_off_rounded
        : (effective < 50 ? Icons.volume_down_rounded : Icons.volume_up_rounded);
    final width = MediaQuery.sizeOf(context).width;
    final showInlineSlider = width >= 980 && onVolumeChanged != null;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppIconButton(
          key: const ValueKey('study-volume-mute'),
          icon: icon,
          tooltip: muted ? '取消静音' : '静音 (${effective.round()}%)',
          semanticLabel: muted ? '取消静音' : '静音',
          size: AppControlSizes.iconButtonCompact,
          iconSize: 17,
          onPressed: enabled ? onToggleMute : null,
        ),
        if (showInlineSlider)
          SizedBox(
            width: 78,
            height: 28,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2.5,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5.5),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 11),
              ),
              child: Slider(
                key: const ValueKey('study-volume-slider'),
                min: 0,
                max: 100,
                value: effective,
                onChanged: enabled ? onVolumeChanged : null,
              ),
            ),
          ),
      ],
    );
  }
}

class _SentenceCounterButton extends StatefulWidget {
  const _SentenceCounterButton({
    required this.active,
    required this.total,
    required this.onCurrentSentence,
  });

  final ValueNotifier<int> active;
  final int total;
  final VoidCallback onCurrentSentence;

  @override
  State<_SentenceCounterButton> createState() => _SentenceCounterButtonState();
}

class _SentenceCounterButtonState extends State<_SentenceCounterButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.total > 0;
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    final bg = !enabled
        ? Colors.transparent
        : (_pressed
              ? context.palette.hover
              : (_hovered
                    ? context.palette.hover.withValues(alpha: 0.72)
                    : Colors.transparent));
    final borderColor = (_focused && enabled)
        ? context.palette.focusRing
        : (_hovered && enabled ? context.palette.border : Colors.transparent);

    return ValueListenableBuilder<int>(
      valueListenable: widget.active,
      builder: (context, active, _) {
        final label = widget.total == 0
            ? '0 / 0 句'
            : '第 ${active + 1} / ${widget.total} 句';
        return Semantics(
          button: true,
          enabled: enabled,
          label: '$label，点击定位到当前句',
          child: Tooltip(
            message: '点击定位到当前句',
            child: TactilePress(
              enabled: enabled,
              pressedScale: 0.96,
              child: Material(
                color: Colors.transparent,
                shape: const StadiumBorder(),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  splashFactory: NoSplash.splashFactory,
                  hoverColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  canRequestFocus: enabled,
                  mouseCursor: enabled
                      ? SystemMouseCursors.click
                      : SystemMouseCursors.basic,
                  onHover: (h) {
                    if (_hovered != h) setState(() => _hovered = h);
                  },
                  onHighlightChanged: (p) {
                    if (_pressed != p) setState(() => _pressed = p);
                  },
                  onFocusChange: (f) {
                    if (_focused != f) setState(() => _focused = f);
                  },
                  onTap: enabled ? widget.onCurrentSentence : null,
                  child: AnimatedContainer(
                    duration: disableAnimations
                        ? Duration.zero
                        : const Duration(milliseconds: 120),
                    constraints: const BoxConstraints(minHeight: 32),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                      border: Border.all(
                        color: borderColor,
                        width: (_focused && enabled) ? 2.0 : 1.0,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        color: enabled ? context.palette.inkSoft : context.palette.muted,
                        fontWeight: FontWeight.w500,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
