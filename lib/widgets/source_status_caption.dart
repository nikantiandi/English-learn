import 'package:material_ui/material_ui.dart';

import '../services/local_source_history_store.dart';
import '../theme.dart';

/// 显示在导入/生成按钮下方或旁侧的轻量级本地处理状态标记。
///
/// - [active] 为 `true`：当前本地库中仍存在（使用柔和松绿强调）。
/// - [active] 为 `false`：历史上曾本地处理过、但当前已从本地库移除（使用柔和次级灰）。
class SourceStatusCaption extends StatelessWidget {
  const SourceStatusCaption({
    super.key,
    required this.label,
    required this.active,
    this.date,
    this.tooltip,
  });

  final String label;
  final bool active;
  final DateTime? date;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final color = active ? context.palette.greenDeep : context.palette.muted;
    final dateText = date == null ? '' : formatSourceHistoryDate(date!);
    final displayText = dateText.isEmpty ? label : '$label · $dateText';

    Widget content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          active ? Icons.check_circle_outline : Icons.history_rounded,
          size: 12,
          color: color,
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            displayText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              height: 1.2,
              fontWeight: active ? FontWeight.w500 : FontWeight.w400,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );

    if (tooltip != null && tooltip!.isNotEmpty) {
      content = Tooltip(message: tooltip!, child: content);
    }
    return content;
  }
}
