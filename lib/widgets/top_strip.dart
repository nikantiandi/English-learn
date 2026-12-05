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
    return SizedBox(
      height: 56,
      child: Stack(
        children: [
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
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
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.inkSoft,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: AppColors.green,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (showActions)
            Positioned(
              right: 10,
              top: 10,
              child: Row(
                children: [
                  _StripIcon(
                    icon: Icons.folder_open,
                    tooltip: '打开输出目录',
                    onTap: () => openInExplorer(app.config.outputDir),
                  ),
                  const SizedBox(width: 2),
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
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        hoverColor: AppColors.hover,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(icon, size: 16, color: AppColors.inkSoft),
        ),
      ),
    );
  }
}
