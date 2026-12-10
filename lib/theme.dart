import 'package:material_ui/material_ui.dart';

/// Qoder 界面的淡黄绿 + 白面板配色（兼顾 WCAG AA 对比度）。
abstract final class AppColors {
  static const bg = Color(0xFFF2F1DB);
  static const panel = Color(0xFFFFFFFF);
  static const panelTint = Color(0xFFFCFCF6);
  static const border = Color(0xFFE4E2CA);
  static const borderStrong = Color(0xFFD0CEB2);
  static const cardBorder = Color(0xFFEBE9D8);
  static const ink = Color(0xFF27301F);
  static const inkSoft = Color(0xFF4C5442);
  static const muted = Color(0xFF636B58);
  static const hover = Color(0xFFEAEAD3);
  static const navActive = Color(0xFFE7E9D4);
  static const accent = Color(0xFF1F2819);
  static const green = Color(0xFF5D7635);
  static const greenDeep = Color(0xFF42582B);
  static const greenSoft = Color(0xFFEFF4E0);
  static const greenBorder = Color(0xFFB7C68F);
  static const highlight = Color(0xFFF9F3E4);
  static const highlightBorder = Color(0xFFE2D7BE);
  static const starActive = Color(0xFFA36B0C);
  static const skeleton = Color(0xFFE8E6D4);
  static const focusRing = Color(0xFF4E6534);
  static const danger = Color(0xFFB0493B);
  static const dangerSoft = Color(0xFFFBEDEA);
  static const logBg = Color(0xFFFAFAF1);
}

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: AppColors.green).copyWith(
    primary: AppColors.accent,
    onPrimary: Colors.white,
    secondary: AppColors.green,
    onSecondary: Colors.white,
    surface: Colors.white,
    onSurface: AppColors.ink,
    outline: AppColors.border,
    error: AppColors.danger,
  );

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.bg,
    fontFamily: 'Microsoft YaHei UI',
    splashFactory: InkRipple.splashFactory,
    hoverColor: AppColors.hover.withValues(alpha: 0.7),
    focusColor: AppColors.focusRing.withValues(alpha: 0.14),
    highlightColor: AppColors.hover.withValues(alpha: 0.45),
    dividerColor: AppColors.cardBorder,
  );

  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: AppColors.ink,
      displayColor: AppColors.ink,
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 350),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x26000000),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      textStyle: const TextStyle(
        fontSize: 11.5,
        height: 1.35,
        color: Colors.white,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.panel,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: AppColors.panelTint,
      selectedColor: AppColors.greenSoft,
      side: const BorderSide(color: AppColors.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      labelStyle: const TextStyle(fontSize: 12, color: AppColors.inkSoft),
      secondaryLabelStyle: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: AppColors.greenDeep,
      ),
      checkmarkColor: AppColors.greenDeep,
    ),
    inputDecorationTheme: InputDecorationTheme(
      hintStyle: const TextStyle(color: AppColors.muted),
      labelStyle: const TextStyle(color: AppColors.inkSoft),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9),
        borderSide: const BorderSide(color: AppColors.greenDeep, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9),
        borderSide: const BorderSide(color: AppColors.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9),
        borderSide: const BorderSide(color: AppColors.danger, width: 1.5),
      ),
    ),
    scrollbarTheme: ScrollbarThemeData(
      radius: const Radius.circular(6),
      thickness: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.hovered) ? 7.0 : 5.0,
      ),
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.hovered)
            ? AppColors.muted.withValues(alpha: 0.65)
            : AppColors.borderStrong.withValues(alpha: 0.85),
      ),
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 3.5,
      activeTrackColor: AppColors.accent,
      inactiveTrackColor: const Color(0xFFE0DEC7),
      thumbColor: Colors.white,
      overlayColor: const Color(0x1A202819),
      thumbShape: const RoundSliderThumbShape(
        enabledThumbRadius: 6,
        elevation: 1.5,
      ),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
      trackShape: const RoundedRectSliderTrackShape(),
    ),
  );
}
