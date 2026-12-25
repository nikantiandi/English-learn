import 'package:material_ui/material_ui.dart';

import '../theme/mobile_theme.dart';

/// 与电脑端设置中心一致的状态胶囊。
class MobileStatusPill extends StatelessWidget {
  const MobileStatusPill(
    this.label, {
    super.key,
    this.active = false,
    this.danger = false,
    this.warning = false,
  });

  final String label;
  final bool active;
  final bool danger;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final palette = MobileAppPalette.of(context);
    final Color bg;
    final Color border;
    final Color fg;
    if (danger) {
      bg = palette.dangerSoft;
      border = palette.dangerBorder;
      fg = palette.danger;
    } else if (warning) {
      bg = palette.highlight;
      border = palette.highlightBorder;
      fg = palette.starActive;
    } else if (active) {
      bg = palette.greenSoft;
      border = palette.greenBorder;
      fg = palette.greenDeep;
    } else {
      bg = palette.panelTint;
      border = palette.cardBorder;
      fg = palette.muted;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: fg,
          height: 1.15,
        ),
      ),
    );
  }
}

/// 与电脑端 `SettingsGroupCard` 对齐的分组设置卡片。
class MobileSettingsGroupCard extends StatelessWidget {
  const MobileSettingsGroupCard({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    required this.children,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final palette = MobileAppPalette.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 11),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: palette.greenSoft,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: palette.greenBorder),
                  ),
                  child: Icon(icon, size: 17, color: palette.greenDeep),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: palette.ink,
                        ),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty) ...[
                        const SizedBox(height: 1.5),
                        Text(
                          subtitle!,
                          style: TextStyle(
                            fontSize: 11.8,
                            color: palette.muted,
                            height: 1.32,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  trailing!,
                ],
              ],
            ),
          ),
          Divider(height: 1, color: palette.cardBorder),
          ...children,
        ],
      ),
    );
  }
}
