import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../theme.dart';
import 'brand_mark.dart';

/// 自绘窗口标题栏：品牌、拖动区域和 Windows 11 风格窗口按钮。
class AppCaption extends StatelessWidget {
  const AppCaption({super.key, this.title = 'English-learn'});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: context.palette.bg,
        border: Border(bottom: BorderSide(color: context.palette.border)),
      ),
      child: WindowCaption(
        backgroundColor: Colors.transparent,
        brightness: Theme.of(context).brightness,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BrandMark(size: 19),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: context.palette.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
