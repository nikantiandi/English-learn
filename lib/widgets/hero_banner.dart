import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/daily_quotes.dart';
import '../reading/services/reading_tts_service.dart';
import '../services/check_in_store.dart';
import '../theme.dart';
import 'ui_primitives.dart';

/// 一天里的五个时段。天空配色、问候语和插画氛围都跟着它走。
enum DayPhase { morning, noon, afternoon, evening, night }

/// 五个时段各自的天空配色。
@immutable
class SkyPalette {
  const SkyPalette({
    required this.top,
    required this.mid,
    required this.low,
    required this.title,
    required this.accent,
    required this.cloud,
    required this.orb,
    required this.star,
    required this.cloudOpacity,
  });

  final Color top;
  final Color mid;
  final Color low;
  final Color title;
  final Color accent;
  final Color cloud;
  final Color orb;
  final Color star;
  final double cloudOpacity;

  @override
  bool operator ==(Object other) {
    return other is SkyPalette &&
        other.top == top &&
        other.mid == mid &&
        other.low == low &&
        other.title == title &&
        other.accent == accent &&
        other.cloud == cloud &&
        other.orb == orb &&
        other.star == star &&
        other.cloudOpacity == cloudOpacity;
  }

  @override
  int get hashCode => Object.hash(
    top,
    mid,
    low,
    title,
    accent,
    cloud,
    orb,
    star,
    cloudOpacity,
  );
}

DayPhase dayPhaseOf(DateTime time) {
  final hour = time.hour;
  if (hour >= 5 && hour < 11) return DayPhase.morning;
  if (hour >= 11 && hour < 14) return DayPhase.noon;
  if (hour >= 14 && hour < 18) return DayPhase.afternoon;
  if (hour >= 18 && hour < 23) return DayPhase.evening;
  return DayPhase.night;
}

SkyPalette skyPaletteOf(DayPhase phase, {bool dark = false}) {
  if (dark) {
    final (Color tint, Color orb, double cloudOpacity) = switch (phase) {
      DayPhase.morning => (const Color(0xFF3E6F62), const Color(0xFFE7C673), 0.38),
      DayPhase.noon => (const Color(0xFF6B653A), const Color(0xFFF0CF75), 0.32),
      DayPhase.afternoon => (const Color(0xFF7B5438), const Color(0xFFEBA96C), 0.36),
      DayPhase.evening => (const Color(0xFF5D4674), const Color(0xFFE6C9A6), 0.30),
      DayPhase.night => (const Color(0xFF283A4E), const Color(0xFFE8DFC0), 0.22),
    };
    final topBase = Color.lerp(AppColors.panelTint, tint, 0.34)!;
    final midBase = Color.lerp(AppColors.panel, tint, 0.14)!;
    final lowBase = AppColors.panel;
    return SkyPalette(
      top: topBase,
      mid: midBase,
      low: lowBase,
      title: AppColors.ink,
      accent: Color.lerp(AppColors.accent, tint, 0.25)!,
      cloud: AppColors.ink.withValues(alpha: 0.08),
      orb: orb,
      star: AppColors.ink.withValues(alpha: 0.85),
      cloudOpacity: cloudOpacity,
    );
  }
  return switch (phase) {
    DayPhase.morning => const SkyPalette(
      top: Color(0xFFD3E7DA),
      mid: Color(0xFFEEF0DA),
      low: Color(0xFFFDF7E7),
      title: Color(0xFF4E6534),
      accent: Color(0xFF7C934F),
      cloud: Color(0xE8FFFFFF),
      orb: Color(0xFFF2C15E),
      star: Color(0xFFFFF4CC),
      cloudOpacity: 0.72,
    ),
    DayPhase.noon => const SkyPalette(
      top: Color(0xFFE8DFA5),
      mid: Color(0xFFF5EEC7),
      low: Color(0xFFFFFAEC),
      title: Color(0xFF62611C),
      accent: Color(0xFF8C8A34),
      cloud: Color(0xF0FFFFFF),
      orb: Color(0xFFFFD36B),
      star: Color(0xFFFFF6CC),
      cloudOpacity: 0.55,
    ),
    DayPhase.afternoon => const SkyPalette(
      top: Color(0xFFF2D2AE),
      mid: Color(0xFFF8E7D0),
      low: Color(0xFFFFF7EA),
      title: Color(0xFF8A5A32),
      accent: Color(0xFFB0763F),
      cloud: Color(0xF0FFFAF0),
      orb: Color(0xFFFFBB6B),
      star: Color(0xFFFFF0C8),
      cloudOpacity: 0.68,
    ),
    DayPhase.evening => const SkyPalette(
      top: Color(0xFFCDC1E1),
      mid: Color(0xFFEFD0D6),
      low: Color(0xFFFFE6D4),
      title: Color(0xFF6B4A63),
      accent: Color(0xFFA2668A),
      cloud: Color(0xE8FFE4E6),
      orb: Color(0xFFFFE0AE),
      star: Color(0xFFFFF3D6),
      cloudOpacity: 0.62,
    ),
    DayPhase.night => const SkyPalette(
      top: Color(0xFF7E8F84),
      mid: Color(0xFFB8C2B3),
      low: Color(0xFFE9EBDE),
      title: Color(0xFF2B3630),
      accent: Color(0xFF5C6F5F),
      cloud: Color(0x5CFFFFFF),
      orb: Color(0xFFFFF2C8),
      star: Color(0xFFFFF8DC),
      cloudOpacity: 0.28,
    ),
  };
}

