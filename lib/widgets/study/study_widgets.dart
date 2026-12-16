import 'package:material_ui/material_ui.dart';

import '../../theme.dart';
import '../../utils.dart';
import '../../models.dart';
import '../study_word_popover.dart';
import '../ui_primitives.dart';

class StudyHeaderTogglePill extends StatelessWidget {
  const StudyHeaderTogglePill({
    super.key,
    required this.icon,
    required this.label,
    required this.active,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: active,
      label: label,
      child: Tooltip(
        message: tooltip,
        child: TactilePress(
          pressedScale: 0.96,
          child: Material(
            color: active ? AppColors.greenSoft : AppColors.panel,
            shape: const StadiumBorder(),
            child: InkWell(
              customBorder: const StadiumBorder(),
              splashFactory: NoSplash.splashFactory,
              hoverColor: AppColors.hover,
              onTap: onTap,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 130),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: active ? AppColors.greenBorder : AppColors.border,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      icon,
                      size: 14,
                      color: active ? AppColors.greenDeep : AppColors.inkSoft,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                        color: active ? AppColors.greenDeep : AppColors.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class StudyCompactStepButton extends StatelessWidget {
  const StudyCompactStepButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppIconButton(
      icon: icon,
      tooltip: tooltip,
      semanticLabel: tooltip,
      size: 30,
      iconSize: 16,
      bordered: true,
      onPressed: enabled ? onTap : null,
    );
  }
}

class StudyToolbarToggleChip extends StatelessWidget {
  const StudyToolbarToggleChip({
    super.key,
    required this.icon,
    required this.label,
    required this.active,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: active,
      label: label,
      child: Tooltip(
        message: tooltip,
        child: TactilePress(
          pressedScale: 0.96,
          child: Material(
            color: active ? AppColors.greenSoft : AppColors.panel,
            shape: const StadiumBorder(),
            child: InkWell(
              customBorder: const StadiumBorder(),
              splashFactory: NoSplash.splashFactory,
              hoverColor: AppColors.hover,
              onTap: onTap,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 130),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: active ? AppColors.greenBorder : AppColors.border,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      icon,
                      size: 13.5,
                      color: active ? AppColors.greenDeep : AppColors.inkSoft,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                        color: active ? AppColors.greenDeep : AppColors.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class StudyLineTile extends StatefulWidget {
  const StudyLineTile({
    super.key,
    required this.index,
    required this.sentence,
    required this.active,
    required this.hidden,
    required this.showChinese,
    required this.looping,
    required this.starred,
    required this.showReveal,
    required this.revealLabel,
    required this.revealTooltip,
    required this.revealActive,
    required this.wordLookupEnabled,
    required this.activeLookupTokenIndex,
    required this.onWordHoverEnter,
    required this.onWordHoverExit,
    required this.onWordTap,
    required this.onTap,
    required this.onStar,
    required this.onLoop,
    required this.onReveal,
  });

  final int index;
  final Sentence sentence;
  final bool active;
  final bool hidden;
  final bool showChinese;
  final bool looping;
  final bool starred;
  final bool showReveal;
  final String revealLabel;
  final String revealTooltip;
  final bool revealActive;
  final bool wordLookupEnabled;
  final int? activeLookupTokenIndex;
  final void Function(int tokenIndex, String word, Offset globalPosition)
  onWordHoverEnter;
  final void Function(int tokenIndex) onWordHoverExit;
  final void Function(int tokenIndex, String word, Offset globalPosition)
  onWordTap;
  final VoidCallback onTap;
  final VoidCallback onStar;
  final VoidCallback onLoop;
  final VoidCallback onReveal;

  @override
  State<StudyLineTile> createState() => _StudyLineTileState();
}

class _StudyLineTileState extends State<StudyLineTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final emphasizeActions =
        widget.active ||
        _hovered ||
        widget.starred ||
        widget.looping ||
        widget.revealActive;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Container(
        margin: const EdgeInsets.only(bottom: 4),
        decoration: BoxDecoration(
          color: widget.active ? AppColors.highlight : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: widget.active
                ? AppColors.highlightBorder
                : (_hovered ? AppColors.cardBorder : Colors.transparent),
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            hoverColor: AppColors.hover.withValues(alpha: 0.45),
            onTap: widget.onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 11, 10, 11),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    width: 3,
                    height: widget.active ? 28 : 0,
                    margin: const EdgeInsets.only(top: 3, right: 8),
                    decoration: BoxDecoration(
                      color: AppColors.greenDeep,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 42),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${widget.sentence.index}',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: widget.active
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: widget.active
                                ? AppColors.greenDeep
                                : AppColors.muted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          formatClock(widget.sentence.startTime),
                          style: TextStyle(
                            fontSize: 10,
                            color: AppColors.muted,
                            fontFamily: 'Consolas',
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (widget.hidden)
                          _placeholder()
                        else
                          InteractiveSentenceText(
                            text: widget.sentence.text,
                            style: TextStyle(
                              fontSize: 15.5,
                              height: 1.6,
                              fontWeight: widget.active
                                  ? FontWeight.w500
                                  : FontWeight.w400,
                              color: AppColors.ink,
                            ),
                            enabled: widget.wordLookupEnabled,
                            activeTokenIndex: widget.activeLookupTokenIndex,
                            onWordHoverEnter: widget.onWordHoverEnter,
                            onWordHoverExit: widget.onWordHoverExit,
                            onWordTap: widget.onWordTap,
                          ),
                        if (widget.showChinese)
                          Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: Text(
                              widget.sentence.zh,
                              style: TextStyle(
                                fontSize: 13.2,
                                height: 1.62,
                                color: AppColors.inkSoft,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 130),
                    opacity: emphasizeActions ? 1.0 : 0.36,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        StudyLineAction(
                          key: ValueKey('study-star-${widget.index}'),
                          icon: widget.starred
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
                          active: widget.starred,
                          activeColor: AppColors.starActive,
                          activeForeground: AppColors.onStarActive,
                          tooltip: widget.starred ? '取消难句收藏 (S)' : '收藏为难句 (S)',
                          onTap: widget.onStar,
                        ),
                        StudyLineAction(
                          key: ValueKey('study-loop-${widget.index}'),
                          icon: Icons.repeat,
                          active: widget.looping,
                          tooltip: '单句循环 (L)',
                          onTap: widget.onLoop,
                        ),
                        if (widget.showReveal)
                          StudyLineAction(
                            key: ValueKey('study-reveal-${widget.index}'),
                            text: widget.revealLabel,
                            active: widget.revealActive,
                            tooltip: widget.revealTooltip,
                            onTap: widget.onReveal,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _placeholder() {
    return Semantics(
      label: '盲听模式已隐藏字幕，按 V 逐级显示',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 9,
            decoration: BoxDecoration(
              color: AppColors.skeleton,
              borderRadius: BorderRadius.circular(5),
            ),
          ),
          const SizedBox(height: 6),
          FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: 0.55,
            child: Container(
              height: 9,
              decoration: BoxDecoration(
                color: AppColors.skeleton,
                borderRadius: BorderRadius.circular(5),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class StudyLineAction extends StatefulWidget {
  const StudyLineAction({
    super.key,
    this.icon,
    this.text,
    required this.active,
    this.activeColor,
    this.activeForeground,
    required this.tooltip,
    required this.onTap,
  });

  final IconData? icon;
  final String? text;
  final bool active;
  final Color? activeColor;
  final Color? activeForeground;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<StudyLineAction> createState() => _StudyLineActionState();
}

class _StudyLineActionState extends State<StudyLineAction> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final background = widget.active
        ? (widget.activeColor ?? AppColors.accent)
        : (_hovered ? AppColors.hover : Colors.transparent);
    return Semantics(
      button: true,
      toggled: widget.active,
      label: widget.tooltip,
      excludeSemantics: true,
      child: Tooltip(
        message: widget.tooltip,
        child: TactilePress(
          pressedScale: 0.92,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() => _hovered = false),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                customBorder: const CircleBorder(),
                splashFactory: NoSplash.splashFactory,
                hoverColor: Colors.transparent,
                onTap: widget.onTap,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: 28,
                  height: 28,
                  margin: const EdgeInsets.only(left: 2),
                  decoration: BoxDecoration(
                    color: background,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: widget.icon != null
                      ? Icon(
                          widget.icon,
                          size: 15,
                          color: widget.active
                              ? (widget.activeForeground ?? AppColors.onAccent)
                              : AppColors.inkSoft,
                        )
                      : Text(
                          widget.text ?? '',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: widget.active
                                ? AppColors.onAccent
                                : AppColors.inkSoft,
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class StudyHintItem extends StatelessWidget {
  const StudyHintItem({super.key, required this.keys, required this.label});

  final List<String> keys;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < keys.length; i++) ...[
          if (i > 0) const SizedBox(width: 2),
          StudyHintKey(text: keys[i]),
        ],
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(fontSize: 10.5, color: AppColors.muted),
        ),
      ],
    );
  }
}

class StudyHintKey extends StatelessWidget {
  const StudyHintKey({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.panelTint,
        borderRadius: BorderRadius.circular(5),
        border: Border(
          top: BorderSide(color: AppColors.borderStrong, width: 0.9),
          left: BorderSide(color: AppColors.borderStrong, width: 0.9),
          right: BorderSide(color: AppColors.borderStrong, width: 0.9),
          bottom: BorderSide(color: AppColors.borderStrong, width: 1.8),
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
          fontFamily: 'Consolas',
          color: AppColors.inkSoft,
        ),
      ),
    );
  }
}

class StudyBackToTopButton extends StatelessWidget {
  const StudyBackToTopButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '返回顶部 (Home)',
      child: TactilePress(
        pressedScale: 0.95,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            boxShadow: const [
              BoxShadow(
                color: Color(0x14000000),
                blurRadius: 10,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Material(
            color: AppColors.panel,
            shape: const StadiumBorder(),
            child: InkWell(
              customBorder: const StadiumBorder(),
              splashFactory: NoSplash.splashFactory,
              hoverColor: AppColors.hover,
              onTap: onTap,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.vertical_align_top_rounded,
                      size: 14,
                      color: AppColors.inkSoft,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '顶部',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 仅在当前句的激活状态真正翻转时重建，避免切句时重绘全部可见行。
class StudyActiveLineScope extends StatefulWidget {
  const StudyActiveLineScope({
    super.key,
    required this.activeListenable,
    required this.index,
    required this.builder,
  });

  final ValueNotifier<int> activeListenable;
  final int index;
  final Widget Function(BuildContext context, bool active) builder;

  @override
  State<StudyActiveLineScope> createState() => _StudyActiveLineScopeState();
}

class _StudyActiveLineScopeState extends State<StudyActiveLineScope> {
  late bool _active;

  @override
  void initState() {
    super.initState();
    _active = widget.activeListenable.value == widget.index;
    widget.activeListenable.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(covariant StudyActiveLineScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeListenable != widget.activeListenable) {
      oldWidget.activeListenable.removeListener(_onChanged);
      widget.activeListenable.addListener(_onChanged);
    }
    _active = widget.activeListenable.value == widget.index;
  }

  @override
  void dispose() {
    widget.activeListenable.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    final next = widget.activeListenable.value == widget.index;
    if (next != _active && mounted) {
      setState(() => _active = next);
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _active);
}
