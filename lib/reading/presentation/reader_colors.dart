import 'package:material_ui/material_ui.dart';

import '../../theme.dart';
import '../domain/models.dart';

const readingHighlightPalette = <({String value, String label, Color color})>[
  (value: '#F7E6A6', label: '柔黄', color: Color(0xFFF7E6A6)),
  (value: '#D8E8CF', label: '浅绿', color: Color(0xFFD8E8CF)),
  (value: '#D6E4F2', label: '浅蓝', color: Color(0xFFD6E4F2)),
];

/// 阅读器独立配色，避免局部深色主题被全局浅色组件颜色覆盖。
@immutable
class ReaderColors {
  const ReaderColors({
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
    required this.hover,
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
  final Color hover;
  final Color highlight;
  final Color searchHighlight;
  final Color onSearchHighlight;
  final Color danger;

  factory ReaderColors.fromTheme(ReadingPageTheme theme) {
    final globalDark = AppColors.isDark;
    return switch (theme) {
      ReadingPageTheme.paper => ReaderColors(
        background: AppColors.bg,
        panel: AppColors.panel,
        panelTint: AppColors.panelTint,
        noteTint: globalDark ? AppColors.highlight : const Color(0xFFFBF4E4),
        border: AppColors.border,
        cardBorder: AppColors.cardBorder,
        text: AppColors.ink,
        secondary: AppColors.inkSoft,
        muted: AppColors.muted,
        accent: AppColors.greenDeep,
        accentSoft: AppColors.greenSoft,
        accentBorder: AppColors.greenBorder,
        action: AppColors.accent,
        onAction: AppColors.onAccent,
        hover: AppColors.hover,
        highlight: AppColors.highlight,
        searchHighlight: globalDark
            ? const Color(0xFF6B5A23)
            : const Color(0xFFF6DF8F),
        onSearchHighlight: globalDark
            ? const Color(0xFFFFF8DF)
            : const Color(0xFF2B2200),
        danger: AppColors.danger,
      ),
      ReadingPageTheme.white => ReaderColors(
        background: Colors.white,
        panel: Colors.white,
        panelTint: const Color(0xFFF5F5EE),
        noteTint: const Color(0xFFFDF6E8),
        border: const Color(0xFFE4E2CA),
        cardBorder: const Color(0xFFEBE9D8),
        text: const Color(0xFF27301F),
        secondary: const Color(0xFF4C5442),
        muted: const Color(0xFF636B58),
        accent: const Color(0xFF42582B),
        accentSoft: const Color(0xFFEFF4E0),
        accentBorder: const Color(0xFFB7C68F),
        action: const Color(0xFF1F2819),
        onAction: Colors.white,
        hover: const Color(0xFFEAEAD3),
        highlight: const Color(0xFFF9F3E4),
        searchHighlight: const Color(0xFFFBE394),
        onSearchHighlight: const Color(0xFF2B2200),
        danger: const Color(0xFFB0493B),
      ),
      ReadingPageTheme.dark => const ReaderColors(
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
        hover: Color(0xFF30362B),
        highlight: Color(0xFF3B3325),
        searchHighlight: Color(0xFF6B5A23),
        onSearchHighlight: Color(0xFFFFF8DF),
        danger: Color(0xFFE69A8F),
      ),
    };
  }
}

ThemeData readingDialogTheme(ReaderColors colors) {
  final brightness = ThemeData.estimateBrightnessForColor(colors.background);
  final onAccent =
      ThemeData.estimateBrightnessForColor(colors.accent) == Brightness.light
      ? const Color(0xFF171A16)
      : Colors.white;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: colors.accent,
        brightness: brightness,
      ).copyWith(
        primary: colors.accent,
        onPrimary: onAccent,
        secondary: colors.secondary,
        onSecondary: colors.text,
        surface: colors.panel,
        onSurface: colors.text,
        outline: colors.border,
        error: colors.danger,
      );
  final textTheme = brightness == Brightness.dark
      ? ThemeData.dark().textTheme
      : ThemeData.light().textTheme;
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: colors.background,
    canvasColor: colors.panel,
    dividerColor: colors.cardBorder,
    textTheme: textTheme.apply(
      bodyColor: colors.text,
      displayColor: colors.text,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: colors.panel,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(
        color: colors.text,
        fontSize: 20,
        fontWeight: FontWeight.w600,
      ),
      contentTextStyle: TextStyle(color: colors.text, fontSize: 14),
    ),
    inputDecorationTheme: InputDecorationTheme(
      labelStyle: TextStyle(color: colors.secondary),
      hintStyle: TextStyle(color: colors.muted),
      enabledBorder: OutlineInputBorder(
        borderSide: BorderSide(color: colors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderSide: BorderSide(color: colors.accent, width: 1.5),
      ),
      border: OutlineInputBorder(borderSide: BorderSide(color: colors.border)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: colors.panelTint,
      selectedColor: colors.accentSoft,
      disabledColor: colors.panelTint,
      side: BorderSide(color: colors.border),
      labelStyle: TextStyle(color: colors.text),
      secondaryLabelStyle: TextStyle(color: colors.accent),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? onAccent
            : colors.muted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? colors.accent
            : colors.border,
      ),
    ),
  );
}
