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
    description: '降噪暖白画布配松青主强调，长时精听更清爽。',
    brightness: Brightness.light,
  ),
  graphiteDark(
    label: '石墨暗色',
    description: '纯净中性石墨灰配柔靛蓝，现代桌面端低噪暗色。',
    brightness: Brightness.dark,
  ),
  warmCharcoal(
    label: '暖碳羊皮',
    description: '暖炭灰底色配柔和琥珀强调，深夜阅读温和不刺眼。',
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

  /// 松纸亮色：降噪暖白画布 + 松青主强调（WCAG AA）。
  static const pinePaper = AppPalette(
    brightness: Brightness.light,
    bg: Color(0xFFF3F3EC),
    panel: Color(0xFFFFFFFF),
    panelTint: Color(0xFFF9F9F5),
    border: Color(0xFFD7D7C8),
    borderStrong: Color(0xFFB8B9A8),
    cardBorder: Color(0xFFE7E7DC),
    ink: Color(0xFF19241F),
    inkSoft: Color(0xFF435049),
    muted: Color(0xFF5F6D65),
    hover: Color(0xFFEAEAE0),
    navActive: Color(0xFFE3EFEA),
    accent: Color(0xFF0F766E),
    onAccent: Color(0xFFFFFFFF),
    green: Color(0xFF0F766E),
    greenDeep: Color(0xFF115E59),
    greenSoft: Color(0xFFE6F4F1),
    greenBorder: Color(0xFF99D1C9),
    highlight: Color(0xFFFBF6E9),
    highlightBorder: Color(0xFFE4D5B0),
    starActive: Color(0xFFA16207),
    skeleton: Color(0xFFE6E6DC),
    focusRing: Color(0xFF0F766E),
    danger: Color(0xFFB91C1C),
    dangerSoft: Color(0xFFFDECEC),
    dangerBorder: Color(0xFFF5B7B7),
    logBg: Color(0xFFF9F9F5),
    sliderInactive: Color(0xFFDDDCD2),
  );

  /// 石墨暗色：中性冷石墨灰 + 柔靛蓝（Linear / Cursor 风格）。
  static const graphiteDark = AppPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF111215),
    panel: Color(0xFF17191E),
    panelTint: Color(0xFF1E2128),
    border: Color(0xFF2E323D),
    borderStrong: Color(0xFF434957),
    cardBorder: Color(0xFF242730),
    ink: Color(0xFFF1F3F7),
    inkSoft: Color(0xFFB4BCCB),
    muted: Color(0xFF858F9F),
    hover: Color(0xFF252932),
    navActive: Color(0xFF222938),
    accent: Color(0xFF7AA2F7),
    onAccent: Color(0xFF0D1320),
    green: Color(0xFF7AA2F7),
    greenDeep: Color(0xFF93B4FA),
    greenSoft: Color(0xFF1C2538),
    greenBorder: Color(0xFF32456B),
    highlight: Color(0xFF1F2430),
    highlightBorder: Color(0xFF36425C),
    starActive: Color(0xFFF5B841),
    skeleton: Color(0xFF232730),
    focusRing: Color(0xFF7AA2F7),
    danger: Color(0xFFF87171),
    dangerSoft: Color(0xFF2E191B),
    dangerBorder: Color(0xFF662E32),
    logBg: Color(0xFF14161B),
    sliderInactive: Color(0xFF2E3340),
  );

  /// 暖碳羊皮：纯炭灰底 + 暖琥珀强调（Claude / Notion Dark 风格）。
  static const warmCharcoal = AppPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF141312),
    panel: Color(0xFF1B1A18),
    panelTint: Color(0xFF23221F),
    border: Color(0xFF36332E),
    borderStrong: Color(0xFF4D4942),
    cardBorder: Color(0xFF292724),
    ink: Color(0xFFF2EFE9),
    inkSoft: Color(0xFFC2BBB0),
    muted: Color(0xFF948D82),
    hover: Color(0xFF2B2926),
    navActive: Color(0xFF2C261F),
    accent: Color(0xFFE09F5A),
    onAccent: Color(0xFF1A130A),
    green: Color(0xFFE09F5A),
    greenDeep: Color(0xFFEAB479),
    greenSoft: Color(0xFF2E2419),
    greenBorder: Color(0xFF5E462C),
    highlight: Color(0xFF26221C),
    highlightBorder: Color(0xFF5A4C38),
    starActive: Color(0xFFF5C451),
    skeleton: Color(0xFF272522),
    focusRing: Color(0xFFE09F5A),
    danger: Color(0xFFF87171),
    dangerSoft: Color(0xFF2E1A1A),
    dangerBorder: Color(0xFF663030),
    logBg: Color(0xFF171614),
    sliderInactive: Color(0xFF3A3731),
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
  static Color get dangerSoft => _current.dangerSoft;
  static Color get dangerBorder => _current.dangerBorder;
  static Color get logBg => _current.logBg;
  static Color get sliderInactive => _current.sliderInactive;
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
    splashFactory: InkRipple.splashFactory,
    hoverColor: palette.hover.withValues(alpha: 0.7),
    focusColor: palette.focusRing.withValues(alpha: 0.16),
    highlightColor: palette.hover.withValues(alpha: 0.45),
    dividerColor: palette.cardBorder,
    extensions: <ThemeExtension<dynamic>>[palette],
  );

  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: palette.ink,
      displayColor: palette.ink,
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 350),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: palette.isDark ? palette.panelTint : palette.ink,
        borderRadius: BorderRadius.circular(8),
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
        fontSize: 11.5,
        height: 1.35,
        color: palette.isDark ? palette.ink : Colors.white,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: palette.panel,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.border),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: palette.panel,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: palette.border),
      ),
      textStyle: TextStyle(fontSize: 12.5, color: palette.ink),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: palette.panelTint,
      selectedColor: palette.greenSoft,
      side: BorderSide(color: palette.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      labelStyle: TextStyle(fontSize: 12, color: palette.inkSoft),
      secondaryLabelStyle: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: palette.greenDeep,
      ),
      checkmarkColor: palette.greenDeep,
    ),
    inputDecorationTheme: InputDecorationTheme(
      hintStyle: TextStyle(color: palette.muted),
      labelStyle: TextStyle(color: palette.inkSoft),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9),
        borderSide: BorderSide(color: palette.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9),
        borderSide: BorderSide(color: palette.greenDeep, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9),
        borderSide: BorderSide(color: palette.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9),
        borderSide: BorderSide(color: palette.danger, width: 1.5),
      ),
    ),
    scrollbarTheme: ScrollbarThemeData(
      radius: const Radius.circular(6),
      thickness: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.hovered) ? 7.0 : 5.0,
      ),
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.hovered)
            ? palette.muted.withValues(alpha: 0.65)
            : palette.borderStrong.withValues(alpha: 0.85),
      ),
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
