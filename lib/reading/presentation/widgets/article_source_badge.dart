import 'package:material_ui/material_ui.dart';

import '../../../theme.dart';
import '../../domain/article_source.dart';

/// 品牌报头徽标样式配置（纯代码绘制，离线可用、贴合纸感界面）。
@immutable
class ArticleSourceBadgeStyle {
  const ArticleSourceBadgeStyle({
    required this.monogram,
    required this.background,
    required this.foreground,
    this.serif = true,
    this.italic = false,
    this.fontWeight = FontWeight.w700,
    this.letterSpacing = 0.0,
    this.fontScale = 0.48,
    this.borderColor,
    this.borderWidth = 1.0,
    this.accentColors = const <Color>[],
    this.topRule = false,
  });

  final String monogram;
  final Color background;
  final Color foreground;
  final bool serif;
  final bool italic;
  final FontWeight fontWeight;
  final double letterSpacing;
  final double fontScale;
  final Color? borderColor;
  final double borderWidth;
  final List<Color> accentColors;
  final bool topRule;
}

/// 22 家内置精选外刊与新闻源的专属报头配色与排版配置。
const Map<String, ArticleSourceBadgeStyle> curatedArticleSourceBadgeStyles =
    <String, ArticleSourceBadgeStyle>{
      'the-guardian': ArticleSourceBadgeStyle(
        monogram: 'G',
        background: Color(0xFF052962),
        foreground: Color(0xFFFFFFFF),
        serif: true,
        fontScale: 0.54,
        accentColors: <Color>[Color(0xFFFFE500)],
      ),
      'the-new-york-times': ArticleSourceBadgeStyle(
        monogram: 'T',
        background: Color(0xFF141414),
        foreground: Color(0xFFFAF8F2),
        serif: true,
        fontScale: 0.56,
      ),
      'the-washington-post': ArticleSourceBadgeStyle(
        monogram: 'WP',
        background: Color(0xFF232A36),
        foreground: Color(0xFFF7F5EE),
        serif: true,
        letterSpacing: -0.4,
        fontScale: 0.39,
      ),
      'christian-science-monitor': ArticleSourceBadgeStyle(
        monogram: 'CSM',
        background: Color(0xFF1B5E75),
        foreground: Color(0xFFFFFFFF),
        serif: true,
        letterSpacing: -0.3,
        fontScale: 0.29,
      ),
      'the-atlantic': ArticleSourceBadgeStyle(
        monogram: 'A',
        background: Color(0xFF9E1B24),
        foreground: Color(0xFFFFFDF9),
        serif: true,
        italic: true,
        fontScale: 0.54,
      ),
      'the-economist': ArticleSourceBadgeStyle(
        monogram: 'E',
        background: Color(0xFFD4222A),
        foreground: Color(0xFFFFFFFF),
        serif: true,
        fontScale: 0.52,
        topRule: true,
      ),
      'financial-times': ArticleSourceBadgeStyle(
        monogram: 'FT',
        background: Color(0xFFF5C7A9),
        foreground: Color(0xFF1F1916),
        serif: true,
        letterSpacing: -0.4,
        fontScale: 0.42,
        borderColor: Color(0xFFE0AF8E),
      ),
      'the-wall-street-journal': ArticleSourceBadgeStyle(
        monogram: 'WSJ',
        background: Color(0xFFF2EDE1),
        foreground: Color(0xFF1A1A1A),
        serif: true,
        letterSpacing: -0.5,
        fontScale: 0.30,
        borderColor: Color(0xFFD5CEBE),
        topRule: true,
      ),
      'bloomberg-businessweek': ArticleSourceBadgeStyle(
        monogram: 'BW',
        background: Color(0xFF1B1D24),
        foreground: Color(0xFFF5B700),
        serif: false,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.4,
        fontScale: 0.40,
      ),
      'nature': ArticleSourceBadgeStyle(
        monogram: 'n',
        background: Color(0xFF8F1D2C),
        foreground: Color(0xFFFFFFFF),
        serif: true,
        fontScale: 0.58,
      ),
      'science': ArticleSourceBadgeStyle(
        monogram: 'S',
        background: Color(0xFFFAF7F2),
        foreground: Color(0xFFC0222A),
        serif: true,
        fontScale: 0.54,
        borderColor: Color(0xFFE4C6C3),
      ),
      'scientific-american': ArticleSourceBadgeStyle(
        monogram: 'SA',
        background: Color(0xFF1E4B85),
        foreground: Color(0xFFFFFFFF),
        serif: true,
        letterSpacing: -0.3,
        fontScale: 0.41,
      ),
      'new-scientist': ArticleSourceBadgeStyle(
        monogram: 'NS',
        background: Color(0xFF0D7490),
        foreground: Color(0xFFFFFFFF),
        serif: false,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
        fontScale: 0.40,
      ),
      'time': ArticleSourceBadgeStyle(
        monogram: 'TIME',
        background: Color(0xFFFFFDF9),
        foreground: Color(0xFFD42027),
        serif: true,
        letterSpacing: -0.3,
        fontScale: 0.25,
        borderColor: Color(0xFFD42027),
        borderWidth: 2.2,
      ),
      'newsweek': ArticleSourceBadgeStyle(
        monogram: 'NW',
        background: Color(0xFF7F1D3A),
        foreground: Color(0xFFFFFFFF),
        serif: false,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.4,
        fontScale: 0.39,
      ),
      'bloomberg': ArticleSourceBadgeStyle(
        monogram: 'B',
        background: Color(0xFF18191D),
        foreground: Color(0xFFFFFFFF),
        serif: false,
        fontWeight: FontWeight.w800,
        fontScale: 0.52,
        accentColors: <Color>[Color(0xFF2563EB)],
      ),
      'huffpost': ArticleSourceBadgeStyle(
        monogram: 'HP',
        background: Color(0xFF0D8A6B),
        foreground: Color(0xFFFFFFFF),
        serif: false,
        italic: true,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.4,
        fontScale: 0.40,
      ),
      'aeon': ArticleSourceBadgeStyle(
        monogram: 'Ae',
        background: Color(0xFF8C4A2F),
        foreground: Color(0xFFFAF5EE),
        serif: true,
        letterSpacing: -0.3,
        fontScale: 0.45,
      ),
      'the-conversation': ArticleSourceBadgeStyle(
        monogram: 'TC',
        background: Color(0xFFC84B31),
        foreground: Color(0xFFFFFFFF),
        serif: false,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.2,
        fontScale: 0.40,
      ),
      'npr': ArticleSourceBadgeStyle(
        monogram: 'npr',
        background: Color(0xFF1F242D),
        foreground: Color(0xFFFFFFFF),
        serif: false,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
        fontScale: 0.35,
        accentColors: <Color>[
          Color(0xFFD62021),
          Color(0xFF141414),
          Color(0xFF237BBD),
        ],
      ),
      'bbc-world': ArticleSourceBadgeStyle(
        monogram: 'BBC',
        background: Color(0xFFB80000),
        foreground: Color(0xFFFFFFFF),
        serif: false,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.2,
        fontScale: 0.30,
      ),
      'voa-learning-english': ArticleSourceBadgeStyle(
        monogram: 'VOA',
        background: Color(0xFF1E5AA8),
        foreground: Color(0xFFFFFFFF),
        serif: false,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.1,
        fontScale: 0.30,
        accentColors: <Color>[Color(0xFFD62828)],
      ),
    };

