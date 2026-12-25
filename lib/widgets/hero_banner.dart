import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/daily_quotes.dart';
import '../reading/services/reading_tts_service.dart';
import '../services/check_in_store.dart';
import '../theme.dart';
import 'mascot_art.dart';
import 'ui_primitives.dart';

export 'mascot_art.dart' show MascotAssets, MascotPose;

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

/// 吉祥物点击分区：女孩主体或左下角小白猫。
enum MascotTapZone { girl, cat }

/// 根据点击区域、时段与当日学习状态生成上下文相关台词。
List<String> mascotLinesFor({
  required MascotTapZone zone,
  required DayPhase phase,
  required int episodeCount,
  required int streak,
  required bool checkedToday,
  required Set<CheckInSource> todaySources,
  int rapidTapCount = 1,
}) {
  if (zone == MascotTapZone.cat) {
    if (rapidTapCount >= 4) {
      return const [
        '喵呜！摸头够啦～',
        '呼噜呼噜……再摸要睡着了。',
        '小猫翻肚皮抗议啦。',
      ];
    }
    return [
      '喵～猫也想听这一段。',
      '呼噜呼噜，一起慢慢读。',
      '小猫盯着书页发呆中。',
      if (phase == DayPhase.night) ...const [
        '喵，夜深啦该盖被子了。',
        '呼噜……小猫已经蜷着睡着啦。',
      ],
      if (checkedToday) '喵！今天打卡真棒。',
    ];
  }

  if (rapidTapCount >= 4) {
    return const [
      '别一直戳我啦，快去听一句～',
      '书都要被你晃掉啦。',
      '再戳我就要考你刚才那句咯。',
    ];
  }

  final lines = <String>[];
  if (episodeCount == 0) {
    lines.addAll(const [
      '书架还是空的，先导入一篇精听吧。',
      '准备好了吗？加一段音频开听。',
    ]);
  } else if (!checkedToday) {
    lines.addAll(const [
      '今天还没打卡，先听一小段热热身？',
      '就差今天的打卡啦，慢慢来。',
    ]);
  } else {
    if (streak >= 7) {
      lines.add('已经连续 $streak 天啦，节奏真稳！');
    } else if (streak >= 3) {
      lines.add('连续打卡 $streak 天了，继续保持呀。');
    }
    if (todaySources.contains(CheckInSource.listening)) {
      lines.add('今天精听完成啦，耳朵状态不错。');
    }
    if (todaySources.contains(CheckInSource.reading)) {
      lines.add('今天读完文章了，语感又攒了一点。');
    }
    if (todaySources.contains(CheckInSource.practice)) {
      lines.add('练完题记得歇会儿，复盘更重要。');
    }
  }

  lines.addAll(switch (phase) {
    DayPhase.morning => const [
      '早安，泡杯茶一起读一句？',
      '早上耳朵最清醒，先听三分钟。',
    ],
    DayPhase.noon => const [
      '午休前听两句，刚好提提神。',
      '吃饱了吗？来段轻松的吧。',
    ],
    DayPhase.afternoon => const [
      '下午容易犯困，把速度放慢一点听。',
      '喝口水，我们继续翻页。',
    ],
    DayPhase.evening => const [
      '晚上安静，最适合精听啦。',
      '台灯打开，慢慢听这一段。',
    ],
    DayPhase.night => const [
      '夜深了，听完这句就早点睡。',
      '别熬太晚，明天再接着学。',
    ],
  });
  return lines;
}

/// 根据时段、打卡状态与短时庆祝态决定吉祥物当前立绘姿态。
MascotPose mascotPoseFor({
  required DayPhase phase,
  required bool checkedToday,
  bool celebrating = false,
}) {
  if (celebrating) return MascotPose.cheer;
  if (phase == DayPhase.night) return MascotPose.night;
  if (checkedToday) return MascotPose.cheer;
  return MascotPose.normal;
}

