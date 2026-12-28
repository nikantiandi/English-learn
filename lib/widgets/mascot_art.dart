import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// 吉祥物全身立绘姿态。
enum MascotPose {
  /// 日间常驻：抱书站立 + 脚边静坐白猫。
  normal,

  /// 深夜陪伴：半眯眼捧热茶 + 蜷缩打盹白猫。
  night,

  /// 打卡庆祝：微笑举手鼓劲 + 抬爪招手白猫。
  cheer,
}

/// 吉祥物与独立白猫贴纸的统一资源入口。
abstract final class MascotAssets {
  static const String normal = 'assets/brand/study_mascot.png';
  static const String night = 'assets/brand/study_mascot_night.png';
  static const String cheer = 'assets/brand/study_mascot_cheer.png';
  static const String catSticker = 'assets/brand/mascot_cat_sticker.png';

  static const List<String> heroVariants = <String>[normal, night, cheer];

  static String assetFor(MascotPose pose) => switch (pose) {
    MascotPose.normal => normal,
    MascotPose.night => night,
    MascotPose.cheer => cheer,
  };
}

/// 预缓存所有吉祥物立绘，避免状态切换时首帧闪烁。
Future<void> precacheMascotAssets(BuildContext context) async {
  for (final path in MascotAssets.heroVariants) {
    if (!context.mounted) return;
    try {
      await precacheImage(AssetImage(path), context);
    } catch (_) {
      // 测试环境或资源未就绪时静默忽略，交由 Image.asset 正常回退。
    }
  }
}

/// 深色模式下对浅奶油色插画施加克制的明度柔和滤镜，避免在暗底卡片上刺眼。
ColorFilter? mascotDarkSoftenFilter({required bool dark}) {
  if (!dark) return null;
  const scale = 0.90;
  return const ColorFilter.matrix(<double>[
    scale, 0, 0, 0, 0,
    0, scale, 0, 0, 0,
    0, 0, scale, 0, 0,
    0, 0, 0, 1, 0,
  ]);
}

/// 独立小白猫贴纸，用于空状态、启动页、等待态等跨页面轻量陪伴。
class MascotCatSticker extends StatelessWidget {
  const MascotCatSticker({
    super.key,
    this.size = 76,
    this.showHalo = true,
    this.opacity = 1.0,
  });

  final double size;
  final bool showHalo;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final dark = context.palette.isDark;
    Widget art = Image.asset(
      MascotAssets.catSticker,
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      isAntiAlias: true,
      gaplessPlayback: true,
      excludeFromSemantics: true,
    );
    final filter = mascotDarkSoftenFilter(dark: dark);
    if (filter != null) {
      art = ColorFiltered(colorFilter: filter, child: art);
    }
    if (opacity < 1.0) {
      art = Opacity(opacity: opacity, child: art);
    }
    if (!showHalo) {
      return SizedBox(width: size, height: size, child: art);
    }

    final haloDiameter = size * 1.12;
    return SizedBox(
      width: haloDiameter,
      height: haloDiameter,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: haloDiameter,
            height: haloDiameter,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  (dark ? context.palette.panelTint : context.palette.greenSoft)
                      .withValues(alpha: dark ? 0.85 : 0.95),
                  context.palette.greenSoft.withValues(alpha: 0),
                ],
              ),
            ),
          ),
          art,
        ],
      ),
    );
  }
}