const List<Color> _customFeedPalette = <Color>[
  Color(0xFF3D5A45), // 墨松绿
  Color(0xFF344E6B), // 靛石蓝
  Color(0xFF8E4A3B), // 砖红陶
  Color(0xFF5B3F5E), // 暮霭紫
  Color(0xFF24595F), // 深青瓷
  Color(0xFF7A5B36), // 暖胡桃
];

const Set<String> _ignoredLeadingArticles = <String>{'the', 'a', 'an'};

/// 解析文章来源对应的品牌报头徽标样式；未收录的自定义源自动生成稳定配色与首字母徽标。
ArticleSourceBadgeStyle resolveArticleSourceBadgeStyle(ArticleSource source) {
  final curated = curatedArticleSourceBadgeStyles[source.id];
  if (curated != null) return curated;

  final seed = source.feedUrl.trim().isNotEmpty ? source.feedUrl : source.id;
  var hash = 0;
  for (final codeUnit in seed.codeUnits) {
    hash = (hash * 31 + codeUnit) & 0x7FFFFFFF;
  }
  final background = _customFeedPalette[hash % _customFeedPalette.length];
  final label = source.title.trim().isNotEmpty
      ? source.title
      : source.displayTitle;
  final monogram = deriveSourceMonogram(label);
  final isCjk = _containsCjk(monogram);

  return ArticleSourceBadgeStyle(
    monogram: monogram,
    background: background,
    foreground: const Color(0xFFFAF8F2),
    serif: !isCjk,
    fontWeight: FontWeight.w700,
    letterSpacing: monogram.length >= 2 ? -0.3 : 0.0,
    fontScale: switch (monogram.length) {
      1 => isCjk ? 0.46 : 0.52,
      2 => 0.40,
      _ => 0.32,
    },
  );
}

