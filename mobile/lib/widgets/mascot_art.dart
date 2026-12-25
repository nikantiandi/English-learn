import 'package:material_ui/material_ui.dart';

import '../theme/mobile_theme.dart';

/// 与电脑端完全对齐的吉祥物全身立绘姿态。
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

  static String assetFor(MascotPose pose) => switch (pose) {
        MascotPose.normal => normal,
        MascotPose.night => night,
        MascotPose.cheer => cheer,
      };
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

/// 独立小白猫贴纸，用于空状态、启动页、复习完成等跨页面轻量陪伴。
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
    final palette = MobileAppPalette.of(context);
    final dark = palette.isDark;
    Widget art = Image.asset(
      MascotAssets.catSticker,
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      isAntiAlias: true,
      gaplessPlayback: true,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => Icon(
        Icons.auto_stories_outlined,
        size: size * 0.56,
        color: palette.muted,
      ),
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
                  (dark ? palette.panelTint : palette.greenSoft)
                      .withValues(alpha: dark ? 0.85 : 0.95),
                  palette.greenSoft.withValues(alpha: 0),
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

/// 吉祥物全身立绘组件（带地面柔和投影与深色降噪）。
class MascotPoseArt extends StatelessWidget {
  const MascotPoseArt({
    super.key,
    required this.pose,
    this.height = 108,
    this.showGroundShadow = true,
  });

  final MascotPose pose;
  final double height;
  final bool showGroundShadow;

  @override
  Widget build(BuildContext context) {
    final dark = MobileAppPalette.of(context).isDark;
    Widget art = Image.asset(
      MascotAssets.assetFor(pose),
      height: height,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      isAntiAlias: true,
      gaplessPlayback: true,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => MascotCatSticker(
        size: height * 0.72,
        showHalo: false,
      ),
    );
    final filter = mascotDarkSoftenFilter(dark: dark);
    if (filter != null) {
      art = ColorFiltered(colorFilter: filter, child: art);
    }
    if (!showGroundShadow) return art;

    return Stack(
      alignment: Alignment.bottomCenter,
      clipBehavior: Clip.none,
      children: [
        Positioned(
          bottom: 2,
          child: Container(
            width: height * 0.66,
            height: height * 0.11,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              gradient: RadialGradient(
                colors: [
                  Colors.black.withValues(alpha: dark ? 0.36 : 0.14),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
        art,
      ],
    );
  }
}
