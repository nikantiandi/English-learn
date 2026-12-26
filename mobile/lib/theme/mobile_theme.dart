import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// 与 Windows 电脑端完全对齐的 4 套全局界面风格（默认「经典原色」）。
enum MobileAppThemeStyle {
  classic(
    code: 'classic',
    label: '经典原色',
    description: '淡黄绿纸感画布配纯白面板，护眼耐看',
    brightness: Brightness.light,
  ),
  pinePaper(
    code: 'pinePaper',
    label: '松纸亮色',
    description: '降噪暖白画布配低饱和灰松绿',
    brightness: Brightness.light,
  ),
  graphiteDark(
    code: 'graphiteDark',
    label: '石墨暗色',
    description: '纯净中性石墨灰配雾蓝灰，柔和低噪',
    brightness: Brightness.dark,
  ),
  warmCharcoal(
    code: 'warmCharcoal',
    label: '暖碳羊皮',
    description: '暖炭灰底色配暖胡桃色，深夜温和护眼',
    brightness: Brightness.dark,
  );

  const MobileAppThemeStyle({
    required this.code,
    required this.label,
    required this.description,
    required this.brightness,
  });

  final String code;
  final String label;
  final String description;
  final Brightness brightness;

  bool get isDark => brightness == Brightness.dark;

  MobileAppPalette get palette => switch (this) {
        MobileAppThemeStyle.classic => MobileAppPalette.classic,
        MobileAppThemeStyle.pinePaper => MobileAppPalette.pinePaper,
        MobileAppThemeStyle.graphiteDark => MobileAppPalette.graphiteDark,
        MobileAppThemeStyle.warmCharcoal => MobileAppPalette.warmCharcoal,
      };

  static MobileAppThemeStyle fromCode(String? raw) {
    for (final style in values) {
      if (style.code == raw) return style;
    }
    return MobileAppThemeStyle.classic;
  }
}

/// 与电脑端 `AppPalette` 像素级一致的语义色板。
@immutable
class MobileAppPalette extends ThemeExtension<MobileAppPalette> {
  const MobileAppPalette({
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
    required this.danger,
    required this.dangerSoft,
    required this.dangerBorder,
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
  final Color danger;
  final Color dangerSoft;
  final Color dangerBorder;
  final Color sliderInactive;

  bool get isDark => brightness == Brightness.dark;

  /// 经典原色：淡黄绿画布 + 纯白面板 + 森林绿强调 + 深墨主按钮
  static const classic = MobileAppPalette(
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
    starActive: Color(0xFF8A5700),
    danger: Color(0xFFB0493B),
    dangerSoft: Color(0xFFFBEDEA),
    dangerBorder: Color(0xFFE7C4BD),
    sliderInactive: Color(0xFFE0DEC7),
  );

  /// 松纸亮色
  static const pinePaper = MobileAppPalette(
    brightness: Brightness.light,
    bg: Color(0xFFF4F4EE),
    panel: Color(0xFFFFFFFF),
    panelTint: Color(0xFFF9F9F5),
    border: Color(0xFFDCDBD0),
    borderStrong: Color(0xFFBFC0B4),
    cardBorder: Color(0xFFE9E9DF),
    ink: Color(0xFF1F2723),
    inkSoft: Color(0xFF4A544F),
    muted: Color(0xFF5D6862),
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
    danger: Color(0xFFB44C43),
    dangerSoft: Color(0xFFFBEEEC),
    dangerBorder: Color(0xFFEBC5C0),
    sliderInactive: Color(0xFFDDDCD2),
  );

  /// 石墨暗色
  static const graphiteDark = MobileAppPalette(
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
    danger: Color(0xFFE87C7C),
    dangerSoft: Color(0xFF2B1B1D),
    dangerBorder: Color(0xFF5C3236),
    sliderInactive: Color(0xFF2D323E),
  );

  /// 暖碳羊皮
  static const warmCharcoal = MobileAppPalette(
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
    danger: Color(0xFFE87C7C),
    dangerSoft: Color(0xFF2C1B1B),
    dangerBorder: Color(0xFF5E3333),
    sliderInactive: Color(0xFF393630),
  );

  /// 深色阅读器弹层配套色板（在浅色全局主题下开启深色阅读时避免弹窗闪白）
  static const readerDark = MobileAppPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF171A16),
    panel: Color(0xFF20251E),
    panelTint: Color(0xFF262C24),
    border: Color(0xFF475042),
    borderStrong: Color(0xFF5C6855),
    cardBorder: Color(0xFF3A4236),
    ink: Color(0xFFE8E6D8),
    inkSoft: Color(0xFFC9CDBF),
    muted: Color(0xFFAEB4A3),
    hover: Color(0xFF2B3228),
    navActive: Color(0xFF2D3529),
    accent: Color(0xFF9EB77A),
    onAccent: Color(0xFF171A16),
    green: Color(0xFF8CA66A),
    greenDeep: Color(0xFFB7C68F),
    greenSoft: Color(0xFF313B29),
    greenBorder: Color(0xFF5A6D48),
    highlight: Color(0xFF3B3325),
    highlightBorder: Color(0xFF5E5238),
    starActive: Color(0xFFE5B55A),
    danger: Color(0xFFE69A8F),
    dangerSoft: Color(0xFF331F1E),
    dangerBorder: Color(0xFF663C39),
    sliderInactive: Color(0xFF384034),
  );

