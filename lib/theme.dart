import 'package:material_ui/material_ui.dart';

/// 全局可选的 4 套界面风格（默认保留原色）。
enum AppThemeStyle {
  classic(
    label: '经典原色',
    description: '淡黄绿画布配纯白面板，保留原有护眼纸感。',
    brightness: Brightness.light,
  ),
  pinePaper(
    label: '松纸亮色',
    description: '降噪暖白画布配低饱和灰松绿，长时精听清爽耐看。',
    brightness: Brightness.light,
  ),
  graphiteDark(
    label: '石墨暗色',
    description: '纯净中性石墨灰配低饱和雾蓝灰，柔和不刺眼。',
    brightness: Brightness.dark,
  ),
  warmCharcoal(
    label: '暖碳羊皮',
    description: '暖炭灰底色配低饱和暖胡桃色，深夜阅读温和护眼。',
    brightness: Brightness.dark,
  );

  const AppThemeStyle({
    required this.label,
    required this.description,
    required this.brightness,
  });

  final String label;
  final String description;
  final Brightness brightness;

  bool get isDark => brightness == Brightness.dark;

  AppPalette get palette => switch (this) {
    AppThemeStyle.classic => AppPalette.classic,
    AppThemeStyle.pinePaper => AppPalette.pinePaper,
    AppThemeStyle.graphiteDark => AppPalette.graphiteDark,
    AppThemeStyle.warmCharcoal => AppPalette.warmCharcoal,
  };
}

