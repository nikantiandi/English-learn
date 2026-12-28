part of 'hero_banner.dart';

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
                        dark: context.palette.isDark,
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
                      color: context.palette.panel.withValues(
                        alpha: context.palette.isDark ? 0.65 : 0.58,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: context.palette.isDark
                            ? context.palette.border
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
                  fill: context.palette.panelTint,
                  border: context.palette.cardBorder,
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
                        color: context.palette.ink,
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