  static MobileAppPalette of(BuildContext context) {
    return Theme.of(context).extension<MobileAppPalette>() ?? classic;
  }

  @override
  MobileAppPalette copyWith({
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
    Color? danger,
    Color? dangerSoft,
    Color? dangerBorder,
    Color? sliderInactive,
  }) {
    return MobileAppPalette(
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
      danger: danger ?? this.danger,
      dangerSoft: dangerSoft ?? this.dangerSoft,
      dangerBorder: dangerBorder ?? this.dangerBorder,
      sliderInactive: sliderInactive ?? this.sliderInactive,
    );
  }

  @override
  MobileAppPalette lerp(covariant ThemeExtension<MobileAppPalette>? other, double t) {
    if (other is! MobileAppPalette) return this;
    return MobileAppPalette(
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
      danger: Color.lerp(danger, other.danger, t)!,
      dangerSoft: Color.lerp(dangerSoft, other.dangerSoft, t)!,
      dangerBorder: Color.lerp(dangerBorder, other.dangerBorder, t)!,
      sliderInactive: Color.lerp(sliderInactive, other.sliderInactive, t)!,
    );
  }
}

/// 与电脑端对齐的阅读器 3 套主题（护眼纸色 / 纯白 / 深色）。
enum ReaderThemeMode {
  paper('paper', '护眼'),
  white('white', '纯白'),
  dark('dark', '深色');

  const ReaderThemeMode(this.code, this.label);

  final String code;
  final String label;

  static ReaderThemeMode fromCode(String? raw) {
    for (final m in values) {
      if (m.code == raw) return m;
    }
    return ReaderThemeMode.paper;
  }
}

/// 与电脑端对齐的阅读字体选项。
enum ReaderFontStyle {
  sans('sans', '无衬线', null),
  serif('serif', '衬线体', 'serif'),
  mono('mono', '等宽', 'monospace');

  const ReaderFontStyle(this.code, this.label, this.fontFamily);

  final String code;
  final String label;
  final String? fontFamily;

  static ReaderFontStyle fromCode(String? raw) {
    for (final f in values) {
      if (f.code == raw) return f;
    }
    return ReaderFontStyle.sans;
  }
}

/// 持久化阅读偏好设置（对应电脑端 ReadingSettings）。
@immutable
class MobileReaderSettings {
  const MobileReaderSettings({
    this.themeMode = ReaderThemeMode.paper,
    this.fontSize = 17.5,
    this.lineHeight = 1.7,
    this.fontStyle = ReaderFontStyle.sans,
    this.lookupEnabled = true,
    this.highlightSavedWords = true,
    this.bilingualMode = false,
    this.focusMode = false,
  });

