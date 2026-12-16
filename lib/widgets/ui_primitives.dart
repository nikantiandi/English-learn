import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Desktop-grade tactile press detent (scale down gently on pointer down,
/// spring back smoothly on release) without intercepting GestureDetector /
/// InkWell / Button tap arenas.
class TactilePress extends StatefulWidget {
  const TactilePress({
    super.key,
    required this.child,
    this.enabled = true,
    this.pressedScale = 0.97,
    this.duration = const Duration(milliseconds: 130),
  });

  final Widget child;
  final bool enabled;
  final double pressedScale;
  final Duration duration;

  @override
  State<TactilePress> createState() => _TactilePressState();
}

class _TactilePressState extends State<TactilePress> {
  bool _pressed = false;

  void _setPressed(bool next) {
    if (!widget.enabled && next) return;
    if (_pressed == next) return;
    setState(() => _pressed = next);
  }

  @override
  void didUpdateWidget(covariant TactilePress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _pressed) {
      _pressed = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _pressed && widget.enabled ? widget.pressedScale : 1.0,
        duration: widget.duration,
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// Compact circular/pill desktop icon button with hover surface + subtle border
/// and 0.92 tactile press detent (Plan A: Antigravity-inspired restraint).
class AppIconButton extends StatefulWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = 30,
    this.iconSize = 15,
    this.active = false,
    this.bordered = false,
    this.danger = false,
    this.color,
    this.activeColor,
    this.semanticLabel,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;
  final double iconSize;
  final bool active;
  final bool bordered;
  final bool danger;
  final Color? color;
  final Color? activeColor;
  final String? semanticLabel;

  @override
  State<AppIconButton> createState() => _AppIconButtonState();
}

class _AppIconButtonState extends State<AppIconButton> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final Color fg;
    if (!enabled) {
      fg = AppColors.muted.withValues(alpha: 0.48);
    } else if (widget.danger) {
      fg = AppColors.danger;
    } else if (widget.active) {
      fg = widget.activeColor ?? AppColors.greenDeep;
    } else if (_hovered) {
      fg = widget.color ?? AppColors.ink;
    } else {
      fg = widget.color ?? AppColors.inkSoft;
    }

    final Color bg;
    if (!enabled) {
      bg = widget.bordered
          ? AppColors.panelTint.withValues(alpha: 0.55)
          : Colors.transparent;
    } else if (widget.danger && _hovered) {
      bg = AppColors.dangerSoft;
    } else if (widget.active) {
      bg = _hovered ? AppColors.hover : AppColors.greenSoft;
    } else if (_hovered) {
      bg = AppColors.hover;
    } else if (widget.bordered) {
      bg = AppColors.panelTint;
    } else {
      bg = Colors.transparent;
    }

    final Color borderColor;
    if (_focused) {
      borderColor = AppColors.focusRing;
    } else if (!enabled) {
      borderColor = widget.bordered
          ? AppColors.border.withValues(alpha: 0.5)
          : Colors.transparent;
    } else if (widget.danger && _hovered) {
      borderColor = AppColors.dangerBorder;
    } else if (widget.active) {
      borderColor = AppColors.greenBorder;
    } else if (_hovered) {
      borderColor = widget.bordered ? AppColors.borderStrong : AppColors.border;
    } else if (widget.bordered) {
      borderColor = AppColors.border;
    } else {
      borderColor = Colors.transparent;
    }

    Widget button = TactilePress(
      enabled: enabled,
      pressedScale: 0.92,
      child: FocusableActionDetector(
        enabled: enabled,
        mouseCursor: enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowHoverHighlight: (h) {
          if (_hovered != h) setState(() => _hovered = h);
        },
        onShowFocusHighlight: (f) {
          if (_focused != f) setState(() => _focused = f);
        },
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            onTap: widget.onPressed,
            customBorder: const CircleBorder(),
            splashFactory: NoSplash.splashFactory,
            hoverColor: Colors.transparent,
            highlightColor: AppColors.hover.withValues(alpha: 0.35),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              curve: Curves.easeOut,
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                color: bg,
                shape: BoxShape.circle,
                border: Border.all(
                  color: borderColor,
                  width: _focused ? 1.5 : 1,
                ),
              ),
              alignment: Alignment.center,
              child: Icon(widget.icon, size: widget.iconSize, color: fg),
            ),
          ),
        ),
      ),
    );

    if (widget.semanticLabel != null) {
      button = Semantics(
        button: true,
        enabled: enabled,
        label: widget.semanticLabel,
        child: button,
      );
    }

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      button = Tooltip(message: widget.tooltip!, child: button);
    }
    return button;
  }
}

/// Option descriptor for [SlidingSegmentedControl].
class SegmentedOption<T> {
  const SegmentedOption({
    required this.value,
    required this.label,
    this.icon,
    this.tooltip,
    this.key,
  });

