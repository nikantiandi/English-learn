import 'package:material_ui/material_ui.dart';

/// Qoder 界面的淡黄绿 + 白面板配色。
abstract final class AppColors {
  static const bg = Color(0xFFF2F1DB);
  static const panel = Color(0xFFFFFFFF);
  static const panelTint = Color(0xFFFCFCF6);
  static const border = Color(0xFFE4E2CA);
  static const cardBorder = Color(0xFFEBE9D8);
  static const ink = Color(0xFF27301F);
  static const inkSoft = Color(0xFF5F6755);
  static const muted = Color(0xFF969C89);
  static const hover = Color(0xFFEAEAD3);
  static const navActive = Color(0xFFE7E9D4);
  static const accent = Color(0xFF1F2819);
  static const green = Color(0xFF7C934F);
  static const greenDeep = Color(0xFF4E6534);
  static const greenSoft = Color(0xFFEFF4E0);
  static const highlight = Color(0xFFFBF1E3);
  static const danger = Color(0xFFB0493B);
  static const dangerSoft = Color(0xFFFBEDEA);
  static const logBg = Color(0xFFFAFAF1);
}

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: AppColors.green).copyWith(
    primary: AppColors.accent,
    onPrimary: Colors.white,
    secondary: AppColors.green,
    surface: Colors.white,
    onSurface: AppColors.ink,
  );

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.bg,
    fontFamily: 'Microsoft YaHei UI',
    splashFactory: InkRipple.splashFactory,
  );

  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: AppColors.ink,
      displayColor: AppColors.ink,
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 3,
      activeTrackColor: AppColors.accent,
      inactiveTrackColor: const Color(0xFFE5E3D0),
      thumbColor: Colors.white,
      overlayColor: const Color(0x14202819),
      thumbShape: const RoundSliderThumbShape(
        enabledThumbRadius: 6,
        elevation: 1,
      ),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
      trackShape: const RoundedRectSliderTrackShape(),
    ),
  );
}