@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.brightness,
    required this.bg,
    required this.panel,
    required this.panelTint,
    required this.border,
    required this.borderStrong,
    required this.cardBorder,
    required this.ink,
    required this.inkSoft,
    required this.muted,
    required this.hover,
    required this.navActive,
    required this.accent,
    required this.onAccent,
    required this.green,
    required this.greenDeep,
    required this.greenSoft,
    required this.greenBorder,
    required this.highlight,
    required this.highlightBorder,
    required this.starActive,
    required this.skeleton,
    required this.focusRing,
    required this.danger,
    required this.dangerSoft,
    required this.dangerBorder,
    required this.logBg,
    required this.sliderInactive,
  });

  final Brightness brightness;
  final Color bg;
  final Color panel;
  final Color panelTint;
  final Color border;
  final Color borderStrong;
  final Color cardBorder;
  final Color ink;
  final Color inkSoft;
  final Color muted;
  final Color hover;
  final Color navActive;
  final Color accent;
  final Color onAccent;
  final Color green;
  final Color greenDeep;
  final Color greenSoft;
  final Color greenBorder;
  final Color highlight;
  final Color highlightBorder;
  final Color starActive;
  final Color skeleton;
  final Color focusRing;
  final Color danger;
  final Color dangerSoft;
  final Color dangerBorder;
  final Color logBg;
  final Color sliderInactive;

  bool get isDark => brightness == Brightness.dark;
  Color get onDanger => isDark ? const Color(0xFF1A0909) : Colors.white;
  Color get onStarActive => isDark ? const Color(0xFF1F1606) : Colors.white;
  Color get dialogBarrier =>
      isDark ? const Color(0x8F000000) : const Color(0x42000000);
  Color get savedWordUnderline => isDark ? greenDeep : green;

  /// 原色：Qoder 淡黄绿 + 白面板配色（保留全部原始色值）。
  static const classic = AppPalette(
    brightness: Brightness.light,
    bg: Color(0xFFF2F1DB),
    panel: Color(0xFFFFFFFF),
    panelTint: Color(0xFFFCFCF6),
    border: Color(0xFFE4E2CA),
    borderStrong: Color(0xFFD0CEB2),
    cardBorder: Color(0xFFEBE9D8),
    ink: Color(0xFF27301F),
    inkSoft: Color(0xFF4C5442),
    muted: Color(0xFF636B58),
    hover: Color(0xFFEAEAD3),
    navActive: Color(0xFFE7E9D4),
    accent: Color(0xFF1F2819),
    onAccent: Color(0xFFFFFFFF),
    green: Color(0xFF5D7635),
    greenDeep: Color(0xFF42582B),
    greenSoft: Color(0xFFEFF4E0),
    greenBorder: Color(0xFFB7C68F),
    highlight: Color(0xFFF9F3E4),
    highlightBorder: Color(0xFFE2D7BE),
    starActive: Color(0xFFA36B0C),
    skeleton: Color(0xFFE8E6D4),
    focusRing: Color(0xFF4E6534),
    danger: Color(0xFFB0493B),
    dangerSoft: Color(0xFFFBEDEA),
    dangerBorder: Color(0xFFE7C4BD),
    logBg: Color(0xFFFAFAF1),
    sliderInactive: Color(0xFFE0DEC7),
  );

  /// 松纸亮色：降噪暖白画布 + 低饱和莫兰迪灰松绿 + 深松烟墨主按钮。
  static const pinePaper = AppPalette(
    brightness: Brightness.light,
    bg: Color(0xFFF4F4EE),
    panel: Color(0xFFFFFFFF),
    panelTint: Color(0xFFF9F9F5),
    border: Color(0xFFDCDBD0),
    borderStrong: Color(0xFFBFC0B4),
    cardBorder: Color(0xFFE9E9DF),
    ink: Color(0xFF1F2723),
    inkSoft: Color(0xFF4A544F),
    muted: Color(0xFF68736D),
    hover: Color(0xFFECECE4),
    navActive: Color(0xFFEAEFEA),
    accent: Color(0xFF25332E),
    onAccent: Color(0xFFFFFFFF),
    green: Color(0xFF567267),
    greenDeep: Color(0xFF3F5B50),
    greenSoft: Color(0xFFEEF3F0),
    greenBorder: Color(0xFFCDD9D3),
    highlight: Color(0xFFFBF7EC),
    highlightBorder: Color(0xFFE6D9BB),
    starActive: Color(0xFFA16207),
    skeleton: Color(0xFFE6E6DC),
    focusRing: Color(0xFF4D6A5F),
    danger: Color(0xFFB44C43),
    dangerSoft: Color(0xFFFBEEEC),
    dangerBorder: Color(0xFFEBC5C0),
    logBg: Color(0xFFF9F9F5),
    sliderInactive: Color(0xFFDDDCD2),
  );

  /// 石墨暗色：中性冷石墨灰 + 低饱和雾蓝灰（柔和低噪）。
  static const graphiteDark = AppPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF111215),
    panel: Color(0xFF17191E),
    panelTint: Color(0xFF1E2128),
    border: Color(0xFF2C303A),
    borderStrong: Color(0xFF414756),
    cardBorder: Color(0xFF23262F),
    ink: Color(0xFFECEFF4),
    inkSoft: Color(0xFFB0B8C7),
    muted: Color(0xFF828C9C),
    hover: Color(0xFF242831),
    navActive: Color(0xFF222630),
    accent: Color(0xFF4B5F7A),
    onAccent: Color(0xFFF2F5FA),
    green: Color(0xFF526885),
    greenDeep: Color(0xFF95AAC6),
    greenSoft: Color(0xFF1D2129),
    greenBorder: Color(0xFF2F3746),
    highlight: Color(0xFF1F232C),
    highlightBorder: Color(0xFF323A4A),
    starActive: Color(0xFFE5B55A),
    skeleton: Color(0xFF232730),
    focusRing: Color(0xFF7F97B8),
    danger: Color(0xFFE87C7C),
    dangerSoft: Color(0xFF2B1B1D),
    dangerBorder: Color(0xFF5C3236),
    logBg: Color(0xFF14161B),
    sliderInactive: Color(0xFF2D323E),
  );

  /// 暖碳羊皮：纯炭灰底 + 低饱和暖胡桃色（温和护眼）。
  static const warmCharcoal = AppPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF141312),
    panel: Color(0xFF1B1A18),
    panelTint: Color(0xFF23221F),
    border: Color(0xFF35322D),
    borderStrong: Color(0xFF4C4840),
    cardBorder: Color(0xFF292723),
    ink: Color(0xFFEFECE6),
    inkSoft: Color(0xFFBFB8AC),
    muted: Color(0xFF918A7F),
    hover: Color(0xFF2A2825),
    navActive: Color(0xFF2A2621),
    accent: Color(0xFF7D6143),
    onAccent: Color(0xFFFAF7F2),
    green: Color(0xFF8A6C4B),
    greenDeep: Color(0xFFCCAA84),
    greenSoft: Color(0xFF23201C),
    greenBorder: Color(0xFF3B342C),
    highlight: Color(0xFF26221C),
    highlightBorder: Color(0xFF4F4435),
    starActive: Color(0xFFE6BC63),
    skeleton: Color(0xFF272522),
    focusRing: Color(0xFFB9976F),
    danger: Color(0xFFE87C7C),
    dangerSoft: Color(0xFF2C1B1B),
    dangerBorder: Color(0xFF5E3333),
    logBg: Color(0xFF171614),
    sliderInactive: Color(0xFF393630),
  );

  @override
  AppPalette copyWith({
    Brightness? brightness,
    Color? bg,
    Color? panel,
    Color? panelTint,
    Color? border,
    Color? borderStrong,
    Color? cardBorder,
    Color? ink,
    Color? inkSoft,
    Color? muted,
    Color? hover,
    Color? navActive,
    Color? accent,
    Color? onAccent,
    Color? green,
    Color? greenDeep,
    Color? greenSoft,
    Color? greenBorder,
    Color? highlight,
    Color? highlightBorder,
    Color? starActive,
    Color? skeleton,
    Color? focusRing,
    Color? danger,
    Color? dangerSoft,
    Color? dangerBorder,
    Color? logBg,
    Color? sliderInactive,
  }) {
    return AppPalette(
      brightness: brightness ?? this.brightness,
      bg: bg ?? this.bg,
      panel: panel ?? this.panel,
      panelTint: panelTint ?? this.panelTint,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      cardBorder: cardBorder ?? this.cardBorder,
      ink: ink ?? this.ink,
      inkSoft: inkSoft ?? this.inkSoft,
      muted: muted ?? this.muted,
      hover: hover ?? this.hover,
      navActive: navActive ?? this.navActive,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      green: green ?? this.green,
      greenDeep: greenDeep ?? this.greenDeep,
      greenSoft: greenSoft ?? this.greenSoft,
      greenBorder: greenBorder ?? this.greenBorder,
      highlight: highlight ?? this.highlight,
      highlightBorder: highlightBorder ?? this.highlightBorder,
      starActive: starActive ?? this.starActive,
      skeleton: skeleton ?? this.skeleton,
      focusRing: focusRing ?? this.focusRing,
      danger: danger ?? this.danger,
      dangerSoft: dangerSoft ?? this.dangerSoft,
      dangerBorder: dangerBorder ?? this.dangerBorder,
      logBg: logBg ?? this.logBg,
      sliderInactive: sliderInactive ?? this.sliderInactive,
    );
  }

  @override
  AppPalette lerp(covariant ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      brightness: t < 0.5 ? brightness : other.brightness,
      bg: Color.lerp(bg, other.bg, t)!,
      panel: Color.lerp(panel, other.panel, t)!,
      panelTint: Color.lerp(panelTint, other.panelTint, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      inkSoft: Color.lerp(inkSoft, other.inkSoft, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      hover: Color.lerp(hover, other.hover, t)!,
      navActive: Color.lerp(navActive, other.navActive, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      green: Color.lerp(green, other.green, t)!,
      greenDeep: Color.lerp(greenDeep, other.greenDeep, t)!,
      greenSoft: Color.lerp(greenSoft, other.greenSoft, t)!,
      greenBorder: Color.lerp(greenBorder, other.greenBorder, t)!,
      highlight: Color.lerp(highlight, other.highlight, t)!,
      highlightBorder: Color.lerp(highlightBorder, other.highlightBorder, t)!,
      starActive: Color.lerp(starActive, other.starActive, t)!,
      skeleton: Color.lerp(skeleton, other.skeleton, t)!,
      focusRing: Color.lerp(focusRing, other.focusRing, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      dangerSoft: Color.lerp(dangerSoft, other.dangerSoft, t)!,
      dangerBorder: Color.lerp(dangerBorder, other.dangerBorder, t)!,
      logBg: Color.lerp(logBg, other.logBg, t)!,
      sliderInactive: Color.lerp(sliderInactive, other.sliderInactive, t)!,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppPalette &&
        other.brightness == brightness &&
        other.bg == bg &&
        other.panel == panel &&
        other.panelTint == panelTint &&
        other.border == border &&
        other.borderStrong == borderStrong &&
        other.cardBorder == cardBorder &&
        other.ink == ink &&
        other.inkSoft == inkSoft &&
        other.muted == muted &&
        other.hover == hover &&
        other.navActive == navActive &&
        other.accent == accent &&
        other.onAccent == onAccent &&
        other.green == green &&
        other.greenDeep == greenDeep &&
        other.greenSoft == greenSoft &&
        other.greenBorder == greenBorder &&
        other.highlight == highlight &&
        other.highlightBorder == highlightBorder &&
        other.starActive == starActive &&
        other.skeleton == skeleton &&
        other.focusRing == focusRing &&
        other.danger == danger &&
        other.dangerSoft == dangerSoft &&
        other.dangerBorder == dangerBorder &&
        other.logBg == logBg &&
        other.sliderInactive == sliderInactive;
  }

  @override
  int get hashCode => Object.hashAll([
    brightness,
    bg,
    panel,
    panelTint,
    border,
    borderStrong,
    cardBorder,
    ink,
    inkSoft,
    muted,
    hover,
    navActive,
    accent,
    onAccent,
    green,
    greenDeep,
    greenSoft,
    greenBorder,
    highlight,
    highlightBorder,
    starActive,
    skeleton,
    focusRing,
    danger,
    dangerSoft,
    dangerBorder,
    logBg,
    sliderInactive,
  ]);
}

/// 便捷从当前 [Theme] 读取 [AppPalette]，自动订阅主题变化。
extension AppPaletteContext on BuildContext {
  AppPalette get palette => AppColors.of(this);
}

/// 全局动态语义色板：随 [AppThemeStyle] 实时切换，并在 `buildAppTheme` 中同步到 [ThemeExtension]。
abstract final class AppColors {
  static AppThemeStyle _style = AppThemeStyle.classic;
  static AppPalette _current = AppPalette.classic;

  static AppThemeStyle get currentStyle => _style;
  static AppPalette get current => _current;
  static bool get isDark => _current.isDark;
  static Brightness get brightness => _current.brightness;

  static void apply(AppThemeStyle style) {
    _style = style;
    _current = style.palette;
  }

  static AppPalette of(BuildContext context) {
    return Theme.of(context).extension<AppPalette>() ?? _current;
  }

  static Color get bg => _current.bg;
  static Color get panel => _current.panel;
  static Color get panelTint => _current.panelTint;
  static Color get border => _current.border;
  static Color get borderStrong => _current.borderStrong;
  static Color get cardBorder => _current.cardBorder;
  static Color get ink => _current.ink;
  static Color get inkSoft => _current.inkSoft;
  static Color get muted => _current.muted;
  static Color get hover => _current.hover;
  static Color get navActive => _current.navActive;
  static Color get accent => _current.accent;
  static Color get onAccent => _current.onAccent;
  static Color get green => _current.green;
  static Color get greenDeep => _current.greenDeep;
  static Color get greenSoft => _current.greenSoft;
  static Color get greenBorder => _current.greenBorder;
  static Color get highlight => _current.highlight;
  static Color get highlightBorder => _current.highlightBorder;
  static Color get starActive => _current.starActive;
  static Color get skeleton => _current.skeleton;
  static Color get focusRing => _current.focusRing;
  static Color get danger => _current.danger;
  static Color get onDanger => _current.onDanger;
  static Color get dangerSoft => _current.dangerSoft;
  static Color get dangerBorder => _current.dangerBorder;
  static Color get onStarActive => _current.onStarActive;
  static Color get dialogBarrier => _current.dialogBarrier;
  static Color get savedWordUnderline => _current.savedWordUnderline;
  static Color get logBg => _current.logBg;
  static Color get sliderInactive => _current.sliderInactive;
}

/// 统一 4px/8px 间距基准。
abstract final class AppSpacing {
  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 20.0;
  static const double xxl = 24.0;
}

/// 统一圆角令牌。
abstract final class AppRadii {
  static const double xs = 6.0;
  static const double sm = 8.0;
  static const double md = 10.0;
  static const double lg = 12.0;
  static const double card = 14.0;
  static const double dialog = 16.0;
  static const double hero = 20.0;
  static const double pill = 999.0;
}

/// 统一控件尺寸令牌。
abstract final class AppControlSizes {
  static const double button = 36.0;
  static const double buttonCompact = 34.0;
  static const double buttonLarge = 40.0;
  static const double iconButton = 36.0;
  static const double iconButtonCompact = 34.0;
  static const double iconButtonLarge = 40.0;
  static const double input = 38.0;
  static const double chip = 32.0;
  static const double segmented = 36.0;
  static const double segmentedCompact = 32.0;
}

/// 统一桌面端字体层级。
abstract final class AppTypography {
  static const String fontFamily = 'Microsoft YaHei UI';

  static TextStyle pageTitleFor(AppPalette palette) => TextStyle(
    fontFamily: fontFamily,
    fontSize: 21,
    fontWeight: FontWeight.w700,
    height: 1.25,
    color: palette.ink,
  );

  static TextStyle sectionTitleFor(AppPalette palette) => TextStyle(
    fontFamily: fontFamily,
    fontSize: 15.5,
    fontWeight: FontWeight.w600,
    height: 1.35,
    color: palette.ink,
  );

  static TextStyle cardTitleFor(AppPalette palette) => TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.4,
    color: palette.ink,
  );

  static TextStyle bodyFor(AppPalette palette) => TextStyle(
    fontFamily: fontFamily,
    fontSize: 13.5,
    fontWeight: FontWeight.w400,
    height: 1.55,
    color: palette.ink,
  );

  static TextStyle labelFor(AppPalette palette) => TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    height: 1.35,
    color: palette.ink,
  );

  static TextStyle labelStrongFor(AppPalette palette) => TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w600,
    height: 1.35,
    color: palette.ink,
  );

  static TextStyle captionFor(AppPalette palette) => TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.45,
    color: palette.muted,
  );

  static TextStyle metaFor(AppPalette palette) => TextStyle(
    fontFamily: fontFamily,
    fontSize: 11.5,
    fontWeight: FontWeight.w500,
    height: 1.3,
    color: palette.muted,
  );

  static TextStyle get pageTitle => pageTitleFor(AppColors.current);
  static TextStyle get sectionTitle => sectionTitleFor(AppColors.current);
  static TextStyle get cardTitle => cardTitleFor(AppColors.current);
  static TextStyle get body => bodyFor(AppColors.current);
  static TextStyle get label => labelFor(AppColors.current);
  static TextStyle get labelStrong => labelStrongFor(AppColors.current);
  static TextStyle get caption => captionFor(AppColors.current);
  static TextStyle get meta => metaFor(AppColors.current);
}

