import 'package:material_ui/material_ui.dart';

/// 应用图标缩略版：深绿底、翻开的书、晨光与绿色书签。
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 30});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/brand/app_mark.png',
      width: size,
      height: size,
      filterQuality: FilterQuality.high,
    );
  }
}
