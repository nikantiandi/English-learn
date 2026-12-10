import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';

class TopStrip extends StatelessWidget {
  const TopStrip({
    super.key,
    this.icon = Icons.headphones,
    this.label = '英语精听 · 本地工作台',
    this.showActions = true,
  });

  final IconData icon;
  final String label;
  final bool showActions;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.cardBorder)),
      ),
      child: Row(
        children: [
          if (showActions) const SizedBox(width: 80),
          Expanded(
            child: Center(
              child: Semantics(
                header: true,
                label: label,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF9F9EF),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 14, color: AppColors.inkSoft),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppColors.inkSoft,
                          ),
                        ),
                      ),
                      const SizedBox(width: 7),
                      ExcludeSemantics(
                        child: Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            color: AppColors.green,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (showActions)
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
                  _StripIcon(
                    icon: Icons.refresh,
                    tooltip: '刷新最近任务',
                    onTap: app.refreshLibrary,
                  ),
                ],
              ),
            ),
        ],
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
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      icon: Icon(icon, size: 17, color: AppColors.inkSoft),
      constraints: const BoxConstraints.tightFor(width: 34, height: 34),
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        hoverColor: AppColors.hover,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }
}