/// 问候标题 + 兜底小句。
@immutable
class Greeting {
  const Greeting({required this.title, required this.hint});

  final String title;
  final String hint;
}

const Map<DayPhase, String> _phaseTitles = {
  DayPhase.morning: '早上好',
  DayPhase.noon: '中午好',
  DayPhase.afternoon: '下午好',
  DayPhase.evening: '晚上好',
  DayPhase.night: '夜深了',
};

const Map<DayPhase, List<String>> _phaseHints = {
  DayPhase.morning: [
    '早上耳朵最清醒，适合精听。',
    '先来一段短的，热热身。',
    '今天的句子在等你。',
    '泡杯茶，开一段新的。',
    '慢慢来，先听三分钟。',
  ],
  DayPhase.noon: [
    '午休时间，听一段再睡。',
    '饭后一句，刚好。',
    '中午适合复习昨天的。',
    '别急着干活，先热身。',
    '听两句，脑子就转起来了。',
  ],
  DayPhase.afternoon: [
    '下午容易走神，把速度放慢。',
    '挑一段熟悉的再听一遍。',
    '喝口水，继续。',
    '这时候适合做跟读。',
    '再撑一段就收工。',
  ],
  DayPhase.evening: [
    '晚上安静，适合精听。',
    '灯打开，音量调小一点。',
    '今天的句子过一遍？',
    '夜里的耳朵很灵。',
    '听一段，然后早点休息。',
  ],
  DayPhase.night: [
    '这个点还没睡？听两句就休息。',
    '夜深了，别开太大声。',
    '就听一小段，好吗。',
    '明天再练也来得及。',
    '把今天的最后一句听完。',
  ],
};

/// 用日期做种子，保证同一天里小句不来回跳。
int daySeed(DateTime date) => date.year * 384 + date.month * 32 + date.day;

Greeting greetingOf(DayPhase phase, DateTime date) {
  final hints = _phaseHints[phase]!;
  final seed = daySeed(date).abs();
  return Greeting(
    title: _phaseTitles[phase]!,
    hint: hints[seed % hints.length],
  );
}

/// 连续打卡天数：今天没打则从昨天开始往回数。
int checkInStreak(Set<DateTime> days, DateTime now) {
  var cursor = DateTime(now.year, now.month, now.day);
  if (!days.contains(cursor)) {
    cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
  }
  var streak = 0;
  while (days.contains(cursor)) {
    streak += 1;
    cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
  }
  return streak;
}

/// 总览页顶部的问候横幅：时段天空 + 问候 + 学习状态 + 吉祥物 + 每日一句。
class HeroBanner extends StatefulWidget {
  const HeroBanner({
    super.key,
    required this.quote,
    required this.episodeCount,
    required this.streak,
    required this.checkedToday,
    required this.onCheckIn,
    this.showCheckInAction = true,
    this.onShuffleQuote,
    this.todaySources = const <CheckInSource>{},
    this.nowOverride,
    this.mascotAsset = 'assets/brand/study_mascot.png',
  });

  final DailyQuote quote;
  final int episodeCount;
  final int streak;
  final bool checkedToday;
  final VoidCallback onCheckIn;
  final bool showCheckInAction;
  final VoidCallback? onShuffleQuote;
  final Set<CheckInSource> todaySources;

