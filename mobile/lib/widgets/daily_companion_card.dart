import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:english_learn_shared/daily_quotes.dart';
import '../state/mobile_app_state.dart';
import '../theme/mobile_theme.dart';
import 'mascot_art.dart';

enum _DayPhase { morning, noon, afternoon, evening, night }

_DayPhase _dayPhaseOf(DateTime time) {
  final h = time.hour;
  if (h >= 5 && h < 10) return _DayPhase.morning;
  if (h >= 10 && h < 14) return _DayPhase.noon;
  if (h >= 14 && h < 18) return _DayPhase.afternoon;
  if (h >= 18 && h < 21) return _DayPhase.evening;
  return _DayPhase.night;
}

({Color top, Color bottom, Color accent, String greeting}) _skyStyle(
  _DayPhase phase,
  MobileAppPalette palette,
) {
  if (palette.isDark) {
    final (Color tint, Color orb, String greeting) = switch (phase) {
      _DayPhase.morning => (const Color(0xFF3E6F62), const Color(0xFFE7C673), '早安'),
      _DayPhase.noon => (const Color(0xFF6B653A), const Color(0xFFF0CF75), '午安'),
      _DayPhase.afternoon => (const Color(0xFF7B5438), const Color(0xFFEBA96C), '下午好'),
      _DayPhase.evening => (const Color(0xFF5D4674), const Color(0xFFE6C9A6), '晚上好'),
      _DayPhase.night => (const Color(0xFF283A4E), const Color(0xFFE8DFC0), '夜深了'),
    };
    return (
      top: Color.lerp(palette.panelTint, tint, 0.34)!,
      bottom: palette.panel,
      accent: orb,
      greeting: greeting,
    );
  }
  return switch (phase) {
    _DayPhase.morning => (
        top: const Color(0xFFEBF4EC),
        bottom: const Color(0xFFFCFDF9),
        accent: const Color(0xFF42582B),
        greeting: '早安',
      ),
    _DayPhase.noon => (
        top: const Color(0xFFF5F3DF),
        bottom: const Color(0xFFFFFFFF),
        accent: const Color(0xFF5D7635),
        greeting: '午安',
      ),
    _DayPhase.afternoon => (
        top: const Color(0xFFFAF0E2),
        bottom: const Color(0xFFFFFCF7),
        accent: const Color(0xFF8A5700),
        greeting: '下午好',
      ),
    _DayPhase.evening => (
        top: const Color(0xFFF1ECF6),
        bottom: const Color(0xFFFCFAFD),
        accent: const Color(0xFF5F4C7A),
        greeting: '晚上好',
      ),
    _DayPhase.night => (
        top: const Color(0xFFE6ECF3),
        bottom: const Color(0xFFF7F9FC),
        accent: const Color(0xFF344B63),
        greeting: '夜深了',
      ),
  };
}

/// 同步电脑端 Hero Banner 视觉与多姿态吉祥物的每日学习陪伴卡。
class DailyCompanionCard extends StatefulWidget {
  const DailyCompanionCard({super.key, this.nowOverride});

  final DateTime? nowOverride;

  @override
  State<DailyCompanionCard> createState() => _DailyCompanionCardState();
}

class _DailyCompanionCardState extends State<DailyCompanionCard>
    with SingleTickerProviderStateMixin {
  late int _quoteIndex;
  late final AnimationController _floatCtrl;

  @override
  void initState() {
    super.initState();
    final now = widget.nowOverride ?? DateTime.now();
    final dayOfYear = now.difference(DateTime(now.year, 1, 1)).inDays;
    _quoteIndex = kDailyQuotes.isEmpty ? 0 : dayOfYear.abs() % kDailyQuotes.length;
    _floatCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    );
  }

  bool get _shouldAnimate =>
      !MediaQuery.disableAnimationsOf(context) &&
      !Platform.environment.containsKey('FLUTTER_TEST');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_shouldAnimate) {
      _floatCtrl.stop();
      _floatCtrl.value = 0;
    } else if (!_floatCtrl.isAnimating) {
      _floatCtrl.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _floatCtrl.dispose();
    super.dispose();
  }

  void _shuffleQuote() {
    if (kDailyQuotes.length <= 1) return;
    HapticFeedback.selectionClick();
    final rng = math.Random();
    int next;
    do {
      next = rng.nextInt(kDailyQuotes.length);
    } while (next == _quoteIndex);
    setState(() => _quoteIndex = next);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<MobileAppState>();
    final palette = MobileAppPalette.of(context);
    final now = widget.nowOverride ?? DateTime.now();
    final phase = _dayPhaseOf(now);
    final sky = _skyStyle(phase, palette);
    final checkedToday = state.isCheckedInToday;
    final streak = state.currentStreakDays;
    final totalDays = state.totalCheckedDays;
    final quote = kDailyQuotes.isNotEmpty ? kDailyQuotes[_quoteIndex] : null;

    final pose = checkedToday
        ? MascotPose.cheer
        : (phase == _DayPhase.night ? MascotPose.night : MascotPose.normal);

    final disableAnim = MediaQuery.disableAnimationsOf(context);

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [sky.top, sky.bottom],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.cardBorder),
      ),
      padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      sky.greeting,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: sky.accent,
                      ),
                    ),
                    if (streak > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: palette.greenSoft,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: palette.greenBorder),
                        ),
                        child: Text(
                          '连续 $streak 天',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: palette.greenDeep,
                          ),
                        ),
                      ),
                  ],
                ),
                if (quote != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    quote.english,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.2,
                      fontWeight: FontWeight.w600,
                      color: palette.ink,
                      height: 1.38,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    quote.chinese,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.8,
                      color: palette.inkSoft,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '— ${quote.author}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.8,
                      color: palette.muted,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilledButton.tonalIcon(
                      key: const ValueKey('daily_check_in_button'),
                      onPressed: checkedToday
                          ? null
                          : () {
                              HapticFeedback.lightImpact();
                              state.checkInToday();
                            },
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 34),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 6,
                        ),
                        backgroundColor:
                            checkedToday ? palette.greenSoft : palette.accent,
                        foregroundColor:
                            checkedToday ? palette.greenDeep : palette.onAccent,
                        disabledBackgroundColor: palette.greenSoft,
                        disabledForegroundColor: palette.greenDeep,
                      ),
                      icon: Icon(
                        checkedToday
                            ? Icons.check_circle_rounded
                            : Icons.local_fire_department_outlined,
                        size: 15,
                      ),
                      label: Text(
                        checkedToday
                            ? '已打卡 · $totalDays 天'
                            : '今日打卡',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '朗读金句',
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      onPressed: quote == null
                          ? null
                          : () => state.tts.speak(
                                quote.english,
                                rate: state.ttsRate,
                                uk: state.preferUkAccent,
                              ),
                      icon: Icon(
                        Icons.volume_up_outlined,
                        size: 19,
                        color: palette.inkSoft,
                      ),
                    ),
                    IconButton(
                      tooltip: '换一句',
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      onPressed: _shuffleQuote,
                      icon: Icon(
                        Icons.shuffle_rounded,
                        size: 19,
                        color: palette.inkSoft,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          AnimatedBuilder(
            animation: _floatCtrl,
            builder: (context, child) {
              final dy = disableAnim ? 0.0 : -3.0 * _floatCtrl.value;
              return Transform.translate(
                offset: Offset(0, dy),
                child: child,
              );
            },
            child: MascotPoseArt(
              pose: pose,
              height: 102,
            ),
          ),
        ],
      ),
    );
  }
}
