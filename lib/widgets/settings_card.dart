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
      padding: contentPadding ?? const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.cardBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x05000000),
            blurRadius: 12,
            offset: Offset(0, 3),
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
                  color: AppColors.greenSoft,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(
                    color: AppColors.greenBorder.withValues(alpha: 0.65),
                  ),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 13.5, color: AppColors.greenDeep),
              ),
              const SizedBox(width: 9),
              Text(
                title,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
              const Spacer(),
              ?trailing,
            ],
          ),
          if (description != null) ...[
            const SizedBox(height: 6),
            Text(
              description!,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.55,
                color: AppColors.muted,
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
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.cardBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x05000000),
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
              padding: const EdgeInsets.fromLTRB(16, 13, 16, 11),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: AppColors.cardBorder),
                ),
              ),
              child: Row(
                children: [
                  if (icon != null) ...[
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: AppColors.greenSoft,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(
                          color: AppColors.greenBorder.withValues(alpha: 0.65),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Icon(icon, size: 13.5, color: AppColors.greenDeep),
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
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.ink,
                          ),
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle!,
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.45,
                              color: AppColors.muted,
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
                color: AppColors.cardBorder,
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
class SettingsItemRow extends StatelessWidget {
  const SettingsItemRow({
    super.key,
    required this.title,
    this.subtitle,
    this.titleTrailing,
    required this.trailing,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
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
  Widget build(BuildContext context) {
    final labelCol = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
            ),
            if (titleTrailing != null) ...[
              const SizedBox(width: 8),
              titleTrailing!,
            ],
          ],
        ),
        if (subtitle != null && subtitle!.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            subtitle!,
            style: TextStyle(
              fontSize: 11.5,
              height: 1.5,
              color: AppColors.muted,
            ),
          ),
        ],
      ],
    );

    final body = LayoutBuilder(
      builder: (context, constraints) {
        final compact = stacked || constraints.maxWidth < stackBelowWidth;
        if (compact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              labelCol,
              const SizedBox(height: 10),
              trailing,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: labelCol),
            const SizedBox(width: 16),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: constraints.maxWidth * 0.62,
              ),
              child: trailing,
            ),
          ],
        );
      },
    );

    if (onTap == null) {
      return Padding(padding: padding, child: body);
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        splashFactory: NoSplash.splashFactory,
        hoverColor: AppColors.hover.withValues(alpha: 0.45),
        highlightColor: AppColors.hover.withValues(alpha: 0.65),
        child: Padding(padding: padding, child: body),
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
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: TextStyle(fontSize: 11.5, color: AppColors.muted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.5,
                color: danger ? AppColors.danger : AppColors.inkSoft,
              ),
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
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
        ? AppColors.dangerSoft
        : (active ? AppColors.greenSoft : AppColors.panelTint);
    final border = danger
        ? AppColors.dangerBorder
        : (active ? AppColors.greenBorder : AppColors.border);
    final fg = danger
        ? AppColors.danger
        : (active ? AppColors.greenDeep : AppColors.muted);
    final dotColor = danger
        ? AppColors.danger
        : (active ? AppColors.green : AppColors.muted.withValues(alpha: 0.6));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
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
              fontSize: 10.5,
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
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
    this.danger = false,
    this.compact = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final bool danger;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final hPad = compact ? 11.0 : 13.0;
    final vPad = compact ? 7.0 : 8.5;
    final minHeight = compact ? 30.0 : 33.0;

    if (primary) {
      return TactilePress(
        enabled: onTap != null,
        child: FilledButton.icon(
          onPressed: onTap,
          icon: Icon(icon, size: 14),
          label: Text(label, style: const TextStyle(fontSize: 12)),
          style: FilledButton.styleFrom(
            minimumSize: Size(0, minHeight),
            padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
          ),
        ),
      );
    }

    if (danger) {
      return TactilePress(
        enabled: onTap != null,
        child: OutlinedButton.icon(
          onPressed: onTap,
          icon: Icon(icon, size: 14),
          label: Text(label, style: const TextStyle(fontSize: 12)),
          style: ButtonStyle(
            shape: const WidgetStatePropertyAll(StadiumBorder()),
            splashFactory: NoSplash.splashFactory,
            backgroundColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.hovered) ||
                  states.contains(WidgetState.pressed)) {
                return AppColors.dangerSoft;
              }
              return AppColors.dangerSoft.withValues(alpha: 0.72);
            }),
            foregroundColor: WidgetStatePropertyAll(AppColors.danger),
            side: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.hovered)) {
                return BorderSide(color: AppColors.danger);
              }
              return BorderSide(color: AppColors.dangerBorder);
            }),
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            minimumSize: WidgetStatePropertyAll(Size(0, minHeight)),
            padding: WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
            ),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      );
    }

    return TactilePress(
      enabled: onTap != null,
      child: OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 14),
        label: Text(label, style: const TextStyle(fontSize: 12)),
        style: OutlinedButton.styleFrom(
          minimumSize: Size(0, minHeight),
          padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
        ),
      ),
    );
  }
}