  final ReaderThemeMode themeMode;
  final double fontSize;
  final double lineHeight;
  final ReaderFontStyle fontStyle;
  final bool lookupEnabled;
  final bool highlightSavedWords;
  final bool bilingualMode;
  final bool focusMode;

  MobileReaderSettings copyWith({
    ReaderThemeMode? themeMode,
    double? fontSize,
    double? lineHeight,
    ReaderFontStyle? fontStyle,
    bool? lookupEnabled,
    bool? highlightSavedWords,
    bool? bilingualMode,
    bool? focusMode,
  }) {
    return MobileReaderSettings(
      themeMode: themeMode ?? this.themeMode,
      fontSize: fontSize ?? this.fontSize,
      lineHeight: lineHeight ?? this.lineHeight,
      fontStyle: fontStyle ?? this.fontStyle,
      lookupEnabled: lookupEnabled ?? this.lookupEnabled,
      highlightSavedWords: highlightSavedWords ?? this.highlightSavedWords,
      bilingualMode: bilingualMode ?? this.bilingualMode,
      focusMode: focusMode ?? this.focusMode,
    );
  }

  Map<String, dynamic> toJson() => {
        'themeMode': themeMode.code,
        'fontSize': fontSize,
        'lineHeight': lineHeight,
        'fontStyle': fontStyle.code,
        'lookupEnabled': lookupEnabled,
        'highlightSavedWords': highlightSavedWords,
        'bilingualMode': bilingualMode,
        // Focus mode is per-session only; never trap subsequent sessions without chrome.
        'focusMode': false,
      };

  factory MobileReaderSettings.fromJson(Map<String, dynamic> json) {
    return MobileReaderSettings(
      themeMode: ReaderThemeMode.fromCode(json['themeMode'] as String?),
      fontSize: ((json['fontSize'] as num?)?.toDouble() ?? 17.5).clamp(14.0, 24.0),
      lineHeight:
          ((json['lineHeight'] as num?)?.toDouble() ?? 1.7).clamp(1.3, 2.2),
      fontStyle: ReaderFontStyle.fromCode(json['fontStyle'] as String?),
      lookupEnabled: json['lookupEnabled'] != false,
      highlightSavedWords: json['highlightSavedWords'] != false,
      bilingualMode: json['bilingualMode'] == true,
      focusMode: false,
    );
  }
}

/// 阅读器局部配色，严格对齐电脑端 `ReaderColors`。
@immutable
class MobileReaderColors {
  const MobileReaderColors({
    required this.background,
    required this.panel,
    required this.panelTint,
    required this.noteTint,
    required this.border,
    required this.cardBorder,
    required this.text,
    required this.secondary,
    required this.muted,
    required this.accent,
    required this.accentSoft,
    required this.accentBorder,
    required this.action,
    required this.onAction,
    required this.highlight,
    required this.searchHighlight,
    required this.onSearchHighlight,
    required this.danger,
  });

  final Color background;
  final Color panel;
  final Color panelTint;
  final Color noteTint;
  final Color border;
  final Color cardBorder;
  final Color text;
  final Color secondary;
  final Color muted;
  final Color accent;
  final Color accentSoft;
  final Color accentBorder;
  final Color action;
  final Color onAction;
  final Color highlight;
  final Color searchHighlight;
  final Color onSearchHighlight;
  final Color danger;

  bool get isDark =>
      ThemeData.estimateBrightnessForColor(background) == Brightness.dark;

