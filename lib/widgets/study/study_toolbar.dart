import 'package:material_ui/material_ui.dart';

import '../../models.dart';
import '../../theme.dart';
import 'study_widgets.dart';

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
        color: AppColors.panelTint,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final controls = Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StudyToolbarToggleChip(
                key: const ValueKey('study-word-lookup'),
                icon: Icons.translate_rounded,
                label: '实时查词',
                active: wordLookupEnabled,
                tooltip: '悬停或点击英文单词实时查看释义 (D)',
                onTap: onToggleWordLookup,
              ),
              StudyToolbarToggleChip(
                key: const ValueKey('study-sentence-pause'),
                icon: Icons.pause_circle_outline,
                label: '逐句停顿',
                active: sentenceBySentence,
                tooltip: '每播完一句自动暂停，按空格接下一句 (P)',
                onTap: onToggleSentenceBySentence,
              ),
              StudyToolbarToggleChip(
                key: const ValueKey('study-auto-follow'),
                icon: autoFollow ? Icons.my_location : Icons.location_disabled,
                label: '自动跟随',
                active: autoFollow,
                tooltip: '播放或切句时自动滚动居中当前句 (F)',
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
                    color: AppColors.cardBorder,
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
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _modeButton('英文', StudyMode.en),
          _modeButton('中英', StudyMode.bilingual),
          _modeButton('盲听', StudyMode.blind),
        ],
      ),
    );
  }

  Widget _modeButton(String label, StudyMode mode) {
    final selected = this.mode == mode;
    return Semantics(
      button: true,
      selected: selected,
      label: '字幕模式：$label',
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          hoverColor: AppColors.hover,
          onTap: () => onModeChanged(mode),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: selected ? AppColors.accent : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected ? Colors.white : AppColors.inkSoft,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _speedChip() {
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
                  const Icon(Icons.check, size: 13, color: AppColors.greenDeep)
                else
                  const SizedBox(width: 13),
                const SizedBox(width: 6),
                Text(_speedLabel(speed), style: const TextStyle(fontSize: 12)),
              ],
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Text(
              _speedLabel(rate),
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: AppColors.inkSoft,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 2),
            const Icon(Icons.expand_more, size: 12, color: AppColors.muted),
          ],
        ),
      ),
    );
  }

  String _speedLabel(double speed) {
    if (speed == 1.0) return '1.0×';
    final text = speed.toStringAsFixed(2);
    return '${text.endsWith('0') ? text.substring(0, text.length - 1) : text}×';
  }
}
