import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'mascot_art.dart';

/// 启动时覆盖内容区的轻量品牌动画。
class StartupSplash extends StatefulWidget {
  const StartupSplash({super.key});

  @override
  State<StartupSplash> createState() => _StartupSplashState();
}

class _StartupSplashState extends State<StartupSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _loop;

  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _loop = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduce == _reduceMotion && (_loop.isAnimating || reduce)) return;
    _reduceMotion = reduce;
    if (reduce) {
      _loop.stop();
      _loop.value = 0.0;
    } else if (!_loop.isAnimating) {
      _loop.repeat();
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -0.35),
            radius: 0.95,
            colors: [context.palette.panelTint, context.palette.bg],
          ),
        ),
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: _reduceMotion ? 1.0 : 0.0, end: 1.0),
            duration: _reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 450),
            curve: Curves.easeOutCubic,
            builder: (context, opacity, child) {
              return Opacity(opacity: opacity, child: child);
            },
            child: AnimatedBuilder(
              animation: _loop,
              builder: (context, _) {
                final phase = _loop.value * 2 * math.pi;
                final float = math.sin(phase) * 2.4;
                final halo = 1 + math.sin(phase) * 0.035;

                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 220,
                      height: 178,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Transform.scale(
                            scale: halo,
                            child: Container(
                              width: 158,
                              height: 158,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: RadialGradient(
                                  colors: [
                                    context.palette.greenSoft,
                                    context.palette.greenSoft.withValues(alpha: 0),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Transform.translate(
                            offset: Offset(0, float),
                            child: const MascotCatSticker(
                              size: 108,
                              showHalo: false,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'English-learn',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.3,
                        color: context.palette.ink,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      '正在准备今天的学习空间',
                      style: TextStyle(
                        fontSize: 11.5,
                        letterSpacing: 0.2,
                        color: context.palette.muted,
                      ),
                    ),
                    const SizedBox(height: 22),
                    _LoadingDots(animation: _loop),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _LoadingDots extends StatelessWidget {
  const _LoadingDots({required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 7),
              _dot(context, animation.value, i),
            ],
          ],
        );
      },
    );
  }

  Widget _dot(BuildContext context, double t, int index) {
    final wave = (math.sin(t * 2 * math.pi - index * 0.8) + 1) / 2;
    return Opacity(
      opacity: 0.22 + wave * 0.68,
      child: Transform.scale(
        scale: 0.8 + wave * 0.32,
        child: Container(
          width: 5,
          height: 5,
          decoration: BoxDecoration(
            color: context.palette.greenDeep,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}
