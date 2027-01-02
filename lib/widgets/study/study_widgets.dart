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
    return AppChoiceChip(
      icon: icon,
      label: label,
      selected: active,
      tooltip: tooltip,
      semanticLabel: label,
      onTap: onTap,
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
      size: AppControlSizes.iconButtonCompact,
      iconSize: 17,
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
    return AppChoiceChip(
      icon: icon,
      label: label,
      selected: active,
      compact: true,
      tooltip: tooltip,
      semanticLabel: label,
      onTap: onTap,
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
    this.savedLemmas = const {},
    this.highlightQuery,
    this.isSearchCurrent = false,
    this.fontScale = 1.0,
    required this.onWordHoverEnter,
    required this.onWordHoverExit,
    required this.onWordTap,
    required this.onTap,
    required this.onStar,
    required this.onLoop,
    required this.onReveal,
    this.onCopy,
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
  final Set<String> savedLemmas;
  final String? highlightQuery;
  final bool isSearchCurrent;
  final double fontScale;
  final void Function(int tokenIndex, String word, Offset globalPosition)
  onWordHoverEnter;
  final void Function(int tokenIndex) onWordHoverExit;
  final void Function(int tokenIndex, String word, Offset globalPosition)
  onWordTap;
  final VoidCallback onTap;
  final VoidCallback onStar;
  final VoidCallback onLoop;
  final VoidCallback onReveal;
  final VoidCallback? onCopy;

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
          color: widget.active
              ? context.palette.highlight
              : (widget.isSearchCurrent
                    ? context.palette.greenSoft.withValues(alpha: 0.45)
                    : Colors.transparent),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: widget.isSearchCurrent
                ? context.palette.greenBorder
                : (widget.active
                      ? context.palette.highlightBorder
                      : (_hovered
                            ? context.palette.cardBorder
                            : Colors.transparent)),
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            hoverColor: context.palette.hover.withValues(alpha: 0.45),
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
                      color: context.palette.greenDeep,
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
                                ? context.palette.greenDeep
                                : context.palette.muted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          formatClock(widget.sentence.startTime),
                          style: TextStyle(
                            fontSize: 10,
                            color: context.palette.muted,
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
                              fontSize: 15.5 * widget.fontScale,
                              height: 1.6,
                              fontWeight: widget.active
                                  ? FontWeight.w500
                                  : FontWeight.w400,
                              color: context.palette.ink,
                            ),
                            enabled: widget.wordLookupEnabled,
                            activeTokenIndex: widget.activeLookupTokenIndex,
                            savedLemmas: widget.savedLemmas,
                            highlightQuery: widget.highlightQuery,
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
                                fontSize: 13.2 * widget.fontScale,
                                height: 1.62,
                                color: context.palette.inkSoft,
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
                          activeColor: context.palette.starActive,
                          activeForeground: context.palette.onStarActive,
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
                        if (widget.onCopy != null && !widget.hidden)
                          StudyLineAction(
                            key: ValueKey('study-copy-${widget.index}'),
                            icon: Icons.copy_outlined,
                            active: false,
                            tooltip: '复制本句',
                            onTap: widget.onCopy!,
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
              color: context.palette.skeleton,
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
                color: context.palette.skeleton,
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
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final background = widget.active
        ? (widget.activeColor ?? context.palette.accent)
        : (_hovered ? context.palette.hover : Colors.transparent);
    final foreground = widget.active
        ? (widget.activeForeground ?? context.palette.onAccent)
        : (_hovered ? context.palette.ink : context.palette.inkSoft);
    return Semantics(
      button: true,
      enabled: true,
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
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                splashFactory: NoSplash.splashFactory,
                hoverColor: Colors.transparent,
                highlightColor: Colors.transparent,
                onFocusChange: (focused) {
                  if (_focused != focused) setState(() => _focused = focused);
                },
                onTap: widget.onTap,
                child: AnimatedContainer(
                  duration: disableAnimations
                      ? Duration.zero
                      : const Duration(milliseconds: 120),
                  width: 32,
                  height: 32,
                  margin: const EdgeInsets.only(left: 2),
                  decoration: BoxDecoration(
                    color: background,
                    shape: BoxShape.circle,
                    border: _focused
                        ? Border.all(color: context.palette.focusRing, width: 2.0)
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: widget.icon != null
                      ? Icon(widget.icon, size: 16, color: foreground)
                      : Text(
                          widget.text ?? '',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: widget.active
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: foreground,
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
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(fontSize: 11.5, color: context.palette.muted),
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
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: context.palette.panelTint,
        borderRadius: BorderRadius.circular(5),
        border: Border(
          top: BorderSide(color: context.palette.borderStrong, width: 0.9),
          left: BorderSide(color: context.palette.borderStrong, width: 0.9),
          right: BorderSide(color: context.palette.borderStrong, width: 0.9),
          bottom: BorderSide(color: context.palette.borderStrong, width: 1.8),
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          fontFamily: 'Consolas',
          color: context.palette.inkSoft,
        ),
      ),
    );
  }
}

class StudyBackToTopButton extends StatefulWidget {
  const StudyBackToTopButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  State<StudyBackToTopButton> createState() => _StudyBackToTopButtonState();
}

class _StudyBackToTopButtonState extends State<StudyBackToTopButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final bg = _pressed
        ? context.palette.hover
        : (_hovered ? context.palette.hover.withValues(alpha: 0.9) : context.palette.panel);
    final borderColor = _focused
        ? context.palette.focusRing
        : (_hovered || _pressed ? context.palette.borderStrong : context.palette.border);
    final fg = _hovered || _pressed ? context.palette.ink : context.palette.inkSoft;

    return Semantics(
      button: true,
      enabled: true,
      label: '返回顶部 (Home)',
      child: Tooltip(
        message: '返回顶部 (Home)',
        child: TactilePress(
          pressedScale: 0.95,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.pill),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 10,
                  offset: Offset(0, 3),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              shape: const StadiumBorder(),
              child: InkWell(
                customBorder: const StadiumBorder(),
                splashFactory: NoSplash.splashFactory,
                hoverColor: Colors.transparent,
                highlightColor: Colors.transparent,
                onHover: (h) {
                  if (_hovered != h) setState(() => _hovered = h);
                },
                onHighlightChanged: (p) {
                  if (_pressed != p) setState(() => _pressed = p);
                },
                onFocusChange: (f) {
                  if (_focused != f) setState(() => _focused = f);
                },
                onTap: widget.onTap,
                child: AnimatedContainer(
                  duration: disableAnimations
                      ? Duration.zero
                      : const Duration(milliseconds: 120),
                  constraints: const BoxConstraints(
                    minHeight: AppControlSizes.buttonCompact,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                    border: Border.all(
                      color: borderColor,
                      width: _focused ? 2.0 : 1.0,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.vertical_align_top_rounded,
                        size: 15,
                        color: fg,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '顶部',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: fg,
                        ),
                      ),
                    ],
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
