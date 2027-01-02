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
    this.subtitleFontScale = 1.0,
    this.loopPauseMs = 0,
    this.searchOpen = false,
    required this.onModeChanged,
    required this.onRateChanged,
    required this.onToggleWordLookup,
    required this.onToggleSentenceBySentence,
    required this.onToggleAutoFollow,
    this.onSubtitleFontScaleChanged,
    this.onLoopPauseMsChanged,
    this.onToggleSearch,
  });

  final StudyMode mode;
  final double rate;
  final List<double> speeds;
  final bool wordLookupEnabled;
  final bool sentenceBySentence;
  final bool autoFollow;
  final double subtitleFontScale;
  final int loopPauseMs;
  final bool searchOpen;
  final ValueChanged<StudyMode> onModeChanged;
  final ValueChanged<double> onRateChanged;
  final VoidCallback onToggleWordLookup;
  final VoidCallback onToggleSentenceBySentence;
  final VoidCallback onToggleAutoFollow;
  final ValueChanged<double>? onSubtitleFontScaleChanged;
  final ValueChanged<int>? onLoopPauseMsChanged;
  final VoidCallback? onToggleSearch;

  static const _fontScaleOptions = <(double, String)>[
    (0.9, '小字号'),
    (1.0, '标准字号'),
    (1.15, '大字号'),
    (1.3, '特大字号'),
  ];

  static const _loopPauseOptions = <(int, String)>[
    (0, '无停顿'),
    (800, '停顿 0.8s'),
    (1500, '停顿 1.5s'),
    (2500, '停顿 2.5s'),
  ];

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
              if (onLoopPauseMsChanged != null) _loopPauseChip(),
              if (onSubtitleFontScaleChanged != null) _fontScaleChip(),
              if (onToggleSearch != null)
                AppIconButton(
                  key: const ValueKey('study-search-toggle'),
                  icon: Icons.search_rounded,
                  tooltip: '搜索本集字幕 (Ctrl+F)',
                  semanticLabel: '搜索本集字幕',
                  size: AppControlSizes.iconButtonCompact,
                  iconSize: 16,
                  active: searchOpen,
                  bordered: true,
                  onPressed: onToggleSearch,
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

  Widget _fontScaleChip() {
    final label = switch (subtitleFontScale) {
      <= 0.94 => '字号 小',
      >= 1.25 => '字号 特大',
      >= 1.1 => '字号 大',
      _ => '字号',
    };
    return PopupMenuButton<double>(
      key: const ValueKey('study-font-scale-menu'),
      tooltip: '调节字幕字号',
      position: PopupMenuPosition.under,
      onSelected: onSubtitleFontScaleChanged,
      itemBuilder: (context) => [
        for (final option in _fontScaleOptions)
          PopupMenuItem<double>(
            value: option.$1,
            height: 34,
            child: Row(
              children: [
                if ((option.$1 - subtitleFontScale).abs() < 0.03)
                  Icon(Icons.check, size: 13, color: context.palette.greenDeep)
                else
                  const SizedBox(width: 13),
                const SizedBox(width: 6),
                Text(option.$2, style: const TextStyle(fontSize: 12.5)),
              ],
            ),
          ),
      ],
      child: AppDropdownTrigger(
        label: label,
        compact: true,
        active: (subtitleFontScale - 1.0).abs() >= 0.03,
        semanticLabel: '字幕字号 $label',
      ),
    );
  }

  Widget _loopPauseChip() {
    final label = loopPauseMs <= 0
        ? '跟读停顿'
        : '停顿 ${(loopPauseMs / 1000).toStringAsFixed(1)}s';
    return PopupMenuButton<int>(
      key: const ValueKey('study-loop-pause-menu'),
      tooltip: '单句循环时在句尾插入跟读停顿',
      position: PopupMenuPosition.under,
      onSelected: onLoopPauseMsChanged,
      itemBuilder: (context) => [
        for (final option in _loopPauseOptions)
          PopupMenuItem<int>(
            value: option.$1,
            height: 34,
            child: Row(
              children: [
                if (option.$1 == loopPauseMs)
                  Icon(Icons.check, size: 13, color: context.palette.greenDeep)
                else
                  const SizedBox(width: 13),
                const SizedBox(width: 6),
                Text(option.$2, style: const TextStyle(fontSize: 12.5)),
              ],
            ),
          ),
      ],
      child: AppDropdownTrigger(
        label: label,
        compact: true,
        active: loopPauseMs > 0,
        semanticLabel: '单句循环停顿 $label',
      ),
    );
  }
}