  factory MobileReaderColors.resolve(
    ReaderThemeMode mode,
    MobileAppPalette appPalette,
  ) {
    return switch (mode) {
      ReaderThemeMode.paper => MobileReaderColors(
          background: appPalette.bg,
          panel: appPalette.panel,
          panelTint: appPalette.panelTint,
          noteTint:
              appPalette.isDark ? appPalette.highlight : const Color(0xFFFBF4E4),
          border: appPalette.border,
          cardBorder: appPalette.cardBorder,
          text: appPalette.ink,
          secondary: appPalette.inkSoft,
          muted: appPalette.muted,
          accent: appPalette.greenDeep,
          accentSoft: appPalette.greenSoft,
          accentBorder: appPalette.greenBorder,
          action: appPalette.accent,
          onAction: appPalette.onAccent,
          highlight: appPalette.highlight,
          searchHighlight: appPalette.isDark
              ? const Color(0xFF6B5A23)
              : const Color(0xFFF6DF8F),
          onSearchHighlight: appPalette.isDark
              ? const Color(0xFFFFF8DF)
              : const Color(0xFF2B2200),
          danger: appPalette.danger,
        ),
      ReaderThemeMode.white => const MobileReaderColors(
          background: Color(0xFFFFFFFF),
          panel: Color(0xFFFFFFFF),
          panelTint: Color(0xFFF5F5EE),
          noteTint: Color(0xFFFDF6E8),
          border: Color(0xFFE4E2CA),
          cardBorder: Color(0xFFEBE9D8),
          text: Color(0xFF27301F),
          secondary: Color(0xFF4C5442),
          muted: Color(0xFF636B58),
          accent: Color(0xFF42582B),
          accentSoft: Color(0xFFEFF4E0),
          accentBorder: Color(0xFFB7C68F),
          action: Color(0xFF1F2819),
          onAction: Colors.white,
          highlight: Color(0xFFF9F3E4),
          searchHighlight: Color(0xFFFBE394),
          onSearchHighlight: Color(0xFF2B2200),
          danger: Color(0xFFB0493B),
        ),
      ReaderThemeMode.dark => const MobileReaderColors(
          background: Color(0xFF171A16),
          panel: Color(0xFF20251E),
          panelTint: Color(0xFF262C24),
          noteTint: Color(0xFF2C2920),
          border: Color(0xFF475042),
          cardBorder: Color(0xFF3A4236),
          text: Color(0xFFE8E6D8),
          secondary: Color(0xFFC9CDBF),
          muted: Color(0xFFAEB4A3),
          accent: Color(0xFFB7C68F),
          accentSoft: Color(0xFF313B29),
          accentBorder: Color(0xFF5A6D48),
          action: Color(0xFF9EB77A),
          onAction: Color(0xFF171A16),
          highlight: Color(0xFF3B3325),
          searchHighlight: Color(0xFF6B5A23),
          onSearchHighlight: Color(0xFFFFF8DF),
          danger: Color(0xFFE69A8F),
        ),
    };
  }
}

/// 解析阅读器内弹窗与底部面板主题：当阅读器开启深色而全局仍为浅色时，切换为深色配套主题避免闪白。
ThemeData resolveReaderOverlayTheme(
  BuildContext context,
  ReaderThemeMode readerMode,
) {
  final current = Theme.of(context);
  if (readerMode == ReaderThemeMode.dark &&
      current.brightness != Brightness.dark) {
    return buildMobileAppThemeFromPalette(MobileAppPalette.readerDark);
  }
  return current;
}

/// 构建与电脑端视觉风格高度统一的 Material 3 主题。
ThemeData buildMobileAppTheme([
  MobileAppThemeStyle style = MobileAppThemeStyle.classic,
]) {
  return buildMobileAppThemeFromPalette(style.palette);
}

