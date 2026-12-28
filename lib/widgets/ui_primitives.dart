import 'package:flutter/services.dart';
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
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _pressed && widget.enabled && !disableAnimations
            ? widget.pressedScale
            : 1.0,
        duration: disableAnimations ? Duration.zero : widget.duration,
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// Visual hierarchy variants for [AppButton].
enum AppButtonVariant { primary, secondary, ghost, danger }

/// Height and padding presets for [AppButton].
enum AppButtonSize { compact, regular, large }

/// Standardized desktop pill button supporting hover, tactile press,
/// keyboard focus ring, disabled state, danger styling, and loading spinner.
class AppButton extends StatefulWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.trailingIcon,
    this.variant = AppButtonVariant.secondary,
    this.size = AppButtonSize.regular,
    this.loading = false,
    this.expand = false,
    this.tooltip,
    this.semanticLabel,
    this.foregroundColor,
    this.backgroundColor,
    this.borderColor,
    this.focusRingColor,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final IconData? trailingIcon;
  final AppButtonVariant variant;
  final AppButtonSize size;
  final bool loading;
  final bool expand;
  final String? tooltip;
  final String? semanticLabel;
  final Color? foregroundColor;
  final Color? backgroundColor;
  final Color? borderColor;
  final Color? focusRingColor;

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final interactive = enabled && !widget.loading;
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    final double minHeight;
    final double hPad;
    final double vPad;
    final double fontSize;
    final double iconSize;
    switch (widget.size) {
      case AppButtonSize.compact:
        minHeight = AppControlSizes.buttonCompact;
        hPad = 12.0;
        vPad = 7.0;
        fontSize = 12.5;
        iconSize = 15.0;
      case AppButtonSize.regular:
        minHeight = AppControlSizes.button;
        hPad = 16.0;
        vPad = 8.0;
        fontSize = 13.0;
        iconSize = 15.5;
      case AppButtonSize.large:
        minHeight = AppControlSizes.buttonLarge;
        hPad = 18.0;
        vPad = 10.0;
        fontSize = 13.5;
        iconSize = 16.0;
    }

    final focusRing = widget.focusRingColor ?? context.palette.focusRing;
    final Color fg;
    final Color bg;
    final BorderSide side;

    switch (widget.variant) {
      case AppButtonVariant.primary:
        final baseBg = widget.backgroundColor ?? context.palette.accent;
        final baseFg = widget.foregroundColor ?? context.palette.onAccent;
        if (!enabled && !widget.loading) {
          bg = baseBg.withValues(alpha: 0.42);
          fg = baseFg.withValues(alpha: 0.72);
        } else if (widget.loading) {
          bg = baseBg.withValues(alpha: 0.86);
          fg = baseFg;
        } else if (_pressed) {
          bg = baseBg.withValues(alpha: 0.88);
          fg = baseFg;
        } else if (_hovered) {
          bg = Color.lerp(
            baseBg,
            context.palette.isDark ? Colors.white : context.palette.green,
            0.12,
          )!;
          fg = baseFg;
        } else {
          bg = baseBg;
          fg = baseFg;
        }
        if (_focused && interactive) {
          side = BorderSide(color: focusRing, width: 2.0);
        } else if (widget.borderColor != null) {
          side = BorderSide(color: widget.borderColor!);
        } else {
          side = BorderSide.none;
        }
      case AppButtonVariant.secondary:
        final baseBg = widget.backgroundColor ?? context.palette.panelTint;
        final baseBorder = widget.borderColor ?? context.palette.border;
        if (!enabled && !widget.loading) {
          bg = baseBg.withValues(alpha: 0.5);
          fg = context.palette.muted.withValues(alpha: 0.55);
        } else if (widget.loading) {
          bg = baseBg;
          fg = widget.foregroundColor ?? context.palette.inkSoft;
        } else if (_pressed) {
          bg = context.palette.hover;
          fg = widget.foregroundColor ?? context.palette.ink;
        } else if (_hovered) {
          bg = context.palette.hover.withValues(alpha: 0.85);
          fg = widget.foregroundColor ?? context.palette.ink;
        } else {
          bg = baseBg;
          fg = widget.foregroundColor ?? context.palette.inkSoft;
        }
        if (_focused && interactive) {
          side = BorderSide(color: focusRing, width: 2.0);
        } else if (!enabled && !widget.loading) {
          side = BorderSide(color: baseBorder.withValues(alpha: 0.55));
        } else if ((_hovered || _pressed) && interactive) {
          side = BorderSide(color: widget.borderColor ?? context.palette.borderStrong);
        } else {
          side = BorderSide(color: baseBorder);
        }
      case AppButtonVariant.ghost:
        final baseBg = widget.backgroundColor ?? Colors.transparent;
        if (!enabled && !widget.loading) {
          bg = Colors.transparent;
          fg = context.palette.muted.withValues(alpha: 0.55);
        } else if (widget.loading) {
          bg = baseBg;
          fg = widget.foregroundColor ?? context.palette.inkSoft;
        } else if (_pressed) {
          bg = context.palette.hover;
          fg = widget.foregroundColor ?? context.palette.ink;
        } else if (_hovered) {
          bg = context.palette.hover.withValues(alpha: 0.72);
          fg = widget.foregroundColor ?? context.palette.ink;
        } else {
          bg = baseBg;
          fg = widget.foregroundColor ?? context.palette.inkSoft;
        }
        if (_focused && interactive) {
          side = BorderSide(color: focusRing, width: 2.0);
        } else if (widget.borderColor != null) {
          side = BorderSide(color: widget.borderColor!);
        } else {
          side = BorderSide.none;
        }
      case AppButtonVariant.danger:
        final baseBg = widget.backgroundColor ?? context.palette.dangerSoft;
        final baseFg = widget.foregroundColor ?? context.palette.danger;
        final baseBorder = widget.borderColor ?? context.palette.dangerBorder;
        if (!enabled && !widget.loading) {
          bg = baseBg.withValues(alpha: 0.45);
          fg = baseFg.withValues(alpha: 0.48);
        } else if (widget.loading) {
          bg = baseBg.withValues(alpha: 0.85);
          fg = baseFg;
        } else if (_pressed) {
          bg = Color.lerp(baseBg, context.palette.danger, 0.14)!;
          fg = baseFg;
        } else if (_hovered) {
          bg = baseBg;
          fg = baseFg;
        } else {
          bg = baseBg.withValues(alpha: 0.72);
          fg = baseFg;
        }
        if (_focused && interactive) {
          side = BorderSide(color: focusRing, width: 2.0);
        } else if (!enabled && !widget.loading) {
          side = BorderSide(color: baseBorder.withValues(alpha: 0.5));
        } else if ((_hovered || _pressed) && interactive) {
          side = BorderSide(color: widget.borderColor ?? context.palette.danger);
        } else {
          side = BorderSide(color: baseBorder);
        }
    }

    final fontWeight = widget.variant == AppButtonVariant.primary
        ? FontWeight.w600
        : FontWeight.w500;

    final Widget? leadingWidget = widget.loading
        ? SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 1.8,
              valueColor: AlwaysStoppedAnimation<Color>(fg),
            ),
          )
        : (widget.icon != null
              ? Icon(widget.icon, size: iconSize, color: fg)
              : null);

    Widget content = AnimatedContainer(
      duration: disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      constraints: BoxConstraints(minHeight: minHeight),
      padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
      decoration: ShapeDecoration(
        color: bg,
        shape: StadiumBorder(side: side),
      ),
      child: Row(
        mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (leadingWidget != null) ...[
            leadingWidget,
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: fontSize,
                fontWeight: fontWeight,
                height: 1.2,
                color: fg,
              ),
            ),
          ),
          if (widget.trailingIcon != null) ...[
            const SizedBox(width: 6),
            Icon(widget.trailingIcon, size: iconSize, color: fg),
          ],
        ],
      ),
    );

    Widget button = TactilePress(
      enabled: interactive,
      pressedScale: 0.97,
      child: Material(
        color: Colors.transparent,
        shape: const StadiumBorder(),
        child: InkWell(
          onTap: interactive ? widget.onPressed : null,
          canRequestFocus: interactive,
          customBorder: const StadiumBorder(),
          splashFactory: NoSplash.splashFactory,
          hoverColor: Colors.transparent,
          highlightColor: Colors.transparent,
          mouseCursor: interactive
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
          child: content,
        ),
      ),
    );

    if (widget.semanticLabel != null && widget.semanticLabel!.isNotEmpty) {
      button = Semantics(
        button: true,
        enabled: interactive,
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

/// Compact circular/pill desktop icon button with hover surface + subtle border,
/// loading state, focus ring, and 0.95 tactile press detent.
class AppIconButton extends StatefulWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = AppControlSizes.iconButton,
    this.iconSize = 16,
    this.active = false,
    this.bordered = false,
    this.danger = false,
    this.loading = false,
    this.color,
    this.activeColor,
    this.iconColor,
    this.backgroundColor,
    this.borderColor,
    this.focusRingColor,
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
  final bool loading;
  final Color? color;
  final Color? activeColor;
  final Color? iconColor;
  final Color? backgroundColor;
  final Color? borderColor;
  final Color? focusRingColor;
  final String? semanticLabel;

  @override
  State<AppIconButton> createState() => _AppIconButtonState();
}

class _AppIconButtonState extends State<AppIconButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final interactive = enabled && !widget.loading;
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final baseColor = widget.iconColor ?? widget.color;
    final focusRing = widget.focusRingColor ?? context.palette.focusRing;

    final Color fg;
    if (!enabled && !widget.loading) {
      fg = context.palette.muted.withValues(alpha: 0.48);
    } else if (widget.danger) {
      fg = widget.iconColor ?? context.palette.danger;
    } else if (widget.active) {
      fg = widget.activeColor ?? widget.iconColor ?? context.palette.greenDeep;
    } else if (_hovered || _pressed) {
      fg = baseColor ?? context.palette.ink;
    } else {
      fg = baseColor ?? context.palette.inkSoft;
    }

    final Color bg;
    if (!enabled && !widget.loading) {
      bg = widget.bordered
          ? (widget.backgroundColor ?? context.palette.panelTint).withValues(
              alpha: 0.55,
            )
          : Colors.transparent;
    } else if (widget.danger && (_hovered || _pressed)) {
      bg = _pressed
          ? Color.lerp(context.palette.dangerSoft, context.palette.danger, 0.14)!
          : context.palette.dangerSoft;
    } else if (widget.danger && widget.bordered) {
      bg = widget.backgroundColor ?? context.palette.dangerSoft.withValues(alpha: 0.6);
    } else if (widget.active) {
      bg = _pressed
          ? context.palette.hover
          : (_hovered
                ? context.palette.hover
                : (widget.backgroundColor ?? context.palette.greenSoft));
    } else if (_pressed) {
      bg = context.palette.hover;
    } else if (_hovered) {
      bg = context.palette.hover.withValues(alpha: 0.85);
    } else if (widget.bordered) {
      bg = widget.backgroundColor ?? context.palette.panelTint;
    } else {
      bg = widget.backgroundColor ?? Colors.transparent;
    }

    final Color borderColor;
    if (_focused && interactive) {
      borderColor = focusRing;
    } else if (!enabled && !widget.loading) {
      if (widget.bordered && widget.danger) {
        borderColor = (widget.borderColor ?? context.palette.dangerBorder).withValues(
          alpha: 0.48,
        );
      } else {
        borderColor = widget.bordered
            ? (widget.borderColor ?? context.palette.border).withValues(alpha: 0.5)
            : Colors.transparent;
      }
    } else if (widget.danger && (_hovered || _pressed)) {
      borderColor = widget.borderColor ?? context.palette.danger;
    } else if (widget.danger && widget.bordered) {
      borderColor = widget.borderColor ?? context.palette.dangerBorder;
    } else if (widget.active) {
      borderColor = widget.borderColor ?? context.palette.greenBorder;
    } else if (_hovered || _pressed) {
      borderColor =
          widget.borderColor ??
          (widget.bordered ? context.palette.borderStrong : context.palette.border);
    } else if (widget.bordered) {
      borderColor = widget.borderColor ?? context.palette.border;
    } else {
      borderColor = widget.borderColor ?? Colors.transparent;
    }

    Widget button = TactilePress(
      enabled: interactive,
      pressedScale: 0.95,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: interactive ? widget.onPressed : null,
          canRequestFocus: interactive,
          customBorder: const CircleBorder(),
          splashFactory: NoSplash.splashFactory,
          hoverColor: Colors.transparent,
          highlightColor: Colors.transparent,
          mouseCursor: interactive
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
            curve: Curves.easeOut,
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: bg,
              shape: BoxShape.circle,
              border: Border.all(
                color: borderColor,
                width: (_focused && interactive) ? 2.0 : 1.0,
              ),
            ),
            alignment: Alignment.center,
            child: widget.loading
                ? SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.8,
                      valueColor: AlwaysStoppedAnimation<Color>(fg),
                    ),
                  )
                : Icon(widget.icon, size: widget.iconSize, color: fg),
          ),
        ),
      ),
    );

    final effectiveLabel =
        (widget.semanticLabel != null && widget.semanticLabel!.isNotEmpty)
        ? widget.semanticLabel
        : ((widget.tooltip != null && widget.tooltip!.isNotEmpty)
              ? widget.tooltip
              : null);
    if (effectiveLabel != null) {
      button = Semantics(
        button: true,
        enabled: interactive,
        toggled: widget.active ? true : null,
        label: effectiveLabel,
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

/// Standardized 36px search input field with leading search icon, focus ring,
/// and 32px clear icon button when non-empty.
class AppSearchField extends StatefulWidget {
  const AppSearchField({
    super.key,
    this.controller,
    this.focusNode,
    this.hintText = '搜索…',
    this.onChanged,
    this.onSubmitted,
    this.onClear,
    this.enabled = true,
    this.autofocus = false,
    this.clearTooltip = '清除搜索',
    this.clearButtonKey,
    this.semanticLabel,
    this.height = AppControlSizes.button,
    this.backgroundColor,
    this.borderColor,
    this.focusRingColor,
    this.textColor,
    this.hintColor,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onClear;
  final bool enabled;
  final bool autofocus;
  final String clearTooltip;
  final Key? clearButtonKey;
  final String? semanticLabel;
  final double height;
  final Color? backgroundColor;
  final Color? borderColor;
  final Color? focusRingColor;
  final Color? textColor;
  final Color? hintColor;

  @override
  State<AppSearchField> createState() => _AppSearchFieldState();
}

class _AppSearchFieldState extends State<AppSearchField> {
  TextEditingController? _internalController;
  FocusNode? _internalFocusNode;
  bool _hovered = false;
  bool _focused = false;
  bool _hasText = false;

  TextEditingController get _controller =>
      widget.controller ?? _internalController!;

  FocusNode get _focusNode => widget.focusNode ?? _internalFocusNode!;

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      _internalController = TextEditingController();
    }
    if (widget.focusNode == null) {
      _internalFocusNode = FocusNode();
    }
    _hasText = _controller.text.isNotEmpty;
    _focused = _focusNode.hasFocus;
    _controller.addListener(_handleTextChanged);
    _focusNode.addListener(_handleFocusChanged);
  }

  @override
  void didUpdateWidget(covariant AppSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      (oldWidget.controller ?? _internalController)?.removeListener(
        _handleTextChanged,
      );
      if (widget.controller == null && _internalController == null) {
        _internalController = TextEditingController();
      }
      _controller.addListener(_handleTextChanged);
      _hasText = _controller.text.isNotEmpty;
    }
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _internalFocusNode)?.removeListener(
        _handleFocusChanged,
      );
      if (widget.focusNode == null && _internalFocusNode == null) {
        _internalFocusNode = FocusNode();
      }
      _focusNode.addListener(_handleFocusChanged);
      _focused = _focusNode.hasFocus;
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_handleTextChanged);
    _focusNode.removeListener(_handleFocusChanged);
    _internalController?.dispose();
    _internalFocusNode?.dispose();
    super.dispose();
  }

  void _handleTextChanged() {
    final next = _controller.text.isNotEmpty;
    if (_hasText != next) {
      setState(() => _hasText = next);
    }
  }

  void _handleFocusChanged() {
    final next = _focusNode.hasFocus;
    if (_focused != next) {
      setState(() => _focused = next);
    }
  }

  void _clear() {
    _controller.clear();
    widget.onChanged?.call('');
    widget.onClear?.call();
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final bg = widget.backgroundColor ?? context.palette.panelTint;
    final baseBorder = widget.borderColor ?? context.palette.border;
    final focusRing = widget.focusRingColor ?? context.palette.focusRing;
    final ink = widget.textColor ?? context.palette.ink;
    final hint = widget.hintColor ?? context.palette.muted;

    final Color borderColor;
    final double borderWidth;
    if (_focused && widget.enabled) {
      borderColor = focusRing;
      borderWidth = 2.0;
    } else if (!widget.enabled) {
      borderColor = baseBorder.withValues(alpha: 0.55);
      borderWidth = 1.0;
    } else if (_hovered) {
      borderColor = widget.borderColor ?? context.palette.borderStrong;
      borderWidth = 1.0;
    } else {
      borderColor = baseBorder;
      borderWidth = 1.0;
    }

    Widget field = Opacity(
      opacity: widget.enabled ? 1.0 : 0.55,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: AnimatedContainer(
          duration: disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 120),
          height: widget.height,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(AppRadii.md),
            border: Border.all(color: borderColor, width: borderWidth),
          ),
          child: Row(
            children: [
              const SizedBox(width: 10),
              Icon(Icons.search_rounded, size: 16, color: hint),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _controller,
                  focusNode: _focusNode,
                  enabled: widget.enabled,
                  autofocus: widget.autofocus,
                  onChanged: widget.onChanged,
                  onSubmitted: widget.onSubmitted,
                  textInputAction: TextInputAction.search,
                  textAlignVertical: TextAlignVertical.center,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 13,
                    height: 1.25,
                    color: ink,
                  ),
                  decoration: InputDecoration(
                    hintText: widget.hintText,
                    hintStyle: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: 13,
                      color: hint,
                    ),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    isCollapsed: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
              if (_hasText && widget.enabled)
                Padding(
                  padding: const EdgeInsets.only(right: 2),
                  child: AppIconButton(
                    key: widget.clearButtonKey,
                    icon: Icons.close_rounded,
                    size: 32,
                    iconSize: 15,
                    tooltip: widget.clearTooltip,
                    semanticLabel: widget.clearTooltip,
                    iconColor: hint,
                    focusRingColor: focusRing,
                    onPressed: _clear,
                  ),
                )
              else
                const SizedBox(width: 10),
            ],
          ),
        ),
      ),
    );

    if (widget.semanticLabel != null && widget.semanticLabel!.isNotEmpty) {
      field = Semantics(
        textField: true,
        enabled: widget.enabled,
        label: widget.semanticLabel,
        child: field,
      );
    }

    return field;
  }
}

