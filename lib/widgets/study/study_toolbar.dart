import 'package:material_ui/material_ui.dart';

import '../../models.dart';
import '../../theme.dart';
import '../ui_primitives.dart';

class StudyToolbar extends StatelessWidget {
  const StudyToolbar({
    super.key,
    required this.mode,
    required this.rate,
    required this.speeds,
    required this.wordLookupEnabled,
    required this.sentenceBySentence,
    required this.autoFollow,
    required this.onModeChanged,
    required this.onRateChanged,
    required this.onToggleWordLookup,
    required this.onToggleSentenceBySentence,
    required this.onToggleAutoFollow,
  });

  final StudyMode mode;
  final double rate;
  final List<double> speeds;
  final bool wordLookupEnabled;
  final bool sentenceBySentence;
  final bool autoFollow;
  final ValueChanged<StudyMode> onModeChanged;
  final ValueChanged<double> onRateChanged;
  final VoidCallback onToggleWordLookup;
  final VoidCallback onToggleSentenceBySentence;
  final VoidCallback onToggleAutoFollow;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('study-toolbar'),
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: context.palette.panelTint,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: context.palette.cardBorder),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final controls = Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppChoiceChip(
                key: const ValueKey('study-word-lookup'),
                icon: Icons.translate_rounded,
                label: '实时查词',
                selected: wordLookupEnabled,
                compact: true,
                tooltip: '悬停或点击英文单词实时查看释义 (D)',
                semanticLabel: '实时查词',
                onTap: onToggleWordLookup,
              ),
              AppChoiceChip(
                key: const ValueKey('study-sentence-pause'),
                icon: Icons.pause_circle_outline,
                label: '逐句停顿',
                selected: sentenceBySentence,
                compact: true,
                tooltip: '每播完一句自动暂停，按空格接下一句 (P)',
                semanticLabel: '逐句停顿',
                onTap: onToggleSentenceBySentence,
              ),
              AppChoiceChip(
                key: const ValueKey('study-auto-follow'),
                icon: autoFollow ? Icons.my_location : Icons.location_disabled,
                label: '自动跟随',
                selected: autoFollow,
                compact: true,
                tooltip: '播放或切句时自动滚动居中当前句 (F)',
                semanticLabel: '自动跟随',
                onTap: onToggleAutoFollow,
              ),
            ],
          );

          return Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _modeSwitch(),
                  const SizedBox(width: 8),
                  Container(
                    width: 1,
                    height: 18,
                    color: context.palette.cardBorder,
                  ),
                  const SizedBox(width: 8),
                  _speedChip(),
                ],
              ),
              controls,
            ],
          );
        },
      ),
    );
  }

  Widget _modeSwitch() {
    return SlidingSegmentedControl<StudyMode>(
      value: mode,
      compact: true,
      onChanged: onModeChanged,
      options: const [
        SegmentedOption(value: StudyMode.en, label: '英文'),
        SegmentedOption(value: StudyMode.bilingual, label: '中英'),
        SegmentedOption(value: StudyMode.blind, label: '盲听'),
      ],
    );
  }

  Widget _speedChip() {
    final speedLabel = _speedLabel(rate);
    return PopupMenuButton<double>(
      tooltip: '播放速度 ([ / ] 调速)',
      position: PopupMenuPosition.under,
      onSelected: onRateChanged,
      itemBuilder: (context) => [
        for (final speed in speeds)
          PopupMenuItem<double>(
            value: speed,
            height: 34,
            child: Row(
              children: [
                if (speed == rate)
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
        label: speedLabel,
        compact: true,
        active: rate != 1.0,
        semanticLabel: '播放速度 $speedLabel',
      ),
    );
  }

  String _speedLabel(double speed) {
    if (speed == 1.0) return '1.0×';
    final text = speed.toStringAsFixed(2);
    return '${text.endsWith('0') ? text.substring(0, text.length - 1) : text}×';
  }
}
