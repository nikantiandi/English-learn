import 'package:material_ui/material_ui.dart';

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
    required this.onClose,
  });

  final ReaderColors colors;
  final ReadingTtsController controller;
  final VoidCallback onPlayPause;
  final VoidCallback onStop;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final ValueChanged<double> onRateChanged;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final sentence = controller.currentSentenceText ?? '';
    return Material(
      color: colors.panel,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: colors.border)),
          ),
          child: Row(
            children: [
              IconButton(
                key: const ValueKey('reading-tts-play-pause'),
                tooltip: controller.isPlaying ? '暂停朗读' : '继续朗读',
                onPressed: onPlayPause,
                icon: Icon(
                  controller.isPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  size: 22,
                  color: colors.accent,
                ),
              ),
              IconButton(
                key: const ValueKey('reading-tts-stop'),
                tooltip: '停止朗读',
                onPressed: onStop,
                icon: Icon(
                  Icons.stop_rounded,
                  size: 20,
                  color: colors.secondary,
                ),
              ),
              IconButton(
                key: const ValueKey('reading-tts-previous'),
                tooltip: '上一句',
                onPressed: onPrevious,
                icon: Icon(
                  Icons.skip_previous_rounded,
                  size: 20,
                  color: colors.secondary,
                ),
              ),
              IconButton(
                key: const ValueKey('reading-tts-next'),
                tooltip: '下一句',
                onPressed: onNext,
                icon: Icon(
                  Icons.skip_next_rounded,
                  size: 20,
                  color: colors.secondary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '第 ${controller.currentParagraphIndex + 1} 段 · '
                      '第 ${controller.currentSentenceIndex + 1} 句',
                      style: TextStyle(fontSize: 10.5, color: colors.muted),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      sentence,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: colors.text),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              PopupMenuButton<double>(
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
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.speed, size: 17, color: colors.secondary),
                      const SizedBox(width: 4),
                      Text(
                        '${controller.rate}x',
                        style: TextStyle(fontSize: 11, color: colors.secondary),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('reading-tts-close'),
                tooltip: '关闭朗读控制条',
                onPressed: onClose,
                icon: Icon(Icons.close, size: 18, color: colors.secondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