ThemeData buildAppTheme([AppThemeStyle style = AppThemeStyle.classic]) {
  AppColors.apply(style);
  final palette = style.palette;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: palette.green,
        brightness: palette.brightness,
      ).copyWith(
        primary: palette.accent,
        onPrimary: palette.onAccent,
        secondary: palette.green,
        onSecondary: palette.onAccent,
        surface: palette.panel,
        onSurface: palette.ink,
        outline: palette.border,
        error: palette.danger,
        onError: palette.isDark ? const Color(0xFF1A0909) : Colors.white,
      );

  final base = ThemeData(
    useMaterial3: true,
    brightness: palette.brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: palette.bg,
    canvasColor: palette.panel,
    fontFamily: 'Microsoft YaHei UI',
    splashFactory: NoSplash.splashFactory,
    hoverColor: palette.hover.withValues(alpha: 0.72),
    focusColor: palette.focusRing.withValues(alpha: 0.16),
    highlightColor: palette.hover.withValues(alpha: 0.42),
    dividerColor: palette.cardBorder,
    extensions: <ThemeExtension<dynamic>>[palette],
  );

  final pillShape = const StadiumBorder();

  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: palette.ink,
      displayColor: palette.ink,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(pillShape),
        splashFactory: NoSplash.splashFactory,
        elevation: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled) ||
              states.contains(WidgetState.pressed)) {
            return 0;
          }
          if (states.contains(WidgetState.hovered)) return 1.5;
          return 0.5;
        }),
        shadowColor: WidgetStatePropertyAll(
          palette.accent.withValues(alpha: 0.28),
        ),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return palette.accent.withValues(alpha: 0.42);
          }
          if (states.contains(WidgetState.pressed)) {
            return palette.accent.withValues(alpha: 0.88);
          }
          if (states.contains(WidgetState.hovered)) {
            return Color.lerp(
              palette.accent,
              palette.isDark ? Colors.white : palette.green,
              0.12,
            );
          }
          return palette.accent;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return palette.onAccent.withValues(alpha: 0.72);
          }
          return palette.onAccent;
        }),
        side: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return BorderSide(color: palette.focusRing, width: 2.0);
          }
          return BorderSide.none;
        }),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        ),
        minimumSize: const WidgetStatePropertyAll(
          Size(0, AppControlSizes.button),
        ),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: const WidgetStatePropertyAll(
          TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(pillShape),
        splashFactory: NoSplash.splashFactory,
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return palette.panelTint.withValues(alpha: 0.5);
          }
          if (states.contains(WidgetState.pressed)) {
            return palette.hover;
          }
          if (states.contains(WidgetState.hovered)) {
            return palette.hover.withValues(alpha: 0.85);
          }
          return palette.panelTint;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return palette.muted.withValues(alpha: 0.55);
          }
          if (states.contains(WidgetState.hovered)) {
            return palette.ink;
          }
          return palette.inkSoft;
        }),
        side: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return BorderSide(color: palette.focusRing, width: 2.0);
          }
          if (states.contains(WidgetState.disabled)) {
            return BorderSide(color: palette.border.withValues(alpha: 0.55));
          }
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.pressed)) {
            return BorderSide(color: palette.borderStrong);
          }
          return BorderSide(color: palette.border);
        }),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        ),
        minimumSize: const WidgetStatePropertyAll(
          Size(0, AppControlSizes.button),
        ),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: const WidgetStatePropertyAll(
          TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(pillShape),
        splashFactory: NoSplash.splashFactory,
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.pressed)) {
            return palette.hover;
          }
          if (states.contains(WidgetState.hovered)) {
            return palette.hover.withValues(alpha: 0.72);
          }
          return Colors.transparent;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return palette.muted.withValues(alpha: 0.55);
          }
          if (states.contains(WidgetState.hovered)) {
            return palette.ink;
          }
          return palette.inkSoft;
        }),
        side: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return BorderSide(color: palette.focusRing, width: 2.0);
          }
          return BorderSide.none;
        }),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
        minimumSize: const WidgetStatePropertyAll(
          Size(0, AppControlSizes.button),
        ),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: const WidgetStatePropertyAll(
          TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(CircleBorder()),
        splashFactory: NoSplash.splashFactory,
        minimumSize: const WidgetStatePropertyAll(
          Size(AppControlSizes.iconButton, AppControlSizes.iconButton),
        ),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return palette.muted.withValues(alpha: 0.48);
          }
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.pressed)) {
            return palette.ink;
          }
          return palette.inkSoft;
        }),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.pressed)) return palette.hover;
          if (states.contains(WidgetState.hovered)) {
            return palette.hover.withValues(alpha: 0.8);
          }
          return Colors.transparent;
        }),
        side: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return BorderSide(color: palette.focusRing, width: 2.0);
          }
          if (states.contains(WidgetState.hovered)) {
            return BorderSide(color: palette.border);
          }
          return BorderSide.none;
        }),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 350),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: palette.isDark ? palette.panelTint : palette.ink,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: palette.isDark ? Border.all(color: palette.border) : null,
        boxShadow: [
          BoxShadow(
            color: palette.isDark
                ? const Color(0x66000000)
                : const Color(0x26000000),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      textStyle: TextStyle(
        fontSize: 12,
        height: 1.4,
        color: palette.isDark ? palette.ink : Colors.white,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: palette.panel,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.dialog),
        side: BorderSide(color: palette.border),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: palette.panel,
      surfaceTintColor: Colors.transparent,
      elevation: 6,
      shadowColor: palette.isDark
          ? const Color(0x88000000)
          : const Color(0x261F2819),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        side: BorderSide(color: palette.borderStrong),
      ),
      textStyle: TextStyle(fontSize: 12.5, color: palette.ink),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: palette.panelTint,
      selectedColor: palette.greenSoft,
      side: BorderSide(color: palette.border),
      shape: const StadiumBorder(),
      labelStyle: TextStyle(fontSize: 12.5, color: palette.inkSoft),
      secondaryLabelStyle: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: palette.greenDeep,
      ),
      checkmarkColor: palette.greenDeep,
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      hintStyle: TextStyle(color: palette.muted),
      labelStyle: TextStyle(color: palette.inkSoft),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide: BorderSide(color: palette.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide: BorderSide(color: palette.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide: BorderSide(color: palette.focusRing, width: 1.8),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide: BorderSide(color: palette.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide: BorderSide(color: palette.danger, width: 1.8),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide: BorderSide(color: palette.border.withValues(alpha: 0.55)),
      ),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbVisibility: const WidgetStatePropertyAll(true),
      trackVisibility: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.dragged),
      ),
      interactive: true,
      radius: const Radius.circular(6),
      crossAxisMargin: 2.0,
      mainAxisMargin: 4.0,
      minThumbLength: 48.0,
      thickness: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.dragged)
            ? 8.0
            : 6.0,
      ),
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.dragged)) {
          return palette.muted.withValues(alpha: 0.85);
        }
        if (states.contains(WidgetState.hovered)) {
          return palette.muted.withValues(alpha: 0.68);
        }
        return palette.muted.withValues(alpha: 0.38);
      }),
      trackColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.dragged)
            ? palette.border.withValues(alpha: 0.35)
            : Colors.transparent,
      ),
      trackBorderColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 3.5,
      activeTrackColor: palette.accent,
      inactiveTrackColor: palette.sliderInactive,
      thumbColor: palette.isDark ? palette.ink : Colors.white,
      overlayColor: palette.accent.withValues(alpha: 0.14),
      thumbShape: const RoundSliderThumbShape(
        enabledThumbRadius: 6,
        elevation: 1.5,
      ),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
      trackShape: const RoundedRectSliderTrackShape(),
    ),
  );
}