/// Standardized 36px (34px compact) dropdown trigger button suitable for
/// standalone use (`onTap != null`) or as a `PopupMenuButton.child` (`onTap == null`).
class AppDropdownTrigger extends StatefulWidget {
  const AppDropdownTrigger({
    super.key,
    required this.label,
    this.onTap,
    this.icon,
    this.trailingIcon = Icons.keyboard_arrow_down_rounded,
    this.active = false,
    this.compact = false,
    this.expand = false,
    this.enabled = true,
    this.maxWidth,
    this.tooltip,
    this.semanticLabel,
    this.backgroundColor,
    this.borderColor,
    this.foregroundColor,
    this.focusRingColor,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final IconData? trailingIcon;
  final bool active;
  final bool compact;
  final bool expand;
  final bool enabled;
  final double? maxWidth;
  final String? tooltip;
  final String? semanticLabel;
  final Color? backgroundColor;
  final Color? borderColor;
  final Color? foregroundColor;
  final Color? focusRingColor;

  @override
  State<AppDropdownTrigger> createState() => _AppDropdownTriggerState();
}

class _AppDropdownTriggerState extends State<AppDropdownTrigger> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final focusRing = widget.focusRingColor ?? context.palette.focusRing;
    final height = widget.compact
        ? AppControlSizes.buttonCompact
        : AppControlSizes.button;
    final fontSize = widget.compact ? 12.5 : 13.0;

    final Color bg;
    if (!widget.enabled) {
      bg = (widget.backgroundColor ?? context.palette.panelTint).withValues(
        alpha: 0.5,
      );
    } else if (widget.active) {
      bg = _pressed
          ? context.palette.hover
          : (widget.backgroundColor ?? context.palette.greenSoft);
    } else if (_pressed) {
      bg = context.palette.hover;
    } else if (_hovered) {
      bg = context.palette.hover.withValues(alpha: 0.85);
    } else {
      bg = widget.backgroundColor ?? context.palette.panelTint;
    }

    final Color fg;
    if (!widget.enabled) {
      fg = context.palette.muted.withValues(alpha: 0.55);
    } else if (widget.active) {
      fg = widget.foregroundColor ?? context.palette.greenDeep;
    } else if (_hovered || _pressed) {
      fg = widget.foregroundColor ?? context.palette.ink;
    } else {
      fg = widget.foregroundColor ?? context.palette.inkSoft;
    }

    final Color border;
    if (_focused && widget.enabled) {
      border = focusRing;
    } else if (!widget.enabled) {
      border = (widget.borderColor ?? context.palette.border).withValues(alpha: 0.55);
    } else if (widget.active) {
      border = widget.borderColor ?? context.palette.greenBorder;
    } else if (_hovered || _pressed) {
      border = widget.borderColor ?? context.palette.borderStrong;
    } else {
      border = widget.borderColor ?? context.palette.border;
    }

    Widget box = AnimatedContainer(
      duration: disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 120),
      height: height,
      constraints: widget.maxWidth != null
          ? BoxConstraints(maxWidth: widget.maxWidth!)
          : null,
      padding: EdgeInsets.symmetric(horizontal: widget.compact ? 10 : 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(
          color: border,
          width: (_focused && widget.enabled) ? 2.0 : 1.0,
        ),
      ),
      child: Row(
        mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (widget.icon != null) ...[
            Icon(widget.icon, size: 15, color: fg),
            const SizedBox(width: 6),
          ],
          if (widget.expand)
            Expanded(
              child: Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: fontSize,
                  fontWeight: widget.active ? FontWeight.w600 : FontWeight.w500,
                  height: 1.2,
                  color: fg,
                ),
              ),
            )
          else
            Flexible(
              child: Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: fontSize,
                  fontWeight: widget.active ? FontWeight.w600 : FontWeight.w500,
                  height: 1.2,
                  color: fg,
                ),
              ),
            ),
          if (widget.trailingIcon != null) ...[
            const SizedBox(width: 6),
            Icon(widget.trailingIcon, size: 16, color: fg),
          ],
        ],
      ),
    );

    if (widget.onTap != null) {
      box = TactilePress(
        enabled: widget.enabled,
        pressedScale: 0.97,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadii.md),
          child: InkWell(
            onTap: widget.enabled ? widget.onTap : null,
            canRequestFocus: widget.enabled,
            borderRadius: BorderRadius.circular(AppRadii.md),
            splashFactory: NoSplash.splashFactory,
            hoverColor: Colors.transparent,
            highlightColor: Colors.transparent,
            mouseCursor: widget.enabled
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
            child: box,
          ),
        ),
      );
    } else {
      box = MouseRegion(
        cursor: widget.enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: box,
      );
    }

    box = Semantics(
      button: true,
      enabled: widget.enabled,
      label: (widget.semanticLabel != null && widget.semanticLabel!.isNotEmpty)
          ? widget.semanticLabel
          : widget.label,
      child: box,
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      box = Tooltip(message: widget.tooltip!, child: box);
    }

    return box;
  }
}

