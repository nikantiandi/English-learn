import 'package:material_ui/material_ui.dart';

import '../../theme.dart';
import 'app_buttons.dart';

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

