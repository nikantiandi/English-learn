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
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.border),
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
          _playPauseButton(),
          const SizedBox(width: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 44),
            child: ValueListenableBuilder<int>(
              valueListenable: positionSeconds,
              builder: (context, seconds, _) => Text(
                formatClock(Duration(seconds: seconds)),
                textAlign: TextAlign.right,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: 11.5,
                  color: AppColors.inkSoft,
                  fontFamily: 'Consolas',
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(child: _progressSlider()),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 44),
            child: ValueListenableBuilder<Duration>(
              valueListenable: duration,
              builder: (context, duration, _) => Text(
                formatClock(duration),
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: 11.5,
                  color: AppColors.muted,
                  fontFamily: 'Consolas',
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Container(width: 1, height: 18, color: AppColors.cardBorder),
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
          _sentenceCounter(),
        ],
      ),
    );
  }

  Widget _playPauseButton() {
    return ValueListenableBuilder<bool>(
      valueListenable: playing,
      builder: (context, playing, _) {
        final label = !hasAudio
            ? '当前无音频'
            : playing
            ? '暂停 (空格)'
            : '播放 (空格)';
        return Semantics(
          button: true,
          enabled: hasAudio,
          label: label,
          child: Tooltip(
            message: label,
            child: TactilePress(
              enabled: hasAudio,
              pressedScale: 0.92,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: hasAudio
                      ? [
                          BoxShadow(
                            color: AppColors.accent.withValues(alpha: 0.24),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Material(
                  color: !hasAudio ? AppColors.borderStrong : AppColors.accent,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    splashFactory: NoSplash.splashFactory,
                    hoverColor: Colors.white.withValues(alpha: 0.08),
                    onTap: onTogglePlay,
                    child: SizedBox(
                      width: 38,
                      height: 38,
                      child: Icon(
                        playing ? Icons.pause : Icons.play_arrow,
                        size: 20,
                        color: !hasAudio
                            ? AppColors.inkSoft
                            : AppColors.onAccent,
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

  Widget _sentenceCounter() {
    return ValueListenableBuilder<int>(
      valueListenable: active,
      builder: (context, active, _) {
        final label = total == 0 ? '0 / 0 句' : '第 ${active + 1} / $total 句';
        return Semantics(
          button: total > 0,
          label: '$label，点击定位到当前句',
          child: Tooltip(
            message: '点击定位到当前句',
            child: TactilePress(
              enabled: total > 0,
              pressedScale: 0.96,
              child: Material(
                color: Colors.transparent,
                shape: const StadiumBorder(),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  splashFactory: NoSplash.splashFactory,
                  hoverColor: AppColors.hover,
                  onTap: total > 0 ? onCurrentSentence : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.inkSoft,
                        fontWeight: FontWeight.w500,
                        fontFeatures: [FontFeature.tabularFigures()],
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
