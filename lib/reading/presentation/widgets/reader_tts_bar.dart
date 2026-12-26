import 'package:material_ui/material_ui.dart';

import '../../../services/pronunciation_service.dart';
import '../../../theme.dart';
import '../../../widgets/ui_primitives.dart';
import '../../application/reading_tts_controller.dart';
import '../../services/reading_tts_service.dart';
import '../reader_colors.dart';

class ReaderTtsBar extends StatelessWidget {
  const ReaderTtsBar({
    super.key,
    required this.colors,
    required this.controller,
    required this.onPlayPause,
    required this.onStop,
    required this.onPrevious,
    required this.onNext,
    required this.onRateChanged,
    this.onAccentChanged,
    required this.onClose,
  });

  final ReaderColors colors;
  final ReadingTtsController controller;
  final VoidCallback onPlayPause;
  final VoidCallback onStop;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final ValueChanged<double> onRateChanged;
  final ValueChanged<PronunciationAccent>? onAccentChanged;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final sentence = controller.currentSentenceText ?? '';
    return Theme(
      data: readingDialogTheme(colors),
      child: Material(
        color: colors.panel,
        elevation: 8,
        child: SafeArea(
          top: false,
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: colors.border)),
            ),
            child: Row(
              children: [
                _TtsPlayPauseButton(
                  key: const ValueKey('reading-tts-play-pause'),
                  isPlaying: controller.isPlaying,
                  colors: colors,
                  onTap: onPlayPause,
                ),
                const SizedBox(width: 6),
                AppIconButton(
                  key: const ValueKey('reading-tts-stop'),
                  tooltip: '停止朗读',
                  onPressed: onStop,
                  icon: Icons.stop_rounded,
                  size: AppControlSizes.iconButton,
                  iconSize: 19,
                  color: colors.secondary,
                  focusRingColor: colors.focusRing,
                ),
                AppIconButton(
                  key: const ValueKey('reading-tts-previous'),
                  tooltip: '上一句',
                  onPressed: onPrevious,
                  icon: Icons.skip_previous_rounded,
                  size: AppControlSizes.iconButton,
                  iconSize: 19,
                  color: colors.secondary,
                  focusRingColor: colors.focusRing,
                ),
                AppIconButton(
                  key: const ValueKey('reading-tts-next'),
                  tooltip: '下一句',
                  onPressed: onNext,
                  icon: Icons.skip_next_rounded,
                  size: AppControlSizes.iconButton,
                  iconSize: 19,
                  color: colors.secondary,
                  focusRingColor: colors.focusRing,
                ),
                Container(
                  width: 1,
                  height: 22,
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  color: colors.cardBorder,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '第 ${controller.currentParagraphIndex + 1} 段 · '
                        '第 ${controller.currentSentenceIndex + 1} 句',
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.muted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        sentence,
                        style: TextStyle(fontSize: 13, color: colors.text),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                if (onAccentChanged != null) ...[
                  Semantics(
                    button: true,
                    label: '切换朗读口音，当前${controller.accent.label}',
                    child: Tooltip(
                      message: '切换美音 / 英音（需系统已安装对应语音包）',
                      child: AppChoiceChip(
                        key: const ValueKey('reading-tts-accent'),
                        label: controller.accent.label,
                        selected: controller.accent == PronunciationAccent.uk,
                        onTap: () => onAccentChanged!(
                          controller.accent == PronunciationAccent.us
                              ? PronunciationAccent.uk
                              : PronunciationAccent.us,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Semantics(
                  button: true,
                  label: '朗读语速 ${controller.rate}x',
                  child: PopupMenuButton<double>(
                    key: const ValueKey('reading-tts-rate'),
                    tooltip: '朗读语速',
                    color: colors.panel,
                    onSelected: onRateChanged,
                    itemBuilder: (context) => [
                      for (final rate in readingTtsRates)
                        PopupMenuItem(
                          value: rate,
                          child: Text(
                            '${rate}x',
                            style: TextStyle(
                              fontSize: 13,
                              color: controller.rate == rate
                                  ? colors.accent
                                  : colors.text,
                              fontWeight: controller.rate == rate
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                    ],
                    child: AppDropdownTrigger(
                      label: '${controller.rate}x',
                      icon: Icons.speed,
                      compact: true,
                      backgroundColor: colors.panelTint,
                      borderColor: colors.cardBorder,
                      foregroundColor: colors.secondary,
                      focusRingColor: colors.focusRing,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                AppIconButton(
                  key: const ValueKey('reading-tts-close'),
                  tooltip: '关闭朗读控制条',
                  onPressed: onClose,
                  icon: Icons.close,
                  size: AppControlSizes.iconButton,
                  iconSize: 17,
                  color: colors.secondary,
                  focusRingColor: colors.focusRing,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TtsPlayPauseButton extends StatefulWidget {
  const _TtsPlayPauseButton({
    super.key,
    required this.isPlaying,
    required this.colors,
    required this.onTap,
  });

  final bool isPlaying;
  final ReaderColors colors;
  final VoidCallback onTap;

  @override
  State<_TtsPlayPauseButton> createState() => _TtsPlayPauseButtonState();
}

class _TtsPlayPauseButtonState extends State<_TtsPlayPauseButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final label = widget.isPlaying ? '暂停朗读' : '继续朗读';
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        child: TactilePress(
          pressedScale: 0.95,
          child: Material(
            color: widget.colors.action,
            shape: CircleBorder(
              side: _focused
                  ? BorderSide(color: widget.colors.focusRing, width: 2.0)
                  : BorderSide.none,
            ),
            child: InkWell(
              customBorder: const CircleBorder(),
              splashFactory: NoSplash.splashFactory,
              onFocusChange: (focused) {
                if (_focused != focused) setState(() => _focused = focused);
              },
              onTap: widget.onTap,
              child: SizedBox(
                width: AppControlSizes.iconButtonLarge,
                height: AppControlSizes.iconButtonLarge,
                child: Icon(
                  widget.isPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  size: 21,
                  color: widget.colors.onAction,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