  /// 测试用：固定时间，同时关掉分钟级时钟。
  final DateTime? nowOverride;

  final String mascotAsset;

  @override
  State<HeroBanner> createState() => _HeroBannerState();
}

class _HeroBannerState extends State<HeroBanner>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const double _mascotAspect = 612 / 1000;
  static const Duration _motionFrame = Duration(milliseconds: 50);

  late DateTime _now;
  Timer? _clock;
  Timer? _bubbleTimer;
  Timer? _motionTimer;
  final Stopwatch _motionClock = Stopwatch();
  String? _bubble;
  bool _motion = false;
  bool _motionReady = false;

  final ValueNotifier<double> _clouds = ValueNotifier<double>(0.0);
  final ValueNotifier<double> _twinkle = ValueNotifier<double>(0.0);
  final ValueNotifier<int> _skyTick = ValueNotifier<int>(0);
  final ValueNotifier<double> _float = ValueNotifier<double>(0.0);
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  final math.Random _random = math.Random();

  @override
  void initState() {
    super.initState();
    _now = widget.nowOverride ?? DateTime.now();
    WidgetsBinding.instance.addObserver(this);
    if (widget.nowOverride == null) {
      _clock = Timer.periodic(const Duration(seconds: 30), (_) {
        final now = DateTime.now();
        if (now.minute == _now.minute &&
            now.hour == _now.hour &&
            now.day == _now.day) {
          return;
        }
        if (!mounted) return;
        setState(() => _now = now);
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final tickerEnabled = TickerMode.valuesOf(context).enabled;
    final motion = !reduceMotion && tickerEnabled;
    if (_motionReady && motion == _motion) return;
    _motion = motion;
    _motionReady = true;
    if (motion) {
      _startMotion();
      _entrance.forward(from: 0);
      return;
    }
    _stopMotion();
    _clouds.value = 0.34;
    _twinkle.value = 0.5;
    _skyTick.value += 1;
    _float.value = 0.5;
    _entrance.value = 1;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_motionReady || !_motion) return;
    if (state == AppLifecycleState.resumed) {
      _startMotion();
    } else if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _stopMotion();
    }
  }

  /// 环境动画按 20fps 驱动即可，合并天空重绘通知避免单帧重复绘制。
  void _startMotion() {
    if (_motionTimer != null) return;
    if (!_motionClock.isRunning) _motionClock.start();
    _motionTimer = Timer.periodic(_motionFrame, (_) {
      if (!mounted) return;
      final seconds =
          _motionClock.elapsedMicroseconds / Duration.microsecondsPerSecond;
      _clouds.value = (seconds / 96) % 1.0;
      _twinkle.value = (seconds / 3.4) % 1.0;
      _skyTick.value += 1;
      final floatPhase = (seconds / 4.6) % 2.0;
      _float.value = floatPhase <= 1.0 ? floatPhase : 2.0 - floatPhase;
    });
  }

  void _stopMotion() {
    _motionTimer?.cancel();
    _motionTimer = null;
    _motionClock.stop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock?.cancel();
    _bubbleTimer?.cancel();
    _motionTimer?.cancel();
    _motionClock.stop();
    _clouds.dispose();
    _twinkle.dispose();
    _skyTick.dispose();
    _float.dispose();
    _entrance.dispose();
    super.dispose();
  }

  void _showBubble() {
    const quips = ['一起读一句？', '我在听。', '翻页吧。', '猫也想听。', '今天也慢慢来。'];
    setState(() => _bubble = quips[_random.nextInt(quips.length)]);
    _bubbleTimer?.cancel();
    _bubbleTimer = Timer(const Duration(milliseconds: 3200), () {
      if (!mounted) return;
      setState(() => _bubble = null);
    });
  }

  String _subtitle(Greeting greeting) {
    if (widget.episodeCount == 0) return '还没有精听材料，先去生成一篇吧。';
    if (!widget.checkedToday) return '今天还没打卡，听完一段再走？';
    return greeting.hint;
  }

  @override
  Widget build(BuildContext context) {
    final phase = dayPhaseOf(_now);
    final palette = skyPaletteOf(phase, dark: AppColors.isDark);
    final greeting = greetingOf(phase, _now);
    final subtitle = _subtitle(greeting);

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 640;
        final compactWide = wide && constraints.maxWidth < 720;
        final mascotHeight = wide ? (compactWide ? 240.0 : 286.0) : 0.0;
        final mascotWidth = mascotHeight * _mascotAspect;
        final topMinHeight = wide ? (compactWide ? 178.0 : 210.0) : 0.0;

        return Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              key: const ValueKey('daily-quote-card'),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.cardBorder),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x0D000000),
                    blurRadius: 26,
                    offset: Offset(0, 9),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  // 静态天空单独成层，云的漂移和星星闪烁不会连带重绘渐变和光晕。
                  Positioned.fill(
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _SkyBackdropPainter(
                          palette: palette,
                          hour: _now.hour,
                          minute: _now.minute,
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _SkyMotionPainter(
                          palette: palette,
                          phase: phase,
                          cloudShift: _clouds,
                          twinkle: _twinkle,
                          repaintTick: _skyTick,
                          motion: _motion,
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(26, 26, 26, 22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ConstrainedBox(
                          constraints: BoxConstraints(minHeight: topMinHeight),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _AnimatedTitle(
                                      text: greeting.title,
                                      controller: _entrance,
                                      color: palette.title,
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      subtitle,
                                      style: TextStyle(
                                        fontSize: 14,
                                        height: 1.6,
                                        color:
                                            phase == DayPhase.night ||
                                                phase == DayPhase.evening
                                            ? AppColors.ink
                                            : AppColors.inkSoft,
                                      ),
                                    ),
                                    const SizedBox(height: 18),
                                    _StatusRow(
                                      episodeCount: widget.episodeCount,
                                      streak: widget.streak,
                                      checkedToday: widget.checkedToday,
                                      todaySources: widget.todaySources,
                                      showCheckInAction:
                                          widget.showCheckInAction,
                                      highContrast:
                                          !AppColors.isDark &&
                                          (phase == DayPhase.night ||
                                              phase == DayPhase.evening),
                                      onCheckIn: widget.onCheckIn,
                                    ),
                                  ],
                                ),
                              ),
                              if (wide) SizedBox(width: mascotWidth + 18),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        _QuotePanel(
                          quote: widget.quote,
                          onShuffle: widget.onShuffleQuote,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (wide)
              Positioned(
                top: compactWide ? -30 : -42,
                right: 22,
                width: mascotWidth,
                height: mascotHeight,
                child: RepaintBoundary(
                  child: _Mascot(
                    asset: widget.mascotAsset,
                    float: _float,
                    motion: _motion,
                    bubble: _bubble,
                    onTap: _showBubble,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _AnimatedTitle extends StatelessWidget {
  const _AnimatedTitle({
    required this.text,
    required this.controller,
    required this.color,
  });

  final String text;
  final AnimationController controller;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final chars = text.split('');
    final style = TextStyle(
      fontSize: 36,
      height: 1.0,
      fontWeight: FontWeight.w800,
      letterSpacing: 0.4,
      color: color,
    );

    return Semantics(
      header: true,
      label: text,
      excludeSemantics: true,
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            final letters = <Widget>[];
            for (var i = 0; i < chars.length; i++) {
              final start = (i * 0.075).clamp(0.0, 0.78);
              final end = math.min(1.0, start + 0.5);
              final raw = ((controller.value - start) / (end - start))
                  .clamp(0.0, 1.0)
                  .toDouble();
              final t = Curves.easeOutCubic.transform(raw);
              final letterText = Text(
                chars[i],
                style: style.copyWith(color: color.withValues(alpha: t)),
              );
              if (t >= 1.0) {
                letters.add(letterText);
              } else {
                letters.add(
                  Transform.translate(
                    offset: Offset(0, (1 - t) * 18),
                    child: Transform.rotate(
                      angle: (1 - t) * -0.1,
                      alignment: Alignment.bottomLeft,
                      child: letterText,
                    ),
                  ),
                );
              }
            }
            return Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: letters,
            );
          },
        ),
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.episodeCount,
    required this.streak,
    required this.checkedToday,
    required this.todaySources,
    required this.onCheckIn,
    this.showCheckInAction = true,
    this.highContrast = false,
  });

  final int episodeCount;
  final int streak;
  final bool checkedToday;
  final Set<CheckInSource> todaySources;
  final VoidCallback onCheckIn;
  final bool showCheckInAction;
  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    final sourceSummary = formatCheckInSources(todaySources);
    final checkInTooltip = checkedToday
        ? (sourceSummary.isEmpty ? '今天已打卡' : '今日打卡来源：$sourceSummary')
        : '手动补打今天（精听满 10 分钟、完成文本阅读或提交 1 次练习也会自动打卡）';
    return Wrap(
      spacing: 11,
      runSpacing: 5,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _valueLabel('$episodeCount', ' 篇精听'),
        const _StatusSeparator(),
        _valueLabel('$streak', ' 天连续'),
        if (showCheckInAction) ...[
          const _StatusSeparator(),
          _CheckInPill(
            checkedToday: checkedToday,
            tooltip: checkInTooltip,
            onTap: onCheckIn,
          ),
        ] else if (checkedToday) ...[
          const _StatusSeparator(),
          Tooltip(
            message: checkInTooltip,
            waitDuration: const Duration(milliseconds: 350),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.green,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  '今天已打卡',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                    color: highContrast ? AppColors.ink : AppColors.greenDeep,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _valueLabel(String value, String label) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: value,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
              fontFeatures: [ui.FontFeature.tabularFigures()],
            ),
          ),
          TextSpan(text: label),
        ],
      ),
      style: TextStyle(
        fontSize: 12.5,
        height: 1.3,
        color: highContrast ? AppColors.ink : AppColors.inkSoft,
      ),
    );
  }
}