ThemeData buildMobileAppThemeFromPalette(MobileAppPalette palette) {
  final scheme = ColorScheme.fromSeed(
    seedColor: palette.green,
    brightness: palette.brightness,
  ).copyWith(
    primary: palette.accent,
    onPrimary: palette.onAccent,
    primaryContainer: palette.greenSoft,
    onPrimaryContainer: palette.greenDeep,
    secondary: palette.green,
    onSecondary: palette.onAccent,
    secondaryContainer: palette.greenSoft,
    onSecondaryContainer: palette.greenDeep,
    tertiary: palette.starActive,
    tertiaryContainer: palette.highlight,
    onTertiaryContainer: palette.ink,
    surface: palette.panel,
    onSurface: palette.ink,
    onSurfaceVariant: palette.muted,
    surfaceContainerLowest: palette.panel,
    surfaceContainerLow: palette.panel,
    surfaceContainer: palette.panelTint,
    surfaceContainerHigh: palette.hover,
    surfaceContainerHighest: palette.navActive,
    outline: palette.border,
    outlineVariant: palette.cardBorder,
    error: palette.danger,
    onError: palette.isDark ? const Color(0xFF1A0909) : Colors.white,
    errorContainer: palette.dangerSoft,
    onErrorContainer: palette.danger,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: palette.brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: palette.bg,
    canvasColor: palette.panel,
    dividerColor: palette.cardBorder,
    extensions: <ThemeExtension<dynamic>>[palette],
  );

  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: palette.ink,
      displayColor: palette.ink,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: palette.bg,
      foregroundColor: palette.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      systemOverlayStyle: palette.isDark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      titleTextStyle: TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        color: palette.ink,
        letterSpacing: -0.2,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: palette.panel,
      surfaceTintColor: Colors.transparent,
      indicatorColor: palette.greenSoft,
      elevation: 0,
      height: 66,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 11.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? palette.greenDeep : palette.muted,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 22,
          color: selected ? palette.greenDeep : palette.muted,
        );
      }),
    ),
    cardTheme: CardThemeData(
      color: palette.panel,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: palette.cardBorder),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: palette.accent,
        foregroundColor: palette.onAccent,
        disabledBackgroundColor: palette.accent.withValues(alpha: 0.42),
        disabledForegroundColor: palette.onAccent.withValues(alpha: 0.72),
        shape: const StadiumBorder(),
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
        textStyle: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: palette.panelTint,
        foregroundColor: palette.inkSoft,
        side: BorderSide(color: palette.border),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        textStyle: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: palette.greenDeep,
        shape: const StadiumBorder(),
        textStyle: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: palette.accent,
      foregroundColor: palette.onAccent,
      elevation: 2,
      shape: const StadiumBorder(),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return palette.greenSoft;
          return palette.panelTint;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return palette.greenDeep;
          return palette.inkSoft;
        }),
        side: WidgetStatePropertyAll(BorderSide(color: palette.border)),
        shape: const WidgetStatePropertyAll(StadiumBorder()),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: palette.panel,
      selectedColor: palette.greenSoft,
      side: BorderSide(color: palette.border),
      shape: const StadiumBorder(),
      labelStyle: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
        color: palette.inkSoft,
      ),
      secondaryLabelStyle: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: palette.greenDeep,
      ),
      checkmarkColor: palette.greenDeep,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.panel,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      hintStyle: TextStyle(color: palette.muted, fontSize: 13.5),
      labelStyle: TextStyle(color: palette.inkSoft, fontSize: 13.5),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: palette.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: palette.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: palette.green, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: palette.danger),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: palette.panel,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: palette.border),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: palette.panel,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: palette.borderStrong,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: palette.green,
      linearTrackColor: palette.sliderInactive,
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: palette.green,
      inactiveTrackColor: palette.sliderInactive,
      thumbColor: palette.greenDeep,
      overlayColor: palette.green.withValues(alpha: 0.14),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return palette.onAccent;
        return palette.muted;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return palette.green;
        return palette.border;
      }),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: palette.isDark ? palette.panelTint : palette.accent,
      contentTextStyle: TextStyle(
        color: palette.isDark ? palette.ink : palette.onAccent,
        fontSize: 13.5,
      ),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: palette.greenDeep,
      unselectedLabelColor: palette.muted,
      indicatorColor: palette.green,
      dividerColor: palette.cardBorder,
    ),
  );
}
