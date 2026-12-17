import 'package:material_ui/material_ui.dart';

import '../../theme.dart';
import '../domain/models.dart';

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
    required this.focusRing,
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
  final Color focusRing;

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
        focusRing: AppColors.focusRing,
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
        focusRing: const Color(0xFF3F5B50),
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
        focusRing: Color(0xFF7F97B8),
      ),
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ReaderColors &&
        other.background == background &&
        other.panel == panel &&
        other.panelTint == panelTint &&
        other.noteTint == noteTint &&
        other.border == border &&
        other.cardBorder == cardBorder &&
        other.text == text &&
        other.secondary == secondary &&
        other.muted == muted &&
        other.accent == accent &&
        other.accentSoft == accentSoft &&
        other.accentBorder == accentBorder &&
        other.action == action &&
        other.onAction == onAction &&
        other.hover == hover &&
        other.highlight == highlight &&
        other.searchHighlight == searchHighlight &&
        other.onSearchHighlight == onSearchHighlight &&
        other.danger == danger &&
        other.focusRing == focusRing;
  }

  @override
  int get hashCode => Object.hashAll([
    background,
    panel,
    panelTint,
    noteTint,
    border,
    cardBorder,
    text,
    secondary,
    muted,
    accent,
    accentSoft,
    accentBorder,
    action,
    onAction,
    hover,
    highlight,
    searchHighlight,
    onSearchHighlight,
    danger,
    focusRing,
  ]);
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
  const pillShape = StadiumBorder();
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: colors.background,
    canvasColor: colors.panel,
    dividerColor: colors.cardBorder,
    splashFactory: NoSplash.splashFactory,
    hoverColor: colors.hover.withValues(alpha: 0.72),
    focusColor: colors.focusRing.withValues(alpha: 0.16),
    highlightColor: colors.hover.withValues(alpha: 0.42),
    textTheme: textTheme.apply(
      bodyColor: colors.text,
      displayColor: colors.text,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(pillShape),
        splashFactory: NoSplash.splashFactory,
        elevation: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled) ||
              states.contains(WidgetState.pressed)) {
            return 0;
          }
          if (states.contains(WidgetState.hovered)) return 1.5;
          return 0.5;
        }),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return colors.action.withValues(alpha: 0.42);
          }
          if (states.contains(WidgetState.pressed)) {
            return colors.action.withValues(alpha: 0.88);
          }
          if (states.contains(WidgetState.hovered)) {
            return Color.lerp(
              colors.action,
              brightness == Brightness.dark ? Colors.white : colors.accent,
              0.12,
            );
          }
          return colors.action;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return colors.onAction.withValues(alpha: 0.72);
          }
          return colors.onAction;
        }),
        side: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return BorderSide(color: colors.focusRing, width: 2.0);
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
        shape: const WidgetStatePropertyAll(pillShape),
        splashFactory: NoSplash.splashFactory,
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return colors.panelTint.withValues(alpha: 0.5);
          }
          if (states.contains(WidgetState.pressed)) {
            return colors.hover;
          }
          if (states.contains(WidgetState.hovered)) {
            return colors.hover.withValues(alpha: 0.85);
          }
          return colors.panelTint;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return colors.muted.withValues(alpha: 0.55);
          }
          if (states.contains(WidgetState.hovered)) {
            return colors.text;
          }
          return colors.secondary;
        }),
        side: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return BorderSide(color: colors.focusRing, width: 2.0);
          }
          if (states.contains(WidgetState.disabled)) {
            return BorderSide(color: colors.border.withValues(alpha: 0.55));
          }
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.pressed)) {
            return BorderSide(color: colors.accentBorder);
          }
          return BorderSide(color: colors.border);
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
        shape: const WidgetStatePropertyAll(pillShape),
        splashFactory: NoSplash.splashFactory,
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.pressed)) {
            return colors.hover;
          }
          if (states.contains(WidgetState.hovered)) {
            return colors.hover.withValues(alpha: 0.72);
          }
          return Colors.transparent;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return colors.muted.withValues(alpha: 0.55);
          }
          if (states.contains(WidgetState.hovered)) {
            return colors.text;
          }
          return colors.secondary;
        }),
        side: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return BorderSide(color: colors.focusRing, width: 2.0);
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
            return colors.muted.withValues(alpha: 0.48);
          }
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.pressed)) {
            return colors.text;
          }
          return colors.secondary;
        }),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.pressed)) return colors.hover;
          if (states.contains(WidgetState.hovered)) {
            return colors.hover.withValues(alpha: 0.8);
          }
          return Colors.transparent;
        }),
        side: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return BorderSide(color: colors.focusRing, width: 2.0);
          }
          if (states.contains(WidgetState.hovered)) {
            return BorderSide(color: colors.border);
          }
          return BorderSide.none;
        }),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: colors.panel,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.dialog),
        side: BorderSide(color: colors.border),
      ),
      titleTextStyle: TextStyle(
        color: colors.text,
        fontSize: 20,
        fontWeight: FontWeight.w600,
      ),
      contentTextStyle: TextStyle(
        color: colors.text,
        fontSize: 13.5,
        height: 1.55,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      labelStyle: TextStyle(color: colors.secondary),
      hintStyle: TextStyle(color: colors.muted),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide: BorderSide(color: colors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide: BorderSide(color: colors.focusRing, width: 1.8),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide: BorderSide(color: colors.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide: BorderSide(color: colors.danger, width: 1.8),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide: BorderSide(color: colors.border),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: colors.panelTint,
      selectedColor: colors.accentSoft,
      disabledColor: colors.panelTint,
      side: BorderSide(color: colors.border),
      shape: const StadiumBorder(),
      labelStyle: TextStyle(fontSize: 12.5, color: colors.text),
      secondaryLabelStyle: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: colors.accent,
      ),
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