class _CheckInPill extends StatefulWidget {
  const _CheckInPill({
    required this.checkedToday,
    required this.tooltip,
    required this.onTap,
  });

  final bool checkedToday;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_CheckInPill> createState() => _CheckInPillState();
}

class _CheckInPillState extends State<_CheckInPill> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final interactive = !widget.checkedToday;
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    final Color bg;
    if (widget.checkedToday) {
      bg = AppColors.panel.withValues(alpha: AppColors.isDark ? 0.55 : 0.45);
    } else if (_pressed) {
      bg = AppColors.isDark
          ? AppColors.hover
          : Colors.white.withValues(alpha: 0.96);
    } else if (_hovered) {
      bg = AppColors.isDark
          ? AppColors.hover
          : Colors.white.withValues(alpha: 0.92);
    } else {
      bg = AppColors.panel.withValues(alpha: AppColors.isDark ? 0.82 : 0.72);
    }

    final Color borderColor;
    if (_focused && interactive) {
      borderColor = AppColors.focusRing;
    } else if (widget.checkedToday) {
      borderColor = AppColors.green.withValues(alpha: 0.35);
    } else {
      borderColor = AppColors.borderStrong;
    }

    return Semantics(
      button: true,
      enabled: interactive,
      label: widget.checkedToday ? '今天已打卡' : '点我打卡',
      hint: widget.tooltip,
      child: Tooltip(
        message: widget.tooltip,
        waitDuration: const Duration(milliseconds: 350),
        child: TactilePress(
          enabled: interactive,
          pressedScale: 0.96,
          child: Material(
            color: Colors.transparent,
            shape: const StadiumBorder(),
            child: InkWell(
              customBorder: const StadiumBorder(),
              canRequestFocus: interactive,
              splashFactory: NoSplash.splashFactory,
              hoverColor: Colors.transparent,
              highlightColor: Colors.transparent,
              mouseCursor: interactive
                  ? SystemMouseCursors.click
                  : SystemMouseCursors.basic,
              onHover: (h) {
                if (_hovered != h) setState(() => _hovered = h);
              },
              onHighlightChanged: (p) {
                if (_pressed != p) setState(() => _pressed = p);
              },
              onFocusChange: (f) {
                if (_focused != f) setState(() => _focused = f);
              },
              onTap: interactive ? widget.onTap : null,
              child: AnimatedContainer(
                duration: disableAnimations
                    ? Duration.zero
                    : const Duration(milliseconds: 120),
                constraints: const BoxConstraints(minHeight: 32),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                  border: Border.all(
                    color: borderColor,
                    width: (_focused && interactive) ? 2.0 : 1.0,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: widget.checkedToday
                            ? AppColors.green
                            : AppColors.muted,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      widget.checkedToday ? '今天已打卡' : '点我打卡',
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                        color: widget.checkedToday
                            ? AppColors.greenDeep
                            : AppColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusSeparator extends StatelessWidget {
  const _StatusSeparator();

  @override
  Widget build(BuildContext context) {
    return Text(
      '·',
      style: TextStyle(
        fontSize: 12.5,
        height: 1.3,
        color: AppColors.ink.withValues(alpha: 0.22),
      ),
    );
  }
}

class _QuotePanel extends StatefulWidget {
  const _QuotePanel({required this.quote, this.onShuffle});

  final DailyQuote quote;
  final VoidCallback? onShuffle;

  @override
  State<_QuotePanel> createState() => _QuotePanelState();
}

class _QuotePanelState extends State<_QuotePanel> {
  bool _hideChinese = false;
  bool _speaking = false;
  bool _copied = false;
  Timer? _copiedTimer;
  SystemReadingTtsService? _tts;

  @override
  void didUpdateWidget(covariant _QuotePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.quote.english != widget.quote.english && _speaking) {
      unawaited(_stopSpeaking());
    }
  }

  @override
  void dispose() {
    _copiedTimer?.cancel();
    _tts?.dispose();
    super.dispose();
  }

  Future<void> _toggleSpeak() async {
    if (_speaking) {
      await _stopSpeaking();
      return;
    }
    _tts ??= SystemReadingTtsService();
    setState(() => _speaking = true);
    try {
      await _tts!.speak(widget.quote.english, rate: 0.95);
    } finally {
      if (mounted) setState(() => _speaking = false);
    }
  }

  Future<void> _stopSpeaking() async {
    await _tts?.stop();
    if (mounted) setState(() => _speaking = false);
  }

  Future<void> _copyQuote() async {
    final text =
        '“${widget.quote.english}”\n${widget.quote.chinese}\n— ${widget.quote.author} · ${widget.quote.source}';
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(() => _copied = true);
    _copiedTimer?.cancel();
    _copiedTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final quote = widget.quote;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      decoration: BoxDecoration(
        color: AppColors.isDark
            ? AppColors.panelTint.withValues(alpha: 0.78)
            : Colors.white.withValues(alpha: 0.56),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.isDark
              ? AppColors.border
              : Colors.white.withValues(alpha: 0.66),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SelectionArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '“${quote.english}”',
                  key: const ValueKey('daily-quote-english'),
                  style: TextStyle(
                    fontFamily: 'Georgia',
                    fontSize: 21,
                    height: 1.5,
                    fontStyle: FontStyle.italic,
                    letterSpacing: 0.1,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 10),
                if (_hideChinese)
                  GestureDetector(
                    onTap: () => setState(() => _hideChinese = false),
                    child: Container(
                      key: const ValueKey('daily-quote-chinese-hidden'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.panel.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Text(
                        '中文已隐藏，点击显示翻译',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                  )
                else
                  Text(
                    quote.chinese,
                    key: const ValueKey('daily-quote-chinese'),
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.7,
                      color: AppColors.inkSoft,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: SelectionArea(
                  child: Text(
                    '— ${quote.author} · ${quote.source}',
                    key: const ValueKey('daily-quote-source'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.6,
                      color: AppColors.muted,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              AppIconButton(
                key: const ValueKey('daily-quote-speak'),
                icon: _speaking
                    ? Icons.stop_circle_outlined
                    : Icons.volume_up_outlined,
                size: 28,
                iconSize: 15,
                tooltip: _speaking ? '停止朗读' : '朗读金句',
                color: _speaking ? AppColors.greenDeep : AppColors.inkSoft,
                onPressed: _toggleSpeak,
              ),
              AppIconButton(
                key: const ValueKey('daily-quote-toggle-zh'),
                icon: _hideChinese
                    ? Icons.visibility_outlined
                    : Icons.translate_outlined,
                size: 28,
                iconSize: 15,
                tooltip: _hideChinese ? '显示中文翻译' : '隐藏中文自测',
                color: _hideChinese ? AppColors.greenDeep : AppColors.inkSoft,
                onPressed: () => setState(() => _hideChinese = !_hideChinese),
              ),
              AppIconButton(
                key: const ValueKey('daily-quote-copy'),
                icon: _copied ? Icons.check : Icons.copy_rounded,
                size: 28,
                iconSize: 14,
                tooltip: _copied ? '已复制' : '复制金句',
                color: _copied ? AppColors.greenDeep : AppColors.inkSoft,
                onPressed: _copyQuote,
              ),
              if (widget.onShuffle != null)
                AppIconButton(
                  key: const ValueKey('daily-quote-shuffle'),
                  icon: Icons.shuffle_rounded,
                  size: 28,
                  iconSize: 15,
                  tooltip: '换一句',
                  color: AppColors.inkSoft,
                  onPressed: widget.onShuffle,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Mascot extends StatelessWidget {
  const _Mascot({
    required this.asset,
    required this.float,
    required this.motion,
    required this.bubble,
    required this.onTap,
  });

  final String asset;
  final ValueNotifier<double> float;
  final bool motion;
  final String? bubble;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: Semantics(
                button: true,
                label: '学习吉祥物，点击查看今日小鼓励',
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    hoverColor: Colors.transparent,
                    splashColor: Colors.transparent,
                    highlightColor: Colors.transparent,
                    onTap: onTap,
                    child: AnimatedBuilder(
                      animation: float,
                      builder: (context, child) {
                        final value = float.value;
                        final lift =
                            motion ? math.sin(value * math.pi) * 4 : 0.0;
                        final angle = motion ? (value - 0.5) * 0.02 : 0.0;
                        return Transform(
                          alignment: Alignment.bottomCenter,
                          transform: Matrix4.translationValues(0, -lift, 0)
                            ..rotateZ(angle),
                          child: child,
                        );
                      },
                      child: Image.asset(
                        asset,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.medium,
                        isAntiAlias: true,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (bubble != null)
              Positioned(
                // 按右边缘贴住人物，避免不同文案长度导致气泡忽远忽近。
                right: constraints.maxWidth + 8,
                top: 34,
                child: Semantics(
                  liveRegion: true,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 158),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.panelTint,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.cardBorder),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x14000000),
                          blurRadius: 10,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Text(
                      bubble!,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// 天空里不动的那部分：渐变、日/月、雾光。
///
/// 独立放在 [RepaintBoundary] 里，云和星星每帧动的时候不必连它一起重画。
class _SkyBackdropPainter extends CustomPainter {
  _SkyBackdropPainter({
    required this.palette,
    required this.hour,
    required this.minute,
  });

  final SkyPalette palette;
  final int hour;
  final int minute;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [palette.top, palette.mid, palette.low],
          stops: const [0, 0.52, 1],
        ).createShader(rect),
    );

    _paintOrb(canvas, size);
    _paintHaze(canvas, size);
  }

  void _paintOrb(Canvas canvas, Size size) {
    final hours = hour + minute / 60;
    final isDay = hours >= 5 && hours < 18;
    final progress = isDay ? (hours - 5) / 13 : ((hours - 18 + 24) % 24) / 11;
    final x = (0.32 + 0.36 * progress) * size.width;
    final y = (0.36 - 0.17 * math.sin(math.pi * progress)) * size.height;
    final center = Offset(x, y);
    final glowRadius = isDay ? 62.0 : 46.0;

    canvas.drawCircle(
      center,
      glowRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            palette.orb.withValues(alpha: isDay ? 0.5 : 0.34),
            palette.orb.withValues(alpha: isDay ? 0.14 : 0.1),
            palette.orb.withValues(alpha: 0),
          ],
          stops: const [0, 0.45, 1],
        ).createShader(Rect.fromCircle(center: center, radius: glowRadius)),
    );

    if (isDay) {
      canvas.drawCircle(center, 13, Paint()..color = const Color(0xFFFFF6DA));
      canvas.drawCircle(
        center,
        13,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..color = palette.orb.withValues(alpha: 0.32),
      );
      return;
    }

    final crescent = Path.combine(
      PathOperation.difference,
      Path()..addOval(Rect.fromCircle(center: center, radius: 11)),
      Path()..addOval(
        Rect.fromCircle(center: center + const Offset(5, -3), radius: 10),
      ),
    );
    canvas.drawPath(crescent, Paint()..color = palette.orb);
  }

  void _paintHaze(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-1.05, 0.78),
          radius: 1.35,
          colors: [
            palette.low.withValues(alpha: 0.9),
            palette.low.withValues(alpha: 0.34),
            palette.low.withValues(alpha: 0),
          ],
          stops: const [0, 0.46, 0.78],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant _SkyBackdropPainter oldDelegate) {
    return oldDelegate.palette != palette ||
        oldDelegate.hour != hour ||
        oldDelegate.minute != minute;
  }
}

class _SkyStar {
  const _SkyStar({
    required this.x,
    required this.y,
    required this.radius,
    required this.offset,
  });

  final double x;
  final double y;
  final double radius;
  final double offset;
}

/// 星星的位置只算一次，避免每帧重新播种随机数。
final List<_SkyStar> _starField = () {
  final random = math.Random(21);
  return List.generate(14, (_) {
    return _SkyStar(
      x: 0.06 + random.nextDouble() * 0.6,
      y: 0.07 + random.nextDouble() * 0.38,
      radius: 0.7 + random.nextDouble() * 1.1,
      offset: random.nextDouble() * math.pi * 2,
    );
  }, growable: false);
}();

/// 会动的天空层：漂移的云和闪烁的星。
///
/// 云用两层低透明度重叠出柔和边缘，避免每帧对每朵云做高斯模糊滤镜。
class _SkyMotionPainter extends CustomPainter {
  _SkyMotionPainter({
    required this.palette,
    required this.phase,
    required this.cloudShift,
    required this.twinkle,
    required Listenable repaintTick,
    required this.motion,
  }) : super(repaint: repaintTick);

  final SkyPalette palette;
  final DayPhase phase;
  final ValueNotifier<double> cloudShift;
  final ValueNotifier<double> twinkle;
  final bool motion;

  static const _clouds = [
    (y: 0.15, width: 0.34, speed: 0.55, start: 0.05, opacity: 1.0),
    (y: 0.27, width: 0.24, speed: 0.36, start: 0.52, opacity: 0.82),
    (y: 0.09, width: 0.18, speed: 0.72, start: 0.82, opacity: 0.66),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    _paintClouds(canvas, size);
    _paintStars(canvas, size);
  }

  void _paintClouds(Canvas canvas, Size size) {
    if (palette.cloudOpacity <= 0) return;
    final shift = motion ? cloudShift.value : 0.34;
    final haloPaint = Paint()..isAntiAlias = true;
    final corePaint = Paint()..isAntiAlias = true;

    for (final cloud in _clouds) {
      final width = cloud.width * size.width;
      final height = width * 0.3;
      final travel = size.width + width;
      final progress = (shift * cloud.speed + cloud.start) % 1.0;
      final left = progress * travel - width * 0.5;
      final center = Offset(left + width / 2, cloud.y * size.height);
      final baseAlpha = palette.cloudOpacity * cloud.opacity;

      final halo = Path()
        ..addRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: center + Offset(0, height * 0.14),
              width: width * 0.84,
              height: height * 0.68,
            ),
            Radius.circular(height * 0.34),
          ),
        )
        ..addOval(
          Rect.fromCircle(
            center: center + Offset(-width * 0.18, -height * 0.1),
            radius: height * 0.36,
          ),
        )
        ..addOval(
          Rect.fromCircle(
            center: center + Offset(0, -height * 0.26),
            radius: height * 0.46,
          ),
        )
        ..addOval(
          Rect.fromCircle(
            center: center + Offset(width * 0.22, -height * 0.06),
            radius: height * 0.32,
          ),
        );
      haloPaint.color = palette.cloud.withValues(alpha: baseAlpha * 0.35);
      canvas.drawPath(halo, haloPaint);

      final shape = Path()
        ..addRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: center + Offset(0, height * 0.14),
              width: width * 0.78,
              height: height * 0.6,
            ),
            Radius.circular(height * 0.3),
          ),
        )
        ..addOval(
          Rect.fromCircle(
            center: center + Offset(-width * 0.18, -height * 0.1),
            radius: height * 0.32,
          ),
        )
        ..addOval(
          Rect.fromCircle(
            center: center + Offset(0, -height * 0.26),
            radius: height * 0.42,
          ),
        )
        ..addOval(
          Rect.fromCircle(
            center: center + Offset(width * 0.22, -height * 0.06),
            radius: height * 0.28,
          ),
        );
      corePaint.color = palette.cloud.withValues(alpha: baseAlpha * 0.78);
      canvas.drawPath(shape, corePaint);
    }
  }

  void _paintStars(Canvas canvas, Size size) {
    final count = switch (phase) {
      DayPhase.night => 14,
      DayPhase.evening => 6,
      _ => 0,
    };
    if (count == 0) return;
    final t = motion ? twinkle.value : 0.55;
    final paint = Paint();
    for (var i = 0; i < count; i++) {
      final star = _starField[i];
      final alpha =
          0.3 + 0.65 * (0.5 + 0.5 * math.sin(t * math.pi * 2 + star.offset));
      paint.color = palette.star.withValues(alpha: alpha);
      canvas.drawCircle(
        Offset(star.x * size.width, star.y * size.height),
        star.radius,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SkyMotionPainter oldDelegate) {
    return oldDelegate.palette != palette ||
        oldDelegate.phase != phase ||
        oldDelegate.motion != motion;
  }
}