/// Reusable desktop confirmation dialog supporting normal and destructive actions.
class AppConfirmDialog extends StatelessWidget {
  const AppConfirmDialog({
    super.key,
    required this.title,
    this.message,
    this.content,
    this.confirmLabel = '确定',
    this.cancelLabel = '取消',
    this.danger = false,
    this.icon,
  });

  final String title;
  final String? message;
  final Widget? content;
  final String confirmLabel;
  final String cancelLabel;
  final bool danger;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: context.palette.panel,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.dialog),
        side: BorderSide(color: context.palette.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: danger
                            ? context.palette.dangerSoft
                            : context.palette.greenSoft,
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                        border: Border.all(
                          color: danger
                              ? context.palette.dangerBorder
                              : context.palette.greenBorder,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        icon,
                        size: 18,
                        color: danger ? context.palette.danger : context.palette.greenDeep,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                  ],
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(title, style: AppTypography.sectionTitleFor(context.palette)),
                    ),
                  ),
                ],
              ),
              if (message != null && message!.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  message!,
                  style: AppTypography.bodyFor(context.palette).copyWith(color: context.palette.inkSoft),
                ),
              ],
              if (content != null) ...[
                const SizedBox(height: AppSpacing.md),
                content!,
              ],
              const SizedBox(height: AppSpacing.xl),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AppButton(
                    label: cancelLabel,
                    variant: AppButtonVariant.secondary,
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  AppButton(
                    label: confirmLabel,
                    variant: danger
                        ? AppButtonVariant.danger
                        : AppButtonVariant.primary,
                    onPressed: () => Navigator.of(context).pop(true),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows an [AppConfirmDialog] and returns `true` if confirmed, `false` if cancelled,
/// or `null` if dismissed via barrier or Escape.
Future<bool?> showAppConfirmDialog(
  BuildContext context, {
  required String title,
  String? message,
  Widget? content,
  String confirmLabel = '确定',
  String cancelLabel = '取消',
  bool danger = false,
  IconData? icon,
  bool barrierDismissible = true,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierColor: context.palette.dialogBarrier,
    builder: (context) => AppConfirmDialog(
      title: title,
      message: message,
      content: content,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      danger: danger,
      icon: icon,
    ),
  );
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
        color: context.palette.panelTint,
        borderRadius: BorderRadius.circular(AppRadii.xs),
        border: Border(
          top: BorderSide(color: context.palette.borderStrong, width: 1),
          left: BorderSide(color: context.palette.borderStrong, width: 1),
          right: BorderSide(color: context.palette.borderStrong, width: 1),
          bottom: BorderSide(color: context.palette.borderStrong, width: 2.2),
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
          color: context.palette.ink,
        ),
      ),
    );
  }
}
