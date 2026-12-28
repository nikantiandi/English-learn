import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import 'ui_primitives.dart';

class TopStrip extends StatelessWidget {
  const TopStrip({
    super.key,
    this.icon = Icons.headphones,
    this.label = '英语精听 · 本地工作台',
    this.showActions = true,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final bool showActions;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final libraryLoading = showActions
        ? context.select<AppState, bool>((state) => state.libraryLoading)
        : false;
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.palette.cardBorder)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final hasRight = showActions || trailing != null;
          final useSymmetricSpacer =
              showActions && trailing == null && constraints.maxWidth >= 520;
          final pill = Semantics(
            header: true,
            label: label,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: context.palette.panelTint,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: context.palette.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 14, color: context.palette.inkSoft),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: context.palette.inkSoft,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 7),
                  ExcludeSemantics(
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: context.palette.green,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );

          return Row(
            children: [
              if (useSymmetricSpacer) const SizedBox(width: 80),
              Expanded(
                child: Align(
                  alignment: useSymmetricSpacer || !hasRight
                      ? Alignment.center
                      : Alignment.centerLeft,
                  child: pill,
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: AppSpacing.sm),
                trailing!,
              ] else if (showActions) ...[
                const SizedBox(width: AppSpacing.sm),
                SizedBox(
                  width: 80,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      _StripIcon(
                        icon: Icons.folder_open,
                        tooltip: '打开输出目录',
                        onTap: () => openInExplorer(app.config.outputDir),
                      ),
                      const SizedBox(width: 4),
                      AppIconButton(
                        icon: Icons.refresh,
                        tooltip: '刷新最近任务',
                        semanticLabel: '刷新最近任务',
                        size: 36,
                        iconSize: 16.5,
                        color: context.palette.inkSoft,
                        loading: libraryLoading,
                        onPressed: libraryLoading ? null : app.refreshLibrary,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _StripIcon extends StatelessWidget {
  const _StripIcon({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppIconButton(
      icon: icon,
      tooltip: tooltip,
      semanticLabel: tooltip,
      size: 36,
      iconSize: 16.5,
      color: context.palette.inkSoft,
      onPressed: onTap,
    );
  }
}
