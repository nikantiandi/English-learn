import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'ui_primitives.dart';

class SettingsCard extends StatelessWidget {
  const SettingsCard({
    super.key,
    required this.icon,
    required this.title,
    required this.child,
    this.description,
    this.trailing,
    this.contentPadding,
  });

  final IconData icon;
  final String title;
  final Widget child;
  final String? description;
  final Widget? trailing;
  final EdgeInsetsGeometry? contentPadding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: contentPadding ?? const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: context.palette.panel,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: context.palette.cardBorder),
        boxShadow: context.palette.isDark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x06000000),
                  blurRadius: 10,
                  offset: Offset(0, 2),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: context.palette.greenSoft,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(
                    color: context.palette.greenBorder.withValues(alpha: 0.65),
                  ),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 13.5, color: context.palette.greenDeep),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: context.palette.ink,
                  ),
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: AppSpacing.sm),
                trailing!,
              ],
            ],
          ),
          if (description != null) ...[
            const SizedBox(height: 6),
            Text(
              description!,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.55,
                color: context.palette.muted,
              ),
            ),
          ],
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

/// Antigravity-style grouped settings card with a crisp header bar and
/// 1px hairline dividers between rows, eliminating double-nested card boxes.
class SettingsGroupCard extends StatelessWidget {
  const SettingsGroupCard({
    super.key,
    this.icon,
    this.title,
    this.subtitle,
    this.trailing,
    required this.children,
  });

  final IconData? icon;
  final String? title;
  final String? subtitle;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final visibleChildren = children;
    return Container(
      decoration: BoxDecoration(
        color: context.palette.panel,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: context.palette.cardBorder),
        boxShadow: context.palette.isDark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x06000000),
                  blurRadius: 10,
                  offset: Offset(0, 2),
                ),
              ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.md,
              ),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: context.palette.cardBorder),
                ),
              ),
              child: Row(
                children: [
                  if (icon != null) ...[
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: context.palette.greenSoft,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(
                          color: context.palette.greenBorder.withValues(alpha: 0.65),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Icon(icon, size: 13.5, color: context.palette.greenDeep),
                    ),
                    const SizedBox(width: 9),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title!,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: context.palette.ink,
                          ),
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle!,
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.5,
                              color: context.palette.muted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (trailing != null) ...[
                    const SizedBox(width: 10),
                    trailing!,
                  ],
                ],
              ),
            ),
          for (var i = 0; i < visibleChildren.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                color: context.palette.cardBorder,
              ),
            visibleChildren[i],
          ],
        ],
      ),
    );
  }
}

/// Horizontal settings row: left label + hint, right aligned control.
/// Gracefully stacks vertically when horizontal space is tight.
class SettingsItemRow extends StatefulWidget {
  const SettingsItemRow({
    super.key,
    required this.title,
    this.subtitle,
    this.titleTrailing,
    required this.trailing,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(
      horizontal: AppSpacing.lg,
      vertical: AppSpacing.md,
    ),
    this.stackBelowWidth = 460,
    this.stacked = false,
  });

  final String title;
  final String? subtitle;
  final Widget? titleTrailing;
  final Widget trailing;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double stackBelowWidth;
  final bool stacked;

  @override
  State<SettingsItemRow> createState() => _SettingsItemRowState();
}

class _SettingsItemRowState extends State<SettingsItemRow> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final labelCol = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                widget.title,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: context.palette.ink,
                ),
              ),
            ),
            if (widget.titleTrailing != null) ...[
              const SizedBox(width: AppSpacing.sm),
              widget.titleTrailing!,
            ],
          ],
        ),
        if (widget.subtitle != null && widget.subtitle!.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            widget.subtitle!,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.55,
              color: context.palette.muted,
            ),
          ),
        ],
      ],
    );

    final body = LayoutBuilder(
      builder: (context, constraints) {
        final compact =
            widget.stacked || constraints.maxWidth < widget.stackBelowWidth;
        if (compact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              labelCol,
              const SizedBox(height: 10),
              widget.trailing,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: labelCol),
            const SizedBox(width: AppSpacing.lg),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: constraints.maxWidth * 0.62,
              ),
              child: widget.trailing,
            ),
          ],
        );
      },
    );

    if (widget.onTap == null) {
      return Padding(padding: widget.padding, child: body);
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: widget.onTap,
        canRequestFocus: true,
        splashFactory: NoSplash.splashFactory,
        hoverColor: context.palette.hover.withValues(alpha: 0.45),
        highlightColor: context.palette.hover.withValues(alpha: 0.65),
        onFocusChange: (focused) {
          if (_focused != focused) setState(() => _focused = focused);
        },
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: _focused
              ? BoxDecoration(
                  border: Border.all(color: context.palette.focusRing, width: 2.0),
                )
              : const BoxDecoration(),
          child: Padding(padding: widget.padding, child: body),
        ),
      ),
    );
  }
}

class SettingsInfoRow extends StatelessWidget {
  const SettingsInfoRow(
    this.label,
    this.value, {
    super.key,
    this.danger = false,
    this.trailing,
  });

  final String label;
  final String value;
  final bool danger;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final labelWidget = Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.5,
              color: context.palette.muted,
            ),
          );
          final valueWidget = Text(
            value,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.5,
              color: danger ? context.palette.danger : context.palette.inkSoft,
            ),
          );

          if (constraints.maxWidth < 260) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                labelWidget,
                const SizedBox(height: AppSpacing.xs),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: valueWidget),
                    if (trailing != null) ...[
                      const SizedBox(width: AppSpacing.sm),
                      trailing!,
                    ],
                  ],
                ),
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 88, maxWidth: 140),
                child: labelWidget,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: valueWidget),
              if (trailing != null) ...[
                const SizedBox(width: AppSpacing.sm),
                trailing!,
              ],
            ],
          );
        },
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill(
    this.label, {
    super.key,
    this.active = true,
    this.danger = false,
    this.showDot = true,
  });

  final String label;
  final bool active;
  final bool danger;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    final bg = danger
        ? context.palette.dangerSoft
        : (active ? context.palette.greenSoft : context.palette.panelTint);
    final border = danger
        ? context.palette.dangerBorder
        : (active ? context.palette.greenBorder : context.palette.border);
    final fg = danger
        ? context.palette.danger
        : (active ? context.palette.greenDeep : context.palette.muted);
    final dotColor = danger
        ? context.palette.danger
        : (active ? context.palette.green : context.palette.muted.withValues(alpha: 0.6));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              height: 1.2,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class SoftActionButton extends StatelessWidget {
  const SoftActionButton({
    super.key,
    this.icon,
    required this.label,
    this.onTap,
    this.onPressed,
    this.primary = false,
    this.danger = false,
    this.compact = false,
    this.loading = false,
    this.tooltip,
  });

  final IconData? icon;
  final String label;
  final VoidCallback? onTap;
  final VoidCallback? onPressed;
  final bool primary;
  final bool danger;
  final bool compact;
  final bool loading;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final variant = primary
        ? AppButtonVariant.primary
        : (danger ? AppButtonVariant.danger : AppButtonVariant.secondary);
    return AppButton(
      label: label,
      icon: icon,
      onPressed: onPressed ?? onTap,
      variant: variant,
      size: compact ? AppButtonSize.compact : AppButtonSize.regular,
      loading: loading,
      tooltip: tooltip,
    );
  }
}
