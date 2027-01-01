import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme.dart';
import 'app_buttons.dart';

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
    this.enabled = true,
    this.trackColor,
    this.borderColor,
    this.thumbColor,
    this.selectedTextColor,
    this.unselectedTextColor,
    this.hoverTextColor,
    this.hoverFillColor,
    this.focusRingColor,
  });

  final T value;
  final List<SegmentedOption<T>> options;
  final ValueChanged<T> onChanged;
  final bool expand;
  final bool compact;
  final bool enabled;
  final Color? trackColor;
  final Color? borderColor;
  final Color? thumbColor;
  final Color? selectedTextColor;
  final Color? unselectedTextColor;
  final Color? hoverTextColor;
  final Color? hoverFillColor;
  final Color? focusRingColor;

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
  int? _pressedIndex;
  int? _focusedIndex;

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
    if (trackBox == null ||
        itemBox == null ||
        !trackBox.hasSize ||
        !itemBox.hasSize) {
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
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final height = widget.compact
        ? AppControlSizes.segmentedCompact
        : AppControlSizes.segmented;
    final hPad = widget.compact ? 10.0 : 12.0;
    final fontSize = widget.compact ? 12.0 : 13.0;
    final hasThumb = _thumbLeft != null && _thumbWidth != null;

    final trackBg = widget.trackColor ?? context.palette.logBg;
    final trackBorder = widget.borderColor ?? context.palette.border;
    final thumbBg = widget.thumbColor ?? context.palette.accent;
    final selectedFg = widget.selectedTextColor ?? context.palette.onAccent;
    final unselectedFg = widget.unselectedTextColor ?? context.palette.inkSoft;
    final hoverFg = widget.hoverTextColor ?? context.palette.ink;
    final hoverFill = widget.hoverFillColor ?? context.palette.hover;
    final focusRing = widget.focusRingColor ?? context.palette.focusRing;

    Widget buildOption(int index) {
      final opt = widget.options[index];
      final selected = opt.value == widget.value;
      final hovered = widget.enabled && _hoveredIndex == index;
      final pressed = widget.enabled && _pressedIndex == index;
      final focused = widget.enabled && _focusedIndex == index;

      final Color fg = selected
          ? selectedFg
          : ((hovered || pressed) ? hoverFg : unselectedFg);

      final Color fill;
      if (selected && !hasThumb) {
        fill = thumbBg;
      } else if (!selected && pressed) {
        fill = hoverFill.withValues(alpha: 0.92);
      } else if (!selected && hovered) {
        fill = hoverFill.withValues(alpha: 0.65);
      } else {
        fill = Colors.transparent;
      }

      Widget content = Semantics(
        button: true,
        selected: selected,
        enabled: widget.enabled,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(7),
          child: InkWell(
            key: opt.key,
            onTap: widget.enabled ? () => widget.onChanged(opt.value) : null,
            canRequestFocus: widget.enabled,
            borderRadius: BorderRadius.circular(7),
            splashFactory: NoSplash.splashFactory,
            hoverColor: Colors.transparent,
            highlightColor: Colors.transparent,
            mouseCursor: widget.enabled
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            onHover: (h) {
              if (h && _hoveredIndex != index) {
                setState(() => _hoveredIndex = index);
              } else if (!h && _hoveredIndex == index) {
                setState(() => _hoveredIndex = null);
              }
            },
            onHighlightChanged: (p) {
              if (p && _pressedIndex != index) {
                setState(() => _pressedIndex = index);
              } else if (!p && _pressedIndex == index) {
                setState(() => _pressedIndex = null);
              }
            },
            onFocusChange: (f) {
              if (f && _focusedIndex != index) {
                setState(() => _focusedIndex = index);
              } else if (!f && _focusedIndex == index) {
                setState(() => _focusedIndex = null);
              }
            },
            child: Container(
              key: _itemKeys[index],
              padding: EdgeInsets.symmetric(horizontal: hPad),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(7),
                color: fill,
                border: focused
                    ? Border.all(color: focusRing, width: 2.0)
                    : null,
              ),
              alignment: Alignment.center,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (opt.icon != null) ...[
                    Icon(opt.icon, size: 13.5, color: fg),
                    const SizedBox(width: 5),
                  ],
                  Flexible(
                    child: AnimatedDefaultTextStyle(
                      duration: disableAnimations
                          ? Duration.zero
                          : const Duration(milliseconds: 140),
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: fontSize,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        height: 1.2,
                        color: fg,
                      ),
                      child: Text(
                        opt.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      if (opt.tooltip != null && opt.tooltip!.isNotEmpty) {
        content = Tooltip(message: opt.tooltip!, child: content);
      }
      return widget.expand ? Expanded(child: content) : content;
    }

    return Opacity(
      opacity: widget.enabled ? 1.0 : 0.48,
      child: NotificationListener<SizeChangedLayoutNotification>(
        onNotification: (_) {
          _scheduleMeasure();
          return false;
        },
        child: SizeChangedLayoutNotifier(
          child: Container(
            height: height,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: trackBg,
              borderRadius: BorderRadius.circular(AppRadii.md),
              border: Border.all(color: trackBorder),
            ),
            child: Stack(
              key: _trackKey,
              children: [
                if (hasThumb)
                  AnimatedPositioned(
                    duration: (_hasAnimatedOnce && !disableAnimations)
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
                          color: thumbBg,
                          borderRadius: BorderRadius.circular(7),
                          boxShadow: [
                            BoxShadow(
                              color: thumbBg.withValues(alpha: 0.22),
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
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < widget.options.length; i++)
                      buildOption(i),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Pill-shaped choice/toggle chip with active indicator dot, focus ring,
/// disabled styling, and tactile press.
class AppChoiceChip extends StatefulWidget {
  const AppChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.showDot = true,
    this.compact = false,
    this.tooltip,
    this.semanticLabel,
    this.selectedBackgroundColor,
    this.selectedBorderColor,
    this.selectedForegroundColor,
    this.focusRingColor,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool showDot;
  final bool compact;
  final String? tooltip;
  final String? semanticLabel;
  final Color? selectedBackgroundColor;
  final Color? selectedBorderColor;
  final Color? selectedForegroundColor;
  final Color? focusRingColor;

  @override
  State<AppChoiceChip> createState() => _AppChoiceChipState();
}

class _AppChoiceChipState extends State<AppChoiceChip> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final focusRing = widget.focusRingColor ?? context.palette.focusRing;

    final bg = widget.selected
        ? (widget.selectedBackgroundColor ?? context.palette.greenSoft)
        : (_pressed && enabled
              ? context.palette.hover
              : (_hovered && enabled ? context.palette.hover : context.palette.panelTint));
    final border = (_focused && enabled)
        ? focusRing
        : (widget.selected
              ? (widget.selectedBorderColor ?? context.palette.greenBorder)
              : (_hovered && enabled
                    ? context.palette.borderStrong
                    : context.palette.border));
    final fg = widget.selected
        ? (widget.selectedForegroundColor ?? context.palette.greenDeep)
        : (_hovered && enabled ? context.palette.ink : context.palette.inkSoft);

    final height = widget.compact
        ? AppControlSizes.chip
        : AppControlSizes.buttonCompact;
    final fontSize = widget.compact ? 12.5 : 13.0;

    Widget chip = Opacity(
      opacity: enabled ? 1.0 : 0.48,
      child: TactilePress(
        enabled: enabled,
        pressedScale: 0.96,
        child: Material(
          color: Colors.transparent,
          shape: const StadiumBorder(),
          child: InkWell(
            onTap: widget.onTap,
            canRequestFocus: enabled,
            customBorder: const StadiumBorder(),
            splashFactory: NoSplash.splashFactory,
            hoverColor: Colors.transparent,
            highlightColor: Colors.transparent,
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
            child: AnimatedContainer(
              duration: disableAnimations
                  ? Duration.zero
                  : const Duration(milliseconds: 120),
              height: height,
              padding: EdgeInsets.symmetric(
                horizontal: widget.compact ? 10 : 12,
              ),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(AppRadii.pill),
                border: Border.all(
                  color: border,
                  width: (_focused && enabled) ? 2.0 : 1.0,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (widget.icon != null) ...[
                    Icon(widget.icon, size: 13.5, color: fg),
                    const SizedBox(width: 5),
                  ] else if (widget.showDot && widget.selected) ...[
                    Container(
                      width: 5,
                      height: 5,
                      margin: const EdgeInsets.only(right: 5),
                      decoration: BoxDecoration(
                        color:
                            widget.selectedForegroundColor ?? context.palette.green,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                  Flexible(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: fontSize,
                        fontWeight: widget.selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        height: 1.2,
                        color: fg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    chip = Semantics(
      button: true,
      selected: widget.selected,
      enabled: enabled,
      label: widget.semanticLabel,
      child: chip,
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      chip = Tooltip(message: widget.tooltip!, child: chip);
    }

    return chip;
  }
}

/// Refined 42x24 desktop toggle switch with keyboard support, focus ring,
/// crisp off-border, hover lift, and horizontal knob squash/stretch on press.
class AppToggleSwitch extends StatefulWidget {
  const AppToggleSwitch({
    super.key,
    required this.value,
    this.onChanged,
    this.pressed = false,
    this.semanticLabel,
    this.focusRingColor,
    this.activeColor,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool pressed;
  final String? semanticLabel;
  final Color? focusRingColor;
  final Color? activeColor;

  @override
  State<AppToggleSwitch> createState() => _AppToggleSwitchState();
}

class _AppToggleSwitchState extends State<AppToggleSwitch> {
  bool _hovered = false;
  bool _localPressed = false;
  bool _focused = false;

  void _toggle() {
    widget.onChanged?.call(!widget.value);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onChanged != null;
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final activePressed = widget.pressed || _localPressed;
    final activeBg = widget.activeColor ?? context.palette.green;
    final focusRing = widget.focusRingColor ?? context.palette.focusRing;

    final trackColor = widget.value
        ? activeBg
        : (_hovered && enabled ? context.palette.border : context.palette.sliderInactive);
    final borderColor = (_focused && enabled)
        ? focusRing
        : (widget.value
              ? activeBg
              : (_hovered && enabled
                    ? context.palette.inkSoft
                    : context.palette.borderStrong));
    final borderWidth = (_focused && enabled) ? 2.0 : 1.0;

    Widget track = Opacity(
      opacity: enabled ? 1.0 : 0.45,
      child: AnimatedContainer(
        duration: disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        width: 42,
        height: 24,
        // Keep borderWidth + padding = 3.0 so knob never shifts/overflows.
        padding: EdgeInsets.all(borderWidth == 2.0 ? 1.0 : 2.0),
        decoration: BoxDecoration(
          color: trackColor,
          borderRadius: BorderRadius.circular(AppRadii.pill),
          border: Border.all(color: borderColor, width: borderWidth),
        ),
        child: AnimatedAlign(
          duration: disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 170),
          curve: Curves.easeOutCubic,
          alignment: widget.value
              ? Alignment.centerRight
              : Alignment.centerLeft,
          child: AnimatedContainer(
            duration: disableAnimations
                ? Duration.zero
                : const Duration(milliseconds: 110),
            curve: Curves.easeOut,
            width: activePressed ? 21 : 18,
            height: 18,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppRadii.pill),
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
      ),
    );

    if (enabled) {
      track = FocusableActionDetector(
        enabled: enabled,
        mouseCursor: SystemMouseCursors.click,
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _toggle();
              return null;
            },
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) {
              _toggle();
              return null;
            },
          ),
        },
        onShowHoverHighlight: (h) {
          if (_hovered != h) setState(() => _hovered = h);
        },
        onShowFocusHighlight: (f) {
          if (_focused != f) setState(() => _focused = f);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _localPressed = true),
          onTapUp: (_) => setState(() => _localPressed = false),
          onTapCancel: () => setState(() => _localPressed = false),
          onTap: _toggle,
          child: track,
        ),
      );
    }

    return Semantics(
      toggled: widget.value,
      enabled: enabled,
      label: widget.semanticLabel,
      child: track,
    );
  }
}

