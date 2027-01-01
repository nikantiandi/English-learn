import 'package:material_ui/material_ui.dart';

import '../../theme.dart';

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