/// 根据时段和深浅模式为吉祥物叠一层克制的环境色温与明度滤镜，消除贴图感。
ColorFilter? mascotColorFilterFor(DayPhase phase, {required bool dark}) {
  if (!dark && phase == DayPhase.morning) return null;

  final (double brightness, Color tint, double strength) = dark
      ? switch (phase) {
          DayPhase.morning => (0.90, const Color(0xFF4B7668), 0.10),
          DayPhase.noon => (0.90, const Color(0xFF8C7E4A), 0.10),
          DayPhase.afternoon => (0.89, const Color(0xFF9C6D4A), 0.11),
          DayPhase.evening => (0.88, const Color(0xFF7B5E8D), 0.12),
          DayPhase.night => (0.85, const Color(0xFF3E556B), 0.15),
        }
      : switch (phase) {
          DayPhase.morning => (1.0, const Color(0xFFFFFFFF), 0.0),
          DayPhase.noon => (1.0, const Color(0xFFFFE599), 0.04),
          DayPhase.afternoon => (0.99, const Color(0xFFF2B679), 0.07),
          DayPhase.evening => (0.96, const Color(0xFFC79CC8), 0.10),
          DayPhase.night => (0.90, const Color(0xFF526A62), 0.14),
        };

  if (brightness == 1.0 && strength == 0.0) return null;
  final scale = brightness * (1 - strength);
  final rOffset = (tint.r * 255.0) * strength;
  final gOffset = (tint.g * 255.0) * strength;
  final bOffset = (tint.b * 255.0) * strength;
  return ColorFilter.matrix(<double>[
    scale, 0, 0, 0, rOffset,
    0, scale, 0, 0, gOffset,
    0, 0, scale, 0, bOffset,
    0, 0, 0, 1, 0,
  ]);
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
  Timer? _celebrateTimer;
  Timer? _motionTimer;
  final Stopwatch _motionClock = Stopwatch();
  String? _bubble;
  MascotTapZone _bubbleZone = MascotTapZone.girl;
  String? _lastBubbleText;
  DateTime? _lastTapAt;
  MascotTapZone? _lastTapZone;
  int _rapidTapCount = 0;
  int _bounceTick = 0;
  bool _celebrating = false;
  bool _precached = false;
  bool _motion = false;
  bool _motionReady = false;

  final ValueNotifier<double> _clouds = ValueNotifier<double>(0.0);
  final ValueNotifier<double> _twinkle = ValueNotifier<double>(0.0);
  final ValueNotifier<int> _skyTick = ValueNotifier<int>(0);
  final ValueNotifier<double> _breath = ValueNotifier<double>(0.0);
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
  void didUpdateWidget(covariant HeroBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.checkedToday && widget.checkedToday) {
      _triggerCelebration();
      _presentBubble('今天打卡完成，辛苦啦！', zone: MascotTapZone.girl);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precached) {
      _precached = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(precacheMascotAssets(context));
      });
    }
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
    _breath.value = 0.0;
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
      _breath.value = (seconds / 4.4) % 1.0;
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
    _celebrateTimer?.cancel();
    _motionTimer?.cancel();
    _motionClock.stop();
    _clouds.dispose();
    _twinkle.dispose();
    _skyTick.dispose();
    _breath.dispose();
    _entrance.dispose();
    super.dispose();
  }

  void _triggerCelebration() {
    setState(() => _celebrating = true);
    _celebrateTimer?.cancel();
    _celebrateTimer = Timer(const Duration(milliseconds: 4200), () {
      if (!mounted) return;
      setState(() => _celebrating = false);
    });
  }

  void _presentBubble(String text, {required MascotTapZone zone}) {
    setState(() {
      _bubble = text;
      _bubbleZone = zone;
      _lastBubbleText = text;
      _bounceTick += 1;
    });
    _bubbleTimer?.cancel();
    _bubbleTimer = Timer(const Duration(milliseconds: 3400), () {
      if (!mounted) return;
      setState(() => _bubble = null);
    });
  }

  void _handleMascotTap(MascotTapZone zone) {
    final now = DateTime.now();
    final sameStreak =
        _lastTapAt != null &&
        _lastTapZone == zone &&
        now.difference(_lastTapAt!) <= const Duration(seconds: 6);
    _rapidTapCount = sameStreak ? _rapidTapCount + 1 : 1;
    _lastTapAt = now;
    _lastTapZone = zone;

    final pool = mascotLinesFor(
      zone: zone,
      phase: dayPhaseOf(_now),
      episodeCount: widget.episodeCount,
      streak: widget.streak,
      checkedToday: widget.checkedToday,
      todaySources: widget.todaySources,
      rapidTapCount: _rapidTapCount,
    );
    final candidates = pool.length > 1 && _lastBubbleText != null
        ? pool.where((line) => line != _lastBubbleText).toList(growable: false)
        : pool;
    final picked = candidates[_random.nextInt(candidates.length)];
    _presentBubble(picked, zone: zone);
  }

  void _handleCheckIn() {
    widget.onCheckIn();
    if (!widget.checkedToday) {
      _triggerCelebration();
      _presentBubble('今天打卡完成，辛苦啦！', zone: MascotTapZone.girl);
    }
  }

  void _handleShuffleQuote() {
    final onShuffle = widget.onShuffleQuote;
    if (onShuffle == null) return;
    onShuffle();
    const lines = ['翻到新的一页啦。', '看看这句合不合心意。'];
    _presentBubble(
      lines[_random.nextInt(lines.length)],
      zone: MascotTapZone.girl,
    );
  }

  void _handleSpeakQuoteStarted() {
    const lines = ['我也一起听。', '跟着节奏默读一遍？'];
    _presentBubble(
      lines[_random.nextInt(lines.length)],
      zone: MascotTapZone.girl,
    );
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
    final mascotFilter = mascotColorFilterFor(phase, dark: AppColors.isDark);
    final mascotPose = mascotPoseFor(
      phase: phase,
      checkedToday: widget.checkedToday,
      celebrating: _celebrating,
    );
    final resolvedMascotAsset = widget.mascotAsset == MascotAssets.normal
        ? MascotAssets.assetFor(mascotPose)
        : widget.mascotAsset;

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 640;
        final compactWide = wide && constraints.maxWidth < 720;
        final mascotHeight = wide ? (compactWide ? 236.0 : 278.0) : 0.0;
        final mascotWidth = mascotHeight * _mascotAspect;
        // 破框高度 + 点击弹跳预留空间，避免头顶被外层滚动容器裁切。
        final mascotOverflow = wide ? (compactWide ? 24.0 : 28.0) : 0.0;
        final headClearance = wide ? mascotOverflow + 8.0 : 0.0;
        // 让脚底与小白猫精准落在下方金句卡片上边缘（微微压边 2px）。
        final topMinHeight = wide ? (compactWide ? 174.0 : 212.0) : 0.0;

        return Padding(
          padding: EdgeInsets.only(top: headClearance),
          child: Stack(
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
                            constraints: BoxConstraints(
                              minHeight: topMinHeight,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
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
                                        onCheckIn: _handleCheckIn,
                                      ),
                                    ],
                                  ),
                                ),
                                if (wide)
                                  SizedBox(width: mascotWidth + 18)
                                else ...[
                                  const SizedBox(width: 12),
                                  _CompactMascotBadge(
                                    asset: resolvedMascotAsset,
                                    colorFilter: mascotFilter,
                                    motion: _motion,
                                    bounceTick: _bounceTick,
                                    bubble: _bubble,
                                    onTap: () => _handleMascotTap(
                                      MascotTapZone.girl,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          _QuotePanel(
                            quote: widget.quote,
                            onShuffle: widget.onShuffleQuote == null
                                ? null
                                : _handleShuffleQuote,
                            onSpeakStarted: _handleSpeakQuoteStarted,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (wide)
                Positioned(
                  top: -mascotOverflow,
                  right: 22,
                  width: mascotWidth,
                  height: mascotHeight,
                  child: RepaintBoundary(
                    child: _Mascot(
                      asset: resolvedMascotAsset,
                      breath: _breath,
                      motion: _motion,
                      colorFilter: mascotFilter,
                      bounceTick: _bounceTick,
                      bubble: _bubble,
                      bubbleZone: _bubbleZone,
                      onTapZone: _handleMascotTap,
                    ),
                  ),
                ),
            ],
          ),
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
  const _QuotePanel({
    required this.quote,
    this.onShuffle,
    this.onSpeakStarted,
  });

  final DailyQuote quote;
  final VoidCallback? onShuffle;
  final VoidCallback? onSpeakStarted;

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
    widget.onSpeakStarted?.call();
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

class _Mascot extends StatefulWidget {
  const _Mascot({
    required this.asset,
    required this.breath,
    required this.motion,
    required this.colorFilter,
    required this.bounceTick,
    required this.bubble,
    required this.bubbleZone,
    required this.onTapZone,
  });

  final String asset;
  final ValueNotifier<double> breath;
  final bool motion;
  final ColorFilter? colorFilter;
  final int bounceTick;
  final String? bubble;
  final MascotTapZone bubbleZone;
  final ValueChanged<MascotTapZone> onTapZone;

  @override
  State<_Mascot> createState() => _MascotState();
}

class _MascotState extends State<_Mascot> with SingleTickerProviderStateMixin {
  bool _hovered = false;
  late final AnimationController _hop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
  );

  @override
  void didUpdateWidget(covariant _Mascot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.bounceTick != oldWidget.bounceTick && widget.motion) {
      _hop.forward(from: 0);
    } else if (!widget.motion && _hop.isAnimating) {
      _hop.stop();
      _hop.value = 0;
    }
  }

  @override
  void dispose() {
    _hop.dispose();
    super.dispose();
  }

  ({double lift, double scaleX, double scaleY, double tilt}) _hopPose(
    double t,
  ) {
    if (t <= 0 || t >= 1) {
      return (lift: 0.0, scaleX: 1.0, scaleY: 1.0, tilt: 0.0);
    }
    final tiltSign = widget.bubbleZone == MascotTapZone.cat ? -1.0 : 1.0;
    if (t < 0.16) {
      final p = Curves.easeOut.transform(t / 0.16);
      return (
        lift: 0.0,
        scaleX: ui.lerpDouble(1.0, 1.035, p)!,
        scaleY: ui.lerpDouble(1.0, 0.945, p)!,
        tilt: 0.0,
      );
    }
    if (t < 0.48) {
      final p = Curves.easeOutCubic.transform((t - 0.16) / 0.32);
      return (
        lift: ui.lerpDouble(0.0, 7.5, p)!,
        scaleX: ui.lerpDouble(1.035, 0.975, p)!,
        scaleY: ui.lerpDouble(0.945, 1.035, p)!,
        tilt: tiltSign * ui.lerpDouble(0.0, 0.015, p)!,
      );
    }
    if (t < 0.78) {
      final p = Curves.easeInCubic.transform((t - 0.48) / 0.30);
      return (
        lift: ui.lerpDouble(7.5, 0.0, p)!,
        scaleX: ui.lerpDouble(0.975, 1.022, p)!,
        scaleY: ui.lerpDouble(1.035, 0.968, p)!,
        tilt: tiltSign * ui.lerpDouble(0.015, -0.006, p)!,
      );
    }
    final p = Curves.easeOutCubic.transform((t - 0.78) / 0.22);
    return (
      lift: 0.0,
      scaleX: ui.lerpDouble(1.022, 1.0, p)!,
      scaleY: ui.lerpDouble(0.968, 1.0, p)!,
      tilt: tiltSign * ui.lerpDouble(-0.006, 0.0, p)!,
    );
  }

  MascotTapZone _zoneFor(Offset localPosition, Size size) {
    if (size.width <= 0 || size.height <= 0) return MascotTapZone.girl;
    final nx = localPosition.dx / size.width;
    final ny = localPosition.dy / size.height;
    // 左下角小白猫区域（兼容站坐与蜷缩打盹两种姿态）。
    if (nx <= 0.40 && ny >= 0.68) return MascotTapZone.cat;
    return MascotTapZone.girl;
  }

  @override
  Widget build(BuildContext context) {
    final artwork = AnimatedSwitcher(
      duration: widget.motion
          ? const Duration(milliseconds: 220)
          : Duration.zero,
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: Image.asset(
        widget.asset,
        key: ValueKey(widget.asset),
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        isAntiAlias: true,
        gaplessPlayback: true,
        excludeFromSemantics: true,
      ),
    );
    final shadedArtwork = widget.colorFilter == null
        ? artwork
        : ColorFiltered(colorFilter: widget.colorFilter!, child: artwork);

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            // 脚底与小白猫下方的柔和接触影，随弹跳轻缩放。
            Positioned(
              left: 0,
              right: 0,
              bottom: -2,
              height: 14,
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _hop,
                  builder: (context, _) {
                    final pose = _hopPose(widget.motion ? _hop.value : 0.0);
                    final factor = (1.0 - pose.lift / 18.0).clamp(0.55, 1.0);
                    return CustomPaint(
                      painter: _MascotShadowPainter(
                        scale: factor,
                        dark: AppColors.isDark,
                      ),
                    );
                  },
                ),
              ),
            ),
            Positioned.fill(
              child: Semantics(
                button: true,
                label: '学习吉祥物，点击查看今日小鼓励',
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  onEnter: (_) {
                    if (!_hovered) setState(() => _hovered = true);
                  },
                  onExit: (_) {
                    if (_hovered) setState(() => _hovered = false);
                  },
                  child: FocusableActionDetector(
                    shortcuts: const <ShortcutActivator, Intent>{
                      SingleActivator(LogicalKeyboardKey.enter):
                          ActivateIntent(),
                      SingleActivator(LogicalKeyboardKey.space):
                          ActivateIntent(),
                    },
                    actions: <Type, Action<Intent>>{
                      ActivateIntent: CallbackAction<ActivateIntent>(
                        onInvoke: (_) {
                          widget.onTapZone(MascotTapZone.girl);
                          return null;
                        },
                      ),
                    },
                    child: GestureDetector(
                      key: const ValueKey('hero-mascot-tap'),
                      behavior: HitTestBehavior.translucent,
                      onTapUp: (details) => widget.onTapZone(
                        _zoneFor(details.localPosition, size),
                      ),
                      child: AnimatedScale(
                        scale: (_hovered && widget.motion) ? 1.022 : 1.0,
                        alignment: Alignment.bottomCenter,
                        duration: widget.motion
                            ? const Duration(milliseconds: 180)
                            : Duration.zero,
                        curve: Curves.easeOutCubic,
                        child: AnimatedBuilder(
                          animation: Listenable.merge([widget.breath, _hop]),
                          builder: (context, child) {
                            final wave = widget.motion
                                ? 0.5 -
                                      0.5 *
                                          math.cos(
                                            widget.breath.value * math.pi * 2,
                                          )
                                : 0.0;
                            final breathScaleY = 1.0 + wave * 0.011;
                            final breathScaleX = 1.0 - wave * 0.004;
                            final pose = _hopPose(
                              widget.motion ? _hop.value : 0.0,
                            );
                            final matrix = Matrix4.identity()
                              ..translateByDouble(0.0, -pose.lift, 0.0, 1.0)
                              ..rotateZ(pose.tilt)
                              ..scaleByDouble(
                                breathScaleX * pose.scaleX,
                                breathScaleY * pose.scaleY,
                                1.0,
                                1.0,
                              );
                            return Transform(
                              alignment: Alignment.bottomCenter,
                              transform: matrix,
                              child: child,
                            );
                          },
                          child: shadedArtwork,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              right: constraints.maxWidth + 6,
              top: widget.bubbleZone == MascotTapZone.cat ? null : 28,
              bottom: widget.bubbleZone == MascotTapZone.cat ? 52 : null,
              child: _MascotBubble(
                text: widget.bubble,
                motion: widget.motion,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// 窄屏降级：在问候行右侧保留吉祥物上半身头像徽章，可点击互动。
class _CompactMascotBadge extends StatefulWidget {
  const _CompactMascotBadge({
    required this.asset,
    required this.colorFilter,
    required this.motion,
    required this.bounceTick,
    required this.bubble,
    required this.onTap,
  });

  final String asset;
  final ColorFilter? colorFilter;
  final bool motion;
  final int bounceTick;
  final String? bubble;
  final VoidCallback onTap;

  @override
  State<_CompactMascotBadge> createState() => _CompactMascotBadgeState();
}

class _CompactMascotBadgeState extends State<_CompactMascotBadge>
    with SingleTickerProviderStateMixin {
  bool _hovered = false;
  late final AnimationController _hop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  );

  @override
  void didUpdateWidget(covariant _CompactMascotBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.bounceTick != oldWidget.bounceTick && widget.motion) {
      _hop.forward(from: 0);
    } else if (!widget.motion && _hop.isAnimating) {
      _hop.stop();
      _hop.value = 0;
    }
  }

  @override
  void dispose() {
    _hop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final artwork = AnimatedSwitcher(
      duration: widget.motion
          ? const Duration(milliseconds: 220)
          : Duration.zero,
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: Image.asset(
        widget.asset,
        key: ValueKey(widget.asset),
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        isAntiAlias: true,
        gaplessPlayback: true,
        excludeFromSemantics: true,
      ),
    );
    final shadedArtwork = widget.colorFilter == null
        ? artwork
        : ColorFiltered(colorFilter: widget.colorFilter!, child: artwork);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Semantics(
          button: true,
          label: '学习吉祥物，点击查看今日小鼓励',
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) {
              if (!_hovered) setState(() => _hovered = true);
            },
            onExit: (_) {
              if (_hovered) setState(() => _hovered = false);
            },
            child: GestureDetector(
              key: const ValueKey('hero-mascot-compact'),
              onTap: widget.onTap,
              child: AnimatedBuilder(
                animation: _hop,
                builder: (context, child) {
                  final lift = widget.motion
                      ? math.sin(_hop.value * math.pi) * 4.0
                      : 0.0;
                  return Transform.translate(
                    offset: Offset(0, -lift),
                    child: child,
                  );
                },
                child: AnimatedScale(
                  scale: (_hovered && widget.motion) ? 1.04 : 1.0,
                  duration: widget.motion
                      ? const Duration(milliseconds: 160)
                      : Duration.zero,
                  curve: Curves.easeOutCubic,
                  child: Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      color: AppColors.panel.withValues(
                        alpha: AppColors.isDark ? 0.65 : 0.58,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: AppColors.isDark
                            ? AppColors.border
                            : Colors.white.withValues(alpha: 0.72),
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x12000000),
                          blurRadius: 10,
                          offset: Offset(0, 3),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      children: [
                        Positioned(
                          top: -1,
                          left: -13,
                          width: 84,
                          height: 137,
                          child: shadedArtwork,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: 66,
          top: 8,
          child: _MascotBubble(
            text: widget.bubble,
            motion: widget.motion,
          ),
        ),
      ],
    );
  }
}

class _MascotBubble extends StatelessWidget {
  const _MascotBubble({required this.text, required this.motion});

  final String? text;
  final bool motion;

  @override
  Widget build(BuildContext context) {
    final duration = motion
        ? const Duration(milliseconds: 220)
        : Duration.zero;
    final reverseDuration = motion
        ? const Duration(milliseconds: 140)
        : Duration.zero;

    return AnimatedSwitcher(
      duration: duration,
      reverseDuration: reverseDuration,
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) {
        if (!motion) return child;
        final scale = Tween<double>(begin: 0.88, end: 1.0).animate(animation);
        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: scale,
            alignment: Alignment.centerRight,
            child: child,
          ),
        );
      },
      child: text == null
          ? const SizedBox.shrink(key: ValueKey('mascot-bubble-empty'))
          : Semantics(
              key: ValueKey('mascot-bubble-$text'),
              liveRegion: true,
              child: CustomPaint(
                painter: _SpeechBubblePainter(
                  fill: AppColors.panelTint,
                  border: AppColors.cardBorder,
                  shadowColor: const Color(0x16000000),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(11, 8, 17, 8),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 164),
                    child: Text(
                      text!,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

class _SpeechBubblePainter extends CustomPainter {
  const _SpeechBubblePainter({
    required this.fill,
    required this.border,
    required this.shadowColor,
  });

  final Color fill;
  final Color border;
  final Color shadowColor;

  @override
  void paint(Canvas canvas, Size size) {
    const tailW = 6.0;
    const tailHalfH = 5.0;
    const r = 10.0;
    final bodyW = (size.width - tailW).clamp(r * 2, size.width);
    final h = size.height;
    final tailY = (h * 0.5).clamp(r + tailHalfH, h - r - tailHalfH);

    final path = Path()
      ..moveTo(r, 0)
      ..lineTo(bodyW - r, 0)
      ..quadraticBezierTo(bodyW, 0, bodyW, r)
      ..lineTo(bodyW, tailY - tailHalfH)
      ..lineTo(bodyW + tailW, tailY)
      ..lineTo(bodyW, tailY + tailHalfH)
      ..lineTo(bodyW, h - r)
      ..quadraticBezierTo(bodyW, h, bodyW - r, h)
      ..lineTo(r, h)
      ..quadraticBezierTo(0, h, 0, h - r)
      ..lineTo(0, r)
      ..quadraticBezierTo(0, 0, r, 0)
      ..close();

    canvas.save();
    canvas.translate(0, 3);
    canvas.drawPath(
      path,
      Paint()
        ..color = shadowColor
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.restore();

    canvas.drawPath(path, Paint()..color = fill);
    canvas.drawPath(
      path,
      Paint()
        ..color = border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
  }

  @override
  bool shouldRepaint(covariant _SpeechBubblePainter oldDelegate) {
    return oldDelegate.fill != fill ||
        oldDelegate.border != border ||
        oldDelegate.shadowColor != shadowColor;
  }
}

class _MascotShadowPainter extends CustomPainter {
  const _MascotShadowPainter({required this.scale, required this.dark});

  final double scale;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final baseAlpha = (dark ? 0.34 : 0.16) * scale;
    final shadowColor = dark ? Colors.black : const Color(0xFF42543B);

    void drawOval(double cx, double rx, double ry) {
      final rect = Rect.fromCenter(
        center: Offset(size.width * cx, size.height * 0.55),
        width: size.width * rx * scale,
        height: size.height * ry * scale,
      );
      canvas.drawOval(
        rect,
        Paint()
          ..shader = RadialGradient(
            colors: [
              shadowColor.withValues(alpha: baseAlpha),
              shadowColor.withValues(alpha: baseAlpha * 0.35),
              shadowColor.withValues(alpha: 0),
            ],
            stops: const [0.0, 0.55, 1.0],
          ).createShader(rect),
      );
    }

    // 女孩双脚投影 + 左下角小白猫投影。
    drawOval(0.62, 0.44, 0.85);
    drawOval(0.20, 0.28, 0.72);
  }

  @override
  bool shouldRepaint(covariant _MascotShadowPainter oldDelegate) {
    return oldDelegate.scale != scale || oldDelegate.dark != dark;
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