  final T value;
  final String label;
  final IconData? icon;
  final String? tooltip;
  final Key? key;
}

/// Recessed-track segmented control with a smooth sliding solid-accent thumb.
/// Supports variable-width option labels cleanly across all layouts.
class SlidingSegmentedControl<T> extends StatefulWidget {
  const SlidingSegmentedControl({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.expand = false,
    this.compact = false,
  });

  final T value;
  final List<SegmentedOption<T>> options;
  final ValueChanged<T> onChanged;
  final bool expand;
  final bool compact;

  @override
  State<SlidingSegmentedControl<T>> createState() =>
      _SlidingSegmentedControlState<T>();
}

class _SlidingSegmentedControlState<T>
    extends State<SlidingSegmentedControl<T>> {
  final GlobalKey _trackKey = GlobalKey();
  late List<GlobalKey> _itemKeys;
  double? _thumbLeft;
  double? _thumbWidth;
  bool _hasAnimatedOnce = false;
  int? _hoveredIndex;

  @override
  void initState() {
    super.initState();
    _itemKeys = List.generate(widget.options.length, (_) => GlobalKey());
    _scheduleMeasure();
  }

  @override
  void didUpdateWidget(covariant SlidingSegmentedControl<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.options.length != widget.options.length) {
      _itemKeys = List.generate(widget.options.length, (_) => GlobalKey());
      _thumbLeft = null;
      _thumbWidth = null;
      _hasAnimatedOnce = false;
    }
    _scheduleMeasure();
  }

  void _scheduleMeasure() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _measureActiveThumb();
    });
  }

  void _measureActiveThumb() {
    final activeIdx = widget.options.indexWhere((o) => o.value == widget.value);
    if (activeIdx < 0 || activeIdx >= _itemKeys.length) return;
    final trackBox =
        _trackKey.currentContext?.findRenderObject() as RenderBox?;
    final itemBox =
        _itemKeys[activeIdx].currentContext?.findRenderObject() as RenderBox?;
    if (trackBox == null || itemBox == null || !trackBox.hasSize || !itemBox.hasSize) {
      return;
    }
    final offset = itemBox.localToGlobal(Offset.zero, ancestor: trackBox);
    final nextLeft = offset.dx;
    final nextWidth = itemBox.size.width;
    if (_thumbLeft != nextLeft || _thumbWidth != nextWidth) {
      setState(() {
        if (_thumbLeft != null) {
          _hasAnimatedOnce = true;
        }
        _thumbLeft = nextLeft;
        _thumbWidth = nextWidth;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final vPad = widget.compact ? 5.0 : 6.0;
    final hPad = widget.compact ? 10.0 : 12.0;
    final fontSize = widget.compact ? 11.5 : 12.0;
    final hasThumb = _thumbLeft != null && _thumbWidth != null;

    Widget buildOption(int index) {
      final opt = widget.options[index];
      final selected = opt.value == widget.value;
      final hovered = _hoveredIndex == index;

      Widget content = InkWell(
        key: opt.key,
        onTap: () => widget.onChanged(opt.value),
        borderRadius: BorderRadius.circular(7),
        splashFactory: NoSplash.splashFactory,
        hoverColor: Colors.transparent,
        highlightColor: Colors.transparent,
        onHover: (h) {
          if (h && _hoveredIndex != index) {
            setState(() => _hoveredIndex = index);
          } else if (!h && _hoveredIndex == index) {
            setState(() => _hoveredIndex = null);
          }
        },
        child: Container(
          key: _itemKeys[index],
          padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(7),
            // Fallback fill on frame 0 before measurement completes
            color: selected && !hasThumb
                ? AppColors.accent
                : (!selected && hovered
                      ? AppColors.hover.withValues(alpha: 0.65)
                      : Colors.transparent),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (opt.icon != null) ...[
                Icon(
                  opt.icon,
                  size: 13.5,
                  color: selected
                      ? AppColors.onAccent
                      : (hovered ? AppColors.ink : AppColors.inkSoft),
                ),
                const SizedBox(width: 5),
              ],
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 140),
                style: TextStyle(
                  fontFamily: 'Microsoft YaHei UI',
                  fontSize: fontSize,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected
                      ? AppColors.onAccent
                      : (hovered ? AppColors.ink : AppColors.inkSoft),
                ),
                child: Text(opt.label),
              ),
            ],
          ),
        ),
      );

      if (opt.tooltip != null && opt.tooltip!.isNotEmpty) {
        content = Tooltip(message: opt.tooltip!, child: content);
      }
      return widget.expand ? Expanded(child: content) : content;
    }

    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        _scheduleMeasure();
        return false;
      },
      child: SizeChangedLayoutNotifier(
        child: Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: AppColors.logBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.border),
          ),
          child: Stack(
            key: _trackKey,
            children: [
              if (hasThumb)
                AnimatedPositioned(
                  duration: _hasAnimatedOnce
                      ? const Duration(milliseconds: 190)
                      : Duration.zero,
                  curve: Curves.easeOutCubic,
                  left: _thumbLeft!,
                  top: 0,
                  bottom: 0,
                  width: _thumbWidth!,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.accent,
                        borderRadius: BorderRadius.circular(7),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.accent.withValues(alpha: 0.22),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              Row(
                mainAxisSize: widget.expand
                    ? MainAxisSize.max
                    : MainAxisSize.min,
                children: [
                  for (var i = 0; i < widget.options.length; i++)
                    buildOption(i),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pill-shaped choice/toggle chip with active indicator dot and tactile press.
class AppChoiceChip extends StatefulWidget {
  const AppChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.showDot = true,
    this.compact = false,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool showDot;
  final bool compact;

  @override
  State<AppChoiceChip> createState() => _AppChoiceChipState();
}

class _AppChoiceChipState extends State<AppChoiceChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final bg = widget.selected
        ? AppColors.greenSoft
        : (_hovered && enabled ? AppColors.hover : AppColors.panelTint);
    final border = widget.selected
        ? AppColors.greenBorder
        : (_hovered && enabled ? AppColors.borderStrong : AppColors.border);
    final fg = widget.selected
        ? AppColors.greenDeep
        : (_hovered && enabled ? AppColors.ink : AppColors.inkSoft);

    return TactilePress(
      enabled: enabled,
      pressedScale: 0.96,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Material(
          color: Colors.transparent,
          shape: const StadiumBorder(),
          child: InkWell(
            onTap: widget.onTap,
            customBorder: const StadiumBorder(),
            splashFactory: NoSplash.splashFactory,
            hoverColor: Colors.transparent,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              padding: EdgeInsets.symmetric(
                horizontal: widget.compact ? 10 : 12,
                vertical: widget.compact ? 5 : 6,
              ),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.icon != null) ...[
                    Icon(widget.icon, size: 13, color: fg),
                    const SizedBox(width: 5),
                  ] else if (widget.showDot && widget.selected) ...[
                    Container(
                      width: 5,
                      height: 5,
                      margin: const EdgeInsets.only(right: 5),
                      decoration: BoxDecoration(
                        color: AppColors.green,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                  Text(
                    widget.label,
                    style: TextStyle(
                      fontSize: widget.compact ? 11.5 : 12,
                      fontWeight: widget.selected
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: fg,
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
}

/// Refined 42x24 desktop toggle switch with crisp off-border, hover lift,
/// and subtle horizontal knob squash/stretch on press.
class AppToggleSwitch extends StatefulWidget {
  const AppToggleSwitch({
    super.key,
    required this.value,
    this.onChanged,
    this.pressed = false,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool pressed;

  @override
  State<AppToggleSwitch> createState() => _AppToggleSwitchState();
}

class _AppToggleSwitchState extends State<AppToggleSwitch> {
  bool _hovered = false;
  bool _localPressed = false;

  @override
  Widget build(BuildContext context) {
    final activePressed = widget.pressed || _localPressed;
    final trackColor = widget.value
        ? AppColors.green
        : (_hovered ? AppColors.border : AppColors.sliderInactive);
    final borderColor = widget.value
        ? AppColors.green
        : (_hovered ? AppColors.inkSoft : AppColors.borderStrong);

    Widget track = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      width: 42,
      height: 24,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: trackColor,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: AnimatedAlign(
        duration: const Duration(milliseconds: 170),
        curve: Curves.easeOutCubic,
        alignment: widget.value ? Alignment.centerRight : Alignment.centerLeft,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOut,
          width: activePressed ? 21 : 18,
          height: 18,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(999),
            boxShadow: const [
              BoxShadow(
                color: Color(0x2B000000),
                blurRadius: 3,
                offset: Offset(0, 1),
              ),
            ],
          ),
        ),
      ),
    );

    if (widget.onChanged == null) return track;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _localPressed = true),
        onTapUp: (_) => setState(() => _localPressed = false),
        onTapCancel: () => setState(() => _localPressed = false),
        onTap: () => widget.onChanged!(!widget.value),
        child: track,
      ),
    );
  }
}

/// Physical keycap badge with subtle bottom thickness edge.
class AppKeyCap extends StatelessWidget {
  const AppKeyCap(this.label, {super.key, this.fontSize = 11});

  final String label;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 24),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.panelTint,
        borderRadius: BorderRadius.circular(6),
        border: Border(
          top: BorderSide(color: AppColors.borderStrong, width: 1),
          left: BorderSide(color: AppColors.borderStrong, width: 1),
          right: BorderSide(color: AppColors.borderStrong, width: 1),
          bottom: BorderSide(color: AppColors.borderStrong, width: 2.2),
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          fontFamily: 'Consolas',
          height: 1.1,
          color: AppColors.ink,
        ),
      ),
    );
  }
}