/// 从任意英文或中文刊名提取 1-2 位简洁报头缩写。
String deriveSourceMonogram(String rawTitle) {
  final cleaned = rawTitle
      .replaceAll(RegExp(r'[《》〈〉「」『』【】()\[\]"\u2018\u2019\u201C\u201D]'), ' ')
      .trim();
  if (cleaned.isEmpty) return 'R';

  final latinWords = RegExp(r'[A-Za-z0-9]+')
      .allMatches(cleaned)
      .map((match) => match.group(0)!)
      .toList(growable: false);

  if (latinWords.isNotEmpty) {
    final filtered = latinWords.length > 1 &&
            _ignoredLeadingArticles.contains(latinWords.first.toLowerCase())
        ? latinWords.sublist(1)
        : latinWords;
    if (filtered.length >= 2) {
      return '${filtered[0][0]}${filtered[1][0]}'.toUpperCase();
    }
    return filtered.first[0].toUpperCase();
  }

  for (final rune in cleaned.runes) {
    final char = String.fromCharCode(rune);
    if (char.trim().isNotEmpty) {
      return char.toUpperCase();
    }
  }
  return 'R';
}

bool _containsCjk(String text) =>
    RegExp(r'[\u4E00-\u9FFF\u3040-\u30FF\uAC00-\uD7AF]').hasMatch(text);

/// 外刊 / 新闻源的品牌报头徽标组件。
class ArticleSourceBadge extends StatelessWidget {
  const ArticleSourceBadge({
    super.key,
    required this.source,
    this.size = 42,
    this.borderRadius,
  });

  final ArticleSource source;
  final double size;
  final double? borderRadius;

  @override
  Widget build(BuildContext context) {
    final style = resolveArticleSourceBadgeStyle(source);
    final isDark = AppColors.of(context).isDark;
    final radius = borderRadius ?? (size * 0.26).clamp(8.0, 14.0);
    final luminance = style.background.computeLuminance();

    final Color? effectiveBorderColor;
    if (style.borderColor != null) {
      effectiveBorderColor = style.borderColor;
    } else if (isDark && luminance < 0.08) {
      effectiveBorderColor = Colors.white.withValues(alpha: 0.16);
    } else if (!isDark && luminance > 0.72) {
      effectiveBorderColor = Colors.black.withValues(alpha: 0.10);
    } else {
      effectiveBorderColor = null;
    }

    final hasBottomAccent = style.accentColors.isNotEmpty;
    final accentHeight = (size * 0.085).clamp(2.5, 4.0);
    final horizontalPadding = (size * 0.11).clamp(3.0, 6.0);

    return ExcludeSemantics(
      child: SizedBox(
        width: size,
        height: size,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 3,
                      offset: const Offset(0, 1),
                    ),
                  ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: style.background),
                if (style.topRule)
                  Positioned(
                    top: (size * 0.11).clamp(3.5, 5.5),
                    left: (size * 0.18).clamp(6.0, 9.0),
                    right: (size * 0.18).clamp(6.0, 9.0),
                    child: Container(
                      height: 1.4,
                      color: style.foreground.withValues(alpha: 0.45),
                    ),
                  ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    style.topRule ? 2 : 0,
                    horizontalPadding,
                    hasBottomAccent ? accentHeight * 0.6 : 0,
                  ),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        style.monogram,
                        maxLines: 1,
                        softWrap: false,
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                          fontFamily: style.serif ? 'Georgia' : 'Segoe UI',
                          fontFamilyFallback: style.serif
                              ? const <String>[
                                  'Times New Roman',
                                  'Microsoft YaHei UI',
                                  'serif',
                                ]
                              : const <String>[
                                  'Microsoft YaHei UI',
                                  'sans-serif',
                                ],
                          fontSize: size * style.fontScale,
                          fontWeight: style.fontWeight,
                          fontStyle: style.italic
                              ? FontStyle.italic
                              : FontStyle.normal,
                          letterSpacing: style.letterSpacing,
                          height: 1.0,
                          color: style.foreground,
                        ),
                      ),
                    ),
                  ),
                ),
                if (hasBottomAccent)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: accentHeight,
                    child: Row(
                      children: [
                        for (final color in style.accentColors)
                          Expanded(child: ColoredBox(color: color)),
                      ],
                    ),
                  ),
                if (effectiveBorderColor != null)
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(radius),
                        border: Border.all(
                          color: effectiveBorderColor,
                          width: style.borderWidth,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
